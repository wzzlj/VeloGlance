// [INPUT]: 依赖 Toybox.Lang/Test、PowerEngine、WorkoutTracker、WorkoutRenderer、LapEngine 与 TelemetrySession
// [OUTPUT]: 导出 WorkoutTest 模块，覆盖课程自动计圈、独立步倒计时解耦、功率目标归一化、三态着色、末 10s 预告与渲染格式化 VM 单测
// [POS]: connectiq/source 的课程训练专项回归测试模块，由 verify.sh Gate 4 执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Test;

module WorkoutTest {
    (:test)
    function testWorkoutStepCompleteAndEndOfWorkoutFallback(logger as Test.Logger) as Boolean {
        var wt = new WorkoutTracker();
        // Seed active step 1 on Lap 1 (t=1s <= 3s -> anchor only, no lap)
        if (wt.updateWithSnapshot(true, 1001, 1000, 10000)) {
            logger.error("Expected Lap 1 workout start (t<=3s) not to trigger lap");
            return false;
        }
        // Scenario 1: Regular callback advance triggers lap
        if (!wt.onWorkoutStepComplete(20000)) {
            logger.error("Expected regular onWorkoutStepComplete to trigger lap");
            return false;
        }
        // Scenario 6: Forward absorption — poll sees new hash 500ms later, absorbed silently
        if (wt.updateWithSnapshot(true, 1002, 20500, 20500)) {
            logger.error("Expected hash jump within 2.5s after callback to be absorbed");
            return false;
        }
        // Verify next distinct step after window still triggers via poll fallback
        if (!wt.updateWithSnapshot(true, 1003, 30000, 30000)) {
            logger.error("Expected missed-callback step change to trigger poll lap");
            return false;
        }
        // Scenario 7: Reverse absorption — late callback within 2.5s after poll lap is absorbed
        if (wt.onWorkoutStepComplete(31200)) {
            logger.error("Expected late onWorkoutStepComplete within 2.5s after poll lap to be absorbed");
            return false;
        }
        // Scenario 2: ACROPOLIS-2892 final step end (active -> null with no callback)
        if (!wt.updateWithSnapshot(false, 0, 60000, 60000)) {
            logger.error("Expected ACROPOLIS-2892 active->inactive transition to trigger lap");
            return false;
        }
        // Confirm inactive->inactive stays silent
        if (wt.updateWithSnapshot(false, 0, 61000, 61000)) {
            logger.error("Expected inactive->inactive poll to remain silent");
            return false;
        }
        logger.debug("Workout callback, forward/reverse absorption & ACROPOLIS-2892 passed");
        return true;
    }

    (:test)
    function testWorkoutStartLap1GraceVsMidRideTakeover(logger as Test.Logger) as Boolean {
        // Scenario 3: onWorkoutStarted at t<=3s only anchors fingerprint (keeps Lap 1)
        var wt1 = new WorkoutTracker();
        if (wt1.onWorkoutStartedWithSnapshot(true, 2001, 2500, 5000)) {
            logger.error("Expected onWorkoutStarted at t<=3s not to lap");
            return false;
        }
        if (!wt1.isActive || wt1.stepHash != 2001) {
            logger.error("Expected fingerprint anchored after Lap 1 workout start");
            return false;
        }
        // Scenario 4: Mid-ride workout start via poll (t>3s) auto-laps to isolate warmup
        var wt2 = new WorkoutTracker();
        if (!wt2.updateWithSnapshot(true, 2002, 15000, 20000)) {
            logger.error("Expected mid-ride workout start (t>3s) to auto-lap");
            return false;
        }
        // Also via callback on mid-ride start (t>3s)
        var wt3 = new WorkoutTracker();
        if (!wt3.onWorkoutStartedWithSnapshot(true, 2003, 15000, 20000)) {
            logger.error("Expected onWorkoutStarted mid-ride (t>3s) to auto-lap");
            return false;
        }
        logger.debug("Workout Lap 1 grace & mid-ride takeover passed");
        return true;
    }

