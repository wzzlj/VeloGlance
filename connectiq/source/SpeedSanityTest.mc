// [INPUT]: 依赖 Toybox.Application.Properties/Application.Storage/Lang/Math/Test/UserProfile 与七大引擎、TelemetrySession、VeloGlanceSettingsMenu、LayoutMetrics、VectorIcons、TelemetryBands
// [OUTPUT]: 导出 SpeedSanityTest 模块，提供 16 项 VM 核心算法、佳明原生 FTP/自定义功率区、6 区时间累计、顶栏拆分、v2.5.1 迁移/三语同步、64 色不变量与单位换算单元测试
// [POS]: connectiq/source 的核心引擎回归测试集，与 SessionSanityTest、PowerBalanceTest 共同构成自动化质量门禁
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;
import Toybox.UserProfile;

// Regression tests run inside the official Garmin Edge 540 Simulator VM (monkeyc -t / monkeydo -t)
module SpeedSanityTest {
    (:test)
    function testHrZonesSanityAndMonotonicGuard(logger as Test.Logger) as Boolean {
        var zGen = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
        if (zGen == null || zGen.size() < 6) {
            logger.error("Expected generic HR zones from simulator");
            return false;
        }
        for (var i = 0; i < 5; i += 1) {
            if (zGen[i] >= zGen[i + 1]) {
                logger.error("Expected strictly monotonic generic HR zones");
                return false;
            }
        }
        logger.debug("HR zones monotonic guard passed: zGen=" + zGen);
        return true;
    }

