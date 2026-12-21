// [INPUT]: 依赖 Toybox.Application.Storage/Lang/Math/Test 与 LapEngine、GradeEngine、PowerEngine、WPrimeEngine、TelemetrySession、LayoutMetrics、RenderMetrics、PowerDeckRenderer
// [OUTPUT]: 导出 SessionSanityTest 模块，提供 19 项会话编排、Zwift 堆叠条、E3 心率环缓、4 档多机型响应式布局与 420x60 紧凑边界回归测试
// [POS]: connectiq/source 的会话与边界回归测试集，与 SpeedSanityTest、PowerBalanceTest 共同构成自动化质量门禁
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

module SessionSanityTest {
    (:test)
    function testLapEngineNanSeedRollbackAndResumeWeight(logger as Test.Logger) as Boolean {
        var nanF = Math.sqrt(-1.0).toFloat();
        if (nanF == nanF) {
            logger.error("Expected IEEE-754 Float NaN from sqrt(-1.0)");
            return false;
        }

        // 1. elapsedDistM NaN guard must never poison lapDistanceKm or _lapStartDistM
        var lap = new LapEngine();
        lap.update(1000, nanF, 10.0, 10.0, 200, 200, 5, true);
        if (lap.lapDistanceKm != null) {
            logger.error("Expected NaN elapsedDistM to leave lapDistanceKm null");
            return false;
        }
        lap.update(2000, 20.0, 10.0, 10.0, 200, 200, 6, true);
        if (lap.lapDistanceKm == null || (lap.lapDistanceKm as Float) != (lap.lapDistanceKm as Float)) {
            logger.error("Expected valid post-NaN distance to recover cleanly");
            return false;
        }

        // 2. seedFrom() mid-activity takeover
        lap.seedFrom(60000, 1000.0, 50);
        if (lap.isLap1() || lap.lapDistanceKm != 0.0 || lap.lapAscentM != 0) {
            logger.error("Expected seedFrom() to set non-Lap1 baseline at 0km/0m");
            return false;
        }
        lap.update(70000, 1100.0, 10.0, 5.0, 220, 180, 58, true);
        if (lap.lapTimeSec != 10 || lap.lapAscentM != 8 ||
            lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.1).abs() > 0.002 ||
            lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected seedFrom() +10s/+100m/+8m -> 36km/h, got spd=" + lap.lapAvgSpeedKmh);
            return false;
        }

        // 3. Standalone >10s non-zero rollback aligns _lapStartTimerMs with new distance/ascent
        lap.update(20000, 500.0, 10.0, 10.0, 200, 200, 20, true);
        if (lap.lapTimeSec != 0 || lap.lapAscentM != 0 ||
            lap.lapDistanceKm == null || (lap.lapDistanceKm as Float).abs() > 0.001) {
            logger.error("Expected >10s non-zero rollback to align lapTimeSec=0 & dist=0, got t=" + lap.lapTimeSec);
            return false;
        }

