// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Math/Test 与 PowerBalanceEngine、EnvironmentEngine、GradeEngine、PowerEngine、WPrimeEngine、LapEngine、TrendEngine、PowerDeckRenderer、VectorIcons、TelemetrySession、VeloGlanceSettingsMenu
// [OUTPUT]: 导出 PowerBalanceTest 模块，提供 16 项多槽位、气象、待机 6 色预览条、v2.6.6 四路终审回归与 15 项设置循环测试
// [POS]: connectiq/source 的多槽位、环境气象、波形缓冲与终审回归单元测试集，与 SpeedSanityTest、SessionSanityTest 共同构成 VM 质量门禁
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

module PowerBalanceTest {
    (:test)
    function testPowerBalance3sAverageGuardsAndStaleExpiry(logger as Test.Logger) as Boolean {
        var eng = new PowerBalanceEngine();

        // 1. Reject single-sided/unknown pedal indicator & out-of-range/sentinel values
        eng.recordSample(50, false, 1000);
        eng.recordSample(50, null, 2000);
        eng.recordSample(null, true, 3000);
        eng.recordSample(-1, true, 4000);
        eng.recordSample(101, true, 5000);
        eng.recordSample(255, true, 6000);
        if (eng.leftPct != null || eng.rightPct != null) {
            logger.error("Expected invalid/unknown-leg balance samples to remain null");
            return false;
        }

        // 2. 3-second sliding average with exact L + R == 100 & same-timestamp dedup
        eng.recordSample(50, true, 10000); // R=50 -> 50%-50%
        eng.recordSample(52, true, 11000); // avg(50,52) = 51 -> 49%-51%
        eng.recordSample(52, true, 11000); // duplicate ts overwrites slot -> still avg(50,52)=51
        if (eng.leftPct != 49 || eng.rightPct != 51) {
            logger.error("Expected 2-sample avg 49%-51%, got " + eng.leftPct + "%-" + eng.rightPct + "%");
            return false;
        }
        eng.recordSample(51, true, 12000); // avg(50,52,51) = 51 -> 49%-51%
        if (eng.leftPct != 49 || eng.rightPct != 51) {
            logger.error("Expected 3-sample avg 49%-51%, got " + eng.leftPct + "%-" + eng.rightPct + "%");
            return false;
        }
        eng.recordSample(48, true, 13000); // window [52,51,48] -> sum=151, (151+1)/3=50 -> 50%-50%
        if (eng.leftPct != 50 || eng.rightPct != 50) {
            logger.error("Expected sliding window [52,51,48] to round to 50%-50%, got " + eng.leftPct + "%-" + eng.rightPct + "%");
            return false;
        }

        // 3. Extreme single-leg sprint (100%-0% and 0%-100%)
        eng.reset();
        eng.recordSample(0, true, 20000);
        if (eng.leftPct != 100 || eng.rightPct != 0) {
            logger.error("Expected R=0 -> 100%-0%, got " + eng.leftPct + "%-" + eng.rightPct + "%");
            return false;
        }
        eng.reset();
        eng.recordSample(100, true, 21000);
        if (eng.leftPct != 0 || eng.rightPct != 100) {
            logger.error("Expected R=100 -> 0%-100%, got " + eng.leftPct + "%-" + eng.rightPct + "%");
            return false;
        }

        // 4. Coasting/stale timeout: <=3.5s holds, >3.5s expires cleanly to null ("--")
        eng.update(24000); // age=3000ms <= 3500ms -> hold
        if (eng.leftPct != 0 || eng.rightPct != 100) {
            logger.error("Expected balance to hold within 3s coasting window");
            return false;
        }
        eng.update(25000); // age=4000ms > 3500ms -> clear
        if (eng.leftPct != null || eng.rightPct != null) {
            logger.error("Expected balance to expire to null after >3.5s without pedaling");
            return false;
        }

        // 5. Monotonic clock wraparound safety
        eng.recordSample(50, true, 30000);
        eng.update(1000); // wrapped clock -> reset safely
        if (eng.leftPct != null || eng.rightPct != null) {
            logger.error("Expected clock wraparound to clear stale balance safely");
            return false;
        }

        logger.debug("PowerBalanceEngine 3s sliding average, guards & stale expiry passed");
        return true;
    }

