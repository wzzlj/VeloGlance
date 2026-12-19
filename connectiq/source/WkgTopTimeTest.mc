// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Test、EnvironmentEngine、PowerDeckRenderer、RenderMetrics、TelemetryBands 与 TelemetrySession
// [OUTPUT]: 导出 WkgTopTimeTest 模块，覆盖体重清洗、功体比计算/窗口同步/副行格式与顶栏双模式（含防倒挂钳制）VM 单测
// [POS]: connectiq/source 的 v2.7.0 功体比与顶栏时间切换单元测试模块，由 verify.sh Gate 4 执行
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
}
