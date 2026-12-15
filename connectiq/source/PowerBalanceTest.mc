// [INPUT]: 依赖 Toybox.Application.Properties/Lang/Math/Test 与 PowerBalanceEngine、EnvironmentEngine、GradeEngine、PowerEngine、TrendEngine、VectorIcons、TelemetrySession、VeloGlanceSettingsMenu
// [OUTPUT]: 导出 PowerBalanceTest 模块，覆盖双边 3s 平衡、4 档主功率多工况压测、严格递减飞轮、蒲福风级/无风 0 级、P2 功率微柱缓冲与 13 项 1:1 设置循环测试
// [POS]: connectiq/source 的多槽位、环境气象、波形缓冲与左右平衡单元测试集，与 SpeedSanityTest、SessionSanityTest 共同构成 VM 质量门禁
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
        var origGrade = TelemetrySession.resolveBoundedProp("gradeSubSlot", 0, 0, 3);
        var origPL = TelemetrySession.resolveBoundedProp("powerSubLeft", 0, 0, 10);
        var origPM = TelemetrySession.resolveBoundedProp("powerSubMid", 1, 0, 10);
        var origPR = TelemetrySession.resolveBoundedProp("powerSubRight", 2, 0, 10);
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
            Properties.setValue("powerSubMid", TelemetrySession.PSUB_30S);
            s.reloadSettings();
            if (s.wPrimeEnabled || s.powerSubMid != TelemetrySession.PSUB_30S) {
                ok = false;
                err = "Expected W' disabled when no power sub-slot uses PSUB_WPRIME";
            }
        }

        // 3. Speed Left (0..1), Grade Sub (0..3), Sparkline (0..1), Bottom Mid/Right (0..5) + invalid fallbacks
        if (ok) {
            Properties.setValue("speedSubLeft", TelemetrySession.SPEED_LEFT_MAX);
            Properties.setValue("gradeSubSlot", TelemetrySession.GRADE_SUB_WIND_SPEED);
            Properties.setValue("sparklineMode", TelemetrySession.SPARK_POWER);
            Properties.setValue("bottomMid", TelemetrySession.BOT_VAM);
            Properties.setValue("bottomRight", TelemetrySession.BOT_DEST);
            s.reloadSettings();
            if (s.speedSubLeft != TelemetrySession.SPEED_LEFT_MAX ||
                s.gradeSubSlot != TelemetrySession.GRADE_SUB_WIND_SPEED ||
                s.sparklineMode != TelemetrySession.SPARK_POWER ||
                s.bottomMid != TelemetrySession.BOT_VAM ||
                s.bottomRight != TelemetrySession.BOT_DEST) {
                ok = false;
                err = "Expected Speed/Grade/Sparkline/Bottom slots to load cleanly";
            }
        }
        if (ok) {
            Properties.setValue("powerSubRight", 99);
            Properties.setValue("sparklineMode", 99);
            Properties.setValue("bottomRight", 99);
            s.reloadSettings();
            if (s.powerSubRight != TelemetrySession.PSUB_WPRIME ||
                s.sparklineMode != TelemetrySession.SPARK_HR ||
                s.bottomRight != TelemetrySession.BOT_ALTITUDE) {
                ok = false;
                err = "Expected out-of-range slot props to fall back to defaults";
            }
        }

        // 4. On-device Menu2 full cycles (4-win, 11-Power w/ AP right after NP, 6-Bottom, 4-Grade, 2-Spark, 2-Speed)
        if (ok) {
            if (VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_NP, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_AP ||
                VeloGlanceSettingsMenu.nextInCycle(TelemetrySession.PSUB_AP, VeloGlanceSettingsMenu.PSUB_CHOICES) != TelemetrySession.PSUB_LP) {
                ok = false; err = "Expected PSUB_AP ordered directly after PSUB_NP";
            }
        }
        if (ok) {
            var curP = TelemetrySession.PSUB_NP;
            for (var k = 0; k < 11; k += 1) {
                if (VeloGlanceSettingsMenu.formatPowerSubLabel(curP).length() == 0) {
                    ok = false; err = "Empty power sub label for " + curP; break;
                }
                curP = VeloGlanceSettingsMenu.nextInCycle(curP, VeloGlanceSettingsMenu.PSUB_CHOICES);
            }
            if (ok && curP != TelemetrySession.PSUB_NP) { ok = false; err = "11-step PSUB_CHOICES did not wrap"; }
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
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(1).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(2).length() == 0 ||
                VeloGlanceSettingsMenu.formatGradeSubSlotLabel(3).length() == 0 ||
                VeloGlanceSettingsMenu.formatSparklineLabel(0).length() == 0 ||
                VeloGlanceSettingsMenu.formatSparklineLabel(1).length() == 0) {
                ok = false;
                err = "Empty Window/Speed/Grade/Sparkline label";
            }
        }

        Properties.setValue("powerWindow", origWin);
        Properties.setValue("speedSubLeft", origSpdL);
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
    function testCassetteStrictMonotonicTaperAndWindBeaufortCalm(logger as Test.Logger) as Boolean {
        // 1. Rear cassette bars MUST strictly taper bar-by-bar (no repeated flat steps) for 7..13-speed across all 4 tiers
        var tierHeights = [
            [15, 3], // Tier S (246w)
            [17, 3], // Tier M (282w)
            [26, 5], // Tier L (420w)
            [29, 6]  // Tier XL (480w)
        ];
        for (var t = 0; t < tierHeights.size(); t += 1) {
            var cfg = tierHeights[t] as Array<Number>;
            var maxH = cfg[0];
            var minH = cfg[1];
            for (var rMax = 7; rMax <= 13; rMax += 1) {
                var prevH = maxH + 1;
                for (var r = 1; r <= rMax; r += 1) {
                    var h = VectorIcons.computeCassetteBarHeight(r, rMax, maxH, minH);
                    if (h >= prevH || h < minH || h > maxH) {
                        logger.error("Cassette taper plateau/out-of-range at rMax=" + rMax + " r=" + r + " prev=" + prevH + " h=" + h);
                        return false;
                    }
                    prevH = h;
                }
            }
        }

        // 2. WMO Beaufort scale boundaries (0..12) + Metric/Statute wind speed conversion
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

        logger.debug("Strict monotonic cassette taper, Beaufort scale & calm-wind guard passed");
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
}
