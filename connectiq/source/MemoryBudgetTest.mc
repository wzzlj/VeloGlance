// [INPUT]: 依赖 Toybox.Application.Properties/Lang/System/Test/WatchUi、VeloGlanceView、VeloGlanceSettingsMenu、MetricSlot 与 TrendEngine
// [OUTPUT]: 导出 MemoryBudgetTest 模块，硬断言主视图、满载 3/3/3 原生主 Menu2、ByteArray 趋势环缓与紧凑数组存档载荷的堆增量上限及单层循环筛选 helper
// [POS]: connectiq/source 的永久内存预算回归测试（仅 (:test) 编译进单测包，零 Release 体积）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

module MemoryBudgetTest {
    (:test)
    function testHeapBudgetsFor128kEdge(logger as Test.Logger) as Boolean {
        var origRL = TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3);
        var origPC = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
        var origBC = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        Properties.setValue("rightLayout", 3);
        Properties.setValue("powerSubCount", 3);
        Properties.setValue("bottomSlotCount", 3);

        var b0 = System.getSystemStats().usedMemory;
        var view = new VeloGlanceView();
        var viewDelta = System.getSystemStats().usedMemory - b0;

        var b1 = System.getSystemStats().usedMemory;
        var menu = new VeloGlanceSettingsMenu();
        var menuDelta = System.getSystemStats().usedMemory - b1;

        var b2 = System.getSystemStats().usedMemory;
        var ckptArr = [
            2, 1000, 60000, 60000,
            1.0d, 30, 200, 60, 60,
            [10, 20, 30, 0, 0, 0],
            20000.0, 60000, 60000.0, false,
            0, 0.0, 0, 0, 0, true, 0, 0.0d, 0.0d, 0,
            false, 0, 0
        ];
        var ckptDelta = System.getSystemStats().usedMemory - b2;

        Properties.setValue("rightLayout", origRL);
        Properties.setValue("powerSubCount", origPC);
        Properties.setValue("bottomSlotCount", origBC);

        logger.debug("MEM_BUDGET view=" + viewDelta + " menu=" + menuDelta + " ckpt=" + ckptDelta);
        if (view == null || menu == null || ckptArr == null) { return false; }
        if (viewDelta > 11000 || menuDelta > 7000 || ckptDelta > 600) {
            logger.error("Heap budget exceeded: view=" + viewDelta + " menu=" + menuDelta + " ckpt=" + ckptDelta);
            return false;
        }
        return true;
    }

    (:test)
    function testInlineCycleFilterAndByteArrayTrend(logger as Test.Logger) as Boolean {
        // Off: full 22-item cycle (NP -> AP, Gear -> NP)
        if (VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_NP, false, 0) != MetricSlot.METRIC_AP ||
            VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_GEAR, false, 0) != MetricSlot.METRIC_NP) {
            logger.error("Expected full 22-item inline cycle when quickMetricsOnly is false");
            return false;
        }
        // On with 0-mask: fallback to full 22-item cycle
        if (VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_NP, true, 0) != MetricSlot.METRIC_AP) {
            logger.error("Expected 0-mask fallback to cycle all 22 metrics");
            return false;
        }
        // On with checked subset: cycles inside subset and advances unchecked curId to next checked in order
        var mask = (1 << MetricSlot.METRIC_NP) | (1 << MetricSlot.METRIC_GRADE);
        if (VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_NP, true, mask) != MetricSlot.METRIC_GRADE ||
            VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_GRADE, true, mask) != MetricSlot.METRIC_NP ||
            VeloGlanceSettingsMenu.nextMetricId(MetricSlot.METRIC_VAM, true, mask) != MetricSlot.METRIC_NP) {
            logger.error("Unexpected filtered inline cycle transition");
            return false;
        }
        var tr = new TrendEngine();
        tr.recordHrSample(239, 5, 2000);
        tr.recordPowerSample(300, 6, 1, true);
        if (tr.hrHist[0] != 239 || tr.hrZoneHist[0] != 5 || tr.pwrZoneHist[0] != 6) {
            logger.error("Expected ByteArray TrendEngine round-trip for HR=239, HRZ=5, PWRZ=6");
            return false;
        }
        if (VeloGlanceSettingsMenu.countFavoriteBits(0) != 0 ||
            VeloGlanceSettingsMenu.countFavoriteBits(mask) != 2 ||
            VeloGlanceSettingsMenu.formatQuickMetricsOnLabel(0).length() == 0 ||
            VeloGlanceSettingsMenu.formatQuickMetricsOnLabel(2).length() == 0) {
            logger.error("Unexpected favorite count helper result");
            return false;
        }
        return true;
    }
}
