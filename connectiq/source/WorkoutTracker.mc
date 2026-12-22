// [INPUT]: 依赖 Toybox.Activity 课程步骤 API、Toybox.Lang/Math 与 PowerEngine 功率分区边界查询
// [OUTPUT]: 导出 WorkoutTracker 类，提供双轨课程自动计圈、独立步倒计时锚点、功率目标归一化与三态达标评估、末 10s 下步提取与断点导入导出
// [POS]: connectiq/source 的课程状态机与目标解析器，由 TelemetrySession 持有并供 WorkoutRenderer 只读消费
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.Lang;
import Toybox.Math;

// WorkoutTracker: Dual-track structured workout step detector (callbacks + zero-alloc 1 Hz fingerprint poll),
// decoupled independent step countdown timer, and pure power-target normalizer/compliance evaluator.
class WorkoutTracker {
    public static const DEDUP_WINDOW_MS = 1500;
    public static const ABSORB_WINDOW_MS = 2500;
    public static const START_LAP1_GRACE_MS = 3000;

    public static const DUR_NONE = 0;
    public static const DUR_TIME = 1;
    public static const DUR_OPEN = 2;

    public static const TGT_NONE = 0;
    public static const TGT_LOW = 1;
    public static const TGT_OK = 2;
    public static const TGT_HIGH = 3;

    public static const STAGE_NONE = 0;
    public static const STAGE_WU = 1;
    public static const STAGE_ACT = 2;
    public static const STAGE_REC = 3;
    public static const STAGE_CD = 4;
    public static const STAGE_OPEN = 5;

    // Garmin Activity.WorkoutStepTargetType power constants (verified against CIQ SDK api.mir)
    public static const TGT_TYPE_POWER = 4;
    public static const TGT_TYPE_POWER_3S = 7;
    public static const TGT_TYPE_POWER_10S = 8;
    public static const TGT_TYPE_POWER_30S = 9;
    public static const TGT_TYPE_POWER_LAP = 10;

    // Garmin Activity.WorkoutStepDurationType & WorkoutIntensity constants
    public static const DUR_TYPE_TIME = 0;
    public static const DUR_TYPE_OPEN = 5;
    private static const INT_ACTIVE = 0;
    private static const INT_REST = 1;
    private static const INT_WARMUP = 2;
    private static const INT_COOLDOWN = 3;
    private static const INT_RECOVERY = 4;
    private static const INT_INTERVAL = 5;

    private static const FNV_OFFSET = -2128831035; // 0x811c9dc5 signed 32-bit
    private static const FNV_PRIME = 16777619;     // 0x01000193

    public var isActive as Boolean = false;
    public var stepHash as Number = 0;

    // Current step scalar outputs (zero heap alloc at 1 Hz)
    public var curDurKind as Number = DUR_NONE;
    public var curDurSec as Number = 0;
    public var stepElapsedSec as Number = 0;
    public var stepRemSec as Number? = null;
    public var curPowerTgtType as Number = -1;
    public var curPowerLow as Number? = null;
    public var curPowerHigh as Number? = null;
    public var curStage as Number = STAGE_NONE;

    // Next step preview outputs (last 10s warning)
    public var hasNextStep as Boolean = false;
    public var nextPowerLow as Number? = null;
    public var nextPowerHigh as Number? = null;
    public var nextStage as Number = STAGE_NONE;

    private var _probeActive as Boolean = false;
    private var _probeHash as Number = 0;
    private var _curStepInfo as Activity.WorkoutStepInfo? = null;
    private var _nxtStepInfo as Activity.WorkoutStepInfo? = null;
    private var _tmpBounds as Array<Number?> = [null, null] as Array<Number?>;
    private var _hasParsedStep as Boolean = false;
    private var _stepStartTimerMs as Number? = null;
    private var _stepAnchorPending as Boolean = false;

    private var _hasLastLapWall as Boolean = false;
    private var _lastLapWallMs as Number = 0;
    private var _absorbPollPending as Boolean = false;
    private var _absorbPollWallMs as Number = 0;
    private var _absorbCbPending as Boolean = false;
    private var _absorbCbWallMs as Number = 0;

    private var _pendingRestoreCheck as Boolean = false;
    private var _restoredActive as Boolean = false;
    private var _restoredHash as Number = 0;
    private var _wasRestoredActive as Boolean = false;

