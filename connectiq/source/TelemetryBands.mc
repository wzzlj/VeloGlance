// [INPUT]: 依赖 Toybox.Graphics/Lang/Math/System、TelemetrySession、EnvironmentEngine、RenderMetrics、VectorIcons 与 LayoutMetrics
// [OUTPUT]: 导出无状态 TelemetryBands 渲染模块（顶栏含 12h AM/PM 与圈时/骑行 ↔ 骑行/总时切换、速度、坡度 4 模式、心率踏频与分屏紧凑布局）
// [POS]: connectiq/source 的扁平带级绘制层，由 VeloGlanceView.onUpdate 逐段直接调度以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

module TelemetryBands {
    const KMH_TO_MPH = 0.621371;
    const M_TO_FT = 3.28084;

    // Module-level formatted string & static width caches (rebuild only when minute/second changes)
    var _lastClockKey as Number = -1;
    var _cachedTopCanvasW as Number = -1;
    var _cachedClockStr as String = "00:00";
    var _cachedAmPmStr as String = "";
    var _cachedClockW as Number = -1;
    var _cachedAmPmW as Number = 0;
    var _lastLapSec as Number = -1;
    var _cachedLapHrStr as String = "";
    var _cachedLapMsStr as String = "0:00";
    var _cachedLapHrW as Number = -1;
    var _lastRideSec as Number = -1;
    var _cachedRideStr as String = "0:00:00";
    var _lastElapsedSec as Number = -1;
    var _cachedElapsedStr as String = "0:00:00";

    function toDisplaySpeed(kmh as Float?, isStatute as Boolean) as Float? {
        if (kmh == null) { return null; }
        return isStatute ? ((kmh as Float) * KMH_TO_MPH) : kmh;
    }

    function toDisplayDist(km as Float?, isStatute as Boolean) as Float? {
        if (km == null) { return null; }
        return isStatute ? ((km as Float) * KMH_TO_MPH) : km;
    }

    function toDisplayElev(meters as Number?, isStatute as Boolean) as Number? {
        if (meters == null) { return null; }
        return isStatute ? Math.round((meters as Number).toFloat() * M_TO_FT).toNumber() : meters;
    }

    function formatDuration(sec as Number, forceHours as Boolean) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        var m = (sVal % 3600) / 60;
        var s = sVal % 60;
        if (forceHours || h > 0) {
            return h.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return m.format("%d") + ":" + s.format("%02d");
    }

    function formatClockStr(hour24 as Number, min as Number, is24Hour as Boolean) as String {
        var hr = hour24;
        if (!is24Hour) {
            hr = hr % 12;
            if (hr == 0) { hr = 12; }
        }
        return hr.format(is24Hour ? "%02d" : "%d") + ":" + min.format("%02d");
    }

    function formatAmPmStr(hour24 as Number, is24Hour as Boolean) as String {
        if (is24Hour) { return ""; }
        return (hour24 >= 12) ? "PM" : "AM";
    }

    function syncClockCache(is24Hour as Boolean) as Void {
        var clock = System.getClockTime();
        var key = (is24Hour ? 10000 : 0) + (clock.hour * 60) + clock.min;
        if (key != _lastClockKey) {
            _lastClockKey = key;
            _cachedClockStr = formatClockStr(clock.hour, clock.min, is24Hour);
            _cachedAmPmStr = formatAmPmStr(clock.hour, is24Hour);
            _cachedClockW = -1;
        }
    }

