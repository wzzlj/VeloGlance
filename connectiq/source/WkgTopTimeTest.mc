// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test、EnvironmentEngine、MetricSlot、UpperRightRenderer、LayoutMetrics、RenderMetrics、TelemetryBands 与 TelemetrySession
// [OUTPUT]: 导出 WkgTopTimeTest 模块，覆盖体重清洗、功体比、%FTP 与窗口同步、22 项统一配色/交叉链/气象门控/几何不变量与顶栏双模式 VM 单测
// [POS]: connectiq/source 的功体比、%FTP 与顶栏时间切换单元测试模块，由 verify.sh Gate 4 执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.Test;

module WkgTopTimeTest {
    (:test)
    function testWeightSanitizeAndWattsPerKgMath(logger as Test.Logger) as Boolean {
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
        var r4 = EnvironmentEngine.computeWattsPerKg(280, 70.0);
        var r0 = EnvironmentEngine.computeWattsPerKg(0, 70.0);
        var rCap = EnvironmentEngine.computeWattsPerKg(2500, 20.0);
        if (r4 == null || ((r4 as Float) - 4.0).abs() > 0.01 ||
            r0 == null || (r0 as Float) != 0.0 ||
            rCap == null || ((rCap as Float) - 99.9).abs() > 0.01) {
            logger.error("Unexpected computeWattsPerKg values");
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
        return true;
    }

    (:test)
    function testWkgSubSlotFormattingAndWindowSync(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        var rm = new RenderMetrics();
        var slot = [0, "", "--", "", -1, 0, 0, -1] as Array<Object>;

        s.wkgVal = null;
        MetricSlot.fillInline(MetricSlot.METRIC_WKG, s, rm, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, LayoutMetrics.DAY_ZONE_COLORS, false, slot);
        if (!(slot[2] as String).equals("--") || (slot[3] as String).length() != 0) {
            logger.error("Expected null wkgVal to render '--' with no suffix");
            return false;
        }
        s.wkgVal = 3.8;
        MetricSlot.fillInline(MetricSlot.METRIC_WKG, s, rm, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, LayoutMetrics.DAY_ZONE_COLORS, false, slot);
        if (!(slot[2] as String).equals("3.8") || !(slot[3] as String).equals("W/kg")) {
            logger.error("Expected W/kg inline descriptor ['3.8', 'W/kg']");
            return false;
        }
        s.activeWeightKg = 80.0;
        var w300 = EnvironmentEngine.computeWattsPerKg(300, s.activeWeightKg);
        var w0 = EnvironmentEngine.computeWattsPerKg(0, s.activeWeightKg);
        if (w300 == null || ((w300 as Float) - 3.75).abs() > 0.01 || w0 == null || (w0 as Float) != 0.0) {
            logger.error("Unexpected W/kg window sync calculation");
            return false;
        }
        return true;
    }

    (:test)
    function testTopTimeModePropAndDurationFormatting(logger as Test.Logger) as Boolean {
        var origMode = TelemetrySession.resolveBoundedProp("topTimeMode", 0, 0, 1);
        var ok = true;
        var s = new TelemetrySession();
        Properties.setValue("topTimeMode", TelemetrySession.TOP_TIME_RIDE_ELAPSED);
        s.reloadSettings();
        if (s.topTimeMode != TelemetrySession.TOP_TIME_RIDE_ELAPSED) { ok = false; }
        if (ok) {
            Properties.setValue("topTimeMode", 99);
            s.reloadSettings();
            if (s.topTimeMode != TelemetrySession.TOP_TIME_LAP_RIDE) { ok = false; }
        }
        if (ok && (!TelemetryBands.formatLapHourStr(3723).equals("1") ||
            !TelemetryBands.formatLapMinSecStr(3723).equals("02:03") ||
            !TelemetryBands.formatLapHourStr(930).equals("") ||
            !TelemetryBands.formatLapMinSecStr(930).equals("15:30") ||
            !TelemetryBands.getElapsedDurationStr(3725).equals("1:02:05"))) {
            ok = false;
        }
        Properties.setValue("topTimeMode", origMode);
        if (!ok) { logger.error("TopTimeMode test failed"); return false; }
        return true;
    }

    (:test)
    function testUpperRightColorsCrossChainAndDualSlotGeometry(logger as Test.Logger) as Boolean {
        if (MetricSlot.resolveFrontGearColor(2, 2, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_BIG ||
            MetricSlot.resolveFrontGearColor(1, 2, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_SMALL ||
            MetricSlot.resolveFrontGearColor(2, 3, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_GEAR_MID ||
            MetricSlot.resolveFrontGearColor(2, 2, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_BIG ||
            MetricSlot.resolveFrontGearColor(1, 2, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_SMALL ||
            MetricSlot.resolveFrontGearColor(2, 3, LayoutMetrics.NIGHT_FG, true) != LayoutMetrics.NIGHT_GEAR_MID ||
            MetricSlot.resolveFrontGearColor(null, null, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_FG ||
            MetricSlot.resolveFrontGearColor(1, 1, LayoutMetrics.DAY_FG, false) != LayoutMetrics.DAY_FG) {
            logger.error("Unexpected front gear semantic colors");
            return false;
        }
        if (!MetricSlot.isCrossChain(2, 2, 1, 12) || !MetricSlot.isCrossChain(2, 2, 2, 12) ||
            !MetricSlot.isCrossChain(1, 2, 11, 12) || !MetricSlot.isCrossChain(1, 2, 12, 12) ||
            !MetricSlot.isCrossChain(3, 3, 1, 10) || !MetricSlot.isCrossChain(1, 3, 9, 10)) {
            logger.error("Expected cross-chain detection on extreme combos");
            return false;
        }
        if (MetricSlot.isCrossChain(2, 2, 3, 12) || MetricSlot.isCrossChain(1, 2, 10, 12) ||
            MetricSlot.isCrossChain(2, 3, 1, 10) || MetricSlot.isCrossChain(null, 1, 1, 12) ||
            MetricSlot.isCrossChain(1, 1, 12, 12) || MetricSlot.isCrossChain(2, 2, 1, 6)) {
            logger.error("Unexpected false positive in cross-chain detection");
            return false;
        }
        if (MetricSlot.resolveGradeTextColor(null, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_MUTED ||
            MetricSlot.resolveGradeTextColor(0.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_FG ||
            MetricSlot.resolveGradeTextColor(0.9, LayoutMetrics.NIGHT_FG, LayoutMetrics.NIGHT_MUTED, true) != LayoutMetrics.NIGHT_FG ||
            MetricSlot.resolveGradeTextColor(-1.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_DOWN ||
            MetricSlot.resolveGradeTextColor(1.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_MILD ||
            MetricSlot.resolveGradeTextColor(3.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_MOD ||
            MetricSlot.resolveGradeTextColor(6.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_STEEP ||
            MetricSlot.resolveGradeTextColor(9.0, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED, false) != LayoutMetrics.DAY_GRADE_HARD ||
            MetricSlot.resolveGradeTextColor(12.0, LayoutMetrics.NIGHT_FG, LayoutMetrics.NIGHT_MUTED, true) != LayoutMetrics.NIGHT_GRADE_EXTR) {
            logger.error("Unexpected resolveGradeTextColor mapping");
            return false;
        }
        if (MetricSlot.resolvePowerZoneValueColor(false, 4, LayoutMetrics.DAY_ZONE_COLORS, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED) != LayoutMetrics.DAY_MUTED ||
            MetricSlot.resolvePowerZoneValueColor(true, 0, LayoutMetrics.DAY_ZONE_COLORS, LayoutMetrics.DAY_FG, LayoutMetrics.DAY_MUTED) != LayoutMetrics.DAY_FG) {
            logger.error("Unexpected null/no-zone power metric card color");
            return false;
        }
        var tiers = [
            [246, 322, 27, 15, 20, 150],
            [282, 470, 29, 17, 23, 167],
            [420, 600, 42, 24, 32, 251],
            [480, 800, 48, 28, 36, 286]
        ];
        var rm = new RenderMetrics();
        for (var t = 0; t < tiers.size(); t += 1) {
            var cfg = tiers[t] as Array<Number>;
            rm.hGrade = cfg[2]; rm.bSubVal = cfg[3]; rm.hSubVal = cfg[4]; rm.speedRightX = cfg[5];
            rm.applyCanvasLayout(cfg[0], cfg[1]);
            var divX = UpperRightRenderer.getDividerX(rm);
            var slotL = UpperRightRenderer.getSlotL(rm);
            var top1 = UpperRightRenderer.getDualSlotTop(rm, true);
            var top2 = UpperRightRenderer.getDualSlotTop(rm, false);
            var slotH = UpperRightRenderer.getDualSlotH(rm);
            if (divX <= rm.speedRightX || slotL <= divX || top1 != rm.speedY ||
                top1 + slotH + rm.sx(6) > top2 || top2 + slotH >= rm.p2Y - rm.sx(2)) {
                logger.error("UpperRight divider/dual-slot invariant failed at " + cfg[0] + "x" + cfg[1]);
                return false;
            }
        }
        return true;
    }

    (:test)
    function testPctFtpMathWindowSyncAndActiveSlotSensorGate(logger as Test.Logger) as Boolean {
        if (EnvironmentEngine.computePctFtp(null, 250) != null ||
            EnvironmentEngine.computePctFtp(-5, 250) != null ||
            EnvironmentEngine.computePctFtp(250, 0) != null ||
            EnvironmentEngine.computePctFtp(0, 250) != 0 ||
            EnvironmentEngine.computePctFtp(250, 250) != 100 ||
            EnvironmentEngine.computePctFtp(300, 250) != 120 ||
            EnvironmentEngine.computePctFtp(201, 300) != 67 ||
            EnvironmentEngine.computePctFtp(2500, 50) != 999) {
            logger.error("Unexpected computePctFtp values");
            return false;
        }
        var s = new TelemetrySession();
        s.rightLayout = MetricSlot.RIGHT_LAYOUT_1;
        s.rightSlot1 = MetricSlot.METRIC_GRADE;
        s.rightSlot2 = MetricSlot.METRIC_WIND_SPEED;
        s.rightSlot3 = MetricSlot.METRIC_LR;
        s.powerSubCount = 0;
        s.powerSubLeft = MetricSlot.METRIC_LR;
        s.bottomSlotCount = 0;
        s.bottomSlotLeft = MetricSlot.METRIC_WIND_SPEED;
        if (s.usesMetric(MetricSlot.METRIC_WIND_SPEED) || s.usesMetric(MetricSlot.METRIC_LR)) {
            logger.error("Hidden slots must NOT trigger ANT+ or Weather demand gate");
            return false;
        }
        s.rightLayout = MetricSlot.RIGHT_LAYOUT_2;
        if (!s.usesMetric(MetricSlot.METRIC_WIND_SPEED) || s.usesMetric(MetricSlot.METRIC_LR)) {
            logger.error("Active slot 2 should enable Weather while hidden slot 3 stays off");
            return false;
        }
        s.rightLayout = MetricSlot.RIGHT_LAYOUT_1;
        s.bottomSlotCount = 1;
        if (!s.usesMetric(MetricSlot.METRIC_WIND_SPEED)) {
            logger.error("Active bottomSlotLeft should enable Weather");
            return false;
        }
        return true;
    }

    (:test)
    function testDuplicateMetricAcrossRegionsAllowed(logger as Test.Logger) as Boolean {
        var origR1 = TelemetrySession.resolveMetricProp("rightSlot1", MetricSlot.METRIC_GRADE);
        var origPL = TelemetrySession.resolveMetricProp("powerSubLeft", MetricSlot.METRIC_NP);
        var origBL = TelemetrySession.resolveMetricProp("bottomSlotLeft", MetricSlot.METRIC_DIST);
        var s = new TelemetrySession();
        Properties.setValue("rightSlot1", MetricSlot.METRIC_WKG);
        Properties.setValue("powerSubLeft", MetricSlot.METRIC_WKG);
        Properties.setValue("bottomSlotLeft", MetricSlot.METRIC_WKG);
        s.reloadSettings();
        var ok = (s.rightSlot1 == MetricSlot.METRIC_WKG && s.powerSubLeft == MetricSlot.METRIC_WKG && s.bottomSlotLeft == MetricSlot.METRIC_WKG);
        Properties.setValue("rightSlot1", origR1);
        Properties.setValue("powerSubLeft", origPL);
        Properties.setValue("bottomSlotLeft", origBL);
        if (!ok) { logger.error("Expected duplicate metric across regions allowed"); return false; }
        return true;
    }
}