    (:test)
    function testWorkoutDualCallbackDedupManualLapAndPausedWrap(logger as Test.Logger) as Boolean {
        var wt = new WorkoutTracker();
        wt.updateWithSnapshot(true, 3001, 1000, 10000);
        // Scenario 5: Dual callbacks (onTimerLap + onWorkoutStepComplete within 1.5s) -> only 1 lap
        if (!wt.onTimerLap(20000)) {
            logger.error("Expected first onTimerLap to trigger lap");
            return false;
        }
        if (wt.onWorkoutStepComplete(20800)) {
            logger.error("Expected onWorkoutStepComplete within 1.5s of onTimerLap to be deduped");
            return false;
        }
        // Poll sees skipped step hash right after Lap key skip -> absorbed cleanly
        if (wt.updateWithSnapshot(true, 3002, 21000, 21000)) {
            logger.error("Expected poll hash change after lap-button skip to be absorbed");
            return false;
        }
        // Scenario 9: Manual sub-lap during long interval (>1.5s later) does not corrupt hash tracking
        if (!wt.onTimerLap(30000)) {
            logger.error("Expected manual sub-lap after 1.5s window to succeed");
            return false;
        }
        if (wt.stepHash != 3002) {
            logger.error("Expected manual sub-lap not to corrupt tracked stepHash");
            return false;
        }
        // After 2.5s absorption expires, genuine step change still triggers
        if (!wt.updateWithSnapshot(true, 3003, 40000, 40000)) {
            logger.error("Expected step change after manual sub-lap expiry to trigger");
            return false;
        }
        // Scenario 8: Paused step skip across 32-bit signed System.getTimer() wraparound (timerMs flat at 40000)
        var wtWrap = new WorkoutTracker();
        wtWrap.updateWithSnapshot(true, 4001, 1000, 2147480000); // anchor on Lap 1 (t<=3s) well before wrap
        if (!wtWrap.onWorkoutStepComplete(2147483400)) {
            logger.error("Expected paused callback before wrap to trigger");
            return false;
        }
        // +600ms across 32-bit boundary -> wrapped to negative signed int -> still deduped!
        if (wtWrap.onTimerLap(-2147483296)) {
            logger.error("Expected 32-bit wraparound dedup within 1.5s while paused");
            return false;
        }
        logger.debug("Workout dual-callback dedup, manual sub-lap & wraparound pause passed");
        return true;
    }

    (:test)
    function testWorkoutNullCallbackFallbackHashToleranceAndRestore(logger as Test.Logger) as Boolean {
        // Scenario 10: triggerLapAt ignores null timer before session start, falls back to _lastTimerMs once active
        var s = new TelemetrySession();
        s.triggerLapAt(null, null, null);
        if (!s.isLap1) {
            logger.error("Expected pre-start null timer callback to keep Lap 1");
            return false;
        }
        // Scenario 11: Null/partial FIT fields produce deterministic hashes without throwing
        var hNull = WorkoutTracker.hashStepInfo(17, null);
        var hObjNull = WorkoutTracker.hashStepObj(17, null);
        var hStrNull = WorkoutTracker.mixString(17, null);
        var hNumNull = WorkoutTracker.mixNumeric(17, null);
        var hNumFlt = WorkoutTracker.mixNumeric(17, 3.5);
        var hA = WorkoutTracker.hashStepScalars(17, 0, 300, 4, 200, 250);
        var hB = WorkoutTracker.hashStepScalars(17, 0, 300, 4, 250, 300);
        var hSame = WorkoutTracker.hashStepScalars(17, 0, 300, 4, 200, 250);
        if (hA == hB || hA != hSame || hNull == 17 || hObjNull == 17 || hStrNull == 17 || hNumNull == 17 || hNumFlt == 17) {
            logger.error("Unexpected WorkoutTracker hash determinism/null-tolerance");
            return false;
        }
        // Scenario 12: Restore divergence detection ("wa"/"wh") + legacy null compatibility
        var wtLeg = new WorkoutTracker();
        wtLeg.restoreState(null, null, null);
        if (wtLeg.updateWithSnapshot(false, 0, 50000, 50000)) {
            logger.error("Expected legacy null checkpoint not to force false lap");
            return false;
        }
        var wtDiv = new WorkoutTracker();
        wtDiv.restoreState(true, 9001, 20000);
        if (!wtDiv.updateWithSnapshot(true, 9002, 50000, 50000)) {
            logger.error("Expected offline workout step change on restore to trigger lap");
            return false;
        }
        var wtEnd = new WorkoutTracker();
        wtEnd.restoreState(true, 9003, 20000);
        if (!wtEnd.updateWithSnapshot(false, 0, 50000, 50000)) {
            logger.error("Expected offline workout end on restore to trigger lap");
            return false;
        }
        var wtSame = new WorkoutTracker();
        wtSame.restoreState(true, 9004, 20000);
        if (wtSame.updateWithSnapshot(true, 9004, 50000, 50000)) {
            logger.error("Expected unchanged workout state on restore not to trigger lap");
            return false;
        }
        logger.debug("Workout null fallback, FIT hash tolerance & restore divergence passed");
        return true;
    }