    // Garmin-native Lap Timer split: <1h -> ("", "M:SS"); >=1h -> ("H", "MM:SS") for upper-left micro hour
    function formatLapHourStr(sec as Number) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        return (h > 0) ? h.format("%d") : "";
    }

    function formatLapMinSecStr(sec as Number) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        var m = (sVal % 3600) / 60;
        var s = sVal % 60;
        return (h > 0) ? (m.format("%02d") + ":" + s.format("%02d")) : (m.format("%d") + ":" + s.format("%02d"));
    }

    function syncLapCache(sec as Number) as Void {
        if (sec != _lastLapSec) {
            _lastLapSec = sec;
            var newHr = formatLapHourStr(sec);
            if (!newHr.equals(_cachedLapHrStr)) {
                _cachedLapHrStr = newHr;
                _cachedLapHrW = -1;
            }
            _cachedLapMsStr = formatLapMinSecStr(sec);
        }
    }

    function getRideDurationStr(sec as Number) as String {
        if (sec != _lastRideSec) {
            _lastRideSec = sec;
            _cachedRideStr = formatDuration(sec, true);
        }
        return _cachedRideStr;
    }

    function getElapsedDurationStr(sec as Number) as String {
        if (sec != _lastElapsedSec) {
            _lastElapsedSec = sec;
            _cachedElapsedStr = formatDuration(sec, true);
        }
        return _cachedElapsedStr;
    }

    function formatSpeed(kmh as Float?) as String {
        if (kmh == null) {
            return "--.-";
        }
        var sv = kmh as Float;
        return (sv >= 99.95) ? Math.round(sv).toNumber().format("%d") : sv.format("%.1f");
    }

    // Compact layout for split-screen / short Edge 550/850 420x60 & ClimbPro-reduced data fields
    // Zone time bar is dispatched flatly prior in VeloGlanceView.onUpdate() when rm.compactHasBar is true.
    function drawCompactLayout(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        zoneColors as Array<Number>
    ) as Void {
        var cx = rm.canvasW / 2;
        var wideEnough = (rm.canvasW >= (rm.hPower * 2));
        var margin = wideEnough ? rm.sx(8) : rm.sx(4);
        var usableW = rm.canvasW - (margin * 2);

        var curZ = session.powerZone;
        var minPy = rm.compactHasBar ? (rm.sx(9) + rm.p2BarActiveH + rm.sx(2)) : rm.sx(2);
        var availH = rm.canvasH - minPy - rm.sx(2);

        var pRaw = (session.powerVal != null) ? (session.powerVal as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.POWER_ZONE_COUNT) ? zoneColors[curZ - 1] : fg;

        // Height- & width-aware font cascade guarantees pY + pH <= canvasH even on 420x60 5/6-field banners
        var pFont = rm.fBio;
        var pH = rm.hBio;
        if (rm.canvasH >= (rm.hPower4 * 2 + rm.hSubVal) && wideEnough) {
            pFont = rm.fPower4;
            pH = rm.hPower4;
        }
        if (pH > availH) {
            pFont = rm.fGrade;
            pH = rm.hGrade;
        }
        if (pH > availH) {
            pFont = rm.fSubVal;
            pH = rm.hSubVal;
        }
        if (pH > availH) {
            pFont = rm.fLbl;
            pH = rm.hLbl;
        }
        var pW = dc.getTextWidthInPixels(pRaw, pFont);
        if (pW > usableW && pFont != rm.fLbl) {
            pFont = (pH > rm.hGrade) ? rm.fGrade : rm.fLbl;
            pH = (pFont == rm.fGrade) ? rm.hGrade : rm.hLbl;
            pW = dc.getTextWidthInPixels(pRaw, pFont);
        }

        var showFooter = (rm.canvasH >= (minPy + pH + rm.bSubVal + rm.sx(8)) && wideEnough);
        var bodyH = showFooter ? (rm.canvasH - rm.bSubVal - rm.sx(5) - minPy) : (rm.canvasH - minPy);
        var pY = minPy + ((bodyH - pH) / 2);
        if (pY < minPy) { pY = minPy; }
        if (pY + pH > rm.canvasH) { pY = rm.canvasH - pH; }
        if (pY < 0) { pY = 0; }

        var over = RenderMetrics.italicOverhang(pH);
        var wGap = rm.sx(4);
        if (pW + over + wGap + rm.wWattLbl <= usableW) {
            var startX = cx - ((pW + over + wGap + rm.wWattLbl) / 2);
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            var uY = pY + pH - rm.sx(2) - rm.bLbl;
            if (uY < pY) { uY = pY; }
            dc.drawText(startX + pW + over + wGap, uY, rm.fLbl, "W", Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_CENTER);
        }

        if (showFooter) {
            var dispSpd = toDisplaySpeed(session.speedKmh, rm.isStatuteDist);
            var spdNum = formatSpeed(dispSpd);
            var hrNum = (session.hrVal != null) ? (session.hrVal as Number).format("%d") : "--";
            var spdStr = (dispSpd != null) ? (spdNum + rm.spdCompactUnitStr) : "--";
            var hrStr = (session.hrVal != null) ? (hrNum + "bpm") : "--";
            var slot3Str = "";
            var s3 = session.powerSubRight;
            if (s3 == TelemetrySession.PSUB_WPRIME && session.wPrimeEnabled && session.wPrimePct != null) {
                slot3Str = "W'" + (session.wPrimePct as Number).format("%d") + "%";
            } else if (s3 == TelemetrySession.PSUB_LR && session.lrLeftPct != null && session.lrRightPct != null) {
                slot3Str = (session.lrLeftPct as Number).format("%d") + "%-" + (session.lrRightPct as Number).format("%d") + "%";
            } else if (s3 == TelemetrySession.PSUB_GEAR && session.rearGearIdx != null) {
                slot3Str = EnvironmentEngine.formatGearText(
                    session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax, "G"
                );
            } else if (s3 == TelemetrySession.PSUB_IF && session.intensityFactor != null) {
                slot3Str = "IF" + (session.intensityFactor as Float).format("%.2f");
            } else if (s3 == TelemetrySession.PSUB_TSS && session.tssVal != null) {
                slot3Str = "TSS" + (session.tssVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_MAX && session.maxPowerVal != null) {
                slot3Str = "MAX" + (session.maxPowerVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_CAL && session.caloriesVal != null) {
                slot3Str = (session.caloriesVal as Number).format("%d") + "kcal";
            } else if (s3 == TelemetrySession.PSUB_WKG && session.wkgVal != null) {
                slot3Str = (session.wkgVal as Float).format("%.1f") + "W/kg";
            } else if (s3 == TelemetrySession.PSUB_NP && session.npVal != null) {
                slot3Str = "NP" + (session.npVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_AP && session.avgPowerVal != null) {
                slot3Str = "AP" + (session.avgPowerVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_LP && session.lapAvgPower != null) {
                slot3Str = "LP" + (session.lapAvgPower as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_30S && session.power30s != null) {
                slot3Str = "30s" + (session.power30s as Number).format("%d");
            }
            var footer = spdStr + " / " + hrStr + ((slot3Str.length() > 0) ? (" / " + slot3Str) : "");
            var fFont = rm.fSubVal;
            var fBase = rm.bSubVal;
            if (dc.getTextWidthInPixels(footer, fFont) > usableW) {
                fFont = rm.fLbl;
                fBase = rm.bLbl;
            }
            if (slot3Str.length() > 0 && dc.getTextWidthInPixels(footer, fFont) > usableW) {
                footer = spdStr + " / " + hrStr;
            }
            if (dc.getTextWidthInPixels(footer, fFont) > usableW) {
                footer = spdNum + " / " + hrNum;
            }
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, rm.canvasH - fBase - rm.sx(5), fFont, footer, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // 1. Obsidian Top Time Bar — Full-size clock (+micro AM/PM in 12h) & Lap/Ride ↔ Ride/Elapsed (Ride always highlighted)
    function drawTopTimeBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        syncClockCache(rm.is24Hour);
        var clockStr = _cachedClockStr;
        var amPmStr = _cachedAmPmStr;
        var isRideElapsed = (session.topTimeMode == TelemetrySession.TOP_TIME_RIDE_ELAPSED);
        var leftSec = isRideElapsed
            ? session.timerSec
            : ((session.lapTimeSec > session.timerSec) ? session.timerSec : session.lapTimeSec);
        syncLapCache(leftSec);
        var lapHrStr = _cachedLapHrStr;
        var lapMsStr = _cachedLapMsStr;
        var rightStr = isRideElapsed ? getElapsedDurationStr(session.elapsedSec) : getRideDurationStr(session.timerSec);

        var barH = rm.topBarH;
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, rm.canvasW, barH);
        if (isNight) {
            dc.setColor(LayoutMetrics.NIGHT_BAR_DIVIDER, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(0, barH - 1, rm.canvasW, barH - 1);
        }

        // Invalidate cached widths whenever canvas width tier changes (e.g. split-screen resize)
        if (rm.canvasW != _cachedTopCanvasW) {
            _cachedTopCanvasW = rm.canvasW;
            _cachedClockW = -1;
            _cachedLapHrW = -1;
        }
        // Clock ALWAYS retains full-size fZoneBadge (widths cached per minute/hour to avoid 1 Hz measurement churn)
        var clkFont = rm.fZoneBadge;
        var amPmGap = rm.sx(2);
        if (_cachedClockW < 0) {
            _cachedClockW = dc.getTextWidthInPixels(clockStr, clkFont);
            _cachedAmPmW = (amPmStr.length() > 0) ? (amPmGap + dc.getTextWidthInPixels(amPmStr, rm.fMicro8)) : 0;
        }
        var clockW = _cachedClockW;
        var leftTotalW = clockW + _cachedAmPmW;

        var tFont = rm.fSubVal;
        var tBase = rm.bSubVal;
        var slashPad = rm.sx(3);
        var slashW = rm.wSlashSub;
        var lapHrGap = rm.sx(1);
        if (_cachedLapHrW < 0) {
            _cachedLapHrW = (lapHrStr.length() > 0) ? (dc.getTextWidthInPixels(lapHrStr, rm.fMicro8) + lapHrGap) : 0;
        }
        var lapHrW = _cachedLapHrW;
        var lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
        var rightValW = dc.getTextWidthInPixels(rightStr, tFont);
        var rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rightValW;
        var rightMargin = rm.marginRight - rm.sx(2);
        var usableW = rightMargin - rm.marginX;

        if (leftTotalW + rightW + rm.sx(8) > usableW) {
            slashPad = rm.sx(2);
            rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rightValW;
        }
        if (leftTotalW + rightW + rm.sx(6) > usableW) {
            tFont = rm.fLbl;
            tBase = rm.bLbl;
            slashW = rm.wSlashMicro;
            slashPad = rm.sx(1);
            lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
            rightValW = dc.getTextWidthInPixels(rightStr, tFont);
        }

        var clkY = rm.sx(2);
        var tY = (clkY + rm.bZoneBadge) - tBase;
        if (tY < clkY) { tY = clkY; }

        var barFg = isNight ? LayoutMetrics.NIGHT_BAR_FG : LayoutMetrics.DAY_BAR_FG;
        var barSub = isNight ? LayoutMetrics.NIGHT_BAR_SUB : LayoutMetrics.DAY_BAR_SUB;
        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rm.marginX, clkY, clkFont, clockStr, Graphics.TEXT_JUSTIFY_LEFT);
        if (amPmStr.length() > 0) {
            var amPmY = (clkY + rm.bZoneBadge) - rm.bMicro8;
            dc.setColor(barSub, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginX + clockW + amPmGap, amPmY, rm.fMicro8, amPmStr, Graphics.TEXT_JUSTIFY_LEFT);
        }

        var slashX = rightMargin - rightValW - slashPad - slashW;
        dc.setColor(isRideElapsed ? barSub : barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightMargin, tY, tFont, rightStr, Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_SLASH : LayoutMetrics.DAY_BAR_SLASH, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, tY, tFont, "/", Graphics.TEXT_JUSTIFY_LEFT);

        var lapRightX = slashX - slashPad;
        dc.setColor(isRideElapsed ? barFg : barSub, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lapRightX, tY, tFont, lapMsStr, Graphics.TEXT_JUSTIFY_RIGHT);
        if (lapHrStr.length() > 0) {
            // Garmin-native superscript hour anchored in upper-left corner of left MM:SS (follows Ride highlight)
            dc.drawText(lapRightX - lapMsW - lapHrGap, clkY, rm.fMicro8, lapHrStr, Graphics.TEXT_JUSTIFY_RIGHT);
        }
    }

    // 2a. Left Motion Band: Italic Speed + stacked italic "km /h" (or "mi /h"); sub-row split out for flat dispatch
    function drawSpeed(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number
    ) as Void {
        var spdStr = formatSpeed(toDisplaySpeed(session.speedKmh, rm.isStatuteDist));
        var spdW = dc.getTextWidthInPixels(spdStr, rm.fSpeed);

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rm.marginX, rm.speedY, rm.fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        var unitX = rm.marginX + spdW + RenderMetrics.italicOverhang(rm.hSpeed) + rm.sx(3);
        var unitBotY = rm.speedY + rm.hSpeed - rm.sx(2) - rm.bLbl;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, unitBotY - rm.bLbl - rm.sx(1), rm.fLbl, rm.distUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, unitBotY, rm.fLbl, "/h", Graphics.TEXT_JUSTIFY_LEFT);
    }

    // 2a-sub. Speed Sub-Row: "LP / AVG" or "MAX / AVG" (Workout mode dispatched flatly to WorkoutRenderer)
    function drawSpeedSubRow(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var isMaxLeft = (session.speedSubLeft == TelemetrySession.SPEED_LEFT_MAX);
        var leftLbl = isMaxLeft ? "MAX" : "LP";
        var wLeftLbl = isMaxLeft ? rm.wMaxMicro : rm.wLpMicro;
        var leftSpdStr = formatSpeed(toDisplaySpeed(isMaxLeft ? session.maxSpeedKmh : session.lapAvgSpeedKmh, rm.isStatuteDist));
        var avgStr = formatSpeed(toDisplaySpeed(session.avgSpeedKmh, rm.isStatuteDist));
        var sFont = rm.fSubVal;
        var sBase = rm.bSubVal;
        var leftValW = dc.getTextWidthInPixels(leftSpdStr, sFont);
        var avgValW = dc.getTextWidthInPixels(avgStr, sFont);
        var sepGap = rm.sx(5);
        var lblGap = rm.sx(3);
        var rowTotalW = wLeftLbl + lblGap + leftValW + (sepGap * 2) + rm.wSlashMicro + rm.wAvgMicro + lblGap + avgValW;

        // Tier 1 tighten keeps standard 4-char speeds crisp in fSubVal with generous gap before Grade Sub-Slot
        if (rowTotalW > rm.sx(150)) {
            sepGap = rm.sx(2);
            lblGap = rm.sx(2);
            rowTotalW = wLeftLbl + lblGap + leftValW + (sepGap * 2) + rm.wSlashMicro + rm.wAvgMicro + lblGap + avgValW;
        }
        if (rowTotalW > rm.sx(153)) {
            sFont = rm.fLbl;
            sBase = rm.bLbl;
            sepGap = rm.sx(2);
            lblGap = rm.sx(2);
            leftValW = dc.getTextWidthInPixels(leftSpdStr, sFont);
        }

        var lblY = rm.spdSubY + sBase - rm.bLbl;
        var rx = rm.marginX;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, leftLbl, Graphics.TEXT_JUSTIFY_LEFT);
        rx += wLeftLbl + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rm.spdSubY, sFont, leftSpdStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += leftValW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += rm.wSlashMicro + sepGap;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += rm.wAvgMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rm.spdSubY, sFont, avgStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // 2b. Right Motion Band: Italic Grade + "%" (sub-slots dispatched flatly from VeloGlanceView to keep VM stack tiny)
    function drawGrade(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number
    ) as Void {
        var gNumStr = "--";
        var hasGrade = (session.gradeVal != null);
        if (hasGrade) {
            var gv = session.gradeVal as Float;
            var mag = gv.abs();
            if (mag < 0.05) {
                gNumStr = "0.0";
            } else {
                var sign = (gv < 0.0) ? "-" : "+";
                gNumStr = (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
            }
        }

        var numW = dc.getTextWidthInPixels(gNumStr, rm.fGrade);
        var gOver = RenderMetrics.italicOverhang(rm.hGrade);
        var gPad = rm.sx(2);
        var gStartX = rm.marginRight - gPad - (numW + gOver + gPad + rm.wPctLbl);
        var gNumY = rm.speedY + gPad;

        dc.setColor(hasGrade ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX, gNumY, rm.fGrade, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX + numW + gOver + gPad, gNumY + (rm.hGrade - gPad) - rm.bLbl, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);
    }

    function drawGradeWedge(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        track as Number,
        isNight as Boolean
    ) as Void {
        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        var gBotY = rm.speedY + rm.sx(2) + rm.hGrade;
        VectorIcons.drawGradeWedge(
            dc,
            session.gradeVal,
            rm.sx(177),
            rm.marginRight,
            wedgeBaseY,
            wedgeBaseY - gBotY - rm.sx(5),
            rm.sx(3),
            track,
            isNight
        );
    }

    function drawGradeGear(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        var gearBoxL = rm.sx(168);
        var numY = wedgeBaseY - rm.bLbl;
        var gearBotY = numY - rm.sx(3);
        var gearMaxH = gearBotY - (rm.speedY + rm.sx(2) + rm.hGrade) - rm.sx(4);
        VectorIcons.drawGearGraphic(
            dc,
            session.frontGearIdx,
            session.frontGearMax,
            session.rearGearIdx,
            session.rearGearMax,
            gearBoxL,
            rm.marginRight,
            gearBotY,
            gearMaxH,
            track,
            isNight,
            rm
        );
        var hasRear = (session.rearGearIdx != null);
        var gearStr = EnvironmentEngine.formatGearText(
            session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax, ""
        );
        dc.setColor(hasRear ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText((gearBoxL + rm.marginRight) / 2, numY, rm.fLbl, gearStr, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // W1 + U1 single-row: "19° [dart] 2" (temp with pure '°' + frameless wind dart + Beaufort 0..12)
    function drawGradeWindLevel(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        var boxW = rm.marginRight - rm.sx(168);
        var hasTemp = (session.weatherTempC != null);
        var tempStr = "--";
        if (hasTemp) {
            var tc = session.weatherTempC as Float;
            var tDisp = rm.isStatuteTemp ? ((tc * 1.8) + 32.0) : tc;
            tempStr = Math.round(tDisp).toNumber().format("%d") + "°";
        }
        var hasBft = (session.windBeaufort != null);
        var bftStr = hasBft ? (session.windBeaufort as Number).format("%d") : "--";

        var wFont = rm.fSubVal;
        var wBase = rm.bSubVal;
        var dartR = rm.sx(6);
        var gapL = rm.sx(4);
        var gapR = rm.sx(3);
        var tempW = dc.getTextWidthInPixels(tempStr, wFont);
        var totW = tempW + gapL + (dartR * 2) + gapR + dc.getTextWidthInPixels(bftStr, wFont);
        if (totW > boxW) {
            wFont = rm.fLbl;
            wBase = rm.bLbl;
            dartR = rm.sx(5);
            gapL = rm.sx(3);
            gapR = rm.sx(2);
            tempW = dc.getTextWidthInPixels(tempStr, wFont);
            totW = tempW + gapL + (dartR * 2) + gapR + dc.getTextWidthInPixels(bftStr, wFont);
        }

        var x0 = rm.marginRight - totW;
        var tY = wedgeBaseY - wBase;
        dc.setColor(hasTemp ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, tY, wFont, tempStr, Graphics.TEXT_JUSTIFY_LEFT);

        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        VectorIcons.drawWindArrowIcon(
            dc, x0 + tempW + gapL + dartR, wedgeBaseY - (wBase / 2), dartR,
            session.windArrowDeg, windCol, session.windIsCalm, track, muted
        );
        dc.setColor((hasBft && !session.windIsCalm) ? windCol : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rm.marginRight, tY, wFont, bftStr, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    // W2 + U2 two-row breathable layout: top right-aligned "19°C/°F", bottom flush "[dart] 14km/h (or mph)"
    function drawGradeWindSpeed(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        var botY = wedgeBaseY - rm.bLbl;
        var topBaseY = botY - rm.sx(4);
        var topY = topBaseY - rm.bSubVal;
        if (session.weatherTempC != null) {
            var tc = session.weatherTempC as Float;
            var tDisp = rm.isStatuteTemp ? ((tc * 1.8) + 32.0) : tc;
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight, topBaseY - rm.bLbl, rm.fLbl, rm.tempUnitStr, Graphics.TEXT_JUSTIFY_RIGHT);
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight - rm.wTempUnit, topY, rm.fSubVal, Math.round(tDisp).toNumber().format("%d"), Graphics.TEXT_JUSTIFY_RIGHT);
        } else {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight, topY, rm.fSubVal, "--", Graphics.TEXT_JUSTIFY_RIGHT);
        }

        var spdDisp = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var hasSpd = (spdDisp != null);
        var spdStr = hasSpd ? (spdDisp as Number).format("%d") : "--";
        var spdW = dc.getTextWidthInPixels(spdStr, rm.fLbl);
        var uW = hasSpd ? rm.wSpdCompactUnit : 0;
        var dartR = rm.sx(5);
        var dartGap = rm.sx(3);
        var minRowX = rm.sx(164);
        var rowX = rm.marginRight - ((dartR * 2) + dartGap + spdW + uW);
        var showDart = true;
        if (rowX < minRowX) {
            rowX = rm.marginRight - ((dartR * 2) + rm.sx(2) + spdW + uW);
            if (rowX < minRowX) {
                showDart = false;
            }
        }
        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        if (showDart) {
            VectorIcons.drawWindArrowIcon(
                dc, rowX + dartR, wedgeBaseY - (rm.bLbl / 2), dartR,
                session.windArrowDeg, windCol, session.windIsCalm, track, muted
            );
        }
        if (hasSpd) {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight, botY, rm.fLbl, rm.spdCompactUnitStr, Graphics.TEXT_JUSTIFY_RIGHT);
            dc.setColor(session.windIsCalm ? muted : windCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight - uW, botY, rm.fLbl, spdStr, Graphics.TEXT_JUSTIFY_RIGHT);
        } else {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rm.marginRight, botY, rm.fLbl, "--", Graphics.TEXT_JUSTIFY_RIGHT);
        }
    }

    // 4. Symmetrical Italic HR (ECG Heart / Z5 Pill) / Tall AA Slash / Cadence (Crank)
    function drawHrAndCadence(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        isNight as Boolean
    ) as Void {

        var hrStr = (session.hrVal != null) ? (session.hrVal as Number).format("%d") : "--";
        var cadStr = (session.cadenceVal != null) ? (session.cadenceVal as Number).format("%d") : "--";
        var numY = rm.hrY;
        var iconCy = numY + (rm.hBio / 2);
        var hrZone = session.hrZone;

        // Derive HR/Cadence width & Z5 pill bounds dynamically from cached center '/' left edge (zero per-frame measurement)
        var slashX = rm.sx(125);
        var slashLeft = slashX - ((rm.wSlashBio + 1) / 2);
        var hrTextX = rm.sx(37);
        var pillX = rm.marginX - rm.sx(2);
        var pillRightPad = rm.sx(5);
        var pillSlashGap = rm.sx(2);
        var maxPillW = slashLeft - pillX - pillSlashGap;
        var maxBioW = slashLeft - hrTextX - pillRightPad - pillSlashGap;

        var hrFont = rm.fBio;
        var hrTextY = numY;
        var hrW = dc.getTextWidthInPixels(hrStr, hrFont);
        if (hrW > maxBioW) {
            hrFont = rm.fGrade;
            hrTextY = numY + ((rm.hBio - rm.hGrade) / 2);
            hrW = dc.getTextWidthInPixels(hrStr, hrFont);
        }

        if (hrZone == 5) {
            var pillW = (hrTextX - pillX) + hrW + pillRightPad;
            if (pillW > maxPillW) { pillW = maxPillW; }
            dc.setColor(LayoutMetrics.HR_Z5_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(pillX, numY - rm.sx(4), pillW, rm.hBio + rm.sx(7), rm.sx(6));
            VectorIcons.drawHeartIcon(dc, rm.sx(23), iconCy, LayoutMetrics.HR_Z5_FG, LayoutMetrics.HR_Z5_BG, rm);
            dc.setColor(LayoutMetrics.HR_Z5_FG, Graphics.COLOR_TRANSPARENT);
            dc.drawText(hrTextX, hrTextY, hrFont, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            var hrPalette = isNight ? LayoutMetrics.NIGHT_HR_ZONE_COLORS : LayoutMetrics.HR_ZONE_COLORS;
            var heartCol = (hrZone >= 1 && hrZone <= 5) ? hrPalette[hrZone - 1] : muted;
            VectorIcons.drawHeartIcon(dc, rm.sx(23), iconCy, heartCol, LayoutMetrics.getHeartTextColor(isNight), rm);
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(hrTextX, hrTextY, hrFont, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        }

        // Tall antialiased motorsport diagonal slash '/' from FontBio36 separating HR & Cadence
        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, numY, rm.fBio, "/", Graphics.TEXT_JUSTIFY_CENTER);

        var cadFont = rm.fBio;
        var cadTextY = numY;
        var cadW = dc.getTextWidthInPixels(cadStr, cadFont);
        var cadOver = RenderMetrics.italicOverhang(rm.hBio);
        var cadX = rm.sx(165);
        var maxCadW = rm.marginRight - rm.sx(143) - rm.sx(17) - cadOver;
        if (cadW > maxCadW) {
            cadFont = rm.fGrade;
            cadTextY = numY + ((rm.hBio - rm.hGrade) / 2);
            cadW = dc.getTextWidthInPixels(cadStr, cadFont);
            cadOver = RenderMetrics.italicOverhang(rm.hGrade);
        }
        var crankCx = rm.sx(148);
        if (cadX + cadW + cadOver > rm.marginRight) {
            cadX = rm.marginRight - cadW - cadOver;
            crankCx = cadX - rm.sx(17);
            var minCrankCx = rm.sx(143);
            if (crankCx < minCrankCx) { crankCx = minCrankCx; }
        }
        VectorIcons.drawCrankIcon(dc, crankCx, iconCy, muted, rm);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cadX, cadTextY, cadFont, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
