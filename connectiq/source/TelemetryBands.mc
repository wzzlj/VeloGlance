// [INPUT]: 依赖 Toybox.Graphics/Lang/Math/System、TelemetrySession、RenderMetrics、VectorIcons、PowerDeckRenderer 与 LayoutMetrics
// [OUTPUT]: 导出无状态 TelemetryBands 渲染模块（顶栏含 12h AM/PM 与佳明上标小时圈时、速度、坡度、E3 悬浮心率折线/心率踏频、底栏与分屏紧凑布局）
// [POS]: connectiq/source 的扁平带级绘制层，由 VeloGlanceView.onUpdate 逐段直接调度以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

module TelemetryBands {
    const KMH_TO_MPH = 0.621371;
    const M_TO_FT = 3.28084;

    // Module-level formatted string caches (rebuild only when minute/second changes)
    var _lastClockKey as Number = -1;
    var _cachedClockStr as String = "00:00";
    var _cachedAmPmStr as String = "";
    var _lastLapSec as Number = -1;
    var _cachedLapHrStr as String = "";
    var _cachedLapMsStr as String = "0:00";
    var _lastRideSec as Number = -1;
    var _cachedRideStr as String = "0:00:00";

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
            _cachedLapHrStr = formatLapHourStr(sec);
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

    function formatSpeed(kmh as Float?) as String {
        if (kmh == null) {
            return "--.-";
        }
        var sv = kmh as Float;
        return (sv >= 99.95) ? Math.round(sv).toNumber().format("%d") : sv.format("%.1f");
    }

    // Compact layout for split-screen / narrow data fields across all Edge resolutions
    function drawCompactLayout(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var cx = rm.canvasW / 2;
        var wideEnough = (rm.canvasW >= (rm.hPower * 2));
        var margin = wideEnough ? rm.sx(8) : rm.sx(4);
        var usableW = rm.canvasW - (margin * 2);

        var curZ = session.powerZone;
        var barY = rm.sx(9);
        PowerDeckRenderer.drawZoneTimeBar(
            dc,
            session.zoneSec,
            curZ,
            margin,
            barY,
            usableW,
            rm.p2BarH,
            rm.p2BarActiveH,
            rm.p2BarR,
            track,
            zoneColors,
            isNight
        );

        var pRaw = (session.powerVal != null) ? (session.powerVal as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.POWER_ZONE_COUNT) ? zoneColors[curZ - 1] : fg;
        var pFont = rm.fBio;
        var pH = rm.hBio;
        if (rm.canvasH >= (rm.hPower4 * 2 + rm.hSubVal) && wideEnough) {
            pFont = rm.fPower4;
            pH = rm.hPower4;
        } else if (rm.canvasH < (rm.hBio * 2)) {
            pFont = rm.fGrade;
            pH = rm.hGrade;
        }
        var pW = dc.getTextWidthInPixels(pRaw, pFont);
        if (pW > usableW) {
            pFont = rm.fGrade;
            pH = rm.hGrade;
            pW = dc.getTextWidthInPixels(pRaw, pFont);
        }

        var minPy = barY + rm.p2BarActiveH + rm.sx(2);
        var pY = ((rm.canvasH - pH) / 2) - rm.sx(4);
        if (pY < minPy) { pY = minPy; }
        var over = RenderMetrics.italicOverhang(pH);
        var wGap = rm.sx(4);
        if (pW + over + wGap + rm.wWattLbl <= usableW) {
            var startX = cx - ((pW + over + wGap + rm.wWattLbl) / 2);
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + pW + over + wGap, pY + pH - rm.sx(2) - rm.bLbl, rm.fLbl, "W", Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_CENTER);
        }