    (:test)
    function testUnifiedSlotsAndSettingsParityCycles(logger as Test.Logger) as Boolean {
        var origTop = TelemetrySession.resolveBoundedProp("topTimeMode", 0, 0, 1);
        var origWin = TelemetrySession.resolvePowerWindowProp();
        var origSpdL = TelemetrySession.resolveBoundedProp("speedSubLeft", 0, 0, 2);
        var origRTop = TelemetrySession.resolveBoundedProp("rightSlotTop", 5, 0, 7);
        var origGrade = TelemetrySession.resolveBoundedProp("gradeSubSlot", 0, 0, 7);
        var origPL = TelemetrySession.resolveBoundedProp("powerSubLeft", 0, 0, 11);
        var origPM = TelemetrySession.resolveBoundedProp("powerSubMid", 1, 0, 11);
        var origPR = TelemetrySession.resolveBoundedProp("powerSubRight", 2, 0, 11);
        var origSpark = TelemetrySession.resolveBoundedProp("sparklineMode", 0, 0, 1);
        var origBM = TelemetrySession.resolveBoundedProp("bottomMid", 0, 0, 5);
        var origBR = TelemetrySession.resolveBoundedProp("bottomRight", 1, 0, 5);

        var ok = true;
        var err = "";

        // 1. Primary Power Window supports all 4 modes (3s default, 1s, 10s, 30s) & invalid falls back to 3s
        Properties.setValue("powerWindow", 10);
        if (TelemetrySession.resolvePowerWindowProp() != 10) { ok = false; err = "Expected 10s preserved"; }
        Properties.setValue("powerWindow", 30);
        if (ok && TelemetrySession.resolvePowerWindowProp() != 30) { ok = false; err = "Expected 30s preserved"; }
        Properties.setValue("powerWindow", 1);
        if (ok && TelemetrySession.resolvePowerWindowProp() != 1) { ok = false; err = "Expected 1s preserved"; }
        Properties.setValue("powerWindow", 99);
        if (ok && TelemetrySession.resolvePowerWindowProp() != 3) { ok = false; err = "Expected invalid window -> 3s"; }

        // 2. Unified 10-option Power Sub-Row pool across Left/Mid/Right; W' activates if ANY slot chooses PSUB_WPRIME
        var s = new TelemetrySession();
        if (ok) {
            Properties.setValue("powerSubLeft", TelemetrySession.PSUB_IF);
            Properties.setValue("powerSubMid", TelemetrySession.PSUB_WPRIME);
            Properties.setValue("powerSubRight", TelemetrySession.PSUB_CAL);
            s.reloadSettings();
            if (!s.wPrimeEnabled || s.powerSubLeft != TelemetrySession.PSUB_IF ||
                s.powerSubMid != TelemetrySession.PSUB_WPRIME || s.powerSubRight != TelemetrySession.PSUB_CAL) {
                ok = false;
                err = "Expected W' enabled when placed in Mid slot";
            }
        }
        if (ok) {
            // Deplete W' to ~50%, then hide PSUB_WPRIME from ALL 3 slots -> W' MUST stay active & preserve reserve (no 100% reset!)
            s.wPrimeEngine.setConfig(200, 10000);
            for (var ws = 1; ws <= 51; ws += 1) {
                s.wPrimeEngine.update(300, ws * 1000, ws * 1000, true, false);
            }
            Properties.setValue("powerSubMid", TelemetrySession.PSUB_30S);
            s.reloadSettings();
            if (!s.wPrimeEnabled || s.powerSubMid != TelemetrySession.PSUB_30S ||
                s.wPrimePct == null || (s.wPrimePct as Number) > 65) {
                ok = false;
                err = "Expected W' reserve to stay intact when cycling PSUB_WPRIME off all slots, got pct=" + s.wPrimePct;
            }
        }

        // 3. Speed Left (0..2), Upper-Right Dual (0..7), Sparkline (0..1), Bottom Mid/Right (0..5) + invalid fallbacks
        if (ok) {
            Properties.setValue("speedSubLeft", TelemetrySession.SPEED_LEFT_MAX);
            Properties.setValue("rightSlotTop", TelemetrySession.RIGHT_SLOT_PCT_FTP);
            Properties.setValue("gradeSubSlot", TelemetrySession.RIGHT_SLOT_WKG);
            Properties.setValue("sparklineMode", TelemetrySession.SPARK_POWER);
            Properties.setValue("bottomMid", TelemetrySession.BOT_VAM);
            Properties.setValue("bottomRight", TelemetrySession.BOT_DEST);
            s.reloadSettings();
            if (s.speedSubLeft != TelemetrySession.SPEED_LEFT_MAX ||
                s.rightSlotTop != TelemetrySession.RIGHT_SLOT_PCT_FTP ||
                s.rightSlotBot != TelemetrySession.RIGHT_SLOT_WKG ||
                s.sparklineMode != TelemetrySession.SPARK_POWER ||
                s.bottomMid != TelemetrySession.BOT_VAM ||
                s.bottomRight != TelemetrySession.BOT_DEST) {
                ok = false;
                err = "Expected Speed/RightDual/Sparkline/Bottom slots to load cleanly";
            }
        }
        if (ok) {
            Properties.setValue("rightSlotTop", 99);
            Properties.setValue("gradeSubSlot", 99);
            Properties.setValue("powerSubRight", 99);
            Properties.setValue("sparklineMode", 99);
            Properties.setValue("bottomRight", 99);
            s.reloadSettings();
            if (s.rightSlotTop != TelemetrySession.RIGHT_SLOT_GRADE_NUM ||
                s.rightSlotBot != TelemetrySession.RIGHT_SLOT_WEDGE ||
                s.powerSubRight != TelemetrySession.PSUB_WPRIME ||
                s.sparklineMode != TelemetrySession.SPARK_HR ||
                s.bottomRight != TelemetrySession.BOT_ALTITUDE) {
                ok = false;
                err = "Expected out-of-range slot props to fall back to defaults";
            }
        }

        // 4. On-device Menu2 full cycles (2-Top, 4-win, 12-Power w/ AP & W/kg, 6-Bottom, 4-Grade, 2-Spark, 2-Speed)
        if (ok) {
            if (VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_NP, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_AP ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_AP, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_LP ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_LP, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_WKG ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_WKG, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_WPRIME) {
                ok = false; err = "Expected PSUB_AP after NP and PSUB_WKG after LP";
            }
        }
        if (ok) {
            var curP = TelemetrySession.PSUB_NP;
            for (var k = 0; k < 12; k += 1) {
                if (VeloGlanceSettingsMenu.formatPowerSubLabel(curP).length() == 0) {
                    ok = false; err = "Empty power sub label for " + curP; break;
                }
                curP = VeloGlanceSettingsMenu.nextInCycle(curP, VeloGlanceSettingsMenu.PSUB_CHOICES);
            }
            if (ok && curP != TelemetrySession.PSUB_NP) { ok = false; err = "12-step PSUB_CHOICES did not wrap"; }
        }
        if (ok) {
            if (VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.TOP_TIME_LAP_RIDE, VeloGlanceSettingsMenu.TOP_TIME_CHOICES) != TelemetrySession.TOP_TIME_RIDE_ELAPSED ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.TOP_TIME_RIDE_ELAPSED, VeloGlanceSettingsMenu.TOP_TIME_CHOICES) != TelemetrySession.TOP_TIME_LAP_RIDE ||
                VeloGlanceSettingsMenu.formatTopTimeLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatTopTimeLabel(1).length() == 0) {
                ok = false; err = "Invalid TOP_TIME_CHOICES cycle or empty label";
            }
        }
        if (ok) {
            var curB = TelemetrySession.BOT_ASCENT;
            for (var b = 0; b < 6; b += 1) {
                if (VeloGlanceSettingsMenu.formatBottomSlotLabel(curB).length() == 0) {
                    ok = false; err = "Empty bottom slot label for " + curB; break;
                }
                curB = VeloGlanceSettingsMenu.nextInCycle(curB, VeloGlanceSettingsMenu.BOT_CHOICES);
            }
            if (ok && curB != TelemetrySession.BOT_ASCENT) { ok = false; err = "6-step BOT_CHOICES did not wrap"; }
        }
        if (ok) {
            if (VeloGlanceSettingsMenu.formatWindowLabel(3).length() == 0 ||
                VeloGlanceSettingsMenu.formatWindowLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatWindowLabel(10).length() == 0 ||
                VeloGlanceSettingsMenu.formatWindowLabel(30).length() == 0 ||
                VeloGlanceSettingsMenu.formatSpeedLeftLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatSpeedLeftLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatSpeedLeftLabel(2).length() == 0 ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.SPEED_LEFT_MAX, VeloGlanceSettingsMenu.SPEED_LEFT_CHOICES) != TelemetrySession.SPEED_LEFT_WORKOUT ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.SPEED_LEFT_WORKOUT, VeloGlanceSettingsMenu.SPEED_LEFT_CHOICES) != TelemetrySession.SPEED_LEFT_LP ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(5).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(4).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(6).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(2).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(3).length() == 0 ||
                VeloGlanceSettingsMenu.formatRightSlotLabel(7).length() == 0 ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.RIGHT_SLOT_GRADE_NUM, VeloGlanceSettingsMenu.RIGHT_SLOT_CHOICES) != TelemetrySession.RIGHT_SLOT_WEDGE ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.RIGHT_SLOT_WKG, VeloGlanceSettingsMenu.RIGHT_SLOT_CHOICES) != TelemetrySession.RIGHT_SLOT_PCT_FTP ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.RIGHT_SLOT_WIND_SPEED, VeloGlanceSettingsMenu.RIGHT_SLOT_CHOICES) != TelemetrySession.RIGHT_SLOT_OFF ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.RIGHT_SLOT_OFF, VeloGlanceSettingsMenu.RIGHT_SLOT_CHOICES) != TelemetrySession.RIGHT_SLOT_GRADE_NUM ||
                VeloGlanceSettingsMenu.formatSparklineLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatSparklineLabel(1).length() == 0) {
                ok = false;
                err = "Empty Window/Speed/Grade/Sparkline label";
            }
        }

        Properties.setValue("topTimeMode", origTop);
        Properties.setValue("powerWindow", origWin);
        Properties.setValue("speedSubLeft", origSpdL);
        Properties.setValue("rightSlotTop", origRTop);
        Properties.setValue("gradeSubSlot", origGrade);
        Properties.setValue("powerSubLeft", origPL);
        Properties.setValue("powerSubMid", origPM);
        Properties.setValue("powerSubRight", origPR);
        Properties.setValue("sparklineMode", origSpark);
        Properties.setValue("bottomMid", origBM);
        Properties.setValue("bottomRight", origBR);

        if (!ok) {
            logger.error(err);
            return false;
        }
        logger.debug("Unified 10-option Power, 6-option Bottom, Speed & Grade slot cycles passed");
        return true;
    }

    (:test)
    function testIfTssGearSanitizeAndExactNpRestore(logger as Test.Logger) as Boolean {
        var if80 = EnvironmentEngine.computeIntensityFactor(200.0d, 250);
        if (if80 == null || ((if80 as Float) - 0.80).abs() > 0.005 ||
            EnvironmentEngine.computeIntensityFactor(null, 250) != null ||
            EnvironmentEngine.computeIntensityFactor(200.0d, 0) != null) {
            logger.error("Unexpected computeIntensityFactor result: " + if80);
            return false;
        }
        var tss100 = EnvironmentEngine.computeTss(250.0d, 250, 3600);
        var tss32 = EnvironmentEngine.computeTss(200.0d, 250, 1800);
        if (tss100 != 100 || tss32 != 32 ||
            EnvironmentEngine.computeTss(250.0d, 250, 0) != null ||
            EnvironmentEngine.computeTss(null, 250, 3600) != null) {
            logger.error("Unexpected computeTss result: tss100=" + tss100 + " tss32=" + tss32);
            return false;
        }

        var pe = new PowerEngine(250, 3);
        if (!pe.restoreNpState(3906250000.0d, 1, 250, 3600, 3600) ||
            pe.normalizedPowerExact == null ||
            EnvironmentEngine.computeTss(pe.normalizedPowerExact, 250, pe.powerActiveSec) != 100) {
            logger.error("Expected restoreNpState to restore normalizedPowerExact & powerActiveSec -> TSS=100");
            return false;
        }

        var gFIdx = EnvironmentEngine.sanitizeGearIdx(2, 3);
        var gFMax = EnvironmentEngine.sanitizeGearMax(gFIdx, 2, 1, 3, 2);
        var gRIdx = EnvironmentEngine.sanitizeGearIdx(9, 13);
        var gRMax = EnvironmentEngine.sanitizeGearMax(gRIdx, 12, 7, 13, 12);
        var gNoMax = EnvironmentEngine.sanitizeGearMax(EnvironmentEngine.sanitizeGearIdx(11, 13), null, 7, 13, 12);
        if (gFIdx != 2 || gFMax != 2 || gRIdx != 9 || gRMax != 12 || gNoMax != 12 ||
            EnvironmentEngine.sanitizeGearIdx(0, 13) != null ||
            EnvironmentEngine.sanitizeGearIdx(255, 13) != null ||
            !EnvironmentEngine.formatGearText(2, 2, 9, 12, "G").equals("G2-9") ||
            !EnvironmentEngine.formatGearText(null, 1, 7, 12, "").equals("7/12")) {
            logger.error("Unexpected gear sanitize/format output");
            return false;
        }
        logger.debug("IF/TSS math, exact NP restore & electronic shifting gear helpers passed");
        return true;
    }

    (:test)
    function testVam30sSlidingAndRelativeWindArrow(logger as Test.Logger) as Boolean {
        // 1. GradeEngine 30s sliding VAM: climbing +0.25 m/s == exact 900 m/h
        var ge = new GradeEngine();
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 31; s += 1) {
            dist += 3.0;
            alt += 0.25;
            ge.update(alt, dist, 3.0, s * 1000, true);
        }
        if (ge.vamMph == null || ((ge.vamMph as Number) - 900).abs() > 15) {
            logger.error("Expected 30s climbing VAM ~900 m/h, got: " + ge.vamMph);
            return false;
        }
        // Descending clears VAM to 0 (never negative)
        var geDown = new GradeEngine();
        for (var d = 1; d <= 10; d += 1) {
            geDown.update(200.0 - (d * 0.3), d * 5.0, 5.0, d * 1000, true);
        }
        if (geDown.vamMph != 0) {
            logger.error("Expected descending VAM == 0, got: " + geDown.vamMph);
            return false;
        }

        // 2. Relative wind bearing & Head/Tail/Cross classification
        // Heading East (PI/2 = 90 deg), Wind FROM East (90 deg) -> rel=0 (HEADWIND), arrow points DOWN (180 deg)
        var piHalf = (Math.PI / 2.0d).toFloat();
        var relHead = EnvironmentEngine.computeRelativeWindDeg(90, piHalf);
        var relTail = EnvironmentEngine.computeRelativeWindDeg(270, piHalf);
        var relCross = EnvironmentEngine.computeRelativeWindDeg(180, piHalf);
        if (relHead != 0 || EnvironmentEngine.classifyWindType(relHead) != EnvironmentEngine.WIND_HEAD ||
            relTail != 180 || EnvironmentEngine.classifyWindType(relTail) != EnvironmentEngine.WIND_TAIL ||
            relCross != 90 || EnvironmentEngine.classifyWindType(relCross) != EnvironmentEngine.WIND_CROSS) {
            logger.error("Unexpected relative wind solve: head=" + relHead + " tail=" + relTail + " cross=" + relCross);
            return false;
        }

        var env = new EnvironmentEngine();
        env.windBearingDeg = 90;
        env.refreshWindVector(piHalf);
        if (!env.windIsRelative || env.windArrowDeg != 180 || env.windType != EnvironmentEngine.WIND_HEAD) {
            logger.error("Expected headwind arrow=180 deg & relative=true, got arrow=" + env.windArrowDeg);
            return false;
        }
        // Stationary / null heading falls back to geographic compass (non-relative)
        env.refreshWindVector(null);
        if (env.windIsRelative || env.windArrowDeg != 270) {
            logger.error("Expected null heading to fall back to non-relative arrow=270 deg");
            return false;
        }

        logger.debug("30s VAM & relative wind compass solver tests passed");
        return true;
    }

    (:test)
    function testPower4WindowMultiScenarioStress(logger as Test.Logger) as Boolean {
        // 1. Cold start & hot-switch across 3s -> 1s -> 10s -> 30s -> 3s with zero null flash
        var pe = new PowerEngine(250, 3);
        for (var s = 1; s <= 20; s += 1) {
            pe.update(200, s * 1000, true);
        }
        for (var s2 = 21; s2 <= 30; s2 += 1) {
            pe.update(320, s2 * 1000, true);
        }
        // Buffer: 20x200W + 10x320W -> 1s=320, 3s=320, 10s=320, 30s=240
        pe.setConfig(250, 1);
        if (pe.displayPower != 320 || !pe.windowLabel.equals("1s") || pe.power3s != 320) {
            logger.error("Expected hot switch to 1s = 320W, got: " + pe.displayPower);
            return false;
        }
        pe.setConfig(250, 10);
        if (pe.displayPower != 320 || !pe.windowLabel.equals("10s")) {
            logger.error("Expected hot switch to 10s = 320W, got: " + pe.displayPower);
            return false;
        }
        pe.setConfig(250, 30);
        if (pe.displayPower != 240 || !pe.windowLabel.equals("30s")) {
            logger.error("Expected hot switch to 30s = 240W, got: " + pe.displayPower);
            return false;
        }
        pe.setConfig(250, 3);
        if (pe.displayPower != 320 || !pe.windowLabel.equals("3s")) {
            logger.error("Expected hot switch back to 3s = 320W (zero flash), got: " + pe.displayPower);
            return false;
        }

        // 2. 10s window under valid 0W coasting, >2500W spike rejection, Auto Pause, <=5s brief blip & >5s long dropout
        pe.setConfig(250, 10);
        for (var c = 31; c <= 35; c += 1) {
            pe.update(0, c * 1000, true); // 5x320 + 5x0 = 160W
        }
        if (pe.displayPower != 160) {
            logger.error("Expected 10s window with 5s 0W coasting = 160W, got: " + pe.displayPower);
            return false;
        }
        pe.update(3000, 36000, true); // Impossible >2500W spike rejected cleanly (1s brief blip)
        if (pe.displayPower != null || pe.npStale) {
            logger.error("Expected >2500W spike to clear live display while preserving 30s buffer");
            return false;
        }
        // Resume after 1s blip: _buf30 still warm
        pe.update(320, 37000, true);
        if (pe.displayPower == null || pe.power30s == null) {
            logger.error("Expected 10s/30s buffers to survive brief <=5s blip");
            return false;
        }
        // >5s prolonged dropout wipes rolling30 and marks npStale
        for (var d = 38; d <= 44; d += 1) {
            pe.update(null, d * 1000, true);
        }
        if (!pe.npStale || pe.power30s != null) {
            logger.error("Expected >5s dropout to clear power30s & set npStale");
            return false;
        }
        // Re-warmup under 30s window starts cleanly from fresh sample
        pe.setConfig(250, 30);
        pe.update(260, 45000, true);
        if (pe.displayPower != 260 || pe.power30s != 260) {
            logger.error("Expected clean 30s post-dropout warmup = 260W, got: " + pe.displayPower);
            return false;
        }

        // 3. Custom Garmin power zones without FTP (ftp==null) must still resolve zones & accumulate zoneSec
        var peCust = new PowerEngine(null, 10);
        peCust.setCustomPowerZones([0, 110, 150, 180, 210, 240, 300, 4000] as Array<Number>);
        peCust.update(190, 1000, true); // Z4 under custom zones
        if (peCust.currentZone != 4 || peCust.zoneSec[3] != 1) {
            logger.error("Expected custom zones without FTP to resolve Z4 & accumulate zoneSec, got Z=" + peCust.currentZone);
            return false;
        }

        logger.debug("4-window (1s/3s/10s/30s) multi-scenario stress tests passed");
        return true;
    }

    (:test)
    function testWindBeaufortAndCalmGuard(logger as Test.Logger) as Boolean {
        // 1. WMO Beaufort scale boundaries (0..12) + Metric/Statute wind speed conversion
        if (EnvironmentEngine.toBeaufortScale(0.0) != 0 ||
            EnvironmentEngine.toBeaufortScale(0.29) != 0 ||
            EnvironmentEngine.toBeaufortScale(0.3) != 1 ||
            EnvironmentEngine.toBeaufortScale(1.6) != 2 ||
            EnvironmentEngine.toBeaufortScale(3.4) != 3 ||
            EnvironmentEngine.toBeaufortScale(5.5) != 4 ||
            EnvironmentEngine.toBeaufortScale(8.0) != 5 ||
            EnvironmentEngine.toBeaufortScale(10.8) != 6 ||
            EnvironmentEngine.toBeaufortScale(33.0) != 12 ||
            EnvironmentEngine.toBeaufortScale(-1.0) != null ||
            EnvironmentEngine.toBeaufortScale(null) != null) {
            logger.error("Unexpected Beaufort scale boundary mapping");
            return false;
        }
        if (EnvironmentEngine.toWindSpeedDisplay(5.0, false) != 18 ||
            EnvironmentEngine.toWindSpeedDisplay(5.0, true) != 11 ||
            EnvironmentEngine.toWindSpeedDisplay(0.0, false) != 0 ||
            EnvironmentEngine.toWindSpeedDisplay(null, false) != null) {
            logger.error("Unexpected Metric/Statute wind speed display conversion");
            return false;
        }

        // 3. Calm (Beaufort 0) MUST resolve to muted gray even when relative headwind angle exists
        var calmCol = VectorIcons.resolveWindColor(EnvironmentEngine.WIND_HEAD, true, true, LayoutMetrics.DAY_MUTED, false);
        var headCol = VectorIcons.resolveWindColor(EnvironmentEngine.WIND_HEAD, true, false, LayoutMetrics.DAY_MUTED, false);
        if (calmCol != LayoutMetrics.DAY_MUTED || headCol != LayoutMetrics.DAY_WIND_HEAD) {
            logger.error("Expected Calm wind to use muted color and active headwind to use DAY_WIND_HEAD");
            return false;
        }

        logger.debug("Beaufort scale & calm-wind guard passed");
        return true;
    }

    (:test)
    function testTrendEnginePowerMicroBarsPauseFreezeAndCoasting(logger as Test.Logger) as Boolean {
        var tr = new TrendEngine();
        // 1. Paused ticks MUST NOT push into power micro-bar history
        tr.recordPowerSample(250, 4, 1, false);
        tr.recordPowerSample(null, 0, 2, true);
        tr.recordPowerSample(3000, 7, 3, true);
        if (tr.pwrHistCnt != 0) {
            logger.error("Expected paused/null/spike power ticks not to push into TrendEngine");
            return false;
        }
        // 2. Valid 0W coasting while recording logs w=0, z=0; same-second & <=10s snap-back dedup
        tr.recordPowerSample(0, 0, 10, true);
        tr.recordPowerSample(220, 3, 10, true); // duplicate sec=10 ignored
        tr.recordPowerSample(240, 4, 8, true);  // <=10s snap-back ignored
        if (tr.pwrHistCnt != 1 || tr.pwrHist[0] != 0 || tr.pwrZoneHist[0] != 0) {
            logger.error("Expected 0W coasting logged with same-sec & snap-back dedup");
            return false;
        }
        // 3. 50 active samples wrap cleanly around PWR_HIST_SIZE=44
        for (var s = 11; s <= 60; s += 1) {
            tr.recordPowerSample(200 + s, 4, s, true);
        }
        if (tr.pwrHistCnt != TrendEngine.PWR_HIST_SIZE) {
            logger.error("Expected pwrHistCnt capped at 44, got: " + tr.pwrHistCnt);
            return false;
        }
        // 4. Real >10s rollback clears old bars and seeds new activity cleanly
        tr.recordPowerSample(180, 2, 1, true);
        if (tr.pwrHistCnt != 1 || tr.pwrHist[0] != 180 || tr.pwrZoneHist[0] != 2) {
            logger.error("Expected >10s rollback to reset power bar ring buffer");
            return false;
        }
        tr.reset();
        if (tr.pwrHistCnt != 0 || tr.hrHistCnt != 0) {
            logger.error("Expected TrendEngine.reset() to clear both HR and Power buffers");
            return false;
        }
        logger.debug("TrendEngine P2 power micro-bar pause freeze, 0W coasting & wrap passed");
        return true;
    }

    (:test)
    function testP1DecoupledZoneSec0WCoastingAndTssActiveSec(logger as Test.Logger) as Boolean {
        // 1. In 30s window, 30s @ 300W followed by 10s @ 0W coasting MUST freeze zoneSec strictly at 30s (zero bleed!)
        var pe = new PowerEngine(250, 30);
        for (var s = 1; s <= 30; s += 1) {
            pe.update(300, s * 1000, true);
        }
        var zSumBefore = pe.zoneSec[0] + pe.zoneSec[1] + pe.zoneSec[2] + pe.zoneSec[3] + pe.zoneSec[4] + pe.zoneSec[5];
        for (var c = 31; c <= 40; c += 1) {
            pe.update(0, c * 1000, true);
        }
        var zSumAfter = pe.zoneSec[0] + pe.zoneSec[1] + pe.zoneSec[2] + pe.zoneSec[3] + pe.zoneSec[4] + pe.zoneSec[5];
        if (zSumBefore != 30 || zSumAfter != 30 || pe.powerActiveSec != 40) {
            logger.error("Expected 30s window 0W coasting to freeze zoneSec=30, got before=" + zSumBefore + " after=" + zSumAfter);
            return false;
        }
        // 2. Prolonged power dropout MUST freeze powerActiveSec (so TSS stops inflating) & hot-switch MUST NOT resurrect stale 300W
        for (var d = 41; d <= 50; d += 1) {
            pe.update(null, d * 1000, true);
        }
        if (pe.powerActiveSec != 40 || !pe.npStale) {
            logger.error("Expected dropout to freeze powerActiveSec=40 & set npStale, got: " + pe.powerActiveSec);
            return false;
        }
        pe.setConfig(250, 10);
        if (pe.displayPower != null) {
            logger.error("Expected hot-switch during power dropout NOT to resurrect stale watts, got: " + pe.displayPower);
            return false;
        }
        logger.debug("Decoupled 0W zoneSec freeze, dropout powerActiveSec & no-resurrect hot-switch passed");
        return true;
    }

    (:test)
    function testP1SymmetricLapGpsPendingRestoreAndGradeTimeout(logger as Test.Logger) as Boolean {
        // 1. Tree-cover 0.5 Hz GPS quantization ([0m, 20m] alternating at 10 m/s = 36 km/h) MUST NOT bias Lap 2 speed down 50%
        var lap = new LapEngine();
        lap.markLapPending(10000);
        lap.update(10000, 100.0, 10.0, 10.0, 220, 220, 0, true);
        var dist = 100.0;
        for (var i = 1; i <= 10; i += 1) {
            if ((i % 2) == 0) { dist += 20.0; }
            lap.update(10000 + (i * 1000), dist, 10.0, 10.0, 220, 220, 0, true);
        }
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.5) {
            logger.error("Expected symmetric GPS filter to hold ~36.0 km/h under 0m/20m jitter, got: " + lap.lapAvgSpeedKmh);
            return false;
        }
        // 2. Pending lap anchor restored after 30s offline gap MUST preserve original LAP timestamp (lapTimeSec == 30)
        lap.markLapPending(1800000);
        lap.update(1830000, 18300.0, 10.0, 10.0, 220, 220, 100, true);
        if (lap.lapTimeSec != 30) {
            logger.error("Expected restored pending lap anchor to preserve 30s offline lap time, got: " + lap.lapTimeSec);
            return false;
        }
        // 3. Corrupted checkpoint ratio (lps=1e9, lpt=1) MUST be rejected cleanly
        var lapBad = new LapEngine();
        lapBad.restoreState(0, 0.0, 0, 1.0e9d, 1.0d, false, 1000, 1.0e6d, 1.0d, false);
        if (lapBad.lapAvgPower != null || lapBad.lapAvgSpeedKmh != null) {
            logger.error("Expected corrupted checkpoint power/speed ratios to be cleared");
            return false;
        }
        // 4. GradeEngine prolonged null outage (>5s) MUST clear stale grade & VAM
        var ge = new GradeEngine();
        for (var g = 1; g <= 20; g += 1) {
            ge.update(100.0 + (g * 0.2), g * 2.0, 2.0, g * 1000, true);
        }
        if (ge.gradePercent == null || ge.vamMph == null) {
            logger.error("Expected active grade & VAM before dropout");
            return false;
        }
        ge.update(null, null, null, 27000, true); // +7s > 5s MAX_GAP_MS
        if (ge.gradePercent != null || ge.vamMph != null) {
            logger.error("Expected >5s sensor null outage to clear stale grade & VAM");
            return false;
        }
        logger.debug("Symmetric Lap GPS filter, pending-lap offline preservation & GradeEngine timeout passed");
        return true;
    }

    (:test)
    function testP1Weather24DayWrapFreshnessAndWPrimeSnapback(logger as Test.Logger) as Boolean {
        // 1. EnvironmentEngine observation freshness (<=2h fresh, >2h stale) & negative timer wraparound
        if (!EnvironmentEngine.isObservationFresh(10000, 13600) ||
            EnvironmentEngine.isObservationFresh(10000, 18000) ||
            EnvironmentEngine.isObservationFresh(10000, 9000)) {
            logger.error("Unexpected EnvironmentEngine.isObservationFresh() boundary result");
            return false;
        }
        var env = new EnvironmentEngine();
        env.update(null, -2147483000, true);
        env.update(null, -2147482000, true); // Only +1s elapsed in negative timer domain -> must stay throttled
        env.reset();
        if (env.tempC != null || env.windSpeedMps != null) {
            logger.error("Expected EnvironmentEngine.reset() to clear cached weather fields");
            return false;
        }

        // 2. WPrimeEngine: single-frame pause sleep + Auto Pause snap-back green-light sprint + capacity-scaled restore
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false); // 50%
        }
        // Single pause callback followed by 60s sleep, then direct recording resume with 2s timer snap-back & 700W sprint
        wp.update(0, 51000, 51000, false, true);
        wp.update(700, 49000, 112000, true, false); // 60s pause recovery (~85%) minus 1s 700W sprint (-500J = -5%) -> ~80%
        if (wp.percent == null || (wp.percent as Number) < 75 || (wp.percent as Number) > 85) {
            logger.error("Expected single-frame pause recovery + snap-back sprint ~80%, got: " + wp.percent);
            return false;
        }
        // Capacity-scaled checkpoint restore + W4 low-reserve hysteresis preservation (22% stays alerted)
        var wp2 = new WPrimeEngine(200, 10000);
        wp2.restoreState(4400.0, 60000, 20000.0, true); // 4400/20000 = 22% scaled to 10kJ, W4=true preserved
        if (wp2.percent != 22 || !wp2.isLowReserve) {
            logger.error("Expected capacity-scaled restore 22% with W4=true, got pct=" + wp2.percent + " low=" + wp2.isLowReserve);
            return false;
        }
        logger.debug("Weather wrap/freshness & WPrime single-pause/snap-back/scaled-restore passed");
        return true;
    }

    (:test)
    function testCpBoundsNormalizationAndStaticZoneSummary(logger as Test.Logger) as Boolean {
        // 1. criticalPower rejects 1..49W typos (falls back to 0=Auto) & wPrimeJoules clamps [1000..50000]
        if (TelemetrySession.normalizeCpProp(0) != 0 ||
            TelemetrySession.normalizeCpProp(30) != 0 ||
            TelemetrySession.normalizeCpProp(50) != 50 ||
            TelemetrySession.normalizeCpProp(601) != 0 ||
            TelemetrySession.normalizeWPrimeProp(500) != 20000 ||
            TelemetrySession.normalizeWPrimeProp(90000) != 50000) {
            logger.error("Unexpected normalizeCpProp / normalizeWPrimeProp boundary handling");
            return false;
        }
        // 2. Zero-allocation static PowerEngine.summarizeZones matches custom & fallback zones
        var zCust = PowerEngine.summarizeZones(250, [0, 110, 150, 180, 210, 240, 300, 4000] as Array<Number>);
        var zAuto = PowerEngine.summarizeZones(250, null);
        if (!(zCust[0] as Boolean) || !(zCust[1] as String).equals("110/150/180/210/240/300W") ||
            (zAuto[0] as Boolean) || (zAuto[1] as String).find("W") == null) {
            logger.error("Unexpected static PowerEngine.summarizeZones output");
            return false;
        }
        logger.debug("CP/W' normalization & static PowerEngine.summarizeZones passed");
        return true;
    }

    (:test)
    function testEdge540ExactPixelIdentitySnapshot(logger as Test.Logger) as Boolean {
        // Uses actual baked Tier S BMFont lineHeights (barlow_36 = 33px)
        var rm = new RenderMetrics();
        rm.hPower = 70; rm.hPower4 = 52; rm.hSpeed = 46; rm.hBio = 33; rm.hGrade = 27;
        rm.hZoneBadge = 20; rm.bZoneBadge = 19; rm.hSubVal = 20; rm.bSubVal = 15;
        rm.hLbl = 16; rm.bLbl = 12; rm.hMicro8 = 10; rm.bMicro8 = 9;
        rm.applyCanvasLayout(246, 322);

        if (rm.isCompact || rm.centerX != 123 || rm.marginX != 12 || rm.marginRight != 234 ||
            rm.barMarginX != 9 || rm.marginY != 10 || rm.speedBarH != 2 ||
            rm.p2BarX != 13 || rm.p2BarW != 220 || rm.p2BarH != 6 || rm.p2BarActiveH != 10 || rm.p2BarR != 3 ||
            rm.topBarH != 23 || rm.speedBarY != 23 || rm.speedY != 33 || rm.spdSubY != 85 ||
            rm.p2Y != 113 || rm.powerY != 127 || rm.powerSubY != 203 || rm.dividerY != 230 ||
            rm.hrY != 248 || rm.bottomY != 297) {
            logger.error("Edge 540 246x322 anchor drift detected: top=" + rm.topBarH + " spd=" + rm.speedY +
                " p2=" + rm.p2Y + " pwr=" + rm.powerY + " div=" + rm.dividerY + " hr=" + rm.hrY + " bot=" + rm.bottomY);
            return false;
        }
        // ClimbPro drawer / reduced height (246x271) & 2-field split (246x160) must cleanly enter compact mode
        rm.applyCanvasLayout(246, 271);
        if (!rm.isCompact) {
            logger.error("Expected Edge 540 ClimbPro-reduced height (246x271) to enter compact mode");
            return false;
        }
        rm.applyCanvasLayout(246, 160);
        if (!rm.isCompact) {
            logger.error("Expected Edge 540 2-field split (246x160) to enter compact mode");
            return false;
        }
        logger.debug("Edge 540 246x322 real-font pixel snapshot & ClimbPro compact fallback passed");
        return true;
    }

    (:test)
    function testStandby6ZonePreviewBarConservationAndZeroFlicker(logger as Test.Logger) as Boolean {
        var out = [0, 0, 0, 0, 0, 0] as Array<Number>;
        if (PowerDeckRenderer.fillStandbyBarWidths(0, out) || PowerDeckRenderer.fillStandbyBarWidths(5, out)) { return false; }
        var widths = [6, 114, 220, 252, 376, 430] as Array<Number>;
        for (var i = 0; i < widths.size(); i += 1) {
            var tw = widths[i];
            if (!PowerDeckRenderer.fillStandbyBarWidths(tw, out)) { return false; }
            var sum = out[0] + out[1] + out[2] + out[3] + out[4] + out[5];
            if (sum != tw || (out[0] - out[5]) > 1 || out[5] < 1) { logger.error("Standby conservation failed: " + tw); return false; }
        }
        return (PowerDeckRenderer.computeZoneBarWidths([10, 10, 10, 10, 10, 10], 1, 3, out) == 0);
    }

    (:test)
    function testV266PowerEarlyRestoreStaleTssDropoutAnd1WBounds(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(250, 10);
        if (!pe.restoreNpState(0.0d, 0, null, 20, 20) || pe.powerActiveSec != 20 || pe.tssActiveSec != 20) { return false; }
        var pe2 = new PowerEngine(250, 10);
        pe2.restoreNpState(8100000000.0d, 1, 300, 100, 100);
        for (var s = 1; s <= 15; s += 1) { pe2.update(0, (100 + s) * 1000, true); }
        if (!pe2.npStale || pe2.tssActiveSec != 100 || pe2.powerActiveSec != 115 || (pe2.exportNpState()[4] as Number) != 100) { return false; }
        var pe3 = new PowerEngine(250, 10);
        for (var k = 1; k <= 15; k += 1) { pe3.update(300, k * 1000, true); }
        pe3.update(null, 16000, true); pe3.update(null, 17000, true); pe3.update(0, 18000, true);
        if (pe3.displayPower != 0 || pe3.power30s != 0) { logger.error("Short dropout bleed"); return false; }
        pe3.update(0, 18000, false); pe3.update(450, 18500, true);
        if (pe3.displayPower != 450) { logger.error("Same-sec resume freeze"); return false; }
        pe3.setConfig(100, 10);
        if (pe3.power3sZone <= 0) { logger.error("power3sZone stale after setConfig"); return false; }
        pe3.resetAll(); pe3.setConfig(250, 1); pe3.update(138, 1000, true);
        return (pe3.currentZone == 1 && pe3.zoneSec[0] == 1);
    }

    (:test)
    function testV266WPrimeSyncSnapbackAndLapPairedRestore(logger as Test.Logger) as Boolean {
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 81; s += 1) { wp.update(300, s * 1000, s * 1000, true, false); }
        wp.update(0, 81000, 81000, false, true);
        wp.update(null, 82000, 682000, true, false);
        if (wp.percent == null || (wp.percent as Number) < 95 || wp.isLowReserve) { logger.error("Missing syncOutputs"); return false; }
        var wp2 = new WPrimeEngine(200, 10000);
        for (var s2 = 1; s2 <= 51; s2 += 1) { wp2.update(300, s2 * 1000, s2 * 1000, true, false); }
        wp2.update(0, 51000, 51000, false, true);
        wp2.update(700, 49000, 52000, true, false);
        var pctAt49 = wp2.percent as Number;
        wp2.update(700, 50000, 53000, true, false);
        wp2.update(700, 51000, 54000, true, false);
        if (wp2.percent != pctAt49) { logger.error("Snap-back double count"); return false; }
        wp2.update(700, 52000, 55000, true, false);
        if ((wp2.percent as Number) >= pctAt49) { return false; }
        var lap = new LapEngine();
        lap.restoreState(0, 0.0, 0, 2.0e7d, 0.0d, false, 1000, 5.0e5d, 0.0d, false);
        lap.update(2000, 10.0, 10.0, 10.0, 200, 200, 0, true);
        if (lap.lapAvgPower != 200) { logger.error("Unpaired lap restore"); return false; }
        return TelemetrySession.isValidHrZones([95, 120, 150, 180, 210, 240] as Array<Number>) &&
            !TelemetrySession.isValidHrZones([95, 120, 150, 180, 210, 255] as Array<Number>);
    }

    (:test)
    function testV266TrendWraparoundRollbackAndCpWpBounds(logger as Test.Logger) as Boolean {
        var tr = new TrendEngine();
        tr.recordHrSample(150, 3, 2147483000);
        tr.recordHrSample(152, 3, -2147482648);
        if (tr.hrHistCnt != 2 || tr.hrHist[1] != 152) { logger.error("HR wrap failed"); return false; }
        tr.recordPowerSample(250, 4, 50, true);
        tr.recordPowerSample(null, 0, 1, true);
        tr.recordPowerSample(220, 3, 45, true);
        if (tr.pwrHistCnt != 1 || tr.pwrHist[0] != 220) { logger.error("Power rollback failed"); return false; }
        tr.recordPowerSample(260, 4, 200, true);
        if (tr.pwrHistCnt != 1 || tr.pwrHist[0] != 260) { logger.error("Power fwd jump failed"); return false; }
        var ge = new GradeEngine();
        ge.update(12000.0, 100.0, 10.0, 1000, true);
        ge.update(100.0, 100.0, 45.0, 2000, true);
        if (ge.gradePercent != null || ge.vamMph != null) { logger.error("Grade bound mismatch"); return false; }
        var cpArr = VeloGlanceSettingsMenu.CP_CHOICES;
        var wpArr = VeloGlanceSettingsMenu.WP_CHOICES;
        return (cpArr[0] == 0 && cpArr[1] == 50 && cpArr[cpArr.size() - 1] == 600 &&
            wpArr[0] == 1000 && wpArr[wpArr.size() - 1] == 50000 &&
            VeloGlanceSettingsMenu.nextInCycle(550, cpArr) == 600 &&
            VeloGlanceSettingsMenu.nextInCycle(45000, wpArr) == 50000);
    }
}