    (:test)
    function testLapEngineRejectsStartupSpeedSpike(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(50, 10.0, 500.0, null, 200, null, 0, true);
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected seed tick to leave lapAvgSpeedKmh null");
            return false;
        }
        lap.update(1050, 100.0, 500.0, 500.0, 200, null, 0, true); // 90m/s & 500m/s spike -> rejected
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected spike to be rejected, got: " + (lap.lapAvgSpeedKmh as Float).toString());
            return false;
        }
        // Lap 1 aligns with nativeAvgSpeed=9.5 m/s (34.2 km/h) & nativeAvgPower=215W
        lap.update(2050, 110.0, 10.0, 9.5, 220, 215, 2, true);
        if (lap.lapAvgPower != 215 || lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 34.2).abs() > 0.1) {
            logger.error("Expected Lap 1 nativeAvgPower=215 & nativeAvgSpeed=34.2 km/h");
            return false;
        }
        logger.debug("LapEngine spike guard & Lap 1 native alignment passed");
        return true;
    }

    (:test)
    function testLapResetWithFreshAndNullBoundary(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(1000, 100.0, 10.0, 10.0, 250, 250, 10, true);
        lap.update(2000, 110.0, 10.0, 10.0, 250, 250, 15, true);
        // Sub-second lap mark with exact fresh boundary -> switches to Lap 2+ local speed & power
        lap.markLapPending(2500);
        if (lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null || lap.lapTimeSec != 0 || lap.lapAscentM != 0) {
            logger.error("Expected markLapPending() to reset lap metrics");
            return false;
        }
        lap.update(2500, 115.0, 10.0, 5.0, 180, 240, 18, true);
        lap.update(3000, 120.0, 10.0, 5.0, 180, 240, 23, true); // Lap 2 ignores ride nativeAvgSpeed=5 & nativeAvgPower=240
        if (lap.lapAvgPower != 180 || lap.lapAscentM != 5 ||
            lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2 ||
            lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.005).abs() > 0.001) {
            logger.error("Expected sub-second lap boundary 36km/h, 5m ascent & 180W");
            return false;
        }
        // Lap mark with null ascent/distance must NOT copy stale pre-lap values
        lap.markLapPending(4000);
        lap.update(4000, null, 10.0, 10.0, 200, 220, null, true);
        if (lap.lapAscentM != null || lap.lapDistanceKm != null) {
            logger.error("Expected null lap boundary fields to stay null until first post-lap tick");
            return false;
        }
        lap.update(5000, 130.0, 10.0, 10.0, 200, 220, 30, true);
        if (lap.lapAscentM != 0) {
            logger.error("Expected first valid post-lap tick to seed lapAscentM=0, got: " + lap.lapAscentM);
            return false;
        }
        lap.update(6000, 140.0, 10.0, 10.0, 200, 220, 34, true);
        if (lap.lapAscentM != 4) {
            logger.error("Expected lapAscentM=4 after +4m climb, got: " + lap.lapAscentM);
            return false;
        }
        // Auto Pause + 1s timer snap-back (6000 -> 5000): lapTime tracks live timer & snap-back does not double-count 500W
        lap.update(6000, 140.0, 0.0, 10.0, 0, 220, 34, false);
        lap.update(5000, 140.0, 0.0, 10.0, 500, 220, 34, true);
        if (lap.lapTimeSec != 1 || lap.lapAvgPower != 200) {
            logger.error("Expected snap-back lapTimeSec=1 & power preserved at 200, got t=" + lap.lapTimeSec + " p=" + lap.lapAvgPower);
            return false;
        }
        // Resume past high-water mark (7000ms): filtered segment lapAvgSpeedKmh holds true 36.0 km/h across pause
        lap.update(7000, 150.0, 10.0, 10.0, 200, 220, 34, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected pause-resilient filtered lapAvgSpeedKmh ~36.0, got: " + lap.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("Lap fresh, null boundary, snap-back & pause-resilient avg passed");
        return true;
    }

    (:test)
    function testPowerTimeBucketsRollbackAndFtpRefresh(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(250, 3);
        pe.update(0, 1000, true);
        if (pe.displayPower != 0 || pe.currentZone != 0) {
            logger.error("Expected valid 0W to display 0 with zone 0");
            return false;
        }
        pe.update(null, 1000, true);
        if (pe.displayPower != null) {
            logger.error("Expected same-tick null sensor to clear displayPower");
            return false;
        }
        pe.resetAll();
        for (var t = 1; t <= 16; t += 1) {
            pe.update(310, t * 2000, true); // 310 / 250 = 1.24 -> Z6
        }
        if (pe.normalizedPower != 310 || pe.currentZone != 6) {
            logger.error("Expected 2s-bucketed NP=310 & Z6, got NP=" + pe.normalizedPower + " Z=" + pe.currentZone);
            return false;
        }
        pe.update(180, 32000, false);
        if (pe.displayPower != 180 || pe.npStale) {
            logger.error("Expected pause to keep live displayPower=180 and freeze NP");
            return false;
        }
        // <=10s snap-back updates live displayPower/zone while preserving NP=310
        pe.update(360, 30000, true);
        if (pe.normalizedPower != 310 || pe.displayPower != 360 || pe.currentZone != 6) {
            logger.error("Expected <=10s snap-back to update live power=360/Z6 while preserving NP=310");
            return false;
        }
        pe.update(400, 33000, true);
        if (pe.npStale || pe.normalizedPower == null || (pe.normalizedPower as Number) <= 310) {
            logger.error("Expected NP to immediately reflect post-pause 400W");
            return false;
        }
        pe.setConfig(400, 3);
        if (pe.currentZone != 4) {
            logger.error("Expected immediate zone refresh to Z4 (400/400), got: " + pe.currentZone);
            return false;
        }
        pe.update(260, 2000, true);
        if (pe.displayPower != 260 || pe.normalizedPower != null) {
            logger.error("Expected rollback to clear old NP and show fresh 260W");
            return false;
        }
        pe.setConfig(250, 1);
        if (!pe.windowLabel.equals("1s") || pe.displayPower != 260) {
            logger.error("Expected hot window switch to '1s' to stay warm at 260W, got: " + pe.displayPower);
            return false;
        }
        logger.debug("Power time-bucket, snap-back live display, rollback & FTP refresh passed");
        return true;
    }

    (:test)
    function testWPrimeDifferentialPauseRecoveryAndRollback(logger as Test.Logger) as Boolean {
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false);
        }
        if (!wp.isEnabled || wp.percent != 50) {
            logger.error("Expected enabled & 50% after 50s at CP+100W, got: " + wp.percent);
            return false;
        }
        // Riding at P == CP for 60s MUST NOT recover W'
        for (var s = 52; s <= 112; s += 1) {
            wp.update(200, s * 1000, s * 1000, true, false);
        }
        if (wp.percent != 50) {
            logger.error("Expected W' to hold strictly at 50% when P==CP, got: " + wp.percent);
            return false;
        }
        // Long manual cafe rest (10 min single sleep step = 600000ms) MUST recover W' cleanly to ~100%
        wp.update(0, 112000, 112000, false, true);
        wp.update(0, 112000, 712000, false, true);
        if (wp.percent == null || (wp.percent as Number) < 99) {
            logger.error("Expected 10-min sleep pause step to recover W' to ~100%, got: " + wp.percent);
            return false;
        }
        // First active resume second with 1200W sprint (-1000J = -10%) MUST NOT be skipped
        wp.update(1200, 113000, 713000, true, false);
        if (wp.percent == null || (wp.percent as Number) > 92) {
            logger.error("Expected first post-pause sprint second to deplete W' to ~90%, got: " + wp.percent);
            return false;
        }
        // Disable W' then re-enable
        wp.setConfig(null, null);
        if (wp.isEnabled || wp.percent != null) {
            logger.error("Expected disabled W' to set isEnabled=false & percent=null");
            return false;
        }
        wp.setConfig(200, 20000);
        if (!wp.isEnabled || wp.percent != 100) {
            logger.error("Expected re-enabled W' to start at 100%");
            return false;
        }
        // Real >10s rollback restores 100%
        wp.update(400, 120000, 720000, true, false);
        wp.update(400, 125000, 725000, true, false);
        wp.update(400, 10000, 10000, true, false);
        if (wp.percent != 100) {
            logger.error("Expected time rollback to reset W' to 100%, got: " + wp.percent);
            return false;
        }
        logger.debug("WPrime differential, 10-min pause recovery, resume sprint & rollback passed");
        return true;
    }

    (:test)
    function testGradeFast25mWindowJitterPauseAndJumpGuard(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        // Faster 25m window: climbing 30m at 1.0 m/s (3.6 km/h, 15% wall) already produces ~15% grade
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 32; s += 1) {
            dist += 1.0;
            alt += 0.15;
            ge.update(alt, dist, 1.0, s * 1000, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 15.0).abs() > 1.0) {
            logger.error("Expected ~15% grade within 32m on faster 25m window, got: " + ge.gradePercent);
            return false;
        }
        // Single 1s null altitude blip & tiny -0.2m GPS jitter MUST NOT wipe grade
        ge.update(null, dist, 1.0, 33000, true);
        ge.update(alt, dist - 0.2, 1.0, 34000, true);
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 15.0).abs() > 1.0) {
            logger.error("Expected brief 1s null/jitter not to blank grade");
            return false;
        }
        // Auto Pause (!isRecording) MUST clear buffer
        ge.update(alt, dist, 0.0, 34000, false);
        ge.update(alt + 0.15, dist + 2.0, 2.0, 35000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected Auto Pause to reset grade buffer until 25m post-resume");
            return false;
        }
        // Barometer calibration jump (+20m in 1s) must reset and clear stale grade
        for (var s2 = 36; s2 <= 55; s2 += 1) {
            dist += 2.0;
            alt += 0.2;
            ge.update(alt, dist, 2.0, s2 * 1000, true);
        }
        ge.update(alt + 20.0, dist + 2.0, 2.0, 56000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected barometer jump to reset stale grade");
            return false;
        }
        logger.debug("GradeEngine 25m window, jitter tolerance, pause & jump guard passed");
        return true;
    }

    (:test)
    function testCheckpointPersistenceAndNpStale(logger as Test.Logger) as Boolean {
        // 1. Round-trip NP, W', and Lap state through Toybox.Application.Storage
        var pe = new PowerEngine(250, 3);
        for (var t = 1; t <= 31; t += 1) {
            pe.update(250, t * 1000, true);
        }
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 26; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false); // -2500J = 75%
        }
        var lap = new LapEngine();
        lap.markLapPending(10000);
        lap.update(10000, 500.0, 10.0, 10.0, 240, 200, 20, true);
        lap.update(20000, 600.0, 10.0, 10.0, 240, 200, 25, true);

        var npArr = pe.exportNpState();
        var wpArr = wp.exportState();
        var lpArr = lap.exportState();
        var ckpt = {
            "np4" => npArr[0], "npc" => npArr[1], "npv" => npArr[2], "npt" => npArr[3],
            "wb" => wpArr[0], "wt" => wpArr[1],
            "lt" => lpArr[0], "ld" => lpArr[1], "la" => lpArr[2],
            "lps" => lpArr[3], "lpt" => lpArr[4], "l1" => lpArr[5], "ll" => lpArr[6],
            "lvd" => lpArr[7], "lvt" => lpArr[8], "lpa" => lpArr[9]
        };
        Storage.setValue("vg_test_ckpt", ckpt as Storage.ValueType);
        var loaded = Storage.getValue("vg_test_ckpt") as Dictionary;
        Storage.deleteValue("vg_test_ckpt");

        var peRestored = new PowerEngine(250, 3);
        peRestored.restoreNpState(loaded.get("np4") as Double?, loaded.get("npc") as Number?, loaded.get("npv") as Number?, loaded.get("npt") as Number?, null);
        var wpRestored = new WPrimeEngine(200, 10000);
        wpRestored.restoreState(loaded.get("wb") as Float?, loaded.get("wt") as Number?, null, null);
        var lapRestored = new LapEngine();
        lapRestored.restoreState(
            loaded.get("lt") as Number?, loaded.get("ld") as Float?, loaded.get("la") as Number?,
            loaded.get("lps") as Double?, loaded.get("lpt") as Double?, loaded.get("l1") as Boolean?, loaded.get("ll") as Number?,
            loaded.get("lvd") as Double?, loaded.get("lvt") as Double?, loaded.get("lpa") as Boolean?
        );
        lapRestored.update(30000, 700.0, 10.0, 10.0, 240, 200, 32, true);

        if (peRestored.normalizedPower != 250 || !peRestored.npStale || wpRestored.percent != 75 ||
            lapRestored.lapTimeSec != 20 || lapRestored.lapAscentM != 12) {
            logger.error("Expected Storage checkpoint round-trip NP=250 (npStale), W'=75%, lapTime=20s, lapAscent=12m");
            return false;
        }

        // 2. Brief 1s ANT+ blip preserves 30s buffer; >5s disconnect sets npStale=true
        pe.update(null, 32000, true);
        if (pe.npStale) {
            logger.error("Expected 1s ANT+ blip to preserve 30s buffer without marking npStale");
            return false;
        }
        for (var d = 33; d <= 38; d += 1) {
            pe.update(null, d * 1000, true);
        }
        if (!pe.npStale) {
            logger.error("Expected npStale=true after >5s power disconnect");
            return false;
        }
        for (var t2 = 39; t2 <= 69; t2 += 1) {
            pe.update(250, t2 * 1000, true);
        }
        if (pe.npStale) {
            logger.error("Expected npStale=false after 30 valid recovery samples");
            return false;
        }
        // 3. Same-second jitter must not double-count into 30s NP
        var pe2 = new PowerEngine(250, 3);
        for (var j = 1; j <= 28; j += 1) {
            pe2.update(200, j * 1000, true);
        }
        pe2.update(200, 29520, true);
        pe2.update(200, 29990, true);
        if (pe2.normalizedPower != null) {
            logger.error("Expected same-second jitter not to double-count into 30s NP prematurely");
            return false;
        }
        pe2.update(200, 30000, true);
        if (pe2.normalizedPower != 200) {
            logger.error("Expected NP=200 on exact 30th integer second");
            return false;
        }
        logger.debug("Storage checkpoint round-trip, brief blip, npStale & jitter bucket tests passed");
        return true;
    }

    (:test)
    function testExtremeGlancePaletteFontsAndLap1State(logger as Test.Logger) as Boolean {
        // 1. Verify pure 64-color MIP grid invariant across Day & Night palettes (inlined to keep helpers out of Release PRG)
        if (LayoutMetrics.DAY_BG != 0xFFFFFF || LayoutMetrics.DAY_FG != 0x000000 ||
            LayoutMetrics.DAY_BAR_BG != 0x000000 || LayoutMetrics.W4_BG != 0xFF0000 ||
            LayoutMetrics.HR_Z5_BG != 0xFF0000 || LayoutMetrics.W4_BG == LayoutMetrics.DAY_ZONE_COLORS[5]) {
            logger.error("Expected pure 64-color MIP Day substrate, black bezel bar & distinct vivid red alerts");
            return false;
        }
        if (LayoutMetrics.DAY_ZONE_COLORS.size() != 7 || LayoutMetrics.NIGHT_ZONE_COLORS.size() != 7 ||
            LayoutMetrics.HR_ZONE_COLORS.size() != 5 || LayoutMetrics.NIGHT_HR_ZONE_COLORS.size() != 5) {
            logger.error("Expected 7-segment Power & 5-segment HR Day/Night zone palettes");
            return false;
        }
        for (var i = 0; i < 7; i += 1) {
            var dc = LayoutMetrics.DAY_ZONE_COLORS[i];
            var nc = LayoutMetrics.NIGHT_ZONE_COLORS[i];
            if ((((dc >> 16) & 0xFF) % 0x55) != 0 || (((dc >> 8) & 0xFF) % 0x55) != 0 || ((dc & 0xFF) % 0x55) != 0 ||
                (((nc >> 16) & 0xFF) % 0x55) != 0 || (((nc >> 8) & 0xFF) % 0x55) != 0 || ((nc & 0xFF) % 0x55) != 0) {
                logger.error("Power zone color off 64-color MIP grid at index " + i);
                return false;
            }
        }
        for (var j = 0; j < 5; j += 1) {
            var hd = LayoutMetrics.HR_ZONE_COLORS[j];
            var hn = LayoutMetrics.NIGHT_HR_ZONE_COLORS[j];
            if ((((hd >> 16) & 0xFF) % 0x55) != 0 || (((hd >> 8) & 0xFF) % 0x55) != 0 || ((hd & 0xFF) % 0x55) != 0 ||
                (((hn >> 16) & 0xFF) % 0x55) != 0 || (((hn >> 8) & 0xFF) % 0x55) != 0 || ((hn & 0xFF) % 0x55) != 0) {
                logger.error("HR zone color off 64-color MIP grid at index " + j);
                return false;
            }
        }
        var sc = [LayoutMetrics.DAY_SPD_BAR_BASE, LayoutMetrics.NIGHT_SPD_BAR_BASE, LayoutMetrics.DAY_GRADE_MOD, LayoutMetrics.DAY_GRADE_EXTR];
        for (var k = 0; k < sc.size(); k += 1) {
            var cv = sc[k];
            if ((((cv >> 16) & 0xFF) % 0x55) != 0 || (((cv >> 8) & 0xFF) % 0x55) != 0 || ((cv & 0xFF) % 0x55) != 0) {
                logger.error("Speed/grade color off 64-color MIP grid at " + k);
                return false;
            }
        }
        if (LayoutMetrics.DAY_ZONE_COLORS[2] != 0x00AA00 || LayoutMetrics.HR_ZONE_COLORS[2] != 0x00AA00 ||
            LayoutMetrics.DAY_GRADE_MOD != 0x00AA00) {
            logger.error("Expected vivid 64-color MIP Z3 emerald green 0x00AA00 and valid speed/grade colors");
            return false;
        }
        // 2. Verify Lap 1 vs Lap 2+ flag drives Lap 1 native alignment cleanly
        var lap = new LapEngine();
        if (!lap.isLap1()) {
            logger.error("Expected fresh LapEngine to report isLap1()=true");
            return false;
        }
        lap.markLapPending(10000);
        if (lap.isLap1()) {
            logger.error("Expected marked lap to report isLap1()=false");
            return false;
        }
        lap.resetAll();
        if (!lap.isLap1()) {
            logger.error("Expected resetAll() to restore isLap1()=true");
            return false;
        }
        logger.debug("Pure 64-color MIP invariant & Lap 1 state guard passed");
        return true;
    }

    (:test)
    function testPower3sExpiryHysteresis30sAnd10sWindows(logger as Test.Logger) as Boolean {
        // 1. Time-bounded 3s rolling average & >3.5s stale sample expiry
        var pe = new PowerEngine(250, 3);
        pe.update(100, 1000, true);
        pe.update(200, 2000, true);
        pe.update(300, 3000, true);
        if (pe.displayPower != 200) {
            logger.error("Expected 3s rolling average = 200W, got: " + pe.displayPower);
            return false;
        }
        // 4s jump (<=5s brief gap) expires all samples older than 3500ms
        pe.update(400, 7000, true);
        if (pe.displayPower != 400) {
            logger.error("Expected >3.5s expired 3s samples to yield 400W, got: " + pe.displayPower);
            return false;
        }

        // 2. Z1-Z7 +/-2% FTP hysteresis (FTP=250 -> Z2/Z3 bound=187.5W, +2%=192.5W, -2%=182.5W)
        pe.setConfig(250, 1);
        pe.update(175, 8000, true);  // 0.70 -> Z2
        if (pe.currentZone != 2) {
            logger.error("Expected Z2 at 175W/250W, got: " + pe.currentZone);
            return false;
        }
        pe.update(190, 9000, true);  // 0.76 -> inside +2% hysteresis band, must hold Z2
        if (pe.currentZone != 2) {
            logger.error("Expected upward hysteresis hold at Z2 (190W), got: " + pe.currentZone);
            return false;
        }
        pe.update(195, 10000, true); // 0.78 -> clears +2% band, advances to Z3
        if (pe.currentZone != 3) {
            logger.error("Expected transition to Z3 at 195W, got: " + pe.currentZone);
            return false;
        }
        pe.update(185, 11000, true); // 0.74 -> inside -2% hysteresis band, must hold Z3
        if (pe.currentZone != 3) {
            logger.error("Expected downward hysteresis hold at Z3 (185W), got: " + pe.currentZone);
            return false;
        }
        pe.update(180, 12000, true); // 0.72 -> clears -2% band, drops to Z2
        if (pe.currentZone != 2) {
            logger.error("Expected transition back to Z2 at 180W, got: " + pe.currentZone);
            return false;
        }

        // 3. D5 power30s rolling mean + 10s and 30s window modes (reusing _buf30)
        var pe30 = new PowerEngine(250, 10);
        if (!pe30.windowLabel.equals("10s")) {
            logger.error("Expected windowLabel='10s', got: " + pe30.windowLabel);
            return false;
        }
        for (var s = 1; s <= 20; s += 1) {
            pe30.update(200, s * 1000, true);
        }
        for (var s2 = 21; s2 <= 30; s2 += 1) {
            pe30.update(320, s2 * 1000, true);
        }
        // Last 10s = 320W; full 30s = (20*200 + 10*320)/30 = 240W
        if (pe30.displayPower != 320 || pe30.power30s != 240) {
            logger.error("Expected 10s display=320W & power30s=240W, got disp=" + pe30.displayPower + " p30=" + pe30.power30s);
            return false;
        }
        pe30.setConfig(250, 30);
        if (!pe30.windowLabel.equals("30s")) {
            logger.error("Expected windowLabel='30s', got: " + pe30.windowLabel);
            return false;
        }
        pe30.update(200, 31000, true); // Replaces oldest 200W with 200W -> power30s stays 240W
        if (pe30.displayPower != 240 || pe30.power30s != 240) {
            logger.error("Expected 30s window displayPower=240W, got: " + pe30.displayPower);
            return false;
        }
        logger.debug("PowerEngine 3s expiry, hysteresis, 10s/30s windows & power30s passed");
        return true;
    }

    (:test)
    function testWPrimeW4HysteresisActiveRecoveryAndOfflineCap(logger as Test.Logger) as Boolean {
        var wp = new WPrimeEngine(200, 10000);
        // Deplete to exactly 20% (1s seed + 80s at CP+100W = -8000J -> 2000J)
        for (var s = 1; s <= 81; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false);
        }
        if (wp.percent != 20 || !wp.isLowReserve) {
            logger.error("Expected W4 low-reserve alert ON at 20%, got pct=" + wp.percent + " low=" + wp.isLowReserve);
            return false;
        }
        // Active P < CP recovery (0W): 1s -> ~22% (must hold W4 ON in 21..24% hysteresis band)
        wp.update(0, 82000, 82000, true, false);
        if (wp.percent == null || (wp.percent as Number) <= 20 || (wp.percent as Number) >= 25 || !wp.isLowReserve) {
            logger.error("Expected active P<CP recovery to 21..24% holding W4 ON, got pct=" + wp.percent + " low=" + wp.isLowReserve);
            return false;
        }
        // Continue active 0W recovery until >= 25% -> W4 MUST release
        for (var r = 83; r <= 86; r += 1) {
            wp.update(0, r * 1000, r * 1000, true, false);
        }
        if (wp.percent == null || (wp.percent as Number) < 25 || wp.isLowReserve) {
            logger.error("Expected W4 release once >=25%, got pct=" + wp.percent + " low=" + wp.isLowReserve);
            return false;
        }

        // Deplete hard to 0% floor (20s at 1000W = -16000J)
        for (var sp = 87; sp <= 106; sp += 1) {
            wp.update(1000, sp * 1000, sp * 1000, true, false);
        }
        if (wp.percent != 0 || !wp.isLowReserve) {
            logger.error("Expected 0% floor clamping with W4 ON, got pct=" + wp.percent);
            return false;
        }

        // Pause cap: bogus >24h jump rejected (stays 0%), valid 2h rest capped to 1h integration (recovers to 100%)
        wp.update(0, 106000, 106000, false, true);
        wp.update(0, 106000, 90106000, false, true); // +25h -> rejected
        if (wp.percent != 0) {
            logger.error("Expected >24h bogus pause jump to be rejected, got pct=" + wp.percent);
            return false;
        }
        wp.update(0, 106000, 97306000, false, true); // +2h -> capped to 1h -> ~100%
        if (wp.percent == null || (wp.percent as Number) < 99 || wp.isLowReserve) {
            logger.error("Expected 2h pause (1h cap) to recover to ~100% and clear W4, got pct=" + wp.percent);
            return false;
        }

        // Offline recovery helper: reject >24h, credit 50s at 0W from 50% -> ~82%
        wp.reset();
        for (var k = 1; k <= 51; k += 1) {
            wp.update(300, k * 1000, k * 1000, true, false);
        }
        wp.applyOfflineRecovery(90000000); // >24h -> ignored
        if (wp.percent != 50) {
            logger.error("Expected >24h applyOfflineRecovery to be ignored, got pct=" + wp.percent);
            return false;
        }
        wp.applyOfflineRecovery(50000); // 50s -> 10000 - 5000*exp(-1) ~= 8161J (82%)
        if (wp.percent == null || (wp.percent as Number) < 80 || (wp.percent as Number) > 84) {
            logger.error("Expected 50s offline recovery from 50% -> ~82%, got pct=" + wp.percent);
            return false;
        }
        logger.debug("WPrime W4 hysteresis, active recovery, 0% floor, pause cap & offline recovery passed");
        return true;
    }

    (:test)
    function testImperialMetricConversionsAndFormatting(logger as Test.Logger) as Boolean {
        var mph = TelemetryBands.toDisplaySpeed(36.0, true);
        var mi = TelemetryBands.toDisplayDist(100.0, true);
        var ft = TelemetryBands.toDisplayElev(1000, true);
        if (mph == null || ((mph as Float) - 22.369).abs() > 0.05 ||
            mi == null || ((mi as Float) - 62.137).abs() > 0.05 ||
            ft != 3281) {
            logger.error("Unexpected Statute conversion: mph=" + mph + " mi=" + mi + " ft=" + ft);
            return false;
        }
        if (TelemetryBands.toDisplaySpeed(null, true) != null ||
            TelemetryBands.toDisplayDist(null, true) != null ||
            TelemetryBands.toDisplayElev(null, true) != null) {
            logger.error("Expected null unit conversions to remain null");
            return false;
        }
        if (!TelemetryBands.formatSpeed(null).equals("--.-") ||
            !TelemetryBands.formatSpeed(34.24).equals("34.2") ||
            !TelemetryBands.formatSpeed(99.95).equals("100") ||
            !TelemetryBands.formatDuration(-5, false).equals("0:00") ||
            !TelemetryBands.formatDuration(3661, true).equals("1:01:01") ||
            !TelemetryBands.formatDuration(65, false).equals("1:05")) {
            logger.error("Unexpected TelemetryBands formatting boundary output");
            return false;
        }
        logger.debug("Imperial/Metric unit conversion & formatting boundary tests passed");
        return true;
    }

    (:test)
    function testGradeWedgeColor7TierBoundaries(logger as Test.Logger) as Boolean {
        if (VectorIcons.getGradeWedgeColor(-1.0, false) != LayoutMetrics.DAY_GRADE_DOWN ||
            VectorIcons.getGradeWedgeColor(-0.9, false) != LayoutMetrics.DAY_GRADE_FLAT ||
            VectorIcons.getGradeWedgeColor(0.9, false) != LayoutMetrics.DAY_GRADE_FLAT ||
            VectorIcons.getGradeWedgeColor(1.0, false) != LayoutMetrics.DAY_GRADE_MILD ||
            VectorIcons.getGradeWedgeColor(3.0, false) != LayoutMetrics.DAY_GRADE_MOD ||
            VectorIcons.getGradeWedgeColor(6.0, false) != LayoutMetrics.DAY_GRADE_STEEP ||
            VectorIcons.getGradeWedgeColor(9.0, false) != LayoutMetrics.DAY_GRADE_HARD ||
            VectorIcons.getGradeWedgeColor(12.0, false) != LayoutMetrics.DAY_GRADE_EXTR) {
            logger.error("Unexpected Day 7-tier grade wedge color boundary");
            return false;
        }
        if (VectorIcons.getGradeWedgeColor(-1.0, true) != LayoutMetrics.NIGHT_GRADE_DOWN ||
            VectorIcons.getGradeWedgeColor(0.0, true) != LayoutMetrics.NIGHT_GRADE_FLAT ||
            VectorIcons.getGradeWedgeColor(1.0, true) != LayoutMetrics.NIGHT_GRADE_MILD ||
            VectorIcons.getGradeWedgeColor(3.0, true) != LayoutMetrics.NIGHT_GRADE_MOD ||
            VectorIcons.getGradeWedgeColor(6.0, true) != LayoutMetrics.NIGHT_GRADE_STEEP ||
            VectorIcons.getGradeWedgeColor(9.0, true) != LayoutMetrics.NIGHT_GRADE_HARD ||
            VectorIcons.getGradeWedgeColor(12.0, true) != LayoutMetrics.NIGHT_GRADE_EXTR) {
            logger.error("Unexpected Night 7-tier grade wedge color boundary");
            return false;
        }
        logger.debug("Grade wedge 7-tier Day & Night boundary colors passed");
        return true;
    }

    (:test)
    function testGarminCustomPowerZonesFallbackAnd6SlotTimeAccumulation(logger as Test.Logger) as Boolean {
        // 1. Default Coggan 7-zone fallback at FTP=250W (55/75/90/105/120/150%):
        // Z1<=137.5W, Z2<=187.5W, Z3<=225W, Z4<=262.5W, Z5<=300W, Z6<=375W, Z7>375W
        var pe = new PowerEngine(250, 1);
        pe.update(135, 1000, true); // Z1 (54% <= 55%) -> slot 0 = 1s
        if (pe.currentZone != 1 || pe.zoneSec[0] != 1) {
            logger.error("Expected 135W/250W in Coggan Z1, got Z=" + pe.currentZone);
            return false;
        }
        pe.update(160, 2000, true); // Z2 (64% > 57% hyst) -> slot 1 = 1s
        pe.update(298, 3000, true); // Z5 (119.2% <= 120%) -> slot 4 = 1s
        if (pe.currentZone != 5 || pe.zoneSec[4] != 1) {
            logger.error("Expected 298W/250W in Coggan Z5, got Z=" + pe.currentZone);
            return false;
        }
        pe.update(310, 4000, true); // Z6 (124% > 122% hyst) -> slot 5 = 1s
        pe.update(400, 5000, true); // Z7 (160% > 152% hyst) -> hero Z7, merges into slot 5 = 2s
        if (pe.currentZone != 7 || pe.zoneSec[5] != 2) {
            logger.error("Expected Z7 hero badge & Z6+Z7 merged slot 5 = 2s, got Z=" + pe.currentZone + " s5=" + pe.zoneSec[5]);
            return false;
        }
        // 0W coasting, Auto Pause, null dropout & <=10s snap-back must NOT inflate zoneSec
        pe.update(0, 6000, true);
        pe.update(300, 6000, false);
        pe.update(null, 7000, true);
        pe.update(300, 5000, true);
        if (pe.zoneSec[0] != 1 || pe.zoneSec[1] != 1 || pe.zoneSec[4] != 1 || pe.zoneSec[5] != 2) {
            logger.error("Expected 0W/pause/null/snap-back never to inflate zoneSec");
            return false;
        }
        // 2. Custom Garmin 8-element power zones [minZ1, maxZ1..maxZ6, maxZ7] override Coggan ratios
        var custom7 = [0, 110, 150, 180, 210, 240, 300, 4000] as Array<Number>;
        if (!pe.setCustomPowerZones(custom7) || !pe.usingNativeZones || !pe.zoneSummaryStr.equals("110/150/180/210/240/300W")) {
            logger.error("Expected valid Garmin 8-elem custom zones to install cleanly, got: " + pe.zoneSummaryStr);
            return false;
        }
        pe.update(120, 8000, true); // 120W > 110W -> Z2 under custom zones (would be Z1 under Coggan 250W!)
        if (pe.currentZone != 2) {
            logger.error("Expected 120W to map to Z2 under custom [0,110,150,...], got Z=" + pe.currentZone);
            return false;
        }
        // 3. Corrupt / non-monotonic / short arrays rejected cleanly -> reverts to Coggan fallback
        if (pe.setCustomPowerZones([0, 200, 180, 220, 250, 300, 350, 4000]) ||
            pe.setCustomPowerZones([0, 100, 150]) ||
            pe.usingNativeZones) {
            logger.error("Expected corrupt custom power zones to be rejected and revert usingNativeZones=false");
            return false;
        }
        // 4. 5-zone custom array (trailing 4000W caps) accepted cleanly
        if (!pe.setCustomPowerZones([0, 130, 160, 180, 200, 230, 4000, 4000]) || !pe.usingNativeZones) {
            logger.error("Expected 5-zone custom power array with 4000W top caps to be accepted");
            return false;
        }
        // 5. Export & restore validation (reject corrupt arrays, accept valid 6-elem)
        var exported = pe.exportZoneSec();
        var pe2 = new PowerEngine(250, 1);
        if (pe2.restoreZoneSec("bad") || pe2.restoreZoneSec([1, 2, 3]) || pe2.restoreZoneSec([1, -1, 0, 0, 0, 0])) {
            logger.error("Expected corrupt zoneSec arrays to be rejected");
            return false;
        }
        if (!pe2.restoreZoneSec(exported) || pe2.zoneSec[5] != 2 || pe2.zoneSec[0] != 1) {
            logger.error("Expected valid zoneSec round-trip restore");
            return false;
        }
        logger.debug("Garmin native custom power zones, Coggan fallback, 6-slot merge & restore passed");
        return true;
    }

    (:test)
    function testGarminNativeFtpZonesAndSettingsMenuHelpers(logger as Test.Logger) as Boolean {
        var session = new TelemetrySession();
        // On CIQ 6.0 Edge 540/1040/550/1050 Simulators, UserProfile.getFunctionalThresholdPower & getPowerZones exist
        if (session.activeFtp < 50 || session.activeFtp > 600 ||
            !session.ftpIsNative || !session.powerZonesNative ||
            session.ftpDisplayStr.find("Garmin") == null ||
            session.powerZonesDisplayStr.find("Garmin") == null) {
            logger.error("Expected Garmin native FTP & power zones active in CIQ 6.0 VM, got ftp=" +
                session.ftpDisplayStr + " zones=" + session.powerZonesDisplayStr);
            return false;
        }
        var prof = VeloGlanceSettingsMenu.readNativeProfileStrings();
        if (prof.size() != 3 || prof[0].find("W") == null || prof[1].find("W") == null || prof[2].length() == 0) {
            logger.error("Expected readNativeProfileStrings() to return live FTP, power zone & weight summaries");
            return false;
        }
        if (VeloGlanceSettingsMenu.nextWindow(3) != 1 ||
            VeloGlanceSettingsMenu.nextWindow(1) != 10 ||
            VeloGlanceSettingsMenu.nextWindow(10) != 30 ||
            VeloGlanceSettingsMenu.nextWindow(30) != 3 ||
            VeloGlanceSettingsMenu.nextCp(250) != 260) {
            logger.error("Unexpected VeloGlanceSettingsMenu stepper behavior");
            return false;
        }
        logger.debug("Garmin native FTP/power zones VM probe & SettingsMenu helpers passed: " + prof[0] + " / " + prof[1]);
        return true;
    }

    (:test)
    function testClock12h24hAmPmAndGarminLapHourSplit(logger as Test.Logger) as Boolean {
        // 1. 12h/24h clock + AM/PM formatting across midnight, noon, and evening
        if (!TelemetryBands.formatClockStr(0, 5, true).equals("00:05") ||
            !TelemetryBands.formatAmPmStr(0, true).equals("") ||
            !TelemetryBands.formatClockStr(0, 5, false).equals("12:05") ||
            !TelemetryBands.formatAmPmStr(0, false).equals("AM") ||
            !TelemetryBands.formatClockStr(12, 30, false).equals("12:30") ||
            !TelemetryBands.formatAmPmStr(12, false).equals("PM") ||
            !TelemetryBands.formatClockStr(18, 4, true).equals("18:04") ||
            !TelemetryBands.formatClockStr(18, 4, false).equals("6:04") ||
            !TelemetryBands.formatAmPmStr(18, false).equals("PM")) {
            logger.error("Unexpected 12h/24h clock or AM/PM formatting");
            return false;
        }
        // 2. Garmin-native Lap Timer superscript-hour split (<1h vs >=1h vs 12h+)
        if (!TelemetryBands.formatLapHourStr(3599).equals("") ||
            !TelemetryBands.formatLapMinSecStr(3599).equals("59:59") ||
            !TelemetryBands.formatLapHourStr(3605).equals("1") ||
            !TelemetryBands.formatLapMinSecStr(3605).equals("00:05") ||
            !TelemetryBands.formatLapHourStr(43452).equals("12") ||
            !TelemetryBands.formatLapMinSecStr(43452).equals("04:12") ||
            !TelemetryBands.formatLapHourStr(-10).equals("") ||
            !TelemetryBands.formatLapMinSecStr(-10).equals("0:00")) {
            logger.error("Unexpected Garmin-native Lap Timer hour/MM:SS split");
            return false;
        }
        logger.debug("12h/24h AM/PM & Garmin superscript-hour lap split tests passed");
        return true;
    }

    (:test)
    function testV251LegacyMigrationAndLocalizedSourceTags(logger as Test.Logger) as Boolean {
        var origVer = TelemetrySession.coerceNumberProp(Properties.getValue("settingsVersion"), 0);
        var origOld = TelemetrySession.coerceNumberProp(Properties.getValue("powerSubSlot"), -1);
        var origMid = TelemetrySession.resolveMetricProp("powerSubMid", MetricSlot.METRIC_LP);
        var ok = true;
        var err = "";

        // 1. v2.5.1 upgrade with powerSubSlot=1 (30s) -> migrates powerSubMid to METRIC_30S & commits settingsVersion=3
        Properties.setValue("settingsVersion", 0);
        Properties.setValue("powerSubSlot", 1);
        Properties.setValue("powerSubMid", MetricSlot.METRIC_LP);
        var s = new TelemetrySession();
        if (s.powerSubMid != MetricSlot.METRIC_30S || TelemetrySession.coerceNumberProp(Properties.getValue("settingsVersion"), 0) != 3) {
            ok = false; err = "Expected v2.5.1 powerSubSlot=1 to migrate powerSubMid=METRIC_30S & commit settingsVersion=3";
        }
        // 2. Fresh install (powerSubSlot=-1) -> preserves default LP & commits settingsVersion=3 cleanly
        if (ok) {
            Properties.setValue("settingsVersion", 0);
            Properties.setValue("powerSubSlot", -1);
            Properties.setValue("powerSubMid", MetricSlot.METRIC_LP);
            var sFresh = new TelemetrySession();
            if (sFresh.powerSubMid != MetricSlot.METRIC_LP || TelemetrySession.coerceNumberProp(Properties.getValue("settingsVersion"), 0) != 3) {
                ok = false; err = "Expected fresh install to keep METRIC_LP & commit settingsVersion=3";
            }
        }
        // 3. Localized source tags eliminate English overwrite on zhs/zht devices
        if (ok) {
            s.setSourceTags("佳明", "默认", "自动");
            if (s.ftpDisplayStr.find("佳明") == null && s.ftpDisplayStr.find("默认") == null) {
                ok = false; err = "Expected localized source tag in ftpDisplayStr, got: " + s.ftpDisplayStr;
            }
            if (ok && s.powerZonesDisplayStr.find("佳明") == null && s.powerZonesDisplayStr.find("自动") == null) {
                ok = false; err = "Expected localized source tag in powerZonesDisplayStr, got: " + s.powerZonesDisplayStr;
            }
        }
        Properties.setValue("settingsVersion", origVer);
        Properties.setValue("powerSubSlot", origOld);
        Properties.setValue("powerSubMid", origMid);
        s.setSourceTags("Garmin", "Default", "Auto");
        if (!ok) { logger.error(err); return false; }
        logger.debug("v2.5.1 legacy settings migration & localized source tags passed");
        return true;
    }
}