        if (rm.canvasH >= (minPy + pH + rm.bSubVal + rm.sx(8)) && wideEnough) {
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
                if (session.frontGearIdx != null && (session.frontGearMax == null || (session.frontGearMax as Number) > 1)) {
                    slot3Str = "G" + (session.frontGearIdx as Number).format("%d") + "-" + (session.rearGearIdx as Number).format("%d");
                } else {
                    var rMaxC = (session.rearGearMax != null) ? (session.rearGearMax as Number) : 12;
                    slot3Str = "G" + (session.rearGearIdx as Number).format("%d") + "/" + rMaxC.format("%d");
                }
            } else if (s3 == TelemetrySession.PSUB_IF && session.intensityFactor != null) {
                slot3Str = "IF" + (session.intensityFactor as Float).format("%.2f");
            } else if (s3 == TelemetrySession.PSUB_TSS && session.tssVal != null) {
                slot3Str = "TSS" + (session.tssVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_MAX && session.maxPowerVal != null) {
                slot3Str = "MAX" + (session.maxPowerVal as Number).format("%d");
            } else if (s3 == TelemetrySession.PSUB_CAL && session.caloriesVal != null) {
                slot3Str = (session.caloriesVal as Number).format("%d") + "kcal";
            } else if (s3 == TelemetrySession.PSUB_NP && session.npVal != null) {
                slot3Str = "NP" + (session.npVal as Number).format("%d");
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

    // 1. Obsidian Top Time Bar — Full-size clock (+micro AM/PM in 12h) & Garmin superscript-hour Lap / Ride
    function drawTopTimeBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        syncClockCache(rm.is24Hour);
        var clockStr = _cachedClockStr;
        var amPmStr = _cachedAmPmStr;
        var clampedLapSec = (session.lapTimeSec > session.timerSec) ? session.timerSec : session.lapTimeSec;
        syncLapCache(clampedLapSec);
        var lapHrStr = _cachedLapHrStr;
        var lapMsStr = _cachedLapMsStr;
        var rideStr = getRideDurationStr(session.timerSec);

        var barH = rm.topBarH;
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, rm.canvasW, barH);
        if (isNight) {
            dc.setColor(LayoutMetrics.NIGHT_BAR_DIVIDER, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(0, barH - 1, rm.canvasW, barH - 1);
        }

        // Clock ALWAYS retains full-size fZoneBadge (never shrinks in 12h or 10h+ mode)
        var clkFont = rm.fZoneBadge;
        var clockW = dc.getTextWidthInPixels(clockStr, clkFont);
        var amPmGap = rm.sx(2);
        var amPmW = (amPmStr.length() > 0) ? (amPmGap + dc.getTextWidthInPixels(amPmStr, rm.fMicro8)) : 0;
        var leftTotalW = clockW + amPmW;

        var tFont = rm.fSubVal;
        var tBase = rm.bSubVal;
        var slashPad = rm.sx(3);
        var slashW = rm.wSlashSub;
        var lapHrGap = rm.sx(1);
        var lapHrW = (lapHrStr.length() > 0) ? (dc.getTextWidthInPixels(lapHrStr, rm.fMicro8) + lapHrGap) : 0;
        var lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
        var rideW = dc.getTextWidthInPixels(rideStr, tFont);
        var rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rideW;
        var rightMargin = rm.marginRight - rm.sx(2);
        var usableW = rightMargin - rm.marginX;

        if (leftTotalW + rightW + rm.sx(8) > usableW) {
            slashPad = rm.sx(2);
            rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rideW;
        }
        if (leftTotalW + rightW + rm.sx(6) > usableW) {
            tFont = rm.fLbl;
            tBase = rm.bLbl;
            slashW = rm.wSlashMicro;
            slashPad = rm.sx(1);
            lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
            rideW = dc.getTextWidthInPixels(rideStr, tFont);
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

        var slashX = rightMargin - rideW - slashPad - slashW;
        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightMargin, tY, tFont, rideStr, Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_SLASH : LayoutMetrics.DAY_BAR_SLASH, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, tY, tFont, "/", Graphics.TEXT_JUSTIFY_LEFT);

        var lapRightX = slashX - slashPad;
        dc.setColor(barSub, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lapRightX, tY, tFont, lapMsStr, Graphics.TEXT_JUSTIFY_RIGHT);
        if (lapHrStr.length() > 0) {
            // Garmin-native superscript hour anchored in upper-left corner of Lap MM:SS
            dc.drawText(lapRightX - lapMsW - lapHrGap, clkY, rm.fMicro8, lapHrStr, Graphics.TEXT_JUSTIFY_RIGHT);
        }
    }

    // 2a. Left Motion Band: Italic Speed + stacked italic "km /h" (or "mi /h") + "LP / AVG" slash row
    function drawSpeed(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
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

    // 2b. Right Motion Band: Italic Grade + "%" + ClimbPro slope wedge
    function drawGrade(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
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

        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        var gSubMode = session.gradeSubSlot;
        if (gSubMode == TelemetrySession.GRADE_SUB_GEAR) {
            // Expanded 66px box: bold full-width gear graphic above + "2-9" bottom-aligned flush with LP/AVG baseline
            var gearBoxL = rm.sx(168);
            var numY = wedgeBaseY - rm.bLbl;
            var gearBotY = numY - rm.sx(3);
            var gearMaxH = gearBotY - (gNumY + rm.hGrade) - rm.sx(4);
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
            var gearStr = "--";
            if (hasRear) {
                if (session.frontGearIdx != null && (session.frontGearMax == null || (session.frontGearMax as Number) > 1)) {
                    gearStr = (session.frontGearIdx as Number).format("%d") + "-" + (session.rearGearIdx as Number).format("%d");
                } else {
                    var rMaxG = (session.rearGearMax != null) ? (session.rearGearMax as Number) : 12;
                    gearStr = (session.rearGearIdx as Number).format("%d") + "/" + rMaxG.format("%d");
                }
            }
            dc.setColor(hasRear ? fg : muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText((gearBoxL + rm.marginRight) / 2, numY, rm.fLbl, gearStr, Graphics.TEXT_JUSTIFY_CENTER);
        } else if (gSubMode == TelemetrySession.GRADE_SUB_WEATHER) {
            // Expanded 66px box: left relative wind compass arrow + right ambient temperature (°C / °F) flush with LP/AVG
            var wBoxL = rm.sx(168);
            var windR = rm.sx(9);
            var windCx = wBoxL + windR + rm.sx(1);
            var windCy = wedgeBaseY - windR;
            VectorIcons.drawWindArrowIcon(
                dc,
                windCx,
                windCy,
                windR,
                session.windArrowDeg,
                session.windType,
                session.windIsRelative,
                track,
                muted,
                isNight
            );
            var hasTemp = (session.weatherTempC != null);
            var tNumStr = "--";
            if (hasTemp) {
                var tc = session.weatherTempC as Float;
                var tDisp = rm.isStatuteTemp ? ((tc * 1.8) + 32.0) : tc;
                tNumStr = Math.round(tDisp).toNumber().format("%d");
            }
            var tFont = rm.fSubVal;
            var tBase = rm.bSubVal;
            var tNumW = dc.getTextWidthInPixels(tNumStr, tFont);
            var tAvail = rm.marginRight - (windCx + windR + rm.sx(3));
            var tUnitW = hasTemp ? rm.wTempUnit : 0;
            if ((tNumW + tUnitW) > tAvail) {
                tFont = rm.fLbl;
                tBase = rm.bLbl;
                tNumW = dc.getTextWidthInPixels(tNumStr, tFont);
            }
            var tY = wedgeBaseY - tBase;
            var uY = wedgeBaseY - rm.bLbl;
            if (hasTemp) {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(rm.marginRight, uY, rm.fLbl, rm.tempUnitStr, Graphics.TEXT_JUSTIFY_RIGHT);
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.drawText(rm.marginRight - tUnitW, tY, tFont, tNumStr, Graphics.TEXT_JUSTIFY_RIGHT);
            } else {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(rm.marginRight, tY, tFont, tNumStr, Graphics.TEXT_JUSTIFY_RIGHT);
            }
        } else {
            VectorIcons.drawGradeWedge(
                dc,
                session.gradeVal,
                rm.sx(177),
                rm.marginRight,
                wedgeBaseY,
                wedgeBaseY - (gNumY + rm.hGrade) - rm.sx(5),
                rm.sx(3),
                track,
                isNight
            );
        }
    }

    // 4a. Floating E3 36s HR Zone Sparkline (no gray horizontal baseline; dynamic >=20bpm span; 1 Hz endpoint pulse)
    function drawHrSparkline(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        var cnt = session.hrHistCnt;
        if (cnt <= 0) {
            return;
        }
        var hrPalette = isNight ? LayoutMetrics.NIGHT_HR_ZONE_COLORS : LayoutMetrics.HR_ZONE_COLORS;
        var cap = TelemetrySession.HR_HIST_SIZE;
        var startIdx = (cnt < cap) ? 0 : session.hrHistIdx;
        var xLeft = rm.marginX;
        var spanW = rm.marginRight - xLeft;
        var plotH = rm.sx(12);
        var yTop = rm.dividerY - (plotH / 2);

        if (cnt == 1) {
            var h0 = session.hrHist[startIdx];
            var z0 = session.resolveHrZone(h0);
            var c0 = (z0 >= 1 && z0 <= 5) ? hrPalette[z0 - 1] : (isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED);
            dc.setColor(c0, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(rm.marginRight, rm.dividerY, rm.sx(2));
            return;
        }

        // Dynamic auto-range over visible samples with minimum 20 bpm vertical span
        var minH = 999;
        var maxH = 0;
        for (var i = 0; i < cnt; i += 1) {
            var v = session.hrHist[(startIdx + i) % cap];
            if (v < minH) { minH = v; }
            if (v > maxH) { maxH = v; }
        }
        var spanH = maxH - minH;
        if (spanH < 20) {
            var pad = (20 - spanH) / 2;
            minH -= pad;
            spanH = 20;
        }

        var denom = (cnt > 1) ? (cnt - 1) : 1;
        var prevX = xLeft;
        var firstV = session.hrHist[startIdx];
        var prevY = yTop + plotH - (((firstV - minH) * plotH) / spanH);

        dc.setPenWidth(rm.sx(2));
        var lastCol = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        for (var k = 1; k < cnt; k += 1) {
            var v = session.hrHist[(startIdx + k) % cap];
            var curX = xLeft + ((k * spanW) / denom);
            var curY = yTop + plotH - (((v - minH) * plotH) / spanH);
            if (curY < yTop) { curY = yTop; }
            if (curY > yTop + plotH) { curY = yTop + plotH; }
            var z = session.resolveHrZone(v);
            lastCol = (z >= 1 && z <= 5) ? hrPalette[z - 1] : (isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED);
            dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(prevX, prevY, curX, curY);
            prevX = curX;
            prevY = curY;
        }
        dc.setPenWidth(1);

        // 1 Hz subtle breathing heartbeat dot at rightmost live HR sample
        var pulseR = ((session.hrHistIdx % 2) == 0) ? rm.sx(3) : rm.sx(2);
        dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(prevX, prevY, pulseR);
    }

    // 4. Floating E3 HR Sparkline + Symmetrical Italic HR (ECG Heart) / Tall AA Slash / Cadence (Crank)
    function drawHrAndCadence(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        isNight as Boolean
    ) as Void {
        drawHrSparkline(dc, session, rm, isNight);

        var hrStr = (session.hrVal != null) ? (session.hrVal as Number).format("%d") : "--";
        var cadStr = (session.cadenceVal != null) ? (session.cadenceVal as Number).format("%d") : "--";
        var numY = rm.hrY;
        var iconCy = numY + (rm.hBio / 2);
        var hrZone = session.hrZone;

        // Derive HR/Cadence width & Z5 pill bounds dynamically from actual center '/' left edge (zero magic-number drift across 4 tiers)
        var slashX = rm.sx(125);
        var slashW = dc.getTextWidthInPixels("/", rm.fBio);
        var slashLeft = slashX - ((slashW + 1) / 2);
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
        if (cadW > maxBioW) {
            cadFont = rm.fGrade;
            cadTextY = numY + ((rm.hBio - rm.hGrade) / 2);
            cadW = dc.getTextWidthInPixels(cadStr, cadFont);
            cadOver = RenderMetrics.italicOverhang(rm.hGrade);
        }
        var cadX = rm.sx(165);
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
