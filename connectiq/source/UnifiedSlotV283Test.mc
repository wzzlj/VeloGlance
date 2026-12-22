// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test、MetricSlot、TelemetrySession、UpperRightRenderer、RenderMetrics、PowerEngine 与 VeloGlanceSettingsMenu
// [OUTPUT]: 导出 UnifiedSlotV283Test 模块，覆盖 v2.8.3 无损迁移、22 项统一展示顺序、隐藏保留原值、3 栏几何、PowerEngine.getZoneForWatts 及纯单层菜单动态槽位显隐与原地循环单测
// [POS]: connectiq/source 的 v2.8.3 统一槽位专项单元测试模块，由 verify.sh Gate 4 执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.Test;

module UnifiedSlotV283Test {
    (:test)
    function testRideEF(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        s.avgHrVal = 150;
        if (!s.efficiencyText().equals("--")) { return false; }
        s.powerEngine.normalizedPowerExact = 212.6d;
        s.hrVal = 180;
        if (!s.efficiencyText().equals("1.42")) { return false; }
        s.avgHrVal = 0;
        return s.efficiencyText().equals("--");
    }

    (:test)
    function testCategoryOrderExact22MetricsNoDescent(logger as Test.Logger) as Boolean {
        var order = MetricSlot.METRIC_ORDER as Array<Number>;
        var n = order.size();
        if (n != 22) {
            logger.error("Unexpected unified metric pool count");
            return false;
        }
        // Retired Total Descent (17) MUST be rejected and normalized to fallback
        if (MetricSlot.isValidMetricId(17) ||
            MetricSlot.normalizeMetricId(17, MetricSlot.METRIC_ASCENT) != MetricSlot.METRIC_ASCENT) {
            logger.error("Retired ID 17 (Total Descent) must be invalid");
            return false;
        }
        // Canonical order anchors: NP first, W' at 7, Distance at 13, Gear last
        var has17 = false;
        for (var i = 0; i < n; i += 1) {
            if (order[i] == 17) { has17 = true; }
        }
        if (MetricSlot.isValidMetricId(20) ||
            MetricSlot.normalizeMetricId(20, MetricSlot.METRIC_NP) != MetricSlot.METRIC_WIND_SPEED ||
            MetricSlot.mapLegacyRightSlot(2) != MetricSlot.METRIC_WIND_SPEED ||
            order[10] != MetricSlot.METRIC_EF || order[20] != MetricSlot.METRIC_WIND_SPEED || has17 ||
            order[0] != MetricSlot.METRIC_NP ||
            order[7] != MetricSlot.METRIC_WPRIME ||
            order[13] != MetricSlot.METRIC_DIST ||
            order[21] != MetricSlot.METRIC_GEAR) {
            logger.error("Unexpected METRIC_ORDER anchors");
            return false;
        }
        return true;
    }

    (:test)
    function testV2ToV3LosslessMigration(logger as Test.Logger) as Boolean {
        var origVer = TelemetrySession.coerceNumberProp(Properties.getValue("settingsVersion"), 0);
        var origRL = TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3);
        var origR1 = TelemetrySession.resolveMetricProp("rightSlot1", MetricSlot.METRIC_GRADE);
        var origR2 = TelemetrySession.resolveMetricProp("rightSlot2", MetricSlot.METRIC_GEAR);
        var origPC = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
        var origBC = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        var origBL = TelemetrySession.resolveMetricProp("bottomSlotLeft", MetricSlot.METRIC_DIST);
        var origBM = TelemetrySession.resolveMetricProp("bottomSlotMid", MetricSlot.METRIC_ASCENT);
        var origBR = TelemetrySession.resolveMetricProp("bottomSlotRight", MetricSlot.METRIC_ALTITUDE);
        var origOT = Properties.getValue("rightSlotTop");
        var origOB = Properties.getValue("gradeSubSlot");
        var origOBM = Properties.getValue("bottomMid");
        var origOBR = Properties.getValue("bottomRight");

