// [INPUT]: 依赖 Toybox.Lang 的基础类型与 Toybox.Math 的舍入运算
// [OUTPUT]: 导出 LapEngine 类，提供原子计圈锚定、速度一致性过滤单圈均速、单圈均功与 Lap 1 原生对齐
// [POS]: 单圈遥测引擎，被 TelemetrySession 持有与驱动，无 UI 或 Storage 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;

// LapEngine: Tracks per-lap time, distance, ascent, average speed, and time-weighted average power.
// On Lap 1 (unseeded), aligns Lap Avg Power & Speed directly with Edge 540 native fields;
// on Lap 2+, uses atomic compute-frame lap anchoring and currentSpeed-consistent segment integration.
class LapEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_VALID_SPEED_MPS = 42.0;
    private const MAX_DT_MS = 3000;
    private const MAX_RESUME_POWER_MS = 1000;

    private var _lapStartTimerMs as Number = 0;
    private var _lapStartDistM as Float? = 0.0;
    private var _lapStartAscentM as Number? = 0;
    private var _lapPowerWeightedSum as Double = 0.0d;
    private var _lapPowerTimeMs as Double = 0.0d;
    private var _lapValidDistM as Double = 0.0d;
    private var _lapValidTimeMs as Double = 0.0d;
    private var _lastTimerMs as Number = -1;
    private var _lastDistM as Float? = null;
    private var _wasPaused as Boolean = false;
    private var _isLap1Unseeded as Boolean = true;
    private var _pendingLapAnchor as Boolean = false;

    private var _latestTimerMs as Number = 0;

    public var lapTimeSec as Number = 0;
    public var lapDistanceKm as Float? = null;
    public var lapAscentM as Number? = null;
    public var lapAvgSpeedKmh as Float? = null;
    public var lapAvgPower as Number? = null;

    public function isLap1() as Boolean {
        return _isLap1Unseeded;
    }

    function resetAll() as Void {
        _lapStartTimerMs = 0;
        _lapStartDistM = 0.0;
        _lapStartAscentM = 0;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = -1;
        _lastDistM = null;
        _wasPaused = false;
        _isLap1Unseeded = true;
        _pendingLapAnchor = false;
        _latestTimerMs = 0;
        lapTimeSec = 0;
        lapDistanceKm = null;
        lapAscentM = null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Preserve high-water _lastTimerMs across pause so <=10s Auto Pause snap-backs never double-count power
    function onPause() as Void {
        _wasPaused = true;
        _lastDistM = null;
    }

    // Mid-activity takeover seeding: start lap baseline from current moment instead of 0
    function seedFrom(tMs as Number?, distM as Float?, ascentM as Number?) as Void {
        var cleanDist = sanitizeDistM(distM);
        resetAll();
        _isLap1Unseeded = false;
        _lapStartTimerMs = (tMs != null && tMs >= 0) ? tMs : 0;
        _lapStartDistM = cleanDist;
        _lapStartAscentM = ascentM;
        _lastTimerMs = (tMs != null && tMs >= 0) ? tMs : -1;
        _lastDistM = cleanDist;
        _latestTimerMs = _lapStartTimerMs;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAscentM = (_lapStartAscentM != null) ? 0 : null;
    }

    // Deferred atomic lap mark for async onTimerLap(): resets UI readouts immediately and locks
    // (timerTime, elapsedDistance, totalAscent) atomically from the next synchronized update() frame.
    function markLapPending(anchorHintMs as Number?) as Void {
        _isLap1Unseeded = false;
        _pendingLapAnchor = true;
        if (anchorHintMs != null && anchorHintMs >= 0) {
            _lapStartTimerMs = anchorHintMs;
            if (anchorHintMs > _latestTimerMs) {
                _latestTimerMs = anchorHintMs;
            }
        } else {
            _lapStartTimerMs = _latestTimerMs;
        }
        _lapStartDistM = null;
        _lapStartAscentM = null;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = -1;
        _lastDistM = null;
        _wasPaused = false;
        lapTimeSec = 0;
        lapDistanceKm = 0.0;
        lapAscentM = 0;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Explicit lap boundary mark (kept backward-compatible for unit tests & synchronous callers).
    // Rejects stale/zero freshDistM regressions when timer is advancing forward.
    function markLap(freshTimerMs as Number?, freshDistM as Float?, freshAscentM as Number?) as Void {
        var cleanDist = sanitizeDistM(freshDistM);
        var prevDist = _lastDistM;
        if (cleanDist != null && prevDist != null &&
            (freshTimerMs == null || (freshTimerMs as Number) >= _latestTimerMs) &&
            (cleanDist as Float) < ((prevDist as Float) - 10.0)) {
            cleanDist = null;
        }
        _isLap1Unseeded = false;
        _pendingLapAnchor = false;
        _lapStartTimerMs = (freshTimerMs != null && freshTimerMs >= 0) ? freshTimerMs : _latestTimerMs;
        if (freshTimerMs != null && freshTimerMs > _latestTimerMs) {
            _latestTimerMs = freshTimerMs;
        }
        _lapStartDistM = cleanDist;
        _lapStartAscentM = freshAscentM;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = (freshTimerMs != null && freshTimerMs >= 0) ? freshTimerMs : -1;
        _lastDistM = cleanDist;
        _wasPaused = false;
        lapTimeSec = 0;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAscentM = (_lapStartAscentM != null) ? 0 : null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    function exportState() as Array<Object?> {
        return [
            _lapStartTimerMs,
            _lapStartDistM,
            _lapStartAscentM,
            _lapPowerWeightedSum,
            _lapPowerTimeMs,
            _isLap1Unseeded,
            _lastTimerMs,
            _lapValidDistM,
            _lapValidTimeMs,
            _pendingLapAnchor
        ] as Array<Object?>;
    }

    function restoreState(
        startTimerMs as Number?,
        startDistM as Float?,
        startAscentM as Number?,
        pwrSum as Double?,
        pwrTimeMs as Double?,
        isLap1 as Boolean?,
        lastTimerMs as Number?,
        validDistM as Double?,
        validTimeMs as Double?,
        pendingAnchor as Boolean?
    ) as Boolean {
        // Reject corrupted core fields without downgrading Lap 1 native alignment
        if (startTimerMs == null || startTimerMs < 0 || isLap1 == null) {
            return false;
        }
        resetAll();
        _lapStartTimerMs = startTimerMs;
        _lapStartDistM = sanitizeDistM(startDistM);
        _lapStartAscentM = startAscentM;
        _lapPowerWeightedSum = (pwrSum != null && pwrSum == pwrSum && pwrSum >= 0.0d && pwrSum <= 1.0e14d) ? pwrSum : 0.0d;
        _lapPowerTimeMs = (pwrTimeMs != null && pwrTimeMs == pwrTimeMs && pwrTimeMs >= 0.0d && pwrTimeMs <= 1.0e11d) ? pwrTimeMs : 0.0d;
        if (_lapPowerTimeMs <= 0.0d || (_lapPowerWeightedSum / _lapPowerTimeMs) > MAX_VALID_POWER.toDouble()) {
            _lapPowerWeightedSum = 0.0d;
            _lapPowerTimeMs = 0.0d;
        }
        _lapValidDistM = (validDistM != null && validDistM == validDistM && validDistM >= 0.0d && validDistM <= 1.0e8d) ? validDistM : 0.0d;
        _lapValidTimeMs = (validTimeMs != null && validTimeMs == validTimeMs && validTimeMs >= 0.0d && validTimeMs <= 1.0e11d) ? validTimeMs : 0.0d;
        if (_lapValidTimeMs <= 0.0d || (_lapValidDistM / (_lapValidTimeMs / 1000.0d)) > MAX_VALID_SPEED_MPS.toDouble()) {
            _lapValidDistM = 0.0d;
            _lapValidTimeMs = 0.0d;
        }
        _isLap1Unseeded = isLap1;
        _pendingLapAnchor = (pendingAnchor != null) ? pendingAnchor : false;
        _lastTimerMs = (lastTimerMs != null && lastTimerMs >= 0) ? lastTimerMs : _lapStartTimerMs;
        _latestTimerMs = _lastTimerMs;
        _wasPaused = true;
        if (_lapPowerTimeMs > 0.0d) {
            lapAvgPower = Math.round(_lapPowerWeightedSum / _lapPowerTimeMs).toNumber();
        }
        if (_lapValidTimeMs > 0.0d) {
            lapAvgSpeedKmh = ((_lapValidDistM / (_lapValidTimeMs / 1000.0d)) * 3.6d).toFloat();
        }
        return true;
    }

    function update(
        timerMs as Number?,
        elapsedDistM as Float?,
        currentSpeedMps as Float?,
        nativeAvgSpeedMps as Float?,
        currentPower as Number?,
        nativeAvgPower as Number?,
        totalAscentM as Number?,
        isRecording as Boolean
    ) as Void {
        var cleanDistM = sanitizeDistM(elapsedDistM);
        var curSpdValid = false;
        var curSpdVal = 0.0;
        if (currentSpeedMps != null) {
            var s = currentSpeedMps as Float;
            if (s == s && s >= 0.0 && s <= MAX_VALID_SPEED_MPS) {
                curSpdValid = true;
                curSpdVal = s;
            }
        }

        // Atomic anchor lock on the first synchronized compute() frame after markLapPending()
        // Preserves exact LAP event timestamp (zero 1..3s delay vs Garmin native Lap Timer) while locking
        // distance/ascent cleanly and crediting any <=MAX_DT_MS active interval via currentPower & currentSpeed.
        if (_pendingLapAnchor) {
            if (timerMs != null) {
                var tSafe = (timerMs >= 0) ? timerMs : 0;
                if (_lapStartTimerMs <= 0 || tSafe < _lapStartTimerMs) {
                    _lapStartTimerMs = tSafe;
                }
                if (tSafe > _latestTimerMs) {
                    _latestTimerMs = tSafe;
                }
                _lapStartDistM = cleanDistM;
                _lapStartAscentM = totalAscentM;
                _lastTimerMs = tSafe;
                _lastDistM = isRecording ? cleanDistM : null;
                _wasPaused = !isRecording;
                _pendingLapAnchor = false;
                var initLapMs = tSafe - _lapStartTimerMs;
                lapTimeSec = (initLapMs > 0) ? (initLapMs / 1000) : 0;
                lapDistanceKm = (cleanDistM != null) ? 0.0 : null;
                lapAscentM = (totalAscentM != null) ? 0 : null;
                lapAvgSpeedKmh = null;
                lapAvgPower = null;
                if (isRecording && initLapMs > 0 && initLapMs <= MAX_DT_MS) {
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        _lapPowerWeightedSum = currentPower.toDouble() * initLapMs.toDouble();
                        _lapPowerTimeMs = initLapMs.toDouble();
                        lapAvgPower = currentPower;
                    }
                    if (curSpdValid) {
                        var initSec = initLapMs.toDouble() / 1000.0d;
                        _lapValidDistM = curSpdVal.toDouble() * initSec;
                        _lapValidTimeMs = initLapMs.toDouble();
                        lapAvgSpeedKmh = (curSpdVal * 3.6);
                    }
                }
            }
            return;
        }

        if (!isRecording) {
            onPause();
        }

        if (timerMs != null) {
            // Check real rollback (> 10s or reset to 0) against _latestTimerMs;
            // ignore minor <= 10s Auto Pause timer snap-backs so lap totals are never wiped mid-ride!
            if (_latestTimerMs > 0 && (timerMs == 0 || (_latestTimerMs - timerMs) > 10000)) {
                if (timerMs > 0) {
                    // Non-zero rollback (e.g. FIT seek): align lap start timer with distance & ascent baseline
                    seedFrom(timerMs, cleanDistM, totalAscentM);
                } else {
                    resetAll();
                    _lapStartDistM = (cleanDistM != null) ? cleanDistM : 0.0;
                    _lapStartAscentM = (totalAscentM != null) ? totalAscentM : 0;
                }
            }
            if (timerMs > _latestTimerMs) {
                _latestTimerMs = timerMs;
            }
        }
        if (cleanDistM != null && _lapStartDistM == null) {
            _lapStartDistM = cleanDistM;
        }
        if (totalAscentM != null && _lapStartAscentM == null) {
            _lapStartAscentM = totalAscentM;
        }

        // Use live timerMs so lapTime stays strictly aligned with top-bar rideTime during Auto Pause snap-backs
        var curTimerMs = (timerMs != null) ? timerMs : _latestTimerMs;
        var lapMs = curTimerMs - _lapStartTimerMs;
        if (lapMs < 0) { lapMs = 0; }
        lapTimeSec = lapMs / 1000;

        var lapDistM = -1.0;
        if (cleanDistM != null && _lapStartDistM != null) {
            lapDistM = (cleanDistM as Float) - (_lapStartDistM as Float);
            if (lapDistM < 0.0) { lapDistM = 0.0; }
            lapDistanceKm = lapDistM / 1000.0;
        } else {
            lapDistanceKm = null;
        }

        if (totalAscentM != null && _lapStartAscentM != null) {
            var dAsc = (totalAscentM as Number) - (_lapStartAscentM as Number);
            if (dAsc < 0) { dAsc = 0; }
            lapAscentM = dAsc;
        } else {
            lapAscentM = null;
        }

        // Accumulate time-weighted lap power & currentSpeed-consistent segment distance/time lap avg speed
        if (isRecording && timerMs != null && timerMs > 0) {
            if (_lastTimerMs < 0) {
                _lastTimerMs = timerMs;
                _lastDistM = cleanDistM;
                _wasPaused = false;
                if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                    _lapPowerWeightedSum += currentPower.toDouble() * 1000.0d;
                    _lapPowerTimeMs += 1000.0d;
                }
            } else if (timerMs > _lastTimerMs) {
                var dtMs = timerMs - _lastTimerMs;
                var prevDist = _lastDistM;
                _lastTimerMs = timerMs;
                _lastDistM = cleanDistM;

                if (_wasPaused) {
                    // Clean post-pause resume past high-water mark: cap active power weight to 1s (matches Power/W')
                    _wasPaused = false;
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        var resumeMs = (dtMs <= MAX_RESUME_POWER_MS) ? dtMs.toDouble() : 1000.0d;
                        _lapPowerWeightedSum += currentPower.toDouble() * resumeMs;
                        _lapPowerTimeMs += resumeMs;
                    }
                } else if (dtMs <= MAX_DT_MS) {
                    var dtSec = dtMs.toDouble() / 1000.0d;
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        _lapPowerWeightedSum += currentPower.toDouble() * dtMs.toDouble();
                        _lapPowerTimeMs += dtMs.toDouble();
                    }

                    var usedDeltaDist = false;
                    if (cleanDistM != null && prevDist != null) {
                        var dDist = ((cleanDistM as Float) - (prevDist as Float)).toDouble();
                        var stepMps = dDist / dtSec;
                        var stepAllowed = (dDist >= 0.0d) && (stepMps <= MAX_VALID_SPEED_MPS.toDouble());
                        if (stepAllowed && curSpdValid) {
                            // Symmetric consistency gate: blocks both GPS catch-up spikes AND stalled 0m quantization ticks
                            var limitMps = (dtMs < 800)
                                ? maxDouble(curSpdVal.toDouble() * 1.25d, curSpdVal.toDouble() + 2.0d)
                                : maxDouble(curSpdVal.toDouble() * 1.4d, curSpdVal.toDouble() + 3.0d);
                            if (stepMps > limitMps || (curSpdVal > 2.0 && stepMps < (curSpdVal.toDouble() * 0.5d))) {
                                stepAllowed = false;
                            }
                        }
                        if (stepAllowed) {
                            _lapValidDistM += dDist;
                            _lapValidTimeMs += dtMs.toDouble();
                            usedDeltaDist = true;
                        }
                    }
                    if (!usedDeltaDist && curSpdValid) {
                        _lapValidDistM += curSpdVal.toDouble() * dtSec;
                        _lapValidTimeMs += dtMs.toDouble();
                    }
                }
            }
            // Note: when timerMs <= _lastTimerMs (Auto Pause snap-back), skip accumulation cleanly!
        }

        // Lap Avg Power: On Lap 1 (unseeded & started >= 1s), align 100% with Edge 540 native info.averagePower;
        // on Lap 2+ (or when nativeAvgPower is null), use local snap-back-safe time-weighted average.
        if (_isLap1Unseeded && timerMs != null && timerMs >= 1000 && nativeAvgPower != null && nativeAvgPower >= 0 && nativeAvgPower <= MAX_VALID_POWER) {
            lapAvgPower = nativeAvgPower;
        } else if (_lapPowerTimeMs > 0.0d) {
            lapAvgPower = Math.round(_lapPowerWeightedSum / _lapPowerTimeMs).toNumber();
        } else {
            lapAvgPower = null;
        }

        // Lap Avg Speed:
        // 1. On Lap 1 (unseeded), align 100% with Edge 540 native info.averageSpeed (prevents LP/AVG 0.1 mismatch)
        // 2. On Lap 2+, use spike-filtered, pause-safe, phase-locked segment accumulator as authoritative source
        // 3. Cold fallback (only when _lapValidTimeMs == 0, e.g. post-seedFrom/restore gap): speed-guarded lapDistM/lapMs
        if (_isLap1Unseeded && timerMs != null && timerMs >= 1000 && nativeAvgSpeedMps != null) {
            var natSpd = nativeAvgSpeedMps as Float;
            if (natSpd == natSpd && natSpd >= 0.0 && natSpd <= MAX_VALID_SPEED_MPS) {
                lapAvgSpeedKmh = natSpd * 3.6;
                return;
            }
        }
        if (_lapValidTimeMs > 0.0d) {
            lapAvgSpeedKmh = ((_lapValidDistM / (_lapValidTimeMs / 1000.0d)) * 3.6d).toFloat();
        } else if (lapDistM >= 0.0 && lapMs >= 1000) {
            var exactMps = lapDistM.toDouble() / (lapMs.toDouble() / 1000.0d);
            var exactAllowed = (exactMps >= 0.0d) && (exactMps <= MAX_VALID_SPEED_MPS.toDouble());
            if (exactAllowed && curSpdValid) {
                var coldLimit = maxDouble(curSpdVal.toDouble() * 1.5d, curSpdVal.toDouble() + 4.0d);
                if (exactMps > coldLimit) {
                    exactAllowed = false;
                }
            }
            lapAvgSpeedKmh = exactAllowed ? (exactMps * 3.6d).toFloat() : null;
        } else {
            lapAvgSpeedKmh = null;
        }
    }

    private function maxDouble(a as Double, b as Double) as Double {
        return (a > b) ? a : b;
    }

    private function sanitizeDistM(distM as Float?) as Float? {
        if (distM == null) {
            return null;
        }
        var d = distM as Float;
        return (d == d && d >= 0.0 && d <= 10000000.0) ? d : null;
    }
}
