// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test 与 PowerBalanceEngine、PowerEngine、TelemetrySession、VeloGlanceSettingsMenu
// [OUTPUT]: 导出 PowerBalanceTest 模块，覆盖双边 ANT+ 3 秒滑动平均、IF/TSS/电变清洗、7 项第三栏位与 3 项坡度下方栏位循环测试
// [POS]: connectiq/source 的功率副行第三栏位、电变与左右平衡单元测试集，与 SpeedSanityTest、SessionSanityTest 共同构成 VM 质量门禁
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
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
    function testPowerThirdSlotAndGradeSubSlotCycles(logger as Test.Logger) as Boolean {
        var origSlot3 = TelemetrySession.SLOT3_WPRIME;
        var origGradeSub = TelemetrySession.GRADE_SUB_WEDGE;
        try { origSlot3 = TelemetrySession.coerceNumberProp(Properties.getValue("powerThirdSlot"), 0); } catch (e) {}
        try { origGradeSub = TelemetrySession.coerceNumberProp(Properties.getValue("gradeSubSlot"), 0); } catch (e) {}

        var ok = true;
        var err = "";

        var s = new TelemetrySession();
        // 1. All 7 powerThirdSlot modes load cleanly; only SLOT3_WPRIME enables W'
        for (var mode = 0; mode <= 6 && ok; mode += 1) {
            Properties.setValue("powerThirdSlot", mode);
            s.reloadSettings();
            var expWp = (mode == TelemetrySession.SLOT3_WPRIME);
            if (s.powerThirdSlot != mode || s.wPrimeEnabled != expWp) {
                ok = false;
                err = "Unexpected powerThirdSlot=" + s.powerThirdSlot + " wPrimeEnabled=" + s.wPrimeEnabled + " for mode=" + mode;
            }
        }
        // Unknown enum falls back to SLOT3_WPRIME
        if (ok) {
            Properties.setValue("powerThirdSlot", 99);
            s.reloadSettings();
            if (s.powerThirdSlot != TelemetrySession.SLOT3_WPRIME || !s.wPrimeEnabled) {
                ok = false;
                err = "Expected unknown powerThirdSlot=99 to fall back to SLOT3_WPRIME";
            }
        }

        // 2. All 3 gradeSubSlot modes + invalid fallback
        for (var gm = 0; gm <= 2 && ok; gm += 1) {
            Properties.setValue("gradeSubSlot", gm);
            s.reloadSettings();
            if (s.gradeSubSlot != gm) {
                ok = false;
                err = "Unexpected gradeSubSlot=" + s.gradeSubSlot + " for mode=" + gm;
            }
        }
        if (ok) {
            Properties.setValue("gradeSubSlot", 99);
            s.reloadSettings();
            if (s.gradeSubSlot != TelemetrySession.GRADE_SUB_WEDGE) {
                ok = false;
                err = "Expected unknown gradeSubSlot=99 to fall back to GRADE_SUB_WEDGE";
            }
        }

        // 3. On-device Menu2 full cycles & non-empty localized labels
        if (ok) {
            var cur3 = TelemetrySession.SLOT3_WPRIME;
            for (var k = 0; k < 7; k += 1) {
                if (VeloGlanceSettingsMenu.formatThirdSlotLabel(cur3).length() == 0) {
                    ok = false;
                    err = "Empty Menu2 label for powerThirdSlot=" + cur3;
                    break;
                }
                cur3 = VeloGlanceSettingsMenu.nextInCycle(cur3, VeloGlanceSettingsMenu.SLOT3_CHOICES);
            }
            if (ok && cur3 != TelemetrySession.SLOT3_WPRIME) {
                ok = false;
                err = "Expected 7-step SLOT3_CHOICES cycle to wrap back to SLOT3_WPRIME";
            }
        }
        if (ok) {
            var g1 = VeloGlanceSettingsMenu.nextInCycle(0, VeloGlanceSettingsMenu.GRADE_SUB_CHOICES);
            var g2 = VeloGlanceSettingsMenu.nextInCycle(g1, VeloGlanceSettingsMenu.GRADE_SUB_CHOICES);
            var g3 = VeloGlanceSettingsMenu.nextInCycle(g2, VeloGlanceSettingsMenu.GRADE_SUB_CHOICES);
            if (g1 != 1 || g2 != 2 || g3 != 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(2).length() == 0) {
                ok = false;
                err = "Unexpected Menu2 gradeSubSlot 3-step cycle or empty label";
            }
        }

        Properties.setValue("powerThirdSlot", origSlot3);
        Properties.setValue("gradeSubSlot", origGradeSub);

        if (!ok) {
            logger.error(err);
            return false;
        }
        logger.debug("7-option powerThirdSlot & 3-option gradeSubSlot cycles passed");
        return true;
    }

    (:test)
    function testIfTssGearSanitizeAndExactNpRestore(logger as Test.Logger) as Boolean {
        // 1. Intensity Factor (IF) & Training Stress Score (TSS) math & null guards
        var if80 = TelemetrySession.computeIntensityFactor(200.0d, 250);
        if (if80 == null || ((if80 as Float) - 0.80).abs() > 0.005 ||
            TelemetrySession.computeIntensityFactor(null, 250) != null ||
            TelemetrySession.computeIntensityFactor(200.0d, 0) != null) {
            logger.error("Unexpected computeIntensityFactor result: " + if80);
            return false;
        }
        // 1h at FTP (250W / 250W) == exact 100 TSS; 30min at IF=0.80 == exact 32 TSS
        var tss100 = TelemetrySession.computeTss(250.0d, 250, 3600);
        var tss32 = TelemetrySession.computeTss(200.0d, 250, 1800);
        if (tss100 != 100 || tss32 != 32 ||
            TelemetrySession.computeTss(250.0d, 250, 0) != null ||
            TelemetrySession.computeTss(null, 250, 3600) != null) {
            logger.error("Unexpected computeTss result: tss100=" + tss100 + " tss32=" + tss32);
            return false;
        }

        // 2. PowerEngine.restoreNpState restores normalizedPowerExact for seamless post-restart IF/TSS
        var pe = new PowerEngine(250, 3);
        if (!pe.restoreNpState(3906250000.0d, 1, 250, 3600) ||
            pe.normalizedPowerExact == null ||
            TelemetrySession.computeTss(pe.normalizedPowerExact, 250, 3600) != 100) {
            logger.error("Expected restoreNpState to restore normalizedPowerExact -> TSS=100");
            return false;
        }

        // 3. Electronic shifting gear sanitization (2x12, missing max fallback, 1x, invalid sentinels)
        var g2x = TelemetrySession.sanitizeGear(2, 2, 1, 3, 2);
        var gRear = TelemetrySession.sanitizeGear(9, 12, 7, 13, 12);
        var gNoMax = TelemetrySession.sanitizeGear(11, null, 7, 13, 12);
        var gBad = TelemetrySession.sanitizeGear(0, 12, 7, 13, 12);
        var gSentinel = TelemetrySession.sanitizeGear(255, 12, 7, 13, 12);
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
}