        var ok = true;
        // Case A: default Grade Num (5) + Wedge (0) -> 1-slot Grade (13); Bottom Descent (3) -> Ascent (14)
        Properties.setValue("settingsVersion", 2);
        Properties.setValue("rightSlotTop", 5);
        Properties.setValue("gradeSubSlot", 0);
        Properties.setValue("bottomMid", 3);
        Properties.setValue("bottomRight", 5);
        var s = new TelemetrySession();
        if (s.rightLayout != 1 || s.rightSlot1 != MetricSlot.METRIC_GRADE ||
            s.bottomSlotCount != 3 || s.bottomSlotLeft != MetricSlot.METRIC_DIST ||
            s.bottomSlotMid != MetricSlot.METRIC_ASCENT || s.bottomSlotRight != MetricSlot.METRIC_DEST) {
            ok = false;
        }

        // Case B: custom Gear (1) + %FTP (6) -> 2-slot [Gear, %FTP]
        if (ok) {
            Properties.setValue("settingsVersion", 2);
            Properties.setValue("rightSlotTop", 1);
            Properties.setValue("gradeSubSlot", 6);
            s.migrateLegacySettingsOnce();
            s.reloadSettings();
            if (s.rightLayout != 2 || s.rightSlot1 != MetricSlot.METRIC_GEAR || s.rightSlot2 != MetricSlot.METRIC_PCT_FTP) {
                ok = false;
            }
        }

        // Case C: single active W/kg (4) + legacy Off (7) -> 1-slot W/kg
        if (ok) {
            Properties.setValue("settingsVersion", 2);
            Properties.setValue("rightSlotTop", 4);
            Properties.setValue("gradeSubSlot", 7);
            s.migrateLegacySettingsOnce();
            s.reloadSettings();
            if (s.rightLayout != 1 || s.rightSlot1 != MetricSlot.METRIC_WKG) {
                ok = false;
            }
        }

        // Case D: double legacy Off (7, 7) -> 1-slot Grade (no Off option in v2.8.3)
        if (ok) {
            Properties.setValue("settingsVersion", 2);
            Properties.setValue("rightSlotTop", 7);
            Properties.setValue("gradeSubSlot", 7);
            s.migrateLegacySettingsOnce();
            s.reloadSettings();
            if (s.rightLayout != 1 || s.rightSlot1 != MetricSlot.METRIC_GRADE) {
                ok = false;
            }
        }

        // Case E: fresh v2.8.4 install with phone-configured v3 settings must NOT be wiped on first run
        if (ok) {
            Properties.setValue("settingsVersion", 0);
            Properties.setValue("rightSlotTop", 5);
            Properties.setValue("gradeSubSlot", 0);
            Properties.setValue("bottomMid", 0);
            Properties.setValue("bottomRight", 1);
            Properties.setValue("rightLayout", 3);
            Properties.setValue("rightSlot1", MetricSlot.METRIC_WKG);
            Properties.setValue("powerSubCount", 2);
            Properties.setValue("bottomSlotCount", 1);
            Properties.setValue("bottomSlotLeft", MetricSlot.METRIC_VAM);
            Properties.setValue("bottomSlotMid", MetricSlot.METRIC_LAP_ASCENT);
            Properties.setValue("bottomSlotRight", MetricSlot.METRIC_DEST);
            s.migrateLegacySettingsOnce();
            s.reloadSettings();
            if (TelemetrySession.coerceNumberProp(Properties.getValue("settingsVersion"), 0) != 3 ||
                s.rightLayout != 3 || s.rightSlot1 != MetricSlot.METRIC_WKG || s.powerSubCount != 2 ||
                s.bottomSlotCount != 1 || s.bottomSlotLeft != MetricSlot.METRIC_VAM ||
                s.bottomSlotMid != MetricSlot.METRIC_LAP_ASCENT || s.bottomSlotRight != MetricSlot.METRIC_DEST) {
                ok = false;
            }
        }

        // Current settings may still contain retired ID 20 in a hidden slot.
        Properties.setValue("rightSlot2", 20);
        s.reloadSettings();
        if (s.rightSlot2 != MetricSlot.METRIC_WIND_SPEED ||
            TelemetrySession.coerceNumberProp(Properties.getValue("rightSlot2"), -1) != MetricSlot.METRIC_WIND_SPEED) {
            ok = false;
        }

