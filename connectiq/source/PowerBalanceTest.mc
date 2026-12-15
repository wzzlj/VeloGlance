// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Math/Test 与 PowerBalanceEngine、EnvironmentEngine、GradeEngine、PowerEngine、TelemetrySession、VeloGlanceSettingsMenu
// [OUTPUT]: 导出 PowerBalanceTest 模块，覆盖双边 ANT+ 3 秒滑动平均、IF/TSS/电变、30s VAM、相对风向角与统一 10 项功率/6 项底栏/速度/坡度槽位循环测试
// [POS]: connectiq/source 的多槽位、环境气象、VAM 与左右平衡单元测试集，与 SpeedSanityTest、SessionSanityTest 共同构成 VM 质量门禁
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
        var origWin = TelemetrySession.resolvePowerWindowProp();
        var origSpdL = TelemetrySession.resolveBoundedProp("speedSubLeft", 0, 0, 1);
        var origGrade = TelemetrySession.resolveBoundedProp("gradeSubSlot", 0, 0, 2);
        var origPL = TelemetrySession.resolveBoundedProp("powerSubLeft", 0, 0, 9);
        var origPM = TelemetrySession.resolveBoundedProp("powerSubMid", 1, 0, 9);
        var origPR = TelemetrySession.resolveBoundedProp("powerSubRight", 2, 0, 9);
        var origBM = TelemetrySession.resolveBoundedProp("bottomMid", 0, 0, 5);
        var origBR = TelemetrySession.resolveBoundedProp("bottomRight", 1, 0, 5);

        var ok = true;
        var err = "";

        // 1. Primary Power Window restricted strictly to 3s & 1s (legacy 10s/30s normalize to 3s)
        Properties.setValue("powerWindow", 10);
        if (TelemetrySession.resolvePowerWindowProp() != 3) { ok = false; err = "Expected legacy 10s -> 3s"; }
        Properties.setValue("powerWindow", 30);
        if (ok && TelemetrySession.resolvePowerWindowProp() != 3) { ok = false; err = "Expected legacy 30s -> 3s"; }
        Properties.setValue("powerWindow", 1);
        if (ok && TelemetrySession.resolvePowerWindowProp() != 1) { ok = false; err = "Expected 1s preserved"; }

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
            Properties.setValue("powerSubMid", TelemetrySession.PSUB_30S);
            s.reloadSettings();
            if (s.wPrimeEnabled || s.powerSubMid != TelemetrySession.PSUB_30S) {
                ok = false;
                err = "Expected W' disabled when no power sub-slot uses PSUB_WPRIME";
            }
        }

        // 3. Speed Left (0..1), Grade Sub (0..2), Bottom Mid/Right (0..5) + invalid fallbacks
        if (ok) {
            Properties.setValue("speedSubLeft", TelemetrySession.SPEED_LEFT_MAX);
            Properties.setValue("gradeSubSlot", TelemetrySession.GRADE_SUB_WEATHER);
            Properties.setValue("bottomMid", TelemetrySession.BOT_VAM);
            Properties.setValue("bottomRight", TelemetrySession.BOT_DEST);
            s.reloadSettings();
            if (s.speedSubLeft != TelemetrySession.SPEED_LEFT_MAX ||
                s.gradeSubSlot != TelemetrySession.GRADE_SUB_WEATHER ||
                s.bottomMid != TelemetrySession.BOT_VAM ||
                s.bottomRight != TelemetrySession.BOT_DEST) {
                ok = false;
                err = "Expected Speed/Grade/Bottom slots to load cleanly";
            }
        }
        if (ok) {
            Properties.setValue("powerSubRight", 99);
            Properties.setValue("bottomRight", 99);
            s.reloadSettings();
            if (s.powerSubRight != TelemetrySession.PSUB_WPRIME || s.bottomRight != TelemetrySession.BOT_ALTITUDE) {
                ok = false;
                err = "Expected out-of-range slot props to fall back to defaults";
            }
        }

        // 4. On-device Menu2 full cycles (10-item Power, 6-item Bottom, 3-item Grade, 2-item Speed) & non-empty labels
        if (ok) {
            var curP = TelemetrySession.PSUB_NP;
            for (var k = 0; k < 10; k += 1) {
                if (VeloGlanceSettingsMenu.formatPowerSubLabel(curP).length() == 0) {
                    ok = false; err = "Empty power sub label for " + curP; break;
                }
                curP = VeloGlanceSettingsMenu.nextInCycle(curP, VeloGlanceSettingsMenu.PSUB_CHOICES);
            }
            if (ok && curP != TelemetrySession.PSUB_NP) { ok = false; err = "10-step PSUB_CHOICES did not wrap"; }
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
            if (VeloGlanceSettingsMenu.formatSpeedLeftLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatSpeedLeftLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(2).length() == 0) {
                ok = false;
                err = "Empty Speed/Grade label";
            }
        }

        Properties.setValue("powerWindow", origWin);
        Properties.setValue("speedSubLeft", origSpdL);
        Properties.setValue("gradeSubSlot", origGrade);
        Properties.setValue("powerSubLeft", origPL);
        Properties.setValue("powerSubMid", origPM);
        Properties.setValue("powerSubRight", origPR);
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
        if (!pe.restoreNpState(3906250000.0d, 1, 250, 3600) ||
            pe.normalizedPowerExact == null ||
            EnvironmentEngine.computeTss(pe.normalizedPowerExact, 250, 3600) != 100) {
            logger.error("Expected restoreNpState to restore normalizedPowerExact -> TSS=100");
            return false;
        }

        var g2x = EnvironmentEngine.sanitizeGear(2, 2, 1, 3, 2);
        var gRear = EnvironmentEngine.sanitizeGear(9, 12, 7, 13, 12);
        var gNoMax = EnvironmentEngine.sanitizeGear(11, null, 7, 13, 12);
        var gBad = EnvironmentEngine.sanitizeGear(0, 12, 7, 13, 12);
        var gSentinel = EnvironmentEngine.sanitizeGear(255, 12, 7, 13, 12);
        if (g2x[0] != 2 || g2x[1] != 2 ||
            gRear[0] != 9 || gRear[1] != 12 ||
            gNoMax[0] != 11 || gNoMax[1] != 12 ||
            gBad[0] != null || gSentinel[0] != null) {
            logger.error("Unexpected sanitizeGear boundary output");
            return false;
        }

        logger.debug("IF/TSS math, exact NP restore & electronic shifting sanitizeGear passed");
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
}
