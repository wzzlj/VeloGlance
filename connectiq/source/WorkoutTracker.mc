// [INPUT]: 依赖 Toybox.Activity 课程步骤 API 与 Toybox.Lang 基础类型
// [OUTPUT]: 导出 WorkoutTracker 类，提供双轨课程状态机、32 位零分配指纹、1.5s 跨源去重、2.5s 双向吸收与断点状态导入导出
// [POS]: connectiq/source 的课程自动计圈状态机，由 TelemetrySession 持有并驱动，避免把 Toybox.Activity 引入 LapEngine
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.Lang;

// WorkoutTracker: Dual-track structured workout step detector (callbacks + zero-alloc 1 Hz fingerprint poll).
// Uses wraparound-safe System.getTimer() monotonic deltas so dedup & absorption work even while paused.
class WorkoutTracker {
    public static const DEDUP_WINDOW_MS = 1500;
    public static const ABSORB_WINDOW_MS = 2500;
    public static const START_LAP1_GRACE_MS = 3000;

    private static const FNV_OFFSET = -2128831035; // 0x811c9dc5 signed 32-bit
    private static const FNV_PRIME = 16777619;     // 0x01000193

    public var isActive as Boolean = false;
    public var stepHash as Number = 0;

    private var _probeActive as Boolean = false;
    private var _probeHash as Number = 0;

    private var _hasLastLapWall as Boolean = false;
    private var _lastLapWallMs as Number = 0;
    private var _absorbPollPending as Boolean = false;
    private var _absorbPollWallMs as Number = 0;
    private var _absorbCbPending as Boolean = false;
    private var _absorbCbWallMs as Number = 0;

    private var _pendingRestoreCheck as Boolean = false;
    private var _restoredActive as Boolean = false;
    private var _restoredHash as Number = 0;

    function reset() as Void {
        isActive = false;
        stepHash = 0;
        _probeActive = false;
        _probeHash = 0;
        _hasLastLapWall = false;
        _lastLapWallMs = 0;
        _absorbPollPending = false;
        _absorbPollWallMs = 0;
        _absorbCbPending = false;
        _absorbCbWallMs = 0;
        _pendingRestoreCheck = false;
        _restoredActive = false;
        _restoredHash = 0;
    }

    // Restores persisted checkpoint state (wa/wh). Legacy checkpoints with savedActive==null leave tracker untouched.
    function restoreState(savedActive as Boolean?, savedHash as Number?) as Void {
        if (savedActive == null) {
            return;
        }
        _restoredActive = savedActive as Boolean;
        _restoredHash = (savedHash != null) ? (savedHash as Number) : 0;
        isActive = _restoredActive;
        stepHash = _restoredHash;
        _pendingRestoreCheck = true;
    }

    // Called from WatchUi.DataField.onWorkoutStarted()
    function onWorkoutStarted(timerMs as Number?, wallMs as Number) as Boolean {
        sampleWorkoutStep();
        return onWorkoutStartedWithSnapshot(_probeActive, _probeHash, timerMs, wallMs);
    }

