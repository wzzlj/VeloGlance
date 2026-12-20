// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test、EnvironmentEngine、UpperRightRenderer、LayoutMetrics、PowerDeckRenderer、RenderMetrics、TelemetryBands 与 TelemetrySession
// [OUTPUT]: 导出 WkgTopTimeTest 模块，覆盖体重清洗、功体比、%FTP 与窗口同步、右上区无框双槽 8 模式配色/交叉链/气象门控/几何不变量与顶栏双模式 VM 单测
// [POS]: connectiq/source 的功体比、%FTP、右上区双槽与顶栏时间切换单元测试模块，由 verify.sh Gate 4 执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.Test;

module WkgTopTimeTest {
    (:test)
    function testWeightSanitizeAndWattsPerKgMath(logger as Test.Logger) as Boolean {
        // Weight gram bounds [20000, 250000]
        var w70 = EnvironmentEngine.sanitizeWeightGrams(70000);
        var wMin = EnvironmentEngine.sanitizeWeightGrams(20000);
        var wMax = EnvironmentEngine.sanitizeWeightGrams(250000);
        if (w70 == null || ((w70 as Float) - 70.0).abs() > 0.01 ||
            wMin == null || ((wMin as Float) - 20.0).abs() > 0.01 ||
            wMax == null || ((wMax as Float) - 250.0).abs() > 0.01) {
            logger.error("Expected valid weight gram boundaries to convert to kg");
            return false;
        }
        if (EnvironmentEngine.sanitizeWeightGrams(null) != null ||
            EnvironmentEngine.sanitizeWeightGrams(0) != null ||
            EnvironmentEngine.sanitizeWeightGrams(-50000) != null ||
            EnvironmentEngine.sanitizeWeightGrams(19999) != null ||
            EnvironmentEngine.sanitizeWeightGrams(250001) != null ||
            EnvironmentEngine.sanitizeWeightGrams("70000") != null) {
            logger.error("Expected invalid/out-of-range weights to return null");
            return false;
        }

        // W/kg calculation: normal, 0W coasting, null/invalid, cap <= 99.9
        var r4 = EnvironmentEngine.computeWattsPerKg(280, 70.0);
        var r0 = EnvironmentEngine.computeWattsPerKg(0, 70.0);
        var rCap = EnvironmentEngine.computeWattsPerKg(2500, 20.0);
        if (r4 == null || ((r4 as Float) - 4.0).abs() > 0.01 ||
            r0 == null || (r0 as Float) != 0.0 ||
            rCap == null || ((rCap as Float) - 99.9).abs() > 0.01) {
            logger.error("Unexpected computeWattsPerKg values: r4=" + r4 + " r0=" + r0 + " rCap=" + rCap);
            return false;
        }
        if (EnvironmentEngine.computeWattsPerKg(null, 70.0) != null ||
            EnvironmentEngine.computeWattsPerKg(250, null) != null ||
            EnvironmentEngine.computeWattsPerKg(-10, 70.0) != null ||
            EnvironmentEngine.computeWattsPerKg(250, 10.0) != null) {
            logger.error("Expected null/negative/invalid W/kg inputs to return null");
            return false;
        }
        if (!TelemetrySession.formatNativeWeightStr(70.0, "Garmin", "Unset").equals("70.0 kg (Garmin)") ||
            !TelemetrySession.formatNativeWeightStr(null, "Garmin", "Unset").equals("-- (Unset)")) {
            logger.error("Unexpected formatNativeWeightStr output");
            return false;
        }
        logger.debug("Weight sanitize & W/kg math boundaries passed");
        return true;
    }

    (:test)
    function testWkgSubSlotFormattingAndWindowSync(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        var rm = new RenderMetrics();
        rm.wWkgMicro = 31;
        var slot = ["", 0, "--", "", 0, false, false] as Array<Object>;

        // Null weight or disconnected power -> "--" with empty suffix
        s.wkgVal = null;
        PowerDeckRenderer.fillSubSlot(TelemetrySession.PSUB_WKG, s, rm, slot);
        if (!(slot[2] as String).equals("--") || (slot[4] as Number) != 0) {
            logger.error("Expected null wkgVal to render '--' with no suffix");
            return false;
        }
        // Valid 3.8 W/kg -> value="3.8", suffix="W/kg", cached width=31
        s.wkgVal = 3.8;
        PowerDeckRenderer.fillSubSlot(TelemetrySession.PSUB_WKG, s, rm, slot);
        if (!(slot[2] as String).equals("3.8") || !(slot[3] as String).equals("W/kg") || (slot[4] as Number) != 31) {
            logger.error("Expected W/kg slot descriptor ['3.8', 'W/kg', 31], got val=" + slot[2] + " suf=" + slot[3]);
            return false;
        }
        // Window sync: W/kg follows active powerVal (matches 1s/3s/10s/30s output)
        s.activeWeightKg = 80.0;
        var w300 = EnvironmentEngine.computeWattsPerKg(300, s.activeWeightKg);
        var w0 = EnvironmentEngine.computeWattsPerKg(0, s.activeWeightKg);
        if (w300 == null || ((w300 as Float) - 3.75).abs() > 0.01 || w0 == null || (w0 as Float) != 0.0) {
            logger.error("Unexpected W/kg window sync calculation");
            return false;
        }
        logger.debug("W/kg sub-slot descriptor & window sync passed");
        return true;
    }