    (:test)
    function testLapEngineCompanionFixesWakeZeroAndIndoorNoFlicker(logger as Test.Logger) as Boolean {
        // R7: Non-recording t==0 pre-hydration wake frame must NOT wipe active lap state
        var lap = new LapEngine();
        lap.markLapPending(10000);
        lap.update(10000, 100.0, 10.0, 10.0, 220, 220, 10, true);
        lap.update(20000, 200.0, 10.0, 10.0, 240, 230, 15, true);
        var savedTime = lap.lapTimeSec;
        var savedPwr = lap.lapAvgPower;
        lap.update(0, null, null, null, null, null, null, false);
        if (lap.lapTimeSec != savedTime || lap.lapAvgPower != savedPwr || lap.isLap1()) {
            logger.error("Expected non-recording t==0 wake frame to preserve lap state, got t=" + lap.lapTimeSec + " p=" + lap.lapAvgPower);
            return false;
        }
        // R8: Indoor trainer with null distance/ascent keeps null on markLapPending (no 0m -> -- flicker)
        var indoor = new LapEngine();
        indoor.update(10000, null, 8.0, 8.0, 200, 200, null, true);
        indoor.markLapPending(12000);
        if (indoor.lapDistanceKm != null || indoor.lapAscentM != null) {
            logger.error("Expected indoor null distance/ascent to stay null on markLapPending");
            return false;
        }
        // Outdoor with active distance/ascent resets cleanly to 0.0 / 0
        lap.markLapPending(25000);
        if (lap.lapDistanceKm == null || (lap.lapDistanceKm as Float) != 0.0 ||
            lap.lapAscentM == null || (lap.lapAscentM as Number) != 0) {
            logger.error("Expected outdoor distance/ascent to reset to 0.0 / 0 on markLapPending");
            return false;
        }
        logger.debug("LapEngine R7 wake-zero preservation & R8 indoor no-flicker passed");
        return true;
    }

    (:test)
    function testV280StepClockDecoupledFromManualLapAndSkipReanchor(logger as Test.Logger) as Boolean {
        // 1. 20-min step: manual onTimerLap at 10:00 MUST NOT reset stepRemSec back to 1200s
        var wt = new WorkoutTracker();
        wt.curDurKind = WorkoutTracker.DUR_TIME;
        wt.curDurSec = 1200;
        wt.updateWithSnapshot(true, 5001, 1000, 10000); // anchors _stepStartTimerMs=0
        wt.updateWithSnapshot(true, 5001, 600000, 600000);
        if (wt.stepRemSec != 600) {
            logger.error("Expected stepRemSec==600 at 10:00, got " + wt.stepRemSec);
            return false;
        }
        if (!wt.onTimerLap(600500)) {
            logger.error("Expected manual sub-lap to succeed");
            return false;
        }
        wt.updateWithSnapshot(true, 5001, 601000, 601000);
        if (wt.stepRemSec != 599) {
            logger.error("Expected manual sub-lap NOT to reset countdown (want 599, got " + wt.stepRemSec + ")");
            return false;
        }
        // 2. Lap-key step skip: poll absorbs double-lap, yet MUST re-anchor _stepStartTimerMs to 602000
        if (wt.updateWithSnapshot(true, 5002, 602000, 602000)) {
            logger.error("Expected step hash change after lap-button skip to be absorbed from double-lap");
            return false;
        }
        if (wt.exportStepStartMs() != 602000) {
            logger.error("Expected absorbed skip to re-anchor _stepStartTimerMs=602000, got " + wt.exportStepStartMs());
            return false;
        }
        // 3. Checkpoint wst round-trip: unchanged step resumes seamlessly; changed step re-anchors
        var wtRes = new WorkoutTracker();
        wtRes.restoreState(true, 5002, 602000);
        wtRes.curDurKind = WorkoutTracker.DUR_TIME;
        wtRes.curDurSec = 300;
        wtRes.updateWithSnapshot(true, 5002, 662000, 662000);
        if (wtRes.stepElapsedSec != 60 || wtRes.stepRemSec != 240) {
            logger.error("Expected restored wst to resume elapsed=60 rem=240, got " + wtRes.stepElapsedSec + "/" + wtRes.stepRemSec);
            return false;
        }
        var wtChg = new WorkoutTracker();
        wtChg.restoreState(true, 5002, 602000);
        wtChg.updateWithSnapshot(true, 5003, 700000, 700000);
        if (wtChg.exportStepStartMs() != 700000) {
            logger.error("Expected offline step change on restore to re-anchor wst=700000");
            return false;
        }
        return true;
    }