    private var _emptySince as Number? = null;
    private var _currentHash as Number? = null;
    function reset() as Void {
        _emptySince = null; _currentHash = null;
        isActive = false; stepHash = 0;
        _probeActive = false; _probeHash = 0;
        _curStepInfo = null; _nxtStepInfo = null;
        _hasParsedStep = false; _stepStartTimerMs = null; _stepAnchorPending = false;
        _hasLastLapWall = false; _lastLapWallMs = 0;
        _absorbPollPending = false; _absorbPollWallMs = 0;
        _absorbCbPending = false; _absorbCbWallMs = 0;
        _pendingRestoreCheck = false; _restoredActive = false; _restoredHash = 0; _wasRestoredActive = false;
        clearStepDetails();
    }

    private function clearStepDetails() as Void {
        curDurKind = DUR_NONE; curDurSec = 0;
        stepElapsedSec = 0; stepRemSec = null;
        curPowerTgtType = -1; curPowerLow = null; curPowerHigh = null; curStage = STAGE_NONE;
        hasNextStep = false; nextPowerLow = null; nextPowerHigh = null; nextStage = STAGE_NONE;
    }

    function exportStepStartMs() as Number? {
        return isActive ? _stepStartTimerMs : null;
    }

    function isPreviewActive() as Boolean {
        return (isActive && curDurKind == DUR_TIME && stepRemSec != null &&
                (stepRemSec as Number) <= 10 && stepElapsedSec >= 5);
    }

    // Restores persisted checkpoint state (wa/wh/wst). Legacy checkpoints with savedActive==null leave tracker untouched.
    (:extendedCode)
    function restoreState(savedActive as Boolean?, savedHash as Number?, savedStepStartMs as Number?) as Void {
        if (savedActive == null) {
            return;
        }
        _restoredActive = savedActive as Boolean;
        _restoredHash = (savedHash != null) ? (savedHash as Number) : 0;
        isActive = _restoredActive;
        stepHash = _restoredHash;
        _stepStartTimerMs = (savedStepStartMs != null && (savedStepStartMs as Number) >= 0) ? savedStepStartMs : null;
        _wasRestoredActive = _restoredActive;
        _hasParsedStep = false;
        _pendingRestoreCheck = true;
    }

    // Read-only standby preview before timer starts: loads step 1 countdown & target without triggering any lap
    function previewStep(powerEngine as PowerEngine?) as Void {
        sampleWorkoutStep();
        if (!_probeActive) {
            if (isActive) {
                isActive = false; stepHash = 0; _stepStartTimerMs = null; _hasParsedStep = false;
                clearStepDetails();
            }
            return;
        }
        if (!isActive || stepHash != _probeHash || !_hasParsedStep) {
            isActive = true;
            stepHash = _probeHash;
            _stepStartTimerMs = 0;
            parseStepPair(_curStepInfo, _nxtStepInfo, powerEngine);
            _hasParsedStep = true;
        }
        stepElapsedSec = 0;
        stepRemSec = (curDurKind == DUR_TIME && curDurSec > 0) ? curDurSec : null;
    }

    // Called from WatchUi.DataField.onWorkoutStarted()
    (:extendedCode)
    function onWorkoutStarted(timerMs as Number?, wallMs as Number, powerEngine as PowerEngine?) as Boolean {
        sampleWorkoutStep();
        var shouldLap = onWorkoutStartedWithSnapshot(_probeActive, _probeHash, timerMs, wallMs);
        if (isActive) {
            parseStepPair(_curStepInfo, _nxtStepInfo, powerEngine);
            _hasParsedStep = true;
            updateStepClock(timerMs);
        }
        return shouldLap;
    }

    (:extendedCode)
    function onWorkoutStartedWithSnapshot(
        nowActive as Boolean,
        nowHash as Number,
        timerMs as Number?,
        wallMs as Number
    ) as Boolean {
        _pendingRestoreCheck = false;
        _wasRestoredActive = false;
        _stepAnchorPending = false;
        _hasParsedStep = false;
        isActive = nowActive;
        stepHash = nowActive ? nowHash : 0;
        if (!nowActive) {
            _stepStartTimerMs = null;
            clearStepDetails();
            return false;
        }
        _stepStartTimerMs = (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS) ? 0 : timerMs;
        updateStepClock(timerMs);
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
        _stepAnchorPending = true;
        recordLapLatch(wallMs, true, false);
        return true;
    }