    function onWorkoutStartedWithSnapshot(
        nowActive as Boolean,
        nowHash as Number,
        timerMs as Number?,
        wallMs as Number
    ) as Boolean {
        _pendingRestoreCheck = false;
        isActive = nowActive;
        stepHash = nowActive ? nowHash : 0;
        // Starting a workout on Lap 1 (<=3s) only anchors fingerprint and keeps native Lap 1 alignment
        if (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS) {
            return false;
        }
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }
        recordLapLatch(wallMs, true, false);
        return true;
    }

    // Called from WatchUi.DataField.onWorkoutStepComplete()
    function onWorkoutStepComplete(wallMs as Number) as Boolean {
        if (_absorbCbPending && withinWindow(wallMs, _absorbCbWallMs, ABSORB_WINDOW_MS)) {
            _absorbCbPending = false;
            return false;
        }
        _absorbCbPending = false;
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }
        recordLapLatch(wallMs, true, false);
        return true;
    }

    // Called from WatchUi.DataField.onTimerLap() / onNextMultisportLeg()
    function onTimerLap(wallMs as Number) as Boolean {
        _absorbCbPending = false;
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }
        // Only arm poll absorption when a workout is active (Lap button often skips a workout step)
        recordLapLatch(wallMs, isActive, false);
        return true;
    }

    // Zero-allocation 1 Hz poll invoked from TelemetrySession.compute()
    function update(timerMs as Number?, wallMs as Number) as Boolean {
        sampleWorkoutStep();
        return updateWithSnapshot(_probeActive, _probeHash, timerMs, wallMs);
    }

    function updateWithSnapshot(
        nowActive as Boolean,
        nowHash as Number,
        timerMs as Number?,
        wallMs as Number
    ) as Boolean {
        var normHash = nowActive ? nowHash : 0;

        // Clear expired single-shot absorption flags eagerly so stale flags never eat a later step change
        if (_absorbPollPending && !withinWindow(wallMs, _absorbPollWallMs, ABSORB_WINDOW_MS)) {
            _absorbPollPending = false;
        }
        if (_absorbCbPending && !withinWindow(wallMs, _absorbCbWallMs, ABSORB_WINDOW_MS)) {
            _absorbCbPending = false;
        }

        // First frame after checkpoint restore: detect offline step advance or workout end
        if (_pendingRestoreCheck) {
            _pendingRestoreCheck = false;
            var changedOffline = (nowActive != _restoredActive) || (nowActive && normHash != _restoredHash);
            isActive = nowActive;
            stepHash = normHash;
            if (!changedOffline) {
                return false;
            }
            if (!_restoredActive && nowActive && (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS)) {
                return false;
            }
            if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
                return false;
            }
            recordLapLatch(wallMs, false, true);
            return true;
        }

        if (!isActive && !nowActive) {
            return false;
        }
        if (isActive && nowActive && normHash == stepHash) {
            return false;
        }

        var wasActive = isActive;
        isActive = nowActive;
        stepHash = normHash;

        // Callback arrived first and armed poll absorption: consume ONE hash transition silently
        if (_absorbPollPending) {
            _absorbPollPending = false;
            return false;
        }
        // First-lap workout start (inactive -> active with t<=3s): anchor only, preserve Lap 1 native alignment
        if (!wasActive && nowActive && (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS)) {
            return false;
        }
        // Cross-source dedup guard (1.5s wall clock)
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }

        // Covers: mid-ride workout start (t>3s), missed step-change callback, and ACROPOLIS-2892 final step end
        recordLapLatch(wallMs, false, true);
        return true;
    }

    private function recordLapLatch(wallMs as Number, armPollAbsorb as Boolean, armCbAbsorb as Boolean) as Void {
        _hasLastLapWall = true;
        _lastLapWallMs = wallMs;
        if (armPollAbsorb) {
            _absorbPollPending = true;
            _absorbPollWallMs = wallMs;
        }
        if (armCbAbsorb) {
            _absorbCbPending = true;
            _absorbCbWallMs = wallMs;
        }
    }

    // Wraparound-safe 32-bit signed System.getTimer() window check
    static function withinWindow(nowMs as Number, refMs as Number, windowMs as Number) as Boolean {
        var dt = nowMs - refMs;
        return (dt >= 0 && dt < windowMs);
    }

    private function sampleWorkoutStep() as Void {
        _probeActive = false;
        _probeHash = 0;
        if (!(Activity has :getCurrentWorkoutStep)) {
            return;
        }
        try {
            var cur = Activity.getCurrentWorkoutStep();
            if (cur == null) {
                return;
            }
            var h = hashStepInfo(FNV_OFFSET, cur);
            if (Activity has :getNextWorkoutStep) {
                var nxt = Activity.getNextWorkoutStep();
                if (nxt != null) {
                    h = mixInt(h, 97);
                    h = hashStepInfo(h, nxt);
                }
            }
            _probeActive = true;
            _probeHash = h;
        } catch (e) {
            _probeActive = false;
            _probeHash = 0;
        }
    }

    static function hashStepInfo(seed as Number, info as Activity.WorkoutStepInfo?) as Number {
        if (info == null) {
            return mixInt(seed, -1);
        }
        var h = seed;
        h = mixInt(h, (info.intensity != null) ? (info.intensity as Number) : -1);
        h = mixString(h, info.name);
        h = mixString(h, info.notes);
        h = hashStepObj(h, info.step);
        return h;
    }

    static function hashStepObj(seed as Number, stepObj as Object?) as Number {
        if (stepObj == null) {
            return mixInt(seed, -2);
        }
        var h = seed;
        if (stepObj instanceof Activity.WorkoutIntervalStep) {
            h = mixInt(h, 2);
            var iv = stepObj as Activity.WorkoutIntervalStep;
            h = mixInt(h, (iv.repetitionNumber != null) ? (iv.repetitionNumber as Number) : -1);
            if (iv.activeStep != null) {
                h = hashWorkoutStep(h, iv.activeStep);
            }
            return h;
        }
        if (stepObj instanceof Activity.WorkoutStep) {
            h = mixInt(h, 1);
            return hashWorkoutStep(h, stepObj as Activity.WorkoutStep);
        }
        return mixInt(h, 3);
    }

    static function hashWorkoutStep(seed as Number, ws as Activity.WorkoutStep?) as Number {
        if (ws == null) {
            return mixInt(seed, -3);
        }
        return hashStepScalars(
            seed,
            ws.durationType as Number?,
            ws.durationValue,
            ws.targetType as Number?,
            ws.targetValueLow,
            ws.targetValueHigh
        );
    }

    static function hashStepScalars(
        seed as Number,
        durType as Number?,
        durVal as Object?,
        tgtType as Number?,
        tgtLow as Number?,
        tgtHigh as Number?
    ) as Number {
        var h = seed;
        h = mixInt(h, (durType != null) ? (durType as Number) : -1);
        h = mixNumeric(h, durVal);
        h = mixInt(h, (tgtType != null) ? (tgtType as Number) : -1);
        h = mixInt(h, (tgtLow != null) ? (tgtLow as Number) : -1);
        h = mixInt(h, (tgtHigh != null) ? (tgtHigh as Number) : -1);
        return h;
    }

    static function mixInt(h as Number, v as Number) as Number {
        return (h ^ v) * FNV_PRIME;
    }

    static function mixNumeric(h as Number, raw as Object?) as Number {
        if (raw == null) {
            return mixInt(h, -1);
        }
        if (raw instanceof Number) {
            return mixInt(h, raw as Number);
        }
        if (raw instanceof Float) {
            var fv = raw as Float;
            if (fv != fv) {
                return mixInt(h, -4);
            }
            return mixInt(h, (fv * 100.0).toNumber());
        }
        return mixInt(h, -5);
    }

    static function mixString(h as Number, raw as String?) as Number {
        if (raw == null) {
            return mixInt(h, -1);
        }
        var s = raw as String;
        var out = mixInt(h, s.length());
        return mixInt(out, s.hashCode());
    }
}
