// [INPUT]: 依赖 Toybox.Lang 基础数值与定长数组类型
// [OUTPUT]: 导出 TrendEngine 类，维护 36s 1 Hz 心率趋势环缓与 44s 1 Hz 功率微柱环缓（暂停冻结、滑行 0W 保留、回滚防重）
// [POS]: connectiq/source 的波形分割线数据缓冲引擎，由 TelemetrySession 持有，零 Graphics/WatchUi 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;

// TrendEngine: Zero-allocation fixed ring buffers for the Divider Sparkline corridor:
// - 36s 1 Hz wall-clock HR trend (continues during stops so riders observe HR recovery)
// - 44s 1 Hz recording-clock 3s-smoothed Power & Zone bars (freezes on Auto Pause, logs valid 0W coasting)
class TrendEngine {
    public static const HR_HIST_SIZE = 36;
    public static const PWR_HIST_SIZE = 44;

    private const MAX_VALID_HR = 240;
    private const MAX_VALID_POWER = 2500;

    public var hrHist as Array<Number> = new Array<Number>[36];
    public var hrHistIdx as Number = 0;
    public var hrHistCnt as Number = 0;
    private var _lastHrSec as Number = -1;

    public var pwrHist as Array<Number> = new Array<Number>[44];
    public var pwrZoneHist as Array<Number> = new Array<Number>[44];
    public var pwrHistIdx as Number = 0;
    public var pwrHistCnt as Number = 0;
    private var _lastPwrSec as Number = -1;

    function reset() as Void {
        hrHistIdx = 0;
        hrHistCnt = 0;
        _lastHrSec = -1;
        pwrHistIdx = 0;
        pwrHistCnt = 0;
        _lastPwrSec = -1;
    }

    // 1 Hz wall-clock ring buffer for floating E3 HR trend sparkline (updates live while riding & pausing)
    function recordHrSample(hr as Number?, wallSec as Number) as Void {
        if (hr == null || (hr as Number) <= 0 || (hr as Number) > MAX_VALID_HR) {
            return;
        }
        if (wallSec == _lastHrSec) {
            return;
        }
        _lastHrSec = wallSec;
        hrHist[hrHistIdx] = hr as Number;
        hrHistIdx = (hrHistIdx + 1) % HR_HIST_SIZE;
        if (hrHistCnt < HR_HIST_SIZE) {
            hrHistCnt += 1;
        }
    }

    // 1 Hz active-recording ring buffer for Zwift-style P2 Power micro-bars (freezes during Auto Pause; keeps 0W coasting)
    function recordPowerSample(watts3s as Number?, zone3s as Number, timerSec as Number?, isRecording as Boolean) as Void {
        if (!isRecording || timerSec == null) {
            return;
        }
        if (watts3s == null) {
            return;
        }
        var w = watts3s as Number;
        if (w < 0 || w > MAX_VALID_POWER) {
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
                } else {
                    // Minor <= 10s Auto Pause snap-back: preserve existing power bars without duplicate push
                    return;
                }
            }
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
