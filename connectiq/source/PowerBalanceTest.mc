// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test 与 PowerBalanceEngine、TelemetrySession、VeloGlanceSettingsMenu
// [OUTPUT]: 导出 PowerBalanceTest 模块，覆盖双边 ANT+ 3 秒滑动平均、无效脚/停脚超时清理与可扩展第三栏位迁移/循环测试
// [POS]: connectiq/source 的功率副行第三栏位与左右平衡单元测试集，与 SpeedSanityTest、SessionSanityTest 共同构成 VM 质量门禁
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
    function testPowerThirdSlotMigrationAndSettingsCycle(logger as Test.Logger) as Boolean {
        var origSlot = TelemetrySession.SLOT3_WPRIME;
        var origWp = true;
        try { origSlot = TelemetrySession.coerceNumberProp(Properties.getValue("powerThirdSlot"), 0); } catch (e) {}
        try {
            var r = Properties.getValue("enableWPrime");
            if (r instanceof Boolean) { origWp = r; }
        } catch (e) {}

        var ok = true;
        var err = "";

        // 1. Legacy v2.5.0 user (enableWPrime=false, powerThirdSlot=0) migrates one-way to SLOT3_OFF
        Properties.setValue("powerThirdSlot", TelemetrySession.SLOT3_WPRIME);
        Properties.setValue("enableWPrime", false);
        var s = new TelemetrySession();
        if (s.powerThirdSlot != TelemetrySession.SLOT3_OFF || s.wPrimeEnabled) {
            ok = false;
            err = "Expected legacy enableWPrime=false to migrate to SLOT3_OFF";
        }

        // 2. Subsequent switch back to SLOT3_WPRIME must stick (enableWPrime was normalized to true)
        if (ok) {
            Properties.setValue("powerThirdSlot", TelemetrySession.SLOT3_WPRIME);
            s.reloadSettings();
            if (s.powerThirdSlot != TelemetrySession.SLOT3_WPRIME || !s.wPrimeEnabled) {
                ok = false;
                err = "Expected switch back to SLOT3_WPRIME to re-enable W' cleanly";
            }
        }

        // 3. Switch to SLOT3_LR_BALANCE disables W' and exposes L/R balance output
        if (ok) {
            Properties.setValue("powerThirdSlot", TelemetrySession.SLOT3_LR_BALANCE);
            s.reloadSettings();
            if (s.powerThirdSlot != TelemetrySession.SLOT3_LR_BALANCE || s.wPrimeEnabled) {
                ok = false;
                err = "Expected SLOT3_LR_BALANCE to activate L/R mode and disable W'";
            }
        }

        // 4. Unknown enum value safely falls back to SLOT3_WPRIME
        if (ok) {
            Properties.setValue("powerThirdSlot", 99);
            s.reloadSettings();
            if (s.powerThirdSlot != TelemetrySession.SLOT3_WPRIME) {
                ok = false;
                err = "Expected unknown slot3 enum=99 to fall back to SLOT3_WPRIME";
            }
        }

        // 5. On-device Menu2 cycle order & non-empty localized labels
        if (ok) {
            var c1 = VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.SLOT3_WPRIME, VeloGlanceSettingsMenu.SLOT3_CHOICES);
            var c2 = VeloGlanceSettingsMenu.nextInCycle(c1, VeloGlanceSettingsMenu.SLOT3_CHOICES);
            var c3 = VeloGlanceSettingsMenu.nextInCycle(c2, VeloGlanceSettingsMenu.SLOT3_CHOICES);
            if (c1 != TelemetrySession.SLOT3_OFF || c2 != TelemetrySession.SLOT3_LR_BALANCE || c3 != TelemetrySession.SLOT3_WPRIME ||
                VeloGlanceSettingsMenu.formatThirdSlotLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatThirdSlotLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatThirdSlotLabel(2).length() == 0) {
                ok = false;
                err = "Unexpected Menu2 Slot 3 cycle or empty label";
            }
        }

        // Always restore original properties
        Properties.setValue("powerThirdSlot", origSlot);
        Properties.setValue("enableWPrime", origWp);

        if (!ok) {
            logger.error(err);
            return false;
        }
        logger.debug("Extensible Power Deck Slot 3 migration, fallback & Menu2 cycle passed");
        return true;
    }
}