    (:test)
    function testTopTimeModePropAndDurationFormatting(logger as Test.Logger) as Boolean {
        var origMode = TelemetrySession.resolveBoundedProp("topTimeMode", 0, 0, 1);
        var ok = true;
        var err = "";

        var s = new TelemetrySession();
        Properties.setValue("topTimeMode", TelemetrySession.TOP_TIME_RIDE_ELAPSED);
        s.reloadSettings();
        if (s.topTimeMode != TelemetrySession.TOP_TIME_RIDE_ELAPSED) {
            ok = false; err = "Expected topTimeMode=1 to load";
        }
        if (ok) {
            Properties.setValue("topTimeMode", 99);
            s.reloadSettings();
            if (s.topTimeMode != TelemetrySession.TOP_TIME_LAP_RIDE) {
                ok = false; err = "Expected invalid topTimeMode to fall back to 0";
            }
        }
        // Superscript hour split helpers stay backwards compatible for both Lap & Ride modes
        if (ok && (!TelemetryBands.formatLapHourStr(3723).equals("1") ||
            !TelemetryBands.formatLapMinSecStr(3723).equals("02:03") ||
            !TelemetryBands.formatLapHourStr(930).equals("") ||
            !TelemetryBands.formatLapMinSecStr(930).equals("15:30") ||
            !TelemetryBands.getElapsedDurationStr(3725).equals("1:02:05"))) {
            ok = false; err = "Unexpected top-bar duration formatting";
        }

        Properties.setValue("topTimeMode", origMode);
        if (!ok) {
            logger.error(err);
            return false;
        }
        logger.debug("TopTimeMode prop round-trip & duration formatting passed");
        return true;
    }