        Properties.setValue("settingsVersion", origVer);
        Properties.setValue("rightLayout", origRL);
        Properties.setValue("rightSlot1", origR1);
        Properties.setValue("rightSlot2", origR2);
        Properties.setValue("powerSubCount", origPC);
        Properties.setValue("bottomSlotCount", origBC);
        Properties.setValue("bottomSlotLeft", origBL);
        Properties.setValue("bottomSlotMid", origBM);
        Properties.setValue("bottomSlotRight", origBR);
        if (origOT != null) { Properties.setValue("rightSlotTop", origOT); }
        if (origOB != null) { Properties.setValue("gradeSubSlot", origOB); }
        if (origOBM != null) { Properties.setValue("bottomMid", origOBM); }
        if (origOBR != null) { Properties.setValue("bottomRight", origOBR); }

        if (!ok) { logger.error("v2 -> v3 lossless migration failed"); return false; }
        return true;
    }

    (:test)
    function testHideAndRestorePreservesSlotSelections(logger as Test.Logger) as Boolean {
        var origPC = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
        var origPM = TelemetrySession.resolveMetricProp("powerSubMid", MetricSlot.METRIC_LP);
        var origBC = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        var origBL = TelemetrySession.resolveMetricProp("bottomSlotLeft", MetricSlot.METRIC_DIST);

        var s = new TelemetrySession();
        Properties.setValue("powerSubMid", MetricSlot.METRIC_TSS);
        Properties.setValue("bottomSlotLeft", MetricSlot.METRIC_VAM);
        Properties.setValue("powerSubCount", 0);
        Properties.setValue("bottomSlotCount", 0);
        s.reloadSettings();
        var ok = (s.powerSubCount == 0 && s.bottomSlotCount == 0 &&
                  s.powerSubMid == MetricSlot.METRIC_TSS && s.bottomSlotLeft == MetricSlot.METRIC_VAM);
        // Re-enable both areas -> prior selections restored immediately!
        Properties.setValue("powerSubCount", 3);
        Properties.setValue("bottomSlotCount", 3);
        s.reloadSettings();
        ok = ok && (s.powerSubCount == 3 && s.bottomSlotCount == 3 &&
                    s.powerSubMid == MetricSlot.METRIC_TSS && s.bottomSlotLeft == MetricSlot.METRIC_VAM);

        Properties.setValue("powerSubCount", origPC);
        Properties.setValue("powerSubMid", origPM);
        Properties.setValue("bottomSlotCount", origBC);
        Properties.setValue("bottomSlotLeft", origBL);
        if (!ok) { logger.error("Expected hidden slot values preserved across Off -> On"); return false; }
        return true;
    }

    (:test)
    function testTripleSlotGeometryAndPowerZoneLookup(logger as Test.Logger) as Boolean {
        var rm = new RenderMetrics();
        rm.speedRightX = 150;
        rm.applyCanvasLayout(246, 322);
        var t0 = UpperRightRenderer.getTripleSlotTop(rm, 0);
        var t1 = UpperRightRenderer.getTripleSlotTop(rm, 1);
        var t2 = UpperRightRenderer.getTripleSlotTop(rm, 2);
        var h3 = UpperRightRenderer.getTripleSlotH(rm);
        if (t0 != rm.speedY || t1 < t0 + h3 || t2 < t1 + h3 || t2 + h3 > UpperRightRenderer.getAreaBot(rm)) {
            logger.error("Triple-slot geometry out of bounds");
            return false;
        }
        var pe = new PowerEngine(250, 3);
        if (pe.getZoneForWatts(null) != 0 || pe.getZoneForWatts(0) != 0 ||
            pe.getZoneForWatts(100) != 1 || pe.getZoneForWatts(250) != 4 || pe.getZoneForWatts(450) != 7) {
            logger.error("Unexpected PowerEngine.getZoneForWatts mapping");
            return false;
        }
        return true;
    }

    (:test)
    function testSingleLevelMenuDynamicSlotsAndInlineCycle(logger as Test.Logger) as Boolean {
        // 1. Incremental slot sync updates only target group without touching anchor or sibling items
        var origRL = TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3);
        var origPC = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
        var origBC = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        Properties.setValue("rightLayout", 1);
        Properties.setValue("powerSubCount", 3);
        Properties.setValue("bottomSlotCount", 3);

        var menu = new VeloGlanceSettingsMenu();
        var ok = (menu.findItemById(:rightSlot1) >= 0 &&
                  menu.findItemById(:rightSlot2) < 0 &&
                  menu.findItemById(:rightSlot3) < 0);
        var rlIdx = menu.findItemById(:rightLayout);
        Properties.setValue("rightLayout", 3);
        menu.syncTailAfter(:rightLayout, 1);
        ok = ok && (menu.findItemById(:rightLayout) == rlIdx &&
                    menu.findItemById(:rightSlot1) == rlIdx + 1 &&
                    menu.findItemById(:rightSlot2) == rlIdx + 2 &&
                    menu.findItemById(:rightSlot3) == rlIdx + 3);
        Properties.setValue("rightLayout", 1);
        menu.syncTailAfter(:rightLayout, 1);
        ok = ok && (menu.findItemById(:rightLayout) == rlIdx &&
                    menu.findItemById(:rightSlot2) < 0 &&
                    menu.findItemById(:rightSlot3) < 0);

        var pcIdx = menu.findItemById(:powerSubCount);
        Properties.setValue("powerSubCount", 0);
        menu.syncTailAfter(:powerSubCount, 2);
        ok = ok && (menu.findItemById(:powerSubCount) == pcIdx &&
                    menu.findItemById(:powerSubLeft) < 0 &&
                    menu.findItemById(:powerSubMid) < 0 &&
                    menu.findItemById(:powerSubRight) < 0);
        Properties.setValue("powerSubCount", 2);
        menu.syncTailAfter(:powerSubCount, 2);
        ok = ok && (menu.findItemById(:powerSubCount) == pcIdx &&
                    menu.findItemById(:powerSubLeft) == pcIdx + 1 &&
                    menu.findItemById(:powerSubMid) == pcIdx + 2 &&
                    menu.findItemById(:powerSubRight) < 0);

        var bcIdx = menu.findItemById(:bottomSlotCount);
        Properties.setValue("bottomSlotCount", 1);
        menu.syncTailAfter(:bottomSlotCount, 3);
        ok = ok && (menu.findItemById(:bottomSlotCount) == bcIdx &&
                    menu.findItemById(:bottomSlotLeft) == bcIdx + 1 &&
                    menu.findItemById(:bottomSlotMid) < 0 &&
                    menu.findItemById(:bottomSlotRight) < 0 &&
                    menu.findItemById(:criticalPower) == bcIdx + 2);

        Properties.setValue("rightLayout", origRL);
        Properties.setValue("powerSubCount", origPC);
        Properties.setValue("bottomSlotCount", origBC);
        if (!ok) {
            logger.error("Incremental slot group sync failed");
            return false;
        }

        // 2. Favorite bit counting & full 22-step inline cycle wraps cleanly back to start
        if (VeloGlanceSettingsMenu.countFavoriteBits(0) != 0 ||
            VeloGlanceSettingsMenu.countFavoriteBits((1 << 0) | (1 << 13) | (1 << 22)) != 3 ||
            VeloGlanceSettingsMenu.formatQuickMetricsOnLabel(0).length() == 0 ||
            VeloGlanceSettingsMenu.formatQuickMetricsOnLabel(10).length() == 0) {
            logger.error("Favorite count formatting failed");
            return false;
        }
        var cur = MetricSlot.METRIC_NP;
        for (var i = 0; i < 22; i += 1) {
            cur = VeloGlanceSettingsMenu.nextMetricId(cur, false, 0);
        }
        if (cur != MetricSlot.METRIC_NP) {
            logger.error("22-step inline cycle did not wrap back to METRIC_NP");
            return false;
        }
        // Single-bit mask stays on the only checked metric
        if (VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_GRADE, true, (1 << MetricSlot.METRIC_GRADE)) != MetricSlot.METRIC_GRADE) {
            logger.error("Single-bit favorite mask should stay on the checked metric");
            return false;
        }
        return true;
    }
}