    (:test)
    function testV280PowerTargetNormalizationAndCompliance(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(250, 3);
        var b = [null, null] as Array<Number?>;
        // Absolute range, ERG single-point, FIT +1000 offset, zone lookup, Z7 open, swap, single-upper
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 265, 285, pe, b) || b[0] != 265 || b[1] != 285) {
            logger.error("Failed absolute watt range normalization"); return false;
        }
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER_3S, 1265, 1285, pe, b) || b[0] != 265 || b[1] != 285) {
            logger.error("Failed FIT +1000 offset normalization"); return false;
        }
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 285, 265, pe, b) || b[0] != 265 || b[1] != 285) {
            logger.error("Failed reversed low/high swap"); return false;
        }
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 270, 270, pe, b) || b[0] != 270 || b[1] != 270) {
            logger.error("Failed ERG single-point normalization"); return false;
        }
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 7, 0, pe, b) || b[0] != 376 || b[1] != null ||
            WorkoutTracker.evaluatePowerCompliance(375,b[0],null) != WorkoutTracker.TGT_LOW ||
            WorkoutTracker.evaluatePowerCompliance(376,b[0],null) != WorkoutTracker.TGT_OK) {
            logger.error("Failed Z7 open-upper zone mapping, got " + b[0] + "/" + b[1]); return false;
        }
        if (!WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 0, 150, pe, b) || b[0] != null || b[1] != 150) {
            logger.error("Failed single-upper 0..150 normalization"); return false;
        }
        // Reject 0/0 firmware %FTP bug, negatives, out-of-range & non-power target types (HR=1, CAD=3, OPEN=2)
        if (WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 0, 0, pe, b) ||
            WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, -10, 0, pe, b) ||
            WorkoutTracker.normalizePowerTarget(WorkoutTracker.TGT_TYPE_POWER, 3000, 3200, pe, b) ||
            WorkoutTracker.normalizePowerTarget(1, 140, 160, pe, b) ||
            WorkoutTracker.normalizePowerTarget(3, 85, 95, pe, b) ||
            WorkoutTracker.normalizePowerTarget(2, 200, 250, pe, b)) {
            logger.error("Failed rejection of invalid/0-0/non-power targets"); return false;
        }
        // Evaluate closed interval, ERG +/-max(5W, 3%) deadband, single-side & null
        if (WorkoutTracker.evaluatePowerCompliance(264, 265, 285) != WorkoutTracker.TGT_LOW ||
            WorkoutTracker.evaluatePowerCompliance(265, 265, 285) != WorkoutTracker.TGT_OK ||
            WorkoutTracker.evaluatePowerCompliance(285, 265, 285) != WorkoutTracker.TGT_OK ||
            WorkoutTracker.evaluatePowerCompliance(286, 265, 285) != WorkoutTracker.TGT_HIGH) {
            logger.error("Failed closed-interval compliance check"); return false;
        }
        // ERG 270W -> tol=round(270*3%)=8W -> [262..278] green
        if (WorkoutTracker.evaluatePowerCompliance(261, 270, 270) != WorkoutTracker.TGT_LOW ||
            WorkoutTracker.evaluatePowerCompliance(262, 270, 270) != WorkoutTracker.TGT_OK ||
            WorkoutTracker.evaluatePowerCompliance(278, 270, 270) != WorkoutTracker.TGT_OK ||
            WorkoutTracker.evaluatePowerCompliance(279, 270, 270) != WorkoutTracker.TGT_HIGH ||
            WorkoutTracker.evaluatePowerCompliance(370, 375, null) != WorkoutTracker.TGT_LOW ||
            WorkoutTracker.evaluatePowerCompliance(375, 375, null) != WorkoutTracker.TGT_OK ||
            WorkoutTracker.evaluatePowerCompliance(151, null, 150) != WorkoutTracker.TGT_HIGH ||
            WorkoutTracker.evaluatePowerCompliance(null, 265, 285) != WorkoutTracker.TGT_NONE) {
            logger.error("Failed ERG/single-side/null compliance check"); return false;
        }
        return true;
    }

    (:test)
    function testV280PowerEngine10sZonesAndPreviewRenderer(logger as Test.Logger) as Boolean {
        // 1. PowerEngine.getPower10s() & custom 5-zone getZoneBoundsWatts()
        var pe = new PowerEngine(250, 3);
        if (pe.getPower10s() != null) { logger.error("Expected cold getPower10s()==null"); return false; }
        for (var i = 1; i <= 5; i += 1) { pe.update(200, i * 1000, true); }
        for (var j = 6; j <= 10; j += 1) { pe.update(300, j * 1000, true); }
        if (pe.getPower10s() != 250) {
            logger.error("Expected getPower10s()==250, got " + pe.getPower10s()); return false;
        }
        pe.setCustomPowerZones([0, 110, 150, 180, 210, 4000] as Array<Number>);
        var zb = [null, null] as Array<Number?>;
        if (!pe.getZoneBoundsWatts(4, zb) || zb[0] != 181 || zb[1] != 210 ||
            !pe.getZoneBoundsWatts(5, zb) || zb[0] != 211 || zb[1] != null ||
            pe.getZoneBoundsWatts(6, zb)) {
            logger.error("Unexpected custom 5-zone getZoneBoundsWatts output"); return false;
        }
        // 2. Last-10s preview & short-step (>=5s elapsed) guard
        var wt = new WorkoutTracker();
        wt.isActive = true;
        wt.curDurKind = WorkoutTracker.DUR_TIME;
        wt.curDurSec = 60; wt.stepElapsedSec = 49; wt.stepRemSec = 11;
        if (wt.isPreviewActive()) { logger.error("Expected 11s rem NOT to trigger preview"); return false; }
        wt.stepElapsedSec = 50; wt.stepRemSec = 10;
        if (!wt.isPreviewActive()) { logger.error("Expected 10s rem & 50s elapsed to trigger preview"); return false; }
        // 8s short sprint step: first 4s keep current target, at 5s enter preview
        wt.curDurSec = 8; wt.stepElapsedSec = 4; wt.stepRemSec = 4;
        if (wt.isPreviewActive()) { logger.error("Expected <5s elapsed short step NOT to trigger preview"); return false; }
        wt.stepElapsedSec = 5; wt.stepRemSec = 3;
        if (!wt.isPreviewActive()) { logger.error("Expected >=5s elapsed short step to trigger preview"); return false; }
        // 3. WorkoutRenderer pure formatting & standby "--:-- / --"
        if (!WorkoutRenderer.formatCountdown(8).equals("00:08") ||
            !WorkoutRenderer.formatCountdown(222).equals("03:42") ||
            !WorkoutRenderer.formatCountdown(4500).equals("1:15:00") ||
            !WorkoutRenderer.formatPowerTargetNum(265, 285).equals("265-285") ||
            !WorkoutRenderer.formatPowerTargetNum(270, 270).equals("270") ||
            !WorkoutRenderer.formatPowerTargetNum(375, null).equals("375+") ||
            !WorkoutRenderer.formatPowerTargetNum(null, 150).equals("0-150") ||
            !WorkoutRenderer.formatStageCode(WorkoutTracker.STAGE_WU).equals("WU") ||
            !WorkoutRenderer.formatStageCode(WorkoutTracker.STAGE_REC).equals("REC") ||
            !WorkoutRenderer.formatStageCode(WorkoutTracker.STAGE_CD).equals("CD")) {
            logger.error("Unexpected WorkoutRenderer formatting"); return false;
        }
        var wtOff = new WorkoutTracker();
        WorkoutRenderer.syncDisplayCache(wtOff, false);
        if (!WorkoutRenderer._cachedLeftStr.equals("--:--") || !WorkoutRenderer._cachedRightStr.equals("--")) {
            logger.error("Expected inactive workout slot to render '--:-- / --'"); return false;
        }
        wt.hasNextStep = false;
        WorkoutRenderer.syncDisplayCache(wt, true);
        if (!WorkoutRenderer._cachedRightStr.equals("END")) {
            logger.error("Expected last-step preview to render 'END'"); return false;
        }
        return true;
    }
}