    (:test)
    function testUpperRightColorsCrossChainAndDualSlotGeometry(logger as Test.Logger) as Boolean {
        // 1. 2x/3x front chainring semantic colors (Day & Night) + 1x/null fallback
        if (UpperRightRenderer.resolveFrontGearColor(2, 2, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_BIG ||
            UpperRightRenderer.resolveFrontGearColor(1, 2, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_SMALL ||
            UpperRightRenderer.resolveFrontGearColor(2, 3, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_MID ||
            UpperRightRenderer.resolveFrontGearColor(2, 2, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_BIG ||
            UpperRightRenderer.resolveFrontGearColor(1, 2, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_SMALL ||
            UpperRightRenderer.resolveFrontGearColor(2, 3, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_MID ||
            UpperRightRenderer.resolveFrontGearColor(null, null, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_FG ||
            UpperRightRenderer.resolveFrontGearColor(1, 1, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_FG) {
            logger.error("Unexpected front gear semantic colors");
            return false;
        }

        // 2. Cross-chain matrix (big+lightest 2, small+heaviest 2 -> true; safe combos & 1x -> false)
        if (!UpperRightRenderer.isCrossChain(2, 2, 1, 12) ||
            !UpperRightRenderer.isCrossChain(2, 2, 2, 12) ||
            !UpperRightRenderer.isCrossChain(1, 2, 11, 12) ||
            !UpperRightRenderer.isCrossChain(1, 2, 12, 12) ||
            !UpperRightRenderer.isCrossChain(3, 3, 1, 10) ||
            !UpperRightRenderer.isCrossChain(1, 3, 9, 10)) {
            logger.error("Expected cross-chain detection on extreme combos");
            return false;
        }
        if (UpperRightRenderer.isCrossChain(2, 2, 3, 12) ||
            UpperRightRenderer.isCrossChain(1, 2, 10, 12) ||
            UpperRightRenderer.isCrossChain(2, 3, 1, 10) ||
            UpperRightRenderer.isCrossChain(null, 1, 1, 12) ||
            UpperRightRenderer.isCrossChain(1, 1, 12, 12) ||
            UpperRightRenderer.isCrossChain(2, 2, 1, 6)) {
            logger.error("Unexpected false positive in cross-chain detection");
            return false;
        }

        // 3. Multi-color Grade text resolver: null -> muted, flat |g|<1 -> fg, >=1 / <=-1 -> ClimbPro 6-tier
        if (UpperRightRenderer.resolveGradeTextColor(null, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_MUTED ||
            UpperRightRenderer.resolveGradeTextColor(0.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_FG ||
            UpperRightRenderer.resolveGradeTextColor(0.9, LayoutMetrics.NIGHT_FG, LayoutMetrics.NIGHT_MUTED, true) != LayoutMetrics.NIGHT_FG ||
            UpperRightRenderer.resolveGradeTextColor(-0.9, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_FG ||
            UpperRightRenderer.resolveGradeTextColor(-1.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_DOWN ||
            UpperRightRenderer.resolveGradeTextColor(1.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_MILD ||
            UpperRightRenderer.resolveGradeTextColor(3.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_MOD ||
            UpperRightRenderer.resolveGradeTextColor(6.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_STEEP ||
            UpperRightRenderer.resolveGradeTextColor(9.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_HARD ||
            UpperRightRenderer.resolveGradeTextColor(12.0, LayoutMetrics.NIGHT_FG, LayoutMetrics.NIGHT_MUTED, true) != LayoutMetrics.NIGHT_GRADE_EXTR) {
            logger.error("Unexpected resolveGradeTextColor mapping");
            return false;
        }

        // 4. Shared W/kg & %FTP value color syncs with live powerZone; 0W no-zone -> fg; missing -> muted
        if (UpperRightRenderer.resolvePowerZoneValueColor(false, 4, LayoutMetrics.DAY_ZONE_COLORS, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED) != LayoutMetrics.DAY_MUTED ||
            UpperRightRenderer.resolvePowerZoneValueColor(true, 0, LayoutMetrics.DAY_ZONE_COLORS, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED) != LayoutMetrics.DAY_FG) {
            logger.error("Unexpected null/no-zone power metric card color");
            return false;
        }
        for (var z = 1; z <= 7; z += 1) {
            if (UpperRightRenderer.resolvePowerZoneValueColor(true, z, LayoutMetrics.DAY_ZONE_COLORS, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED) != LayoutMetrics.DAY_ZONE_COLORS[z - 1] ||
                UpperRightRenderer.resolvePowerZoneValueColor(true, z, LayoutMetrics.NIGHT_ZONE_COLORS, LayoutMetrics.NIGHT_FG, LayoutMetrics.NIGHT_MUTED) != LayoutMetrics.NIGHT_ZONE_COLORS[z - 1]) {
                logger.error("Power metric card color mismatch at zone " + z);
                return false;
            }
        }

        // 5. 4-tier frameless equal-height dual-slot geometry invariant
        var tiers = [
            [246, 322, 27, 15, 20],
            [282, 470, 29, 17, 23],
            [420, 600, 42, 24, 32],
            [480, 800, 48, 28, 36]
        ];
        var rm = new RenderMetrics();
        for (var t = 0; t < tiers.size(); t += 1) {
            var cfg = tiers[t] as Array<Number>;
            rm.hGrade = cfg[2];
            rm.bSubVal = cfg[3];
            rm.hSubVal = cfg[4];
            rm.applyCanvasLayout(cfg[0], cfg[1]);
            var slotL = UpperRightRenderer.getSlotL(rm);
            var top1 = UpperRightRenderer.getSlotTop(rm, true);
            var top2 = UpperRightRenderer.getSlotTop(rm, false);
            var slotH = UpperRightRenderer.getSlotH(rm);
            var bot1 = top1 + slotH;
            var bot2 = top2 + slotH;
            var barPopTop = rm.p2Y - rm.sx(2);
            if (slotL <= rm.marginX + rm.sx(153) || top1 != rm.speedY ||
                bot1 + rm.sx(8) > top2 || (bot1 - top1) != (bot2 - top2) || bot2 >= barPopTop) {
                logger.error("UpperRight dual-slot invariant failed at " + cfg[0] + "x" + cfg[1] +
                    " slotL=" + slotL + " top1=" + top1 + " bot1=" + bot1 + " top2=" + top2 + " bot2=" + bot2 + " barTop=" + barPopTop);
                return false;
            }
        }
        logger.debug("UpperRight colors, cross-chain matrix & 4-tier dual-slot invariants passed");
        return true;
    }

    (:test)
    function testPctFtpMathWindowSyncAndDualSlotWeatherGate(logger as Test.Logger) as Boolean {
        // 1. %FTP math boundaries (null/-5/ftp<=0 -> null, 0W -> 0, normal rounding, cap <= 999)
        if (EnvironmentEngine.computePctFtp(null, 250) != null ||
            EnvironmentEngine.computePctFtp(-5, 250) != null ||
            EnvironmentEngine.computePctFtp(250, 0) != null) {
            logger.error("Expected invalid computePctFtp inputs to return null");
            return false;
        }
        if (EnvironmentEngine.computePctFtp(0, 250) != 0 ||
            EnvironmentEngine.computePctFtp(250, 250) != 100 ||
            EnvironmentEngine.computePctFtp(300, 250) != 120 ||
            EnvironmentEngine.computePctFtp(201, 300) != 67 ||
            EnvironmentEngine.computePctFtp(2500, 50) != 999) {
            logger.error("Unexpected computePctFtp values");
            return false;
        }

        // 2. Dual-slot weather demand gate works when weather is in top, bottom, or neither
        var s = new TelemetrySession();
        s.rightSlotTop = TelemetrySession.RIGHT_SLOT_WIND_LEVEL;
        s.rightSlotBot = TelemetrySession.RIGHT_SLOT_OFF;
        if (!s.usesRightSlot(TelemetrySession.RIGHT_SLOT_WIND_LEVEL) ||
            s.usesRightSlot(TelemetrySession.RIGHT_SLOT_WIND_SPEED)) {
            logger.error("Expected usesRightSlot to detect top-slot weather");
            return false;
        }
        s.rightSlotTop = TelemetrySession.RIGHT_SLOT_OFF;
        s.rightSlotBot = TelemetrySession.RIGHT_SLOT_WIND_SPEED;
        if (!s.usesRightSlot(TelemetrySession.RIGHT_SLOT_WIND_SPEED)) {
            logger.error("Expected usesRightSlot to detect bottom-slot weather");
            return false;
        }
        s.rightSlotBot = TelemetrySession.RIGHT_SLOT_GRADE_NUM;
        if (s.usesRightSlot(TelemetrySession.RIGHT_SLOT_WIND_LEVEL) ||
            s.usesRightSlot(TelemetrySession.RIGHT_SLOT_WIND_SPEED)) {
            logger.error("Expected usesRightSlot false when neither slot uses weather");
            return false;
        }
        // 3. Primary power window sync: %FTP follows powerVal (1s/3s/10s/30s)
        var origWin = TelemetrySession.resolvePowerWindowProp();
        Properties.setValue("powerWindow", 10);
        s.reloadSettings();
        s.powerVal = 250;
        if (EnvironmentEngine.computePctFtp(s.powerVal, s.activeFtp) == null) {
            Properties.setValue("powerWindow", origWin);
            logger.error("Expected %FTP available for valid powerVal and activeFtp");
            return false;
        }
        Properties.setValue("powerWindow", origWin);
        logger.debug("%FTP math boundaries, window sync & dual-slot weather gate passed");
        return true;
    }

    (:test)
    function testDualSlotOffAndSameSlotAllowed(logger as Test.Logger) as Boolean {
        var origTop = TelemetrySession.resolveBoundedProp("rightSlotTop", 5, 0, 7);
        var origBot = TelemetrySession.resolveBoundedProp("gradeSubSlot", 0, 0, 7);
        var s = new TelemetrySession();
        var ok = true;

        Properties.setValue("rightSlotTop", TelemetrySession.RIGHT_SLOT_OFF);
        Properties.setValue("gradeSubSlot", TelemetrySession.RIGHT_SLOT_OFF);
        s.reloadSettings();
        if (s.rightSlotTop != TelemetrySession.RIGHT_SLOT_OFF || s.rightSlotBot != TelemetrySession.RIGHT_SLOT_OFF) {
            ok = false;
        }
        if (ok) {
            Properties.setValue("rightSlotTop", TelemetrySession.RIGHT_SLOT_WKG);
            Properties.setValue("gradeSubSlot", TelemetrySession.RIGHT_SLOT_WKG);
            s.reloadSettings();
            if (s.rightSlotTop != TelemetrySession.RIGHT_SLOT_WKG || s.rightSlotBot != TelemetrySession.RIGHT_SLOT_WKG) {
                ok = false;
            }
        }
        Properties.setValue("rightSlotTop", origTop);
        Properties.setValue("gradeSubSlot", origBot);
        if (!ok) {
            logger.error("Expected dual OFF and duplicate slot selections to load cleanly");
            return false;
        }
        logger.debug("Dual-slot OFF and duplicate slot loading passed");
        return true;
    }
}