        // 4. GPS teleport spike falls back to spike-filtered segment accumulator (currentSpeedMps)
        lap.markLapPending(10000);
        lap.update(10000, 100.0, 10.0, 10.0, 200, 200, 0, true);
        lap.update(11000, 110.0, 10.0, 10.0, 200, 200, 0, true);
        lap.update(12000, 1000.0, 10.0, 10.0, 200, 200, 0, true); // 890m/1s teleport -> fallback to 10m/s = 36 km/h
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected teleport fallback to segment speed ~36.0 km/h, got: " + lap.lapAvgSpeedKmh);
            return false;
        }

        // 5. Post-pause first-tick power weighting capped at 1s (matches PowerEngine & WPrimeEngine)
        lap.markLapPending(10000);
        lap.update(10000, 0.0, 10.0, 10.0, 200, 200, 0, true);
        lap.update(11000, 10.0, 10.0, 10.0, 200, 200, 0, true); // 1s @ 200W
        lap.update(11000, 10.0, 0.0, 10.0, 0, 200, 0, false);   // pause
        lap.update(13500, 10.0, 10.0, 10.0, 400, 200, 0, true); // dt=2.5s resume -> capped to 1s @ 400W -> avg=300W
        if (lap.lapAvgPower != 300) {
            logger.error("Expected post-pause 1s capped power avg=300W, got: " + lap.lapAvgPower);
            return false;
        }
        logger.debug("LapEngine NaN, seedFrom, rollback, teleport fallback & 1s resume weight passed");
        return true;
    }

    (:test)
    function testGradeDownhillFlatSpikeStopExpiryAndWrap(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        var dist = 0.0;
        var alt = 500.0;
        var tMs = 0;

        // 1. Downhill -8% grade
        for (var i = 1; i <= 20; i += 1) {
            tMs += 1000;
            dist += 2.0;
            alt -= 0.16;
            ge.update(alt, dist, 2.0, tMs, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) + 8.0).abs() > 1.0) {
            logger.error("Expected downhill ~-8%, got: " + ge.gradePercent);
            return false;
        }

        // 2. Flat 0% transition + >40-sample ring-buffer wrap (>120m total distance)
        for (var j = 1; j <= 25; j += 1) {
            tMs += 1000;
            dist += 2.0;
            ge.update(alt, dist, 2.0, tMs, true);
        }
        if (ge.gradePercent == null || (ge.gradePercent as Float).abs() > 1.0) {
            logger.error("Expected flat ~0% grade, got: " + ge.gradePercent);
            return false;
        }
        for (var k = 1; k <= 30; k += 1) {
            tMs += 1000;
            dist += 2.0;
            alt += 0.12; // +6% climb after ring-buffer wrap (75 samples > BUF_SIZE=40)
            ge.update(alt, dist, 2.0, tMs, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 6.0).abs() > 1.0) {
            logger.error("Expected ~+6% grade after ring-buffer wrap, got: " + ge.gradePercent);
            return false;
        }

        // 3. Prolonged <0.8 m/s stop (>5s) without Auto Pause must expire buffer on resume
        for (var st = 1; st <= 6; st += 1) {
            tMs += 1000;
            ge.update(alt + 1.0, dist, 0.3, tMs, true); // low-speed crawl with barometer drift
        }
        if (ge.gradePercent != null) {
            logger.error("Expected low-speed crawl to clear gradePercent");
            return false;
        }
        tMs += 1000;
        dist += 2.0;
        ge.update(alt + 1.0, dist, 2.0, tMs, true); // dt=7000ms > 5000ms -> resets stale pre-stop buffer
        if (ge.gradePercent != null) {
            logger.error("Expected prolonged stop >5s to expire buffer on resume until 25m moved");
            return false;
        }

        // 4. Impossible >25% slope spike clears _smoothedGrade & gradePercent
        var geSpike = new GradeEngine();
        var sDist = 0.0;
        var sAlt = 100.0;
        for (var sp = 1; sp <= 16; sp += 1) {
            sDist += 2.0;
            sAlt += 0.60; // 30% slope (aStep=0.6m <= 12m, hits MAX_VALID_GRADE=25%)
            geSpike.update(sAlt, sDist, 2.0, sp * 1000, true);
        }
        if (geSpike.gradePercent != null) {
            logger.error("Expected >25% slope spike to be rejected, got: " + geSpike.gradePercent);
            return false;
        }
        logger.debug("GradeEngine downhill, flat, wrap, prolonged-stop expiry & >25% guard passed");
        return true;
    }

    (:test)
    function testTelemetrySessionHrZonesAndSpeedGuards(logger as Test.Logger) as Boolean {
        // 1. isValidHrZones accepts Garmin Edge cycling minZ1==0 while catching 0xFF (255), non-monotonic, short, and negative arrays
        var validZ = [95, 115, 134, 152, 171, 190] as Array<Number>;
        var edgeZeroMinZ = [0, 109, 133, 150, 168, 190] as Array<Number>;
        var bug255 = [95, 115, 134, 152, 171, 255] as Array<Number>;
        var nonMono = [95, 115, 134, 134, 171, 190] as Array<Number>;
        var shortZ = [95, 115, 134, 152, 171] as Array<Number>;
        var negZ = [-1, 115, 134, 152, 171, 190] as Array<Number>;

        if (!TelemetrySession.isValidHrZones(validZ) ||
            !TelemetrySession.isValidHrZones(edgeZeroMinZ) ||
            TelemetrySession.isValidHrZones(null) ||
            TelemetrySession.isValidHrZones(bug255) ||
            TelemetrySession.isValidHrZones(nonMono) ||
            TelemetrySession.isValidHrZones(shortZ) ||
            TelemetrySession.isValidHrZones(negZ)) {
            logger.error("Expected isValidHrZones to accept valid 6-elem monotonic (incl. minZ1==0) & reject invalid/255");
            return false;
        }

        // 2. resolveHrZoneFrom exact Garmin inclusive Z1..Z5 upper boundaries (<= maxZ_i) & null/0 handling
        if (TelemetrySession.resolveHrZoneFrom(null, validZ) != 0 ||
            TelemetrySession.resolveHrZoneFrom(0, validZ) != 0 ||
            TelemetrySession.resolveHrZoneFrom(115, validZ) != 1 ||
            TelemetrySession.resolveHrZoneFrom(116, validZ) != 2 ||
            TelemetrySession.resolveHrZoneFrom(134, validZ) != 2 ||
            TelemetrySession.resolveHrZoneFrom(135, validZ) != 3 ||
            TelemetrySession.resolveHrZoneFrom(152, validZ) != 3 ||
            TelemetrySession.resolveHrZoneFrom(153, validZ) != 4 ||
            TelemetrySession.resolveHrZoneFrom(171, validZ) != 4 ||
            TelemetrySession.resolveHrZoneFrom(172, validZ) != 5 ||
            TelemetrySession.resolveHrZoneFrom(195, validZ) != 5) {
            logger.error("Unexpected resolveHrZoneFrom Garmin inclusive boundary mapping");
            return false;
        }

        // 3. isValidSpeedMps accepts 0..42 m/s and rejects null, negative, >42, NaN
        var nanF = Math.sqrt(-1.0).toFloat();
        if (!TelemetrySession.isValidSpeedMps(0.0) ||
            !TelemetrySession.isValidSpeedMps(42.0) ||
            TelemetrySession.isValidSpeedMps(null) ||
            TelemetrySession.isValidSpeedMps(-0.1) ||
            TelemetrySession.isValidSpeedMps(42.1) ||
            TelemetrySession.isValidSpeedMps(nanF)) {
            logger.error("Unexpected isValidSpeedMps boundary validation");
            return false;
        }
        logger.debug("TelemetrySession HR zone & speed guard helpers passed");
        return true;
    }

    (:test)
    function testTelemetrySessionCorruptCheckpointResilience(logger as Test.Logger) as Boolean {
        var session = new TelemetrySession();
        session.clearCheckpoint();

        // 1. Non-Array Storage value rejected safely
        Storage.setValue("vg_ckpt_v2", "corrupt_string" as Storage.ValueType);
        if (session.tryRestoreCheckpoint(1000, 60000, 60000)) {
            session.clearCheckpoint();
            logger.error("Expected non-Array checkpoint to return false");
            return false;
        }

        // 2. Wrong version, mismatched startSec & future savedTimer (> timerMs + 10000) rejected
        var base = [2, 999, 50000, 50000, null, null, null, null, null, null, null, null, null, null,
                    null, null, null, null, null, null, null, null, null, null, false, 0, null];
        Storage.setValue("vg_ckpt_v2", base as Storage.ValueType);
        if (session.tryRestoreCheckpoint(1000, 60000, 60000)) {
            session.clearCheckpoint();
            logger.error("Expected mismatched startSec checkpoint to be rejected");
            return false;
        }
        base[1] = 1000; base[2] = 75000;
        Storage.setValue("vg_ckpt_v2", base as Storage.ValueType);
        if (session.tryRestoreCheckpoint(1000, 60000, 60000)) {
            session.clearCheckpoint();
            logger.error("Expected future savedTimer > timerMs+10s checkpoint to be rejected");
            return false;
        }
        base[0] = 1; base[2] = 50000;
        Storage.setValue("vg_ckpt_v2", base as Storage.ValueType);
        if (session.tryRestoreCheckpoint(1000, 60000, 60000)) {
            session.clearCheckpoint();
            logger.error("Expected wrong schema version checkpoint to be rejected");
            return false;
        }

        // 3. All-corrupt nested field types must return false WITHOUT downgrading Lap 1 native alignment
        var badTypes = [2, 1000, 50000, "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad",
                        "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", "bad", false, 0, null];
        Storage.setValue("vg_ckpt_v2", badTypes as Storage.ValueType);
        var ok = session.tryRestoreCheckpoint(1000, 60000, 60000);
        if (ok || !session.isLap1 || session.npVal != null) {
            session.clearCheckpoint();
            logger.error("Expected all-corrupt checkpoint to return false and preserve Lap 1 alignment");
            return false;
        }

        // 4. Partially corrupt lap (bad l1) with valid NP must still restore NP while preserving Lap 1 alignment
        var partialBad = [2, 1000, 50000, 50000, 3906250000.0d, 1, 250, 50, 50, null, "bad", "bad", null, null,
                          0, 0.0, 0, 0.0d, 0.0d, "bad", 50000, null, null, null, false, 0, null];
        Storage.setValue("vg_ckpt_v2", partialBad as Storage.ValueType);
        var partialOk = session.tryRestoreCheckpoint(1000, 60000, 60000);
        session.clearCheckpoint();
        if (!partialOk || session.npVal != 250 || !session.isLap1) {
            logger.error("Expected partial-corrupt checkpoint to restore NP=250 while preserving isLap1=true");
            return false;
        }
        logger.debug("TelemetrySession corrupt checkpoint resilience & Lap 1 preservation passed");
        return true;
    }

    (:test)
    function testTelemetrySessionOnTimerLapPreservesCheckpoint(logger as Test.Logger) as Boolean {
        // Seed a realistic mid-ride checkpoint (NP=250W, W'=50% at t=51s, elapsed=51s)
        var s1 = new TelemetrySession();
        s1.clearCheckpoint();
        s1.powerEngine.setConfig(250, 3);
        s1.wPrimeEngine.setConfig(200, 10000);
        for (var t = 1; t <= 51; t += 1) {
            s1.powerEngine.update(250, t * 1000, true);
            s1.wPrimeEngine.update(300, t * 1000, t * 1000, true, false);
        }
        s1.saveCheckpoint(123456, 51000, 51000);

        // Fresh session receives pre-start onTimerLap() (ignored -> stays Lap 1) then mid-ride triggerLapAt() -> preserves checkpoint
        var s2 = new TelemetrySession();
        s2.wPrimeEngine.setConfig(200, 10000);
        s2.onTimerLap();
        if (!s2.isLap1) {
            s1.clearCheckpoint();
            logger.error("Expected pre-start onTimerLap() to preserve Lap 1 alignment");
            return false;
        }
        s2.triggerLapAt(51000, null, 51000);
        if (s2.isLap1) {
            s1.clearCheckpoint();
            logger.error("Expected mid-ride triggerLapAt() to transition session out of Lap 1");
            return false;
        }

        // Subsequent restore at t=51s, elapsed=101s (50s offline pause) restores NP=250 & W'~82%, keeping Lap 2
        var restored = s2.tryRestoreCheckpoint(123456, 51000, 101000);
        s2.clearCheckpoint();
        if (!restored || s2.npVal != 250 || s2.isLap1 ||
            s2.wPrimePct == null || (s2.wPrimePct as Number) < 80 || (s2.wPrimePct as Number) > 84) {
            logger.error("Expected preserved checkpoint restore NP=250, W'~82% & Lap2 kept, got np=" + s2.npVal + " wp=" + s2.wPrimePct);
            return false;
        }
        logger.debug("TelemetrySession onTimerLap-before-compute checkpoint guard passed");
        return true;
    }

    (:test)
    function testPowerRestoreNoBackfillAndSameSecondDropout(logger as Test.Logger) as Boolean {
        // 1. restoreNpState() sets _wasPaused=true & power30s=null so resuming 4s later advances 1s (not 4s backfill)
        var pe = new PowerEngine(250, 3);
        pe.restoreNpState(100000000.0d, 1, 100, 100, null);
        if (!pe.npStale || pe.power30s != null) {
            logger.error("Expected restoreNpState() to mark npStale=true & power30s=null");
            return false;
        }
        pe.update(300, 104000, true); // 4s gap after restore -> should insert 1 sample (not 4)
        for (var i = 1; i <= 28; i += 1) {
            pe.update(300, (104 + i) * 1000, true);
        }
        // Only 29 samples in _buf30 -> npStale must STILL be true (proves no 4s backfill happened!)
        if (!pe.npStale) {
            logger.error("Expected 29 post-restore samples to remain npStale=true (zero backfill skew)");
            return false;
        }
        pe.update(300, 133000, true); // 30th sample completes fresh window -> npStale=false
        if (pe.npStale) {
            logger.error("Expected 30th post-restore sample to clear npStale");
            return false;
        }

        // 2. Duplicate same-second null callbacks must NOT prematurely trip >5s dropout counter
        for (var dup = 0; dup < 10; dup += 1) {
            pe.update(null, 134000, true);
        }
        if (pe.npStale) {
            logger.error("Expected same-second duplicate null callbacks not to trip >5s dropout");
            return false;
        }
        logger.debug("PowerEngine restore no-backfill & same-second dropout dedup passed");
        return true;
    }

    (:test)
    function testLayoutMetricsNightContrastAndGeometryBudget(logger as Test.Logger) as Boolean {
        // 1. HR 5-zone Day & Night palettes
        if (LayoutMetrics.HR_ZONE_COLORS.size() != 5 || LayoutMetrics.NIGHT_HR_ZONE_COLORS.size() != 5) {
            logger.error("Expected 5-element Day & Night HR zone palettes");
            return false;
        }
        // 2. Zone badge contrast helper: Night Z1..Z5 -> black ink, Night Z6..Z7 & all Day -> white ink
        for (var z = 1; z <= 7; z += 1) {
            if (LayoutMetrics.getZoneBadgeTextColor(z, false) != 0xFFFFFF) {
                logger.error("Expected white badge text in Day mode for Z" + z);
                return false;
            }
            var expectedNight = (z <= 5) ? 0x000000 : 0xFFFFFF;
            if (LayoutMetrics.getZoneBadgeTextColor(z, true) != expectedNight) {
                logger.error("Unexpected Night badge text color for Z" + z);
                return false;
            }
        }
        if (LayoutMetrics.getHeartTextColor(false) != 0xFFFFFF || LayoutMetrics.getHeartTextColor(true) != 0x000000) {
            logger.error("Unexpected heart digit ink color for Day/Night");
            return false;
        }
        // 3. Zwift 6-zone bar geometry fits symmetrically on 246px canvas (13px left & 13px right)
        var p2Right = LayoutMetrics.P2_BAR_X + LayoutMetrics.P2_BAR_W;
        var leftInset = LayoutMetrics.P2_BAR_X;
        var rightInset = LayoutMetrics.CANVAS_W - p2Right;
        if (p2Right > LayoutMetrics.CANVAS_W || leftInset != rightInset || leftInset < 10 ||
            LayoutMetrics.P2_BAR_ZONES != 6 || LayoutMetrics.POWER_ZONE_COUNT != 7 ||
            LayoutMetrics.P2_BAR_ACTIVE_H <= LayoutMetrics.P2_BAR_H) {
            logger.error("Expected Zwift 6-zone bar symmetric on 246px canvas with active height bump");
            return false;
        }
        // 4. RenderMetrics keeps hero Z-badge font decoupled from fLbl, exact barlow_sub_17 base=15 & micro_8 base=9
        var rm = new RenderMetrics();
        if (rm.fZoneBadge == rm.fLbl || rm.hZoneBadge <= rm.hLbl || rm.bSubVal != 15 || rm.bZoneBadge != 19 ||
            rm.bMicro8 != 9 || RenderMetrics.POWER_ZONE_LABELS.size() != 8 ||
            RenderMetrics.italicOverhang(70) <= 0 || LayoutMetrics.SPEED_BAR_H != 2 || LayoutMetrics.P2_BAR_H != 6) {
            logger.error("Expected RenderMetrics 9-font italic setup, exact baselines, overhang > 0, and bar constants");
            return false;
        }
        logger.debug("LayoutMetrics Night contrast, P2 geometry & RenderMetrics font separation passed");
        return true;
    }

    (:test)
    function testLapPendingAtomicAnchorAndPhaseSkewGuard(logger as Test.Logger) as Boolean {
        // 1. markLapPending() locks (timerTime, elapsedDistance, totalAscent) atomically on next update()
        var lap = new LapEngine();
        lap.update(19000, 190.0, 10.0, 10.0, 220, 220, 10, true);
        lap.update(20000, 200.0, 10.0, 10.0, 220, 220, 10, true);
        lap.markLapPending(20000);
        if (lap.isLap1() || lap.lapTimeSec != 0 || lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null) {
            logger.error("Expected markLapPending() to clear lap metrics immediately");
            return false;
        }
        // First synchronized frame after async onTimerLap(): preserves exact t=20s anchor (0-lag lapTimeSec=1) & 36km/h without phase spike
        lap.update(21000, 210.0, 10.0, 10.0, 220, 220, 11, true);
        if (lap.lapTimeSec != 1 || lap.lapAvgPower != 220 ||
            lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected atomic anchor frame to keep 0-lag lapTimeSec=1, 220W & ~36km/h, got t=" + lap.lapTimeSec + " spd=" + lap.lapAvgSpeedKmh);
            return false;
        }
        // Next 1s frame: exact 10m / 1s -> 36.0 km/h & 225W avg (zero 144/58 km/h phase-skew spike)
        lap.update(22000, 220.0, 10.0, 10.0, 230, 220, 12, true);
        if (lap.lapTimeSec != 2 || lap.lapAscentM != 1 || lap.lapAvgPower != 225 ||
            lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected atomic post-lap tick to report t=2, 225W & ~36.0 km/h, got: " + lap.lapAvgSpeedKmh);
            return false;
        }

        // 2. Direct sub-second markLap() phase skew (t=20750ms, dist=200m -> t=21000ms, dist=210m @ 10m/s)
        var lap2 = new LapEngine();
        lap2.update(20000, 200.0, 10.0, 10.0, 220, 220, 10, true);
        lap2.markLapPending(20750);
        lap2.update(20750, 200.0, 10.0, 10.0, 220, 220, 10, true);
        lap2.update(21000, 210.0, 10.0, 10.0, 220, 220, 10, true); // dDist/dt = 40 m/s > limit -> integrates curSpd 10 m/s
        lap2.update(22000, 220.0, 10.0, 10.0, 220, 220, 10, true);
        if (lap2.lapAvgSpeedKmh == null || ((lap2.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected sub-second phase skew to hold ~36.0 km/h (no 144/58 spike), got: " + lap2.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("LapEngine atomic markLapPending & sub-second phase-skew guard passed");
        return true;
    }

    (:test)
    function testLapStaleZeroDistAndSimInflationGuard(logger as Test.Logger) as Boolean {
        // 1. Stale 0.0 elapsedDistance on markLap() after 300m must NOT surge to 144 km/h on tick 10
        var lap = new LapEngine();
        lap.update(29000, 290.0, 10.0, 10.0, 220, 220, 0, true);
        lap.update(30000, 300.0, 10.0, 10.0, 220, 220, 0, true);
        lap.markLapPending(30000);
        lap.update(30000, 0.0, 10.0, 10.0, 220, 220, 0, true);
        for (var s = 1; s <= 10; s += 1) {
            lap.update(30000 + (s * 1000), 300.0 + (s * 10.0), 10.0, 10.0, 220, 220, 0, true);
            if (lap.lapAvgSpeedKmh != null && (lap.lapAvgSpeedKmh as Float) > 38.0) {
                logger.error("Expected stale 0.0 markLap never to spike >38 km/h, got: " + lap.lapAvgSpeedKmh);
                return false;
            }
        }
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected stale 0.0 markLap to hold ~36.0 km/h, got: " + lap.lapAvgSpeedKmh);
            return false;
        }

        // 2. Simulator elapsedDistance inflation (dDist = 30 m/s vs curSpd = 9.0 m/s = 32.4 km/h)
        var lapSim = new LapEngine();
        lapSim.markLapPending(10000);
        lapSim.update(10000, 100.0, 9.0, 9.0, 210, 210, 0, true);
        for (var k = 1; k <= 5; k += 1) {
            lapSim.update(10000 + (k * 1000), 100.0 + (k * 30.0), 9.0, 9.0, 210, 210, 0, true);
        }
        if (lapSim.lapAvgSpeedKmh == null || ((lapSim.lapAvgSpeedKmh as Float) - 32.4).abs() > 0.2) {
            logger.error("Expected Simulator inflated dDist to fall back to curSpd ~32.4 km/h, got: " + lapSim.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("LapEngine stale-zero markLap & Simulator distance-inflation guard passed");
        return true;
    }

    (:test)
    function testLapPausedGpsDriftNeverPollutesAvgSpeed(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.markLapPending(10000);
        lap.update(10000, 100.0, 8.0, 8.0, 200, 200, 0, true);
        lap.update(11000, 108.0, 8.0, 8.0, 200, 200, 0, true); // 8.0 m/s = 28.8 km/h
        lap.update(12000, 116.0, 8.0, 8.0, 200, 200, 0, true);
        // Pause & accumulate +20m GPS drift while stopped
        lap.update(12000, 116.0, 0.0, 8.0, 0, 200, 0, false);
        lap.update(12000, 136.0, 0.0, 8.0, 0, 200, 0, false);
        // Resume riding at 8.0 m/s: +20m paused drift MUST NOT inflate LP avg speed
        lap.update(13000, 144.0, 8.0, 8.0, 200, 200, 0, true);
        lap.update(14000, 152.0, 8.0, 8.0, 200, 200, 0, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 28.8).abs() > 0.2) {
            logger.error("Expected paused +20m GPS drift not to pollute LP ~28.8 km/h, got: " + lap.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("LapEngine paused GPS drift immunity passed");
        return true;
    }

    (:test)
    function testLapPendingOnTimerLapSessionIntegration(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        s.clearCheckpoint();
        // Seed Lap 1 metrics directly on engine then trigger mid-ride lap at t=11000ms
        s.lapEngine.update(10000, 100.0, 10.0, 10.0, 250, 250, 5, true);
        s.lapEngine.update(11000, 110.0, 10.0, 10.0, 250, 250, 5, true);
        s.triggerLapAt(11000, null, 11000);
        if (s.isLap1 || s.lapTimeSec != 0 || s.lapAvgSpeedKmh != null || s.lapAvgPower != null) {
            logger.error("Expected TelemetrySession.onTimerLap() to immediately reset UI lap readouts");
            return false;
        }
        // Next synchronized frames keep exact 0-lag anchor & compute clean 36.0 km/h without spike
        s.lapEngine.update(12000, 120.0, 10.0, 10.0, 210, 240, 6, true);
        s.lapEngine.update(13000, 130.0, 10.0, 10.0, 210, 240, 7, true);
        if (s.lapEngine.lapTimeSec != 2 || s.lapEngine.lapAvgPower != 210 ||
            s.lapEngine.lapAvgSpeedKmh == null || ((s.lapEngine.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected post-onTimerLap() synchronized frames to yield t=2, 36.0 km/h & 210W, got spd=" + s.lapEngine.lapAvgSpeedKmh);
            return false;
        }
        s.clearCheckpoint();
        logger.debug("TelemetrySession.onTimerLap() pending-anchor integration passed");
        return true;
    }

    (:test)
    function testLap2CheckpointPreservesValidSpeedHistory(logger as Test.Logger) as Boolean {
        // 30s into Lap 2 at 36.0 km/h (10 m/s) -> save checkpoint -> restore -> climb 2s at 10.8 km/h (3 m/s)
        var s1 = new TelemetrySession();
        s1.clearCheckpoint();
        s1.lapEngine.markLapPending(60000);
        s1.lapEngine.update(60000, 600.0, 10.0, 10.0, 250, 250, 10, true);
        for (var i = 1; i <= 30; i += 1) {
            s1.lapEngine.update(60000 + (i * 1000), 600.0 + (i * 10.0), 10.0, 10.0, 250, 250, 10, true);
        }
        s1.saveCheckpoint(55555, 90000, 90000);

        var s2 = new TelemetrySession();
        var ok = s2.tryRestoreCheckpoint(55555, 90000, 90000);
        s2.clearCheckpoint();
        if (!ok || s2.lapAvgSpeedKmh == null || ((s2.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected restored Lap 2 speed ~36.0 km/h, got: " + s2.lapAvgSpeedKmh);
            return false;
        }
        // Tick 1 (post-restore resume) & Tick 2 (active accumulation at 3.0 m/s = 10.8 km/h): must stay ~35.2 km/h, NOT collapse to 10.8!
        s2.lapEngine.update(91000, 903.0, 3.0, 9.8, 250, 250, 11, true);
        s2.lapEngine.update(92000, 906.0, 3.0, 9.6, 250, 250, 12, true);
        if (s2.lapEngine.lapAvgSpeedKmh == null || (s2.lapEngine.lapAvgSpeedKmh as Float) < 33.0) {
            logger.error("Expected Lap 2 history preserved after restore (~35 km/h), got: " + s2.lapEngine.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("Lap 2 checkpoint valid speed history preservation passed");
        return true;
    }

    (:test)
    function testPendingLapAnchorPersistenceAndSub5sRestore(logger as Test.Logger) as Boolean {
        // 1. markLapPending(1800000) anchors hint time & persists pendingAnchor across restart
        var lap = new LapEngine();
        lap.update(1770000, 17700.0, 10.0, 10.0, 220, 220, 100, true);
        lap.markLapPending(1800000);
        var exp = lap.exportState();
        var lap2 = new LapEngine();
        var rOk = lap2.restoreState(
            exp[0] as Number?, exp[1] as Float?, exp[2] as Number?,
            exp[3] as Double?, exp[4] as Double?, exp[5] as Boolean?, exp[6] as Number?,
            exp[7] as Double?, exp[8] as Double?, exp[9] as Boolean?
        );
        if (!rOk || (exp[0] as Number) != 1800000 || !(exp[9] as Boolean)) {
            logger.error("Expected pending lap anchor hint=1800000 & lpa=true to persist");
            return false;
        }
        // First post-restore frame locks atomically preserving exact LAP anchor (lapTimeSec=1, 220W, 36km/h)
        lap2.update(1801000, 18010.0, 10.0, 10.0, 220, 220, 101, true);
        if (lap2.lapTimeSec != 1 || lap2.lapAvgPower != 220) {
            logger.error("Expected restored pending lap anchor to lock atomically at t=1s & 220W");
            return false;
        }
        // 2. Sub-5s checkpoint (t=2000ms) restores cleanly at t=3000ms (no >5s dead zone)
        var s1 = new TelemetrySession();
        s1.clearCheckpoint();
        s1.lapEngine.markLapPending(2000);
        s1.lapEngine.update(2000, 20.0, 10.0, 10.0, 200, 200, 0, true);
        s1.saveCheckpoint(77777, 2000, 2000);
        var s2 = new TelemetrySession();
        var sub5Ok = s2.tryRestoreCheckpoint(77777, 3000, 3000);
        s2.clearCheckpoint();
        if (!sub5Ok || s2.isLap1) {
            logger.error("Expected sub-5s checkpoint to restore Lap 2 cleanly");
            return false;
        }
        logger.debug("Pending lap anchor persistence & sub-5s checkpoint restore passed");
        return true;
    }

    (:test)
    function testPowerRestoreValidationAndInstantWindowSwitch(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(250, 3);
        // Tampered npVal > MAX_VALID_POWER rejected; valid fourthSum recomputes exact NP
        if (pe.restoreNpState(3906250000.0d, 1, 9999, 50, null)) {
            logger.error("Expected tampered npVal=9999 to be rejected");
            return false;
        }
        if (!pe.restoreNpState(3906250000.0d, 1, 123, 50, null) || pe.normalizedPower != 250) {
            logger.error("Expected restoreNpState to recompute NP=250 from fourthSum, got: " + pe.normalizedPower);
            return false;
        }
        // Switching 3s -> 10s -> 30s with populated _buf30 immediately yields displayPower (no 1s '--' flash)
        var pe2 = new PowerEngine(250, 3);
        for (var s = 1; s <= 15; s += 1) {
            pe2.update(280, s * 1000, true);
        }
        pe2.setConfig(250, 10);
        if (pe2.displayPower != 280 || pe2.currentZone != 5) {
            logger.error("Expected instant 10s displayPower=280 & Z5 after window switch, got: " + pe2.displayPower);
            return false;
        }
        pe2.setConfig(250, 30);
        if (pe2.displayPower != 280) {
            logger.error("Expected instant 30s displayPower=280 after window switch, got: " + pe2.displayPower);
            return false;
        }
        logger.debug("PowerEngine restore validation & instant 10s/30s window switch passed");
        return true;
    }

    (:test)
    function testWPrimeUnchangedConfigPreservesLiveIntegration(logger as Test.Logger) as Boolean {
        var wp = new WPrimeEngine(200, 10000);
        wp.update(300, 1000, 1000, true, false);
        wp.update(300, 2000, 2000, true, false); // -100J (99%)
        // Unchanged setConfig (e.g. toggling unrelated powerSubSlot) must NOT clear _lastTimerMs
        wp.setConfig(200, 10000);
        wp.update(1200, 3000, 3000, true, false); // -1000J -> total -1100J = 89%
        if (wp.percent == null || (wp.percent as Number) > 90) {
            logger.error("Expected unchanged W' setConfig not to drop next 1s sprint, got pct=" + wp.percent);
            return false;
        }
        logger.debug("WPrime unchanged setConfig live integration preservation passed");
        return true;
    }

    (:test)
    function testSettingsCoercionAndSensorUpperBounds(logger as Test.Logger) as Boolean {
        // 1. Garmin Connect Mobile String/Float/Long property coercion
        if (TelemetrySession.coerceNumberProp("280", 250) != 280 ||
            TelemetrySession.coerceNumberProp(280.4, 250) != 280 ||
            TelemetrySession.coerceNumberProp(280l, 250) != 280 ||
            TelemetrySession.coerceNumberProp("bad", 250) != 250 ||
            TelemetrySession.coerceNumberProp(null, 250) != 250) {
            logger.error("Unexpected coerceNumberProp handling for String/Float/Long");
            return false;
        }
        // 2. Ascent & Altitude NaN, negative, out-of-range & rounding guards
        var nanF = Math.sqrt(-1.0).toFloat();
        if (TelemetrySession.sanitizeAscentM(nanF) != null ||
            TelemetrySession.sanitizeAscentM(-1.0) != null ||
            TelemetrySession.sanitizeAscentM(150000.0) != null ||
            TelemetrySession.sanitizeAscentM(123.6) != 124 ||
            TelemetrySession.sanitizeAltitudeM(nanF) != null ||
            TelemetrySession.sanitizeAltitudeM(-600.0) != null ||
            TelemetrySession.sanitizeAltitudeM(12000.0) != null ||
            TelemetrySession.sanitizeAltitudeM(245.6) != 246) {
            logger.error("Unexpected sanitizeAscentM / sanitizeAltitudeM boundary result");
            return false;
        }
        logger.debug("Settings coercion & sensor upper/NaN boundary guards passed");
        return true;
    }

    (:test)
    function testZwiftBarWidthAllocatorConservationAndCheckpoint(logger as Test.Logger) as Boolean {
        var out = [0, 0, 0, 0, 0, 0] as Array<Number>;
        // 1. Cold start (0s, no active zone) returns 0
        if (PowerDeckRenderer.computeZoneBarWidths([0, 0, 0, 0, 0, 0], 0, 220, out) != 0) {
            logger.error("Expected cold start to return 0 width");
            return false;
        }
        // 2. Active cold entry (first second in Z4) fills full 220px
        var coldAct = PowerDeckRenderer.computeZoneBarWidths([0, 0, 0, 0, 0, 0], 4, 220, out);
        if (coldAct != 220 || out[3] != 220 || out[0] != 0) {
            logger.error("Expected active cold entry in Z4 to occupy full 220px");
            return false;
        }
        // 3. Extreme skew (1s sprint in Z7 after 57min ride): sum==220, active>=12, ridden>=3, proportional order
        PowerDeckRenderer.computeZoneBarWidths([240, 1800, 720, 480, 210, 1], 7, 220, out);
        var sum = out[0] + out[1] + out[2] + out[3] + out[4] + out[5];
        if (sum != 220 || out[5] < 12 || out[0] < 3 || out[4] < 3 ||
            !(out[1] > out[2] && out[2] > out[3] && out[3] > out[0])) {
            logger.error("Expected exact 220px conservation & >=12px active Z6+Z7 sprint slot, got sum=" + sum + " w5=" + out[5]);
            return false;
        }
        // 4. Unridden zones stay strictly 0px & narrow compact 114px conserves total
        PowerDeckRenderer.computeZoneBarWidths([0, 600, 0, 300, 0, 0], 2, 114, out);
        if (out[0] != 0 || out[2] != 0 || out[4] != 0 || out[5] != 0 || (out[1] + out[3]) != 114 || out[1] <= out[3]) {
            logger.error("Expected unridden zones=0px and narrow 114px exact conservation");
            return false;
        }
        // 5. TelemetrySession checkpoint round-trip preserves 6-zone seconds ("zt")
        var s1 = new TelemetrySession();
        s1.clearCheckpoint();
        s1.powerEngine.setCustomPowerZones(null); // Deterministic Coggan fallback independent of simulator.ini zones
        s1.powerEngine.setConfig(250, 1);
        for (var t = 1; t <= 5; t += 1) {
            s1.powerEngine.update(250, t * 1000, true); // Z4 -> slot 3 = 5s
        }
        s1.saveCheckpoint(88888, 5000, 5000);
        var s2 = new TelemetrySession();
        var ok = s2.tryRestoreCheckpoint(88888, 5000, 5000);
        s2.clearCheckpoint();
        if (!ok || s2.zoneSec[3] != 5 || s2.zoneSec[0] != 0) {
            logger.error("Expected TelemetrySession checkpoint to restore zoneSec[3]=5, got: " + s2.zoneSec[3]);
            return false;
        }
        logger.debug("Zwift bar width allocator conservation & checkpoint persistence passed");
        return true;
    }

    (:test)
    function testHrSparklineRingBufferAndReset(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        s.clearCheckpoint();
        // Invalid HR samples (null, 0, 255 sentinel) must be ignored
        s.trendEngine.recordHrSample(null, 0, 1000);
        s.trendEngine.recordHrSample(0, 0, 2000);
        s.trendEngine.recordHrSample(255, 0, 3000);
        if (s.trendEngine.hrHistCnt != 0) {
            logger.error("Expected invalid HR samples not to populate sparkline ring buffer");
            return false;
        }
        // Same-second dedup (<1000ms): pushing twice at 10000ms & 10500ms records once (and caches zone)
        s.trendEngine.recordHrSample(140, 3, 10000);
        s.trendEngine.recordHrSample(145, 3, 10500);
        if (s.trendEngine.hrHistCnt != 1 || s.trendEngine.hrHist[0] != 140 || s.trendEngine.hrZoneHist[0] != 3) {
            logger.error("Expected 1 Hz wall-clock dedup & cached hrZoneHist in HR sparkline ring buffer");
            return false;
        }
        // 40 valid 1 Hz samples wrap cleanly around TrendEngine.HR_HIST_SIZE=36
        for (var t = 11; t <= 50; t += 1) {
            s.trendEngine.recordHrSample(120 + (t % 50), 2, t * 1000);
        }
        if (s.trendEngine.hrHistCnt != TrendEngine.HR_HIST_SIZE) {
            logger.error("Expected HR ring buffer count capped at 36, got: " + s.trendEngine.hrHistCnt);
            return false;
        }
        // >10s HR strap dropout MUST expire stale curve instead of stitching multi-minute gaps
        s.trendEngine.recordHrSample(null, 0, 65000);
        if (s.trendEngine.hrHistCnt != 0) {
            logger.error("Expected >10s HR dropout to clear expired sparkline, got cnt=" + s.trendEngine.hrHistCnt);
            return false;
        }
        // resetActivityState() clears ring buffer cleanly
        s.trendEngine.recordHrSample(135, 3, 66000);
        s.resetActivityState();
        if (s.trendEngine.hrHistCnt != 0 || s.trendEngine.hrHistIdx != 0) {
            logger.error("Expected resetActivityState() to clear HR sparkline history");
            return false;
        }
        logger.debug("E3 HR sparkline ring buffer dedup, >10s expiry, wrap & reset passed");
        return true;
    }

    (:test)
    function testMultiEdgeResponsiveLayoutsAndCompactDetection(logger as Test.Logger) as Boolean {
        // Actual baked BMFont heights for Tier M (1040 282x470), Tier L (550/850 420x600), Tier XL (1050/1060 480x800)
        var tiers = [
            [282, 470, 80, 59, 52, 39, 23, 17, 17, 310],
            [420, 600, 117, 87, 76, 57, 32, 24, 25, 452],
            [480, 800, 133, 99, 88, 65, 37, 28, 29, 521]
        ];
        var rm = new RenderMetrics();
        for (var i = 0; i < tiers.size(); i += 1) {
            var cfg = tiers[i] as Array<Number>;
            var cw = cfg[0];
            var ch = cfg[1];
            rm.hPower = cfg[2]; rm.hPower4 = cfg[3]; rm.hSpeed = cfg[4]; rm.hBio = cfg[5];
            rm.hZoneBadge = cfg[6]; rm.bSubVal = cfg[7]; rm.hLbl = cfg[8];
            rm.applyCanvasLayout(cw, ch);

            if (rm.isCompact || rm.marginX + rm.marginRight != cw || (rm.p2BarX * 2) + rm.p2BarW != cw ||
                rm.p2BarActiveH <= rm.p2BarH || rm.speedBarH < 2 ||
                !(rm.topBarH == rm.speedBarY && rm.speedBarY + rm.speedBarH < rm.speedY &&
                  rm.speedY + rm.hSpeed < rm.spdSubY && rm.spdSubY + rm.bSubVal < rm.p2Y &&
                  rm.p2Y + rm.p2BarH < rm.powerY && rm.powerY + rm.hPower < rm.powerSubY &&
                  rm.powerSubY + rm.bSubVal < rm.dividerY && rm.dividerY < rm.hrY &&
                  rm.hrY + rm.hBio < rm.bottomY && rm.bottomY + rm.bSubVal < ch)) {
                logger.error("Responsive layout invariant failed for " + cw + "x" + ch);
                return false;
            }
            // Reduced ClimbPro / banner height must switch cleanly to compact layout (zero overlap)
            rm.applyCanvasLayout(cw, cfg[9]);
            if (!rm.isCompact) {
                logger.error("Expected reduced banner height " + cw + "x" + cfg[9] + " to enter compact mode");
                return false;
            }
        }
        // Real Edge 550/850 5/6-field banner (420x60) must disable top compact bar so power never clips
        rm.hPower = 117; rm.hPower4 = 87; rm.hSpeed = 76; rm.hBio = 57; rm.hGrade = 42;
        rm.hZoneBadge = 32; rm.bSubVal = 24; rm.hLbl = 25;
        rm.applyCanvasLayout(420, 60);
        if (!rm.isCompact || rm.compactHasBar) {
            logger.error("Expected Edge 550/850 420x60 banner to enter compact mode with compactHasBar=false");
            return false;
        }
        logger.debug("Multi-Edge 4-tier real-font responsive layout, ClimbPro & 420x60 banner checks passed");
        return true;
    }
}