    // Called from WatchUi.DataField.onTimerLap() / onNextMultisportLeg(). NEVER resets _stepStartTimerMs!
    function onTimerLap(wallMs as Number) as Boolean {
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }
        _absorbCbPending = false;
        // Only arm poll absorption when a workout is active (Lap button often skips a workout step)
        recordLapLatch(wallMs, isActive, false);
        return true;
    }

    // Zero-allocation 1 Hz poll invoked from TelemetrySession.compute()
    function update(timerMs as Number?, wallMs as Number, powerEngine as PowerEngine?) as Boolean {
        sampleWorkoutStep();
        if (!_probeActive && _probeHash == -1) { _emptySince = null; updateStepClock(timerMs); return false; }
        var shouldLap = pollSnapshot(_probeActive, _probeHash, timerMs, wallMs);
        if (_probeActive && isActive && !_hasParsedStep) {
            parseStepPair(_curStepInfo, _nxtStepInfo, powerEngine);
            _hasParsedStep = true;
        }
        updateStepClock(timerMs);
        return shouldLap;
    }

    // Only confirmed absence is forwarded to the event state machine.
    function pollSnapshot(active as Boolean, hash as Number, timer as Number?, wall as Number) as Boolean {
        if (!active && isActive) {
            if (_emptySince == null) { _emptySince = wall; }
            if (withinWindow(wall, _emptySince as Number, 2000)) { return false; }
        }
        _emptySince = null;
        return updateWithSnapshot(active, hash, timer, wall);
    }

    function updateWithSnapshot(
        nowActive as Boolean,
        nowHash as Number,
        timerMs as Number?,
        wallMs as Number
    ) as Boolean {
        var normHash = nowActive ? nowHash : 0;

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
            _hasParsedStep = false;
            if (!nowActive) {
                _stepStartTimerMs = null; _stepAnchorPending = false; _wasRestoredActive = false;
                clearStepDetails();
            } else if (changedOffline) {
                _stepStartTimerMs = timerMs; _stepAnchorPending = false; _wasRestoredActive = false;
            }
            updateStepClock(timerMs);
            if (!changedOffline) { return false; }
            if (!_restoredActive && nowActive && (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS)) {
                return false;
            }
            if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) { return false; }
            recordLapLatch(wallMs, false, true);
            return true;
        }

        if (!isActive && !nowActive) {
            return false;
        }
        if (isActive && nowActive && normHash == stepHash) {
            if (_stepAnchorPending && timerMs != null) {
                _stepStartTimerMs = timerMs;
                _stepAnchorPending = false;
            }
            updateStepClock(timerMs);
            return false;
        }

        var wasActive = isActive;
        isActive = nowActive;
        stepHash = normHash;
        _hasParsedStep = false;
        _stepAnchorPending = false;
        _wasRestoredActive = false;

        // ALWAYS re-anchor step countdown on real stepHash transitions (even when poll absorbs a lap-button skip!)
        if (!nowActive) {
            _stepStartTimerMs = null;
            clearStepDetails();
        } else if (!wasActive && (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS)) {
            _stepStartTimerMs = 0;
        } else {
            _stepStartTimerMs = timerMs;
        }
        updateStepClock(timerMs);

        if (_absorbPollPending) {
            _absorbPollPending = false;
            return false;
        }
        if (!wasActive && nowActive && (timerMs == null || (timerMs as Number) <= START_LAP1_GRACE_MS)) {
            return false;
        }
        if (_hasLastLapWall && withinWindow(wallMs, _lastLapWallMs, DEDUP_WINDOW_MS)) {
            return false;
        }

        recordLapLatch(wallMs, false, true);
        return true;
    }

    private function updateStepClock(timerMs as Number?) as Void {
        if (!isActive) {
            stepElapsedSec = 0;
            stepRemSec = null;
            return;
        }
        if (_stepStartTimerMs == null && timerMs != null) {
            _stepStartTimerMs = ((timerMs as Number) <= START_LAP1_GRACE_MS && !_wasRestoredActive) ? 0 : timerMs;
        }
        if (_stepStartTimerMs == null || timerMs == null) {
            stepElapsedSec = 0;
            stepRemSec = (curDurKind == DUR_TIME && curDurSec > 0) ? curDurSec : null;
            return;
        }
        var elMs = (timerMs as Number) - (_stepStartTimerMs as Number);
        if (elMs < 0) { elMs = 0; }
        stepElapsedSec = elMs / 1000;
        if (curDurKind == DUR_TIME && curDurSec > 0) {
            var rem = curDurSec - stepElapsedSec;
            stepRemSec = (rem > 0) ? rem : 0;
        } else {
            stepRemSec = null;
        }
    }

    private function recordLapLatch(wallMs as Number, armPollAbsorb as Boolean, armCbAbsorb as Boolean) as Void {
        _hasLastLapWall = true;
        _lastLapWallMs = wallMs;
        if (armPollAbsorb) { _absorbPollPending = true; _absorbPollWallMs = wallMs; }
        if (armCbAbsorb) { _absorbCbPending = true; _absorbCbWallMs = wallMs; }
    }

    static function withinWindow(nowMs as Number, refMs as Number, windowMs as Number) as Boolean {
        var dt = nowMs - refMs;
        return (dt >= 0 && dt < windowMs);
    }

    private function sampleWorkoutStep() as Void {
        _probeActive = false; _probeHash = 0;
        _curStepInfo = null; _nxtStepInfo = null;
        if (!(Activity has :getCurrentWorkoutStep)) { return; }
        try {
            var cur = Activity.getCurrentWorkoutStep();
            if (cur == null) { return; }
            _curStepInfo = cur;
            var h = hashStepInfo(FNV_OFFSET, cur);
            var current = h;
            try {
                if (Activity has :getNextWorkoutStep) {
                    var nxt = Activity.getNextWorkoutStep();
                    if (nxt != null) {
                        _nxtStepInfo = nxt;
                        h = mixInt(h, 97);
                        h = hashStepInfo(h, nxt);
                    }
                }
            } catch (previewError) { _nxtStepInfo = null; h = current; }
            _probeActive = true;
            _probeHash = (isActive && current == _currentHash && _nxtStepInfo == null) ? stepHash : h;
            _currentHash = current;
        } catch (e) {
            _probeActive = false; _probeHash = -1;
            _curStepInfo = null; _nxtStepInfo = null;
        }
    }

    private function parseStepPair(
        curInfo as Activity.WorkoutStepInfo?,
        nxtInfo as Activity.WorkoutStepInfo?,
        powerEngine as PowerEngine?
    ) as Void {
        clearStepDetails();
        if (curInfo == null) { return; }
        curStage = mapIntensityStage(curInfo.intensity as Number?);
        var curWs = unwrapStep(curInfo);
        if (curWs != null) {
            var dt = curWs.durationType as Number?;
            if (dt != null && (dt as Number) == DUR_TYPE_TIME) {
                var dur = toSafeInt(curWs.durationValue);
                if (dur != null && (dur as Number) > 0) {
                    curDurKind = DUR_TIME;
                    curDurSec = dur as Number;
                }
            } else if (dt != null && (dt as Number) == DUR_TYPE_OPEN) {
                curDurKind = DUR_OPEN;
            }
            var tgtType = curWs.targetType as Number?;
            if (normalizePowerTarget(tgtType, curWs.targetValueLow, curWs.targetValueHigh, powerEngine, _tmpBounds)) {
                curPowerTgtType = tgtType as Number;
                curPowerLow = _tmpBounds[0];
                curPowerHigh = _tmpBounds[1];
            }
        }
        if (nxtInfo != null) {
            hasNextStep = true;
            nextStage = mapIntensityStage(nxtInfo.intensity as Number?);
            var nxtWs = unwrapStep(nxtInfo);
            if (nxtWs != null &&
                normalizePowerTarget(nxtWs.targetType as Number?, nxtWs.targetValueLow, nxtWs.targetValueHigh, powerEngine, _tmpBounds)) {
                nextPowerLow = _tmpBounds[0];
                nextPowerHigh = _tmpBounds[1];
            }
        }
    }

    static function unwrapStep(info as Activity.WorkoutStepInfo?) as Activity.WorkoutStep? {
        if (info == null || info.step == null) { return null; }
        var st = info.step;
        if (st instanceof Activity.WorkoutStep) {
            return st as Activity.WorkoutStep;
        }
        var iv = st as Activity.WorkoutIntervalStep;
        var inten = info.intensity as Number?;
        var isRest = (inten != null && ((inten as Number) == INT_REST || (inten as Number) == INT_RECOVERY));
        if (isRest && iv.restStep != null) { return iv.restStep; }
        if (iv.activeStep != null) { return iv.activeStep; }
        return iv.restStep;
    }

    static function mapIntensityStage(intensity as Number?) as Number {
        if (intensity == null) { return STAGE_NONE; }
        var iv = intensity as Number;
        if (iv == INT_WARMUP) { return STAGE_WU; }
        if (iv == INT_REST || iv == INT_RECOVERY) { return STAGE_REC; }
        if (iv == INT_COOLDOWN) { return STAGE_CD; }
        if (iv == INT_ACTIVE || iv == INT_INTERVAL) { return STAGE_ACT; }
        return STAGE_NONE;
    }

    static function isPowerTargetType(tgtType as Number?) as Boolean {
        if (tgtType == null) { return false; }
        var t = tgtType as Number;
        return (t == TGT_TYPE_POWER || t == TGT_TYPE_POWER_3S || t == TGT_TYPE_POWER_10S ||
                t == TGT_TYPE_POWER_30S || t == TGT_TYPE_POWER_LAP);
    }

    // Normalizes raw Garmin/FIT power targets into [lowW, highW]; rejects 0/0 firmware bug, negatives & non-power targets.
    static function normalizePowerTarget(
        tgtType as Number?,
        rawLow as Object?,
        rawHigh as Object?,
        powerEngine as PowerEngine?,
        outBounds as Array<Number?>
    ) as Boolean {
        if (outBounds.size() < 2) { return false; }
        outBounds[0] = null; outBounds[1] = null;
        if (!isPowerTargetType(tgtType)) { return false; }
        var lo = toSafeInt(rawLow);
        var hi = toSafeInt(rawHigh);
        if ((lo == null || (lo as Number) <= 0) && (hi == null || (hi as Number) <= 0)) {
            return false;
        }
        // Power zone number (1..7) with empty/zero upper bound maps via native custom zones
        if (lo != null && (lo as Number) >= 1 && (lo as Number) <= 7 && (hi == null || (hi as Number) <= 0)) {
            return (powerEngine != null) ? powerEngine.getZoneBoundsWatts(lo as Number, outBounds) : false;
        }
        // FIT +1000W offset encoding (0..2000W encoded as 1000..3000, e.g. 1265..1285 -> 265..285)
        var fitOffsetCandidate = (lo == null || (lo as Number) <= 3000) && (hi == null || (hi as Number) <= 3000);
        if (fitOffsetCandidate && ((lo != null && (lo as Number) > 1000) || (hi != null && (hi as Number) > 1000))) {
            if (lo != null && (lo as Number) > 1000) { lo = (lo as Number) - 1000; }
            if (hi != null && (hi as Number) > 1000) { hi = (hi as Number) - 1000; }
        }
        if (lo != null && hi != null && (lo as Number) > (hi as Number)) {
            var tmp = lo; lo = hi; hi = tmp;
        }
        // Single upper bound (0..high -> outBounds=[null, high])
        if ((lo == null || (lo as Number) == 0) && hi != null && (hi as Number) >= 1 && (hi as Number) <= 2500) {
            outBounds[1] = hi as Number;
            return true;
        }
        // Single lower bound (low+ -> outBounds=[low, null])
        if (lo != null && (lo as Number) >= 1 && (lo as Number) <= 2500 && (hi == null || (hi as Number) <= 0)) {
            outBounds[0] = lo as Number;
            return true;
        }
        if (lo != null && (lo as Number) >= 1 && (lo as Number) <= 2500 &&
            hi != null && (hi as Number) >= 1 && (hi as Number) <= 2500) {
            outBounds[0] = lo as Number;
            outBounds[1] = hi as Number;
            return true;
        }
        return false;
    }

    // Evaluates live power compliance: closed interval for [low, high], +/-max(5W, 3%) green deadband for ERG single-point.
    static function evaluatePowerCompliance(livePower as Number?, low as Number?, high as Number?) as Number {
        if (livePower == null || (low == null && high == null)) { return TGT_NONE; }
        var p = livePower as Number;
        if (low != null && high != null && (low as Number) == (high as Number)) {
            var tgt = low as Number;
            var tol = ((tgt * 3) + 50) / 100;
            if (tol < 5) { tol = 5; }
            if (p < (tgt - tol)) { return TGT_LOW; }
            if (p > (tgt + tol)) { return TGT_HIGH; }
            return TGT_OK;
        }
        if (low != null && p < (low as Number)) { return TGT_LOW; }
        if (high != null && p > (high as Number)) { return TGT_HIGH; }
        return TGT_OK;
    }

    static function toSafeInt(raw as Object?) as Number? {
        if (raw == null) { return null; }
        if (raw instanceof Number) { return raw as Number; }
        if (raw instanceof Long) { return (raw as Long).toNumber(); }
        if (raw instanceof Float) {
            var fv = raw as Float;
            return (fv == fv) ? Math.round(fv).toNumber() : null;
        }
        if (raw instanceof Double) {
            var dv = raw as Double;
            return (dv == dv) ? Math.round(dv).toNumber() : null;
        }
        return null;
    }

    static function hashStepInfo(seed as Number, info as Activity.WorkoutStepInfo?) as Number {
        if (info == null) { return mixInt(seed, -1); }
        var h = seed;
        h = mixInt(h, (info.intensity != null) ? (info.intensity as Number) : -1);
        h = mixString(h, info.name);
        h = mixString(h, info.notes);
        return hashStepObj(h, info.step);
    }

    static function hashStepObj(seed as Number, stepObj as Object?) as Number {
        if (stepObj == null) { return mixInt(seed, -2); }
        var h = seed;
        if (stepObj instanceof Activity.WorkoutIntervalStep) {
            h = mixInt(h, 2);
            var iv = stepObj as Activity.WorkoutIntervalStep;
            h = mixInt(h, (iv.repetitionNumber != null) ? (iv.repetitionNumber as Number) : -1);
            if (iv.activeStep != null) { h = hashWorkoutStep(h, iv.activeStep); }
            return h;
        }
        if (stepObj instanceof Activity.WorkoutStep) {
            h = mixInt(h, 1);
            return hashWorkoutStep(h, stepObj as Activity.WorkoutStep);
        }
        return mixInt(h, 3);
    }

    static function hashWorkoutStep(seed as Number, ws as Activity.WorkoutStep?) as Number {
        if (ws == null) { return mixInt(seed, -3); }
        return hashStepScalars(
            seed, ws.durationType as Number?, ws.durationValue,
            ws.targetType as Number?, ws.targetValueLow, ws.targetValueHigh
        );
    }

    static function hashStepScalars(
        seed as Number, durType as Number?, durVal as Object?,
        tgtType as Number?, tgtLow as Number?, tgtHigh as Number?
    ) as Number {
        var h = seed;
        h = mixInt(h, (durType != null) ? (durType as Number) : -1);
        h = mixNumeric(h, durVal);
        h = mixInt(h, (tgtType != null) ? (tgtType as Number) : -1);
        h = mixInt(h, (tgtLow != null) ? (tgtLow as Number) : -1);
        return mixInt(h, (tgtHigh != null) ? (tgtHigh as Number) : -1);
    }

    static function mixInt(h as Number, v as Number) as Number { return (h ^ v) * FNV_PRIME; }

    static function mixNumeric(h as Number, raw as Object?) as Number {
        if (raw == null) { return mixInt(h, -1); }
        if (raw instanceof Number) { return mixInt(h, raw as Number); }
        if (raw instanceof Float) {
            var fv = raw as Float;
            return (fv == fv) ? mixInt(h, (fv * 100.0).toNumber()) : mixInt(h, -4);
        }
        return mixInt(h, -5);
    }

    static function mixString(h as Number, raw as String?) as Number {
        if (raw == null) { return mixInt(h, -1); }
        var s = raw as String;
        return mixInt(mixInt(h, s.length()), s.hashCode());
    }
}
