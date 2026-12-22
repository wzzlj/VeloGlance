// [INPUT]: 依赖 Toybox.Lang 的数值类型与 Toybox.Math 的指数/舍入运算
// [OUTPUT]: 导出 WPrimeEngine 类，提供微分 W'bal 消耗/恢复模型、暂停实时恢复、离线恢复与 W4 低储备迟滞
// [POS]: 无氧储备核心引擎，被 TelemetrySession 持有与驱动，无 UI 或 Storage 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;

// WPrimeEngine: Standard differential W'bal model (Skiba / Froncioni-Clarke differential form).
// - P > CP: linear expenditure  B_new = max(0, B_old - (P - CP) * dt)
// - P == CP: balance remains strictly unchanged (zero false recovery)
// - P < CP: exponential recovery B_new = Wmax - (Wmax - B_old) * exp(-(CP - P) * dt / Wmax)
// - Paused (Auto Pause / red light / long rest): 0W physiological recovery via elapsedTime
class WPrimeEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_PAUSE_STEP_MS = 3600000; // Cap single-step recovery integration at 1h
    private const MAX_SANE_PAUSE_MS = 86400000; // Reject bogus >24h elapsed jumps
    private const M_E = 2.7182818;

    private var _cp as Float? = null;
    private var _wPrimeMax as Float? = null;
    private var _wBal as Float = 0.0;
    private var _pendingMs as Number = 0;
    private var _excess as Float = 0.0;
    private var _lastTimerMs as Number = -1;
    private var _lastPauseElapsedMs as Number = -1;
    private var _lastElapsedMs as Number = -1;
    private var _wasPaused as Boolean = false;
    private var _initialized as Boolean = false;

    public var isEnabled as Boolean = false;
    public var percent as Number? = null;
    public var isLowReserve as Boolean = false; // W4 state: <=20% trigger, >=25% release

    function initialize(cp as Number?, wPrimeJoules as Number?) {
        setConfig(cp, wPrimeJoules);
    }

    (:extendedCode)
    function setConfig(cp as Number?, wPrimeJoules as Number?) as Void {
        var validCfg = (cp != null && cp > 0 && wPrimeJoules != null && wPrimeJoules > 0);
        if (validCfg && isEnabled && _cp != null && _wPrimeMax != null &&
            (cp as Number).toFloat() == (_cp as Float) &&
            (wPrimeJoules as Number).toFloat() == (_wPrimeMax as Float)) {
            // Unchanged W' settings (e.g. toggling powerSubSlot): preserve live timestamps without dropping 1s
            return;
        }
        if (!validCfg && !isEnabled) {
            return;
        }
        // Always break sampling timestamps on actual config toggle/update to avoid bridging across disabled intervals
        _pendingMs = 0;
        _lastTimerMs = -1;
        _lastPauseElapsedMs = -1;
        _wasPaused = false;
        if (validCfg) {
            var newMax = (wPrimeJoules as Number).toFloat();
            if (!_initialized || _wPrimeMax == null || (_wPrimeMax as Float) <= 0.0) {
                _wBal = newMax;
                _initialized = true;
            } else {
                // Preserve percentage reserve proportionally when W' capacity is updated mid-ride
                var ratio = _wBal / (_wPrimeMax as Float);
                if (ratio < 0.0) { ratio = 0.0; }
                if (ratio > 1.0) { ratio = 1.0; }
                _wBal = newMax * ratio;
            }
            _cp = (cp as Number).toFloat();
            _wPrimeMax = newMax;
            isEnabled = true;
            syncOutputs();
        } else {
            _cp = null;
            _wPrimeMax = null;
            _initialized = false;
            isEnabled = false;
            percent = null;
            isLowReserve = false;
        }
    }

    function reset() as Void {
        _pendingMs = 0;
        _lastTimerMs = -1;
        _lastPauseElapsedMs = -1;
        _lastElapsedMs = -1;
        _wasPaused = false;
        isLowReserve = false;
        if (_cp != null && _wPrimeMax != null) {
            _wBal = _wPrimeMax as Float;
            _initialized = true;
            syncOutputs();
        } else {
            _wBal = 0.0;
            _initialized = false;
            percent = null;
        }
    }

    function exportState() as Array<Object?> {
        return [_wBal, _lastTimerMs, _lastElapsedMs, _wPrimeMax, isLowReserve] as Array<Object?>;
    }

    (:extendedCode)
    function restoreState(wBal as Float?, lastTimerMs as Number?, savedMax as Float?, savedLow as Boolean?) as Boolean {
        if (!isEnabled || _wPrimeMax == null || wBal == null) {
            return false;
        }
        var wb = wBal as Float;
        if (wb != wb || wb < -1.0e7 || wb > 1.0e7) {
            return false;
        }
        var wMax = _wPrimeMax as Float;
        var clamped = wb;
        if (savedMax != null) {
            var sm = savedMax as Float;
            if (sm == sm && sm >= 1000.0 && sm <= 100000.0 && sm != wMax) {
                var ratio = wb / sm;
                if (ratio < 0.0) { ratio = 0.0; }
                if (ratio > 1.0) { ratio = 1.0; }
                clamped = wMax * ratio;
            }
        }
        if (clamped < 0.0) { clamped = 0.0; }
        if (clamped > wMax) { clamped = wMax; }
        _wBal = clamped;
        _initialized = true;
        if (lastTimerMs != null && lastTimerMs >= 0) {
            _lastTimerMs = lastTimerMs;
        }
        isLowReserve = (savedLow != null) ? (savedLow as Boolean) : false;
        _wasPaused = true;
        syncOutputs();
        return true;
    }

    // Credit physiological 0W recovery accrued while DataField was inactive during a pause
    function applyOfflineRecovery(offlinePauseMs as Number?) as Void {
        if (!isEnabled || !_initialized || _cp == null || _wPrimeMax == null || offlinePauseMs == null) {
            return;
        }
        var pauseMs = offlinePauseMs as Number;
        if (pauseMs <= 0 || pauseMs > MAX_SANE_PAUSE_MS) {
            return;
        }
        var effDtMs = (pauseMs > MAX_PAUSE_STEP_MS) ? MAX_PAUSE_STEP_MS : pauseMs;
        applyZeroWattRecovery(effDtMs);
        syncOutputs();
    }

    function update(instantPower as Number?, timerMs as Number?, elapsedMs as Number?, isRecording as Boolean, isPaused as Boolean) as Void {
        if (_cp == null || _wPrimeMax == null || !_initialized) {
            percent = null;
            isLowReserve = false;
            return;
        }

        if (elapsedMs != null && elapsedMs >= 0) {
            _lastElapsedMs = elapsedMs;
        }

        // Real-time physiological recovery at 0W during Auto Pause / traffic light / long stops
        if (!isRecording) {
            if (_pendingMs > 0) { _pendingMs = 0; syncOutputs(); }
            _wasPaused = true;
            if (isPaused && elapsedMs != null) {
                if (_lastPauseElapsedMs < 0) {
                    _lastPauseElapsedMs = elapsedMs;
                } else if (elapsedMs > _lastPauseElapsedMs) {
                    var pauseDtMs = elapsedMs - _lastPauseElapsedMs;
                    _lastPauseElapsedMs = elapsedMs;
                    if (pauseDtMs <= MAX_SANE_PAUSE_MS) {
                        var effDtMs = (pauseDtMs > MAX_PAUSE_STEP_MS) ? MAX_PAUSE_STEP_MS : pauseDtMs;
                        applyZeroWattRecovery(effDtMs);
                        syncOutputs();
                    }
                }
            } else {
                _lastPauseElapsedMs = -1;
            }
            return;
        }

        // Flush any remaining un-credited pause interval when resuming directly from a single-callback pause/sleep
        if (_wasPaused && _lastPauseElapsedMs >= 0 && elapsedMs != null && (elapsedMs as Number) > _lastPauseElapsedMs) {
            var tailPauseMs = (elapsedMs as Number) - _lastPauseElapsedMs;
            if (timerMs != null && _lastTimerMs >= 0 && (timerMs as Number) > _lastTimerMs) {
                var activeAdv = (timerMs as Number) - _lastTimerMs;
                if (activeAdv < tailPauseMs) { tailPauseMs -= activeAdv; }
                else { tailPauseMs = 0; }
            }
            if (tailPauseMs > 0 && tailPauseMs <= MAX_SANE_PAUSE_MS) {
                var effTail = (tailPauseMs > MAX_PAUSE_STEP_MS) ? MAX_PAUSE_STEP_MS : tailPauseMs;
                applyZeroWattRecovery(effTail);
                syncOutputs();
            }
        }
        _lastPauseElapsedMs = -1;
        if (timerMs == null) {
            return;
        }
        if (_lastTimerMs < 0) {
            _lastTimerMs = timerMs;
            _wasPaused = false;
            syncOutputs();
            return;
        }

        var dtMs = timerMs - _lastTimerMs;
        if (dtMs <= 0) {
            if (timerMs == 0 || dtMs < -10000) {
                reset();
                _lastTimerMs = timerMs;
            } else if (_wasPaused && instantPower != null && instantPower <= MAX_VALID_POWER) {
                // Preview a sprint without persisting unelapsed work.
                _wasPaused = false;
                _excess = instantPower.toFloat() - (_cp as Float);
                if (_excess > 0) { _pendingMs = 1000; previewSprint(); }
            }
            return;
        }
        _lastTimerMs = timerMs;
        if (_wasPaused) {
            _wasPaused = false;
            if (dtMs > 1000) { dtMs = 1000; }
        }
        if (_pendingMs > 0) {
            var used = dtMs < _pendingMs ? dtMs : _pendingMs;
            _wBal -= _excess * used / 1000.0;
            if (_wBal < 0) { _wBal = 0.0; }
            _pendingMs -= used;
            dtMs -= used;
            syncOutputs();
            if (_pendingMs > 0) { previewSprint(); }
            if (dtMs == 0) { return; }
        }

        // Ignore long gaps or invalid power spikes; never grant free recovery on missing power
        if (dtMs > 5000 || instantPower == null || instantPower < 0 || instantPower > MAX_VALID_POWER) {
            return;
        }

        var dt = dtMs.toFloat() / 1000.0;
        var p = instantPower.toFloat();
        var cp2 = _cp as Float;
        var wMax2 = _wPrimeMax as Float;

        if (p > cp2) {
            _wBal -= (p - cp2) * dt;
            if (_wBal < 0.0) {
                _wBal = 0.0;
            }
        } else if (p < cp2) {
            // Standard differential recovery only strictly below CP
            var dcp = cp2 - p;
            var factor = Math.pow(M_E, -(dcp * dt) / wMax2).toFloat();
            _wBal = wMax2 - ((wMax2 - _wBal) * factor);
        }
        // When p == cp, _wBal stays strictly unchanged

        if (_wBal > wMax2) {
            _wBal = wMax2;
        }
        syncOutputs();
    }

    private function applyZeroWattRecovery(dtMs as Number) as Void {
        if (_cp == null || _wPrimeMax == null) {
            return;
        }
        var cp = _cp as Float;
        var wMax = _wPrimeMax as Float;
        var pDt = dtMs.toFloat() / 1000.0;
        var pFactor = Math.pow(M_E, -(cp * pDt) / wMax).toFloat();
        _wBal = wMax - ((wMax - _wBal) * pFactor);
        if (_wBal > wMax) {
            _wBal = wMax;
        }
    }

    private function previewSprint() as Void {
        var estimate = _wBal - _excess * _pendingMs / 1000.0;
        percent = estimate <= 0 ? 0 : Math.round(estimate * 100.0 / (_wPrimeMax as Float)).toNumber();
    }

    private function syncOutputs() as Void {
        if (_wPrimeMax == null || (_wPrimeMax as Float) <= 0.0) {
            percent = null;
            isLowReserve = false;
            return;
        }
        var pct = Math.round((_wBal / (_wPrimeMax as Float)) * 100.0).toNumber();
        if (pct < 0) { pct = 0; }
        if (pct > 100) { pct = 100; }
        percent = pct;

        // W4 hysteresis: trigger <= 20%, release >= 25%
        if (!isLowReserve && pct <= 20) {
            isLowReserve = true;
        } else if (isLowReserve && pct >= 25) {
            isLowReserve = false;
        }
    }
}
