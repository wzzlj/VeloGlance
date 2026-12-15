// [INPUT]: 依赖 Toybox.Lang 提供基础数值与数组类型
// [OUTPUT]: 导出 PowerBalanceEngine 类，执行双边 ANT+ 左右平衡 3 秒滑动平均、无效脚过滤与 3.5 秒停脚超时清理
// [POS]: connectiq/source 的左右平衡纯算法引擎，由 TelemetrySession 按需驱动，零 AntPlus/Graphics 依赖以支持离线 VM 单测
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;

// PowerBalanceEngine: Pure 3-second sliding average for ANT+ dual-sided pedal power balance.
// Enforces rightPedalIndicator == true (rejects unknown/single-sided reports), keeps L + R == 100,
// and expires stale/coasting readings after >3s so the UI cleanly falls back to "--".
class PowerBalanceEngine {
    public static const WINDOW_SIZE = 3;
    public static const STALE_TIMEOUT_MS = 3500;

    public var leftPct as Number? = null;
    public var rightPct as Number? = null;

    private var _rightBuf as Array<Number> = [0, 0, 0];
    private var _tsBuf as Array<Number> = [0, 0, 0];
    private var _idx as Number = 0;
    private var _cnt as Number = 0;
    private var _hasSample as Boolean = false;
    private var _lastSampleMs as Number = 0;
    private var _lastRecomputeMs as Number = 0;
    private var _hasRecompute as Boolean = false;

    function initialize() {
        reset();
    }

    function reset() as Void {
        for (var i = 0; i < WINDOW_SIZE; i += 1) {
            _rightBuf[i] = 0;
            _tsBuf[i] = 0;
        }
        _idx = 0;
        _cnt = 0;
        _hasSample = false;
        _lastSampleMs = 0;
        _hasRecompute = false;
        _lastRecomputeMs = 0;
        leftPct = null;
        rightPct = null;
    }

    // Records a validated ANT+ PedalPowerBalance sample (pedalPowerPercent is right-leg % when rightPedalIndicator is true).
    function recordSample(pedalPowerPercent as Number?, rightPedalIndicator as Boolean?, nowMs as Number) as Void {
        if (rightPedalIndicator == null || !(rightPedalIndicator as Boolean)) {
            return;
        }
        if (pedalPowerPercent == null) {
            return;
        }
        var r = pedalPowerPercent as Number;
        if (r < 0 || r > 100) {
            return;
        }

        if (_hasSample && (nowMs - _lastSampleMs) < 0) {
            reset();
        }
        if (_hasSample && nowMs == _lastSampleMs) {
            var prevSlot = (_idx + WINDOW_SIZE - 1) % WINDOW_SIZE;
            _rightBuf[prevSlot] = r;
            _tsBuf[prevSlot] = nowMs;
        } else {
            _rightBuf[_idx] = r;
            _tsBuf[_idx] = nowMs;
            _idx = (_idx + 1) % WINDOW_SIZE;
            if (_cnt < WINDOW_SIZE) {
                _cnt += 1;
            }
            _hasSample = true;
            _lastSampleMs = nowMs;
        }
        recompute(nowMs);
    }

    // Refreshes sliding average at current wall-clock timestamp and clears output after >3.5s without valid pedaling samples.
    function update(nowMs as Number) as Void {
        if (_cnt == 0) {
            leftPct = null;
            rightPct = null;
            return;
        }
        if (_hasSample && (nowMs - _lastSampleMs) < 0) {
            reset();
            return;
        }
        // Skip duplicate recompute on the same tick right after recordSample()
        if (_hasRecompute && nowMs == _lastRecomputeMs) {
            return;
        }
        recompute(nowMs);
    }

    private function recompute(nowMs as Number) as Void {
        _hasRecompute = true;
        _lastRecomputeMs = nowMs;
        var sumR = 0;
        var validCnt = 0;
        for (var i = 0; i < _cnt; i += 1) {
            var age = nowMs - _tsBuf[i];
            if (age >= 0 && age <= STALE_TIMEOUT_MS) {
                sumR += _rightBuf[i];
                validCnt += 1;
            }
        }
        if (validCnt == 0) {
            leftPct = null;
            rightPct = null;
            return;
        }
        var avgR = (sumR + (validCnt / 2)) / validCnt;
        if (avgR < 0) { avgR = 0; }
        else if (avgR > 100) { avgR = 100; }
        rightPct = avgR;
        leftPct = 100 - avgR;
    }
}
