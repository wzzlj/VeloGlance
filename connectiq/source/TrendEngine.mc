// [INPUT]: 依赖 Toybox.Lang 基础数值与定长数组类型
// [OUTPUT]: 导出 TrendEngine 类，维护 36s 1 Hz 心率趋势与分区缓存（断连 >10s 自动过期清零）及 44s 1 Hz 功率微柱环缓（暂停冻结、0W 留点、断连留空隙）
// [POS]: connectiq/source 的波形分割线数据缓冲引擎，由 TelemetrySession 持有，零 Graphics/WatchUi 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;

// TrendEngine: Zero-allocation fixed ring buffers for the Divider Sparkline corridor:
// - 36s 1 Hz wall-clock HR trend + cached zone colors (continues during stops, expires on >10s strap dropout)
// - 44s 1 Hz recording-clock 3s-smoothed Power & Zone bars (freezes on Auto Pause, logs 0W coasting & -1 dropout gaps)
class TrendEngine {
    public static const HR_HIST_SIZE = 36;
    public static const PWR_HIST_SIZE = 44;

    private const MAX_VALID_HR = 240;
    private const MAX_VALID_POWER = 2500;
    private const MAX_HR_GAP_MS = 10000;
    private const MIN_HR_STEP_MS = 1000;

    public var hrHist as ByteArray = new [36]b;
    public var hrZoneHist as ByteArray = new [36]b;
    public var hrHistIdx as Number = 0;
    public var hrHistCnt as Number = 0;
    private var _hasHrMs as Boolean = false;
    private var _lastValidHrMs as Number = 0;
    private var _lastHrMs as Number = 0;

    public var pwrHist as Array<Number> = new Array<Number>[44];
    public var pwrZoneHist as ByteArray = new [44]b;
    public var pwrHistIdx as Number = 0;
    public var pwrHistCnt as Number = 0;
    private var _lastPwrSec as Number = -1;

    function reset() as Void {
        hrHistIdx = 0;
        hrHistCnt = 0;
        _hasHrMs = false;
        _lastHrMs = 0;
        pwrHistIdx = 0;
        pwrHistCnt = 0;
        _lastPwrSec = -1;
    }

    // 1 Hz wall-clock ring buffer for floating E3 HR trend sparkline (updates live while pausing;
    // uses raw 32-bit ms deltas so 24.85-day getTimer() wraparound never wipes HR history; expires on >10s dropout)
    function recordHrSample(hr as Number?, hrZone as Number, wallMs as Number) as Void {
        if (_hasHrMs) {
            var gapMs = wallMs - _lastValidHrMs;
            if (gapMs < 0 || gapMs > MAX_HR_GAP_MS) {
                hrHistIdx = 0;
                hrHistCnt = 0;
                _hasHrMs = false;
            }
        }
        if (hr == null || (hr as Number) <= 0 || (hr as Number) > MAX_VALID_HR) {
            return;
        }
        if (_hasHrMs) {
            var stepMs = wallMs - _lastHrMs;
            if (stepMs >= 0 && stepMs < MIN_HR_STEP_MS) {
                return;
            }
            // Advance on the original phase so jitter cannot accumulate.
            for (var n = stepMs / 1000; n > 1; n -= 1) {
                hrHist[hrHistIdx] = 0;
                hrZoneHist[hrHistIdx] = 0;
                hrHistIdx = (hrHistIdx + 1) % HR_HIST_SIZE;
                if (hrHistCnt < HR_HIST_SIZE) { hrHistCnt += 1; }
            }
            _lastHrMs = wallMs - (stepMs % 1000);
        } else { _lastHrMs = wallMs; }
        _hasHrMs = true;
        _lastValidHrMs = wallMs;
        hrHist[hrHistIdx] = hr as Number;
        hrZoneHist[hrHistIdx] = (hrZone >= 1 && hrZone <= 5) ? hrZone : 0;
        hrHistIdx = (hrHistIdx + 1) % HR_HIST_SIZE;
        if (hrHistCnt < HR_HIST_SIZE) {
            hrHistCnt += 1;
        }
    }

    // 1 Hz active-recording ring buffer for Zwift-style P2 Power micro-bars:
    // freezes during Auto Pause; logs valid 0W coasting (0) and active power dropouts (-1 empty gap).
    function recordPowerSample(watts3s as Number?, zone3s as Number, timerSec as Number?, isRecording as Boolean) as Void {
        if (!isRecording || timerSec == null) {
            return;
        }
        var tSec = timerSec as Number;
        if (_lastPwrSec >= 0) {
            if (tSec == _lastPwrSec) {
                return;
            }
            if (tSec < _lastPwrSec) {
                if (tSec == 0 || (_lastPwrSec - tSec) > 10) {
                    pwrHistIdx = 0;
                    pwrHistCnt = 0;
                    _lastPwrSec = -1;
                } else {
                    // Minor <= 10s Auto Pause snap-back: preserve existing power bars without duplicate push
                    return;
                }
            } else if ((tSec - _lastPwrSec) > 10) {
                // Forward page-away jump >10s: drop stale power bars rather than splicing old history next to live
                pwrHistIdx = 0;
                pwrHistCnt = 0;
            } else {
                while (_lastPwrSec + 1 < tSec) {
                    _lastPwrSec += 1;
                    pwrHist[pwrHistIdx] = -1;
                    pwrZoneHist[pwrHistIdx] = 0;
                    pwrHistIdx = (pwrHistIdx + 1) % PWR_HIST_SIZE;
                    if (pwrHistCnt < PWR_HIST_SIZE) { pwrHistCnt += 1; }
                }
            }
        }
        if (watts3s == null) {
            // Only log explicit dropout gap (-1) once ride has started showing bars
            if (pwrHistCnt > 0) {
                _lastPwrSec = tSec;
                pwrHist[pwrHistIdx] = -1;
                pwrZoneHist[pwrHistIdx] = 0;
                pwrHistIdx = (pwrHistIdx + 1) % PWR_HIST_SIZE;
                if (pwrHistCnt < PWR_HIST_SIZE) {
                    pwrHistCnt += 1;
                }
            }
            return;
        }
        var w = watts3s as Number;
        if (w < 0 || w > MAX_VALID_POWER) {
            return;
        }
        _lastPwrSec = tSec;
        var z = (w > 0 && zone3s >= 1 && zone3s <= 7) ? zone3s : 0;
        pwrHist[pwrHistIdx] = w;
        pwrZoneHist[pwrHistIdx] = z;
        pwrHistIdx = (pwrHistIdx + 1) % PWR_HIST_SIZE;
        if (pwrHistCnt < PWR_HIST_SIZE) {
            pwrHistCnt += 1;
        }
    }
}
