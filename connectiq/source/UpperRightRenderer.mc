// [INPUT]: 依赖 Toybox.Graphics/Lang/Math、TelemetrySession、EnvironmentEngine、RenderMetrics、VectorIcons 与 LayoutMetrics 调色板
// [OUTPUT]: 导出无状态 UpperRightRenderer 模块，绘制无框等高居中双槽（8 模式：坡度数字/坡度图形/G1 撞色档位/W/kg/%FTP/风级/风速/空白关闭）
// [POS]: connectiq/source 的右上区双槽专用渲染层，由 VeloGlanceView.onUpdate 扁平调用两次以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module UpperRightRenderer {
    function getSlotL(rm as RenderMetrics) as Number {
        return rm.sx(168);
    }

    function getAreaTop(rm as RenderMetrics) as Number {
        return rm.speedY;
    }

    function getAreaBot(rm as RenderMetrics) as Number {
        return rm.spdSubY + rm.bSubVal + rm.sx(3);
    }

    function getSlotGap(rm as RenderMetrics) as Number {
        return rm.sx(8);
    }

    // Equal-height top & bottom slots; any odd rounding pixel stays in the blank center gap
    function getSlotH(rm as RenderMetrics) as Number {
        return (getAreaBot(rm) - getAreaTop(rm) - getSlotGap(rm)) / 2;
    }

    function getSlotTop(rm as RenderMetrics, isTop as Boolean) as Number {
        return isTop ? getAreaTop(rm) : (getAreaBot(rm) - getSlotH(rm));
    }

    // Grade text color: null -> muted, flat |g|<1% -> high-contrast fg (distinct from null), >=1% / <=-1% -> ClimbPro 6-tier
    function resolveGradeTextColor(
        gradeVal as Float?,
        fg as Number,
        muted as Number,
        isNight as Boolean
    ) as Number {
        if (gradeVal == null) {
            return muted;
        }
        var gv = gradeVal as Float;
        if (gv.abs() < 1.0) {
            return fg;
        }
        return VectorIcons.getGradeWedgeColor(gv, isNight);
    }

    // Shared color resolver for W/kg & %FTP cards: no value -> muted, live zone 1..7 -> zone color, 0W/no-zone -> fg
    function resolvePowerZoneValueColor(
        hasVal as Boolean,
        powerZone as Number,
        zoneColors as Array<Number>,
        fg as Number,
        muted as Number
    ) as Number {
        if (!hasVal) {
            return muted;
        }
        if (powerZone >= 1 && powerZone <= LayoutMetrics.POWER_ZONE_COUNT) {
            return zoneColors[powerZone - 1];
        }
        return fg;
    }

    // Detects 2x/3x extreme cross-chain combinations (big ring + 2 lightest cogs, or small ring + 2 heaviest cogs)
    function isCrossChain(
        frontIdx as Number?,
        frontMax as Number?,
        rearIdx as Number?,
        rearMax as Number?
    ) as Boolean {
        if (frontIdx == null || rearIdx == null) {
            return false;
        }
        var fMax = (frontMax != null) ? (frontMax as Number) : 2;
        if (fMax < 2) {
            return false;
        }
        var rMax = (rearMax != null) ? (rearMax as Number) : 12;
        if (rMax < 7) {
            return false;
        }
        var fi = frontIdx as Number;
        var ri = rearIdx as Number;
        return ((fi == fMax && ri <= 2) || (fi == 1 && ri >= rMax - 1));
    }

    function resolveFrontGearColor(
        frontIdx as Number?,
        frontMax as Number?,
        fg as Number,
        isNight as Boolean
    ) as Number {
        if (frontIdx == null) {
            return fg;
        }
        var fMax = (frontMax != null && (frontMax as Number) >= 1 && (frontMax as Number) <= 3)
            ? (frontMax as Number)
            : 2;
        if (fMax < 2) {
            return fg;
        }
        var fi = frontIdx as Number;
        if (fi >= fMax) {
            return isNight ? LayoutMetrics.NIGHT_GEAR_BIG : LayoutMetrics.DAY_GEAR_BIG;
        }
        if (fi <= 1) {
            return isNight ? LayoutMetrics.NIGHT_GEAR_SMALL : LayoutMetrics.DAY_GEAR_SMALL;
        }
        return isNight ? LayoutMetrics.NIGHT_GEAR_MID : LayoutMetrics.DAY_GEAR_MID;
    }

    // Flat slot dispatcher invoked twice from VeloGlanceView.onUpdate() (top slot then bottom slot)
    function drawSlot(
        dc as Graphics.Dc,
        mode as Number,
        isTop as Boolean,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        track as Number,
        bg as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        if (mode == TelemetrySession.RIGHT_SLOT_OFF) {
            return;
        }
        var slotL = getSlotL(rm);
        var slotR = rm.marginRight;
        var slotW = slotR - slotL;
        var slotTop = getSlotTop(rm, isTop);
        var slotH = getSlotH(rm);

        if (mode == TelemetrySession.RIGHT_SLOT_GRADE_NUM) {
            drawGradeNum(dc, session.gradeVal, slotL, slotW, slotTop, slotH, rm, fg, muted, isNight);
        } else if (mode == TelemetrySession.RIGHT_SLOT_GEAR) {
            drawGear(dc, session, slotL, slotW, slotTop, slotH, rm, fg, muted, divCol, track, bg, isNight);
        } else if (mode == TelemetrySession.RIGHT_SLOT_WIND_LEVEL) {
            drawWindLevel(dc, session, slotL, slotW, slotTop, slotH, rm, fg, muted, track, isNight);
        } else if (mode == TelemetrySession.RIGHT_SLOT_WIND_SPEED) {
            drawWindSpeed(dc, session, slotL, slotW, slotTop, slotH, rm, fg, muted, track, isNight);
        } else if (mode == TelemetrySession.RIGHT_SLOT_WKG) {
            var hasWkg = (session.wkgVal != null);
            var wkgStr = hasWkg ? (session.wkgVal as Float).format("%.1f") : "--";
            drawPowerMetricCard(dc, wkgStr, hasWkg, "W/kg", session.powerZone, slotL, slotW, slotTop, slotH, rm, fg, muted, zoneColors);
        } else if (mode == TelemetrySession.RIGHT_SLOT_PCT_FTP) {
            var hasPct = (session.pctFtpVal != null);
            var pctStr = hasPct ? (session.pctFtpVal as Number).format("%d") : "--";
            drawPowerMetricCard(dc, pctStr, hasPct, "%FTP", session.powerZone, slotL, slotW, slotTop, slotH, rm, fg, muted, zoneColors);
        } else {
            var inset = rm.sx(2);
            VectorIcons.drawGradeWedge(
                dc, session.gradeVal,
                slotL + inset, slotR - inset,
                (slotTop + slotH) - rm.sx(2),
                slotH - rm.sx(4),
                rm.sx(3), track, isNight
            );
        }
    }

    // Mode 5: Centered italic grade numeral (fZoneBadge 18px + ClimbPro multi-color) + muted "%"
    function drawGradeNum(
        dc as Graphics.Dc,
        gradeVal as Float?,
        slotL as Number,
        slotW as Number,
        slotTop as Number,
        slotH as Number,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        isNight as Boolean
    ) as Void {
        var gNumStr = "--";
        if (gradeVal != null) {
            var gv = gradeVal as Float;
            var mag = gv.abs();
            if (mag < 0.05) {
                gNumStr = "0.0";
            } else {
                var sign = (gv < 0.0) ? "-" : "+";
                gNumStr = (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
            }
        }

        var vFont = rm.fZoneBadge;
        var vBase = rm.bZoneBadge;
        var vOver = RenderMetrics.italicOverhang(rm.hZoneBadge);
        var gap = rm.sx(2);
        var numW = dc.getTextWidthInPixels(gNumStr, vFont);
        var totW = numW + vOver + gap + rm.wPctLbl;
        if (totW > slotW) {
            gap = rm.sx(1);
            totW = numW + vOver + gap + rm.wPctLbl;
        }
        if (totW > slotW) {
            vFont = rm.fSubVal;
            vBase = rm.bSubVal;
            vOver = RenderMetrics.italicOverhang(rm.hSubVal);
            numW = dc.getTextWidthInPixels(gNumStr, vFont);
            totW = numW + vOver + gap + rm.wPctLbl;
        }

        var x0 = slotL + ((slotW - totW) / 2);
        var numY = slotTop + ((slotH - vBase) / 2);
        var pctY = numY + vBase - rm.bLbl;
        var numCol = resolveGradeTextColor(gradeVal, fg, muted, isNight);

        dc.setColor(numCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, numY, vFont, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + numW + vOver + gap, pctY, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Mode 1 (G1): Solid rounded [G] badge + color-coded front/rear gear numbers with cross-chain red alert
    function drawGear(
        dc as Graphics.Dc,
        session as TelemetrySession,
        slotL as Number,
        slotW as Number,
        slotTop as Number,
        slotH as Number,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        track as Number,
        bg as Number,
        isNight as Boolean
    ) as Void {
        var hasRear = (session.rearGearIdx != null);
        var pillW = rm.wGearMicro + (rm.sx(2) * 2);
        var pillH = rm.bLbl + rm.sx(4);
        var pillCol = hasRear
            ? (isNight ? LayoutMetrics.NIGHT_GEAR_ACTIVE : LayoutMetrics.DAY_GEAR_ACTIVE)
            : track;
        var pillFg = hasRear ? (isNight ? 0x000000 : 0xFFFFFF) : bg;

        var vFont = rm.fSubVal;
        var vBase = rm.bSubVal;
        var gap = rm.sx(3);

        if (!hasRear) {
            var dashW = dc.getTextWidthInPixels("--", vFont);
            var dx = slotL + ((slotW - (pillW + gap + dashW)) / 2);
            var dy = slotTop + ((slotH - vBase) / 2);
            var dPillY = dy + ((vBase - pillH) / 2);
            dc.setColor(pillCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(dx, dPillY, pillW, pillH, rm.sx(3));
            dc.setColor(pillFg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dx + rm.sx(2), dPillY + ((pillH - rm.bLbl) / 2), rm.fLbl, "G", Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dx + pillW + gap, dy, vFont, "--", Graphics.TEXT_JUSTIFY_LEFT);
            return;
        }

        var is2x = (session.frontGearIdx != null && (session.frontGearMax == null || (session.frontGearMax as Number) > 1));
        var fStr = "";
        var sepStr = "";
        var rStr = "";
        var fCol = fg;
        var rCol = fg;
        if (is2x) {
            fStr = (session.frontGearIdx as Number).format("%d");
            sepStr = "-";
            rStr = (session.rearGearIdx as Number).format("%d");
            fCol = resolveFrontGearColor(session.frontGearIdx, session.frontGearMax, fg, isNight);
            if (isCrossChain(session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax)) {
                rCol = isNight ? LayoutMetrics.NIGHT_GEAR_CROSS : LayoutMetrics.DAY_GEAR_CROSS;
            }
        } else {
            fStr = (session.rearGearIdx as Number).format("%d");
            sepStr = "/";
            var rMax = (session.rearGearMax != null) ? (session.rearGearMax as Number) : 12;
            rStr = rMax.format("%d");
            rCol = muted;
        }

        var fw = dc.getTextWidthInPixels(fStr, vFont);
        var sw = dc.getTextWidthInPixels(sepStr, vFont);
        var rw = dc.getTextWidthInPixels(rStr, vFont);
        var totalW = pillW + gap + fw + sw + rw;
        if (totalW > slotW) {
            gap = rm.sx(2);
            totalW = pillW + gap + fw + sw + rw;
        }
        if (totalW > slotW) {
            vFont = rm.fLbl;
            vBase = rm.bLbl;
            fw = dc.getTextWidthInPixels(fStr, vFont);
            sw = dc.getTextWidthInPixels(sepStr, vFont);
            rw = dc.getTextWidthInPixels(rStr, vFont);
            totalW = pillW + gap + fw + sw + rw;
        }

        var x0 = slotL + ((slotW - totalW) / 2);
        var valY = slotTop + ((slotH - vBase) / 2);
        var pillY = valY + ((vBase - pillH) / 2);
        dc.setColor(pillCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x0, pillY, pillW, pillH, rm.sx(3));
        dc.setColor(pillFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + rm.sx(2), pillY + ((pillH - rm.bLbl) / 2), rm.fLbl, "G", Graphics.TEXT_JUSTIFY_LEFT);

        var tx = x0 + pillW + gap;
        dc.setColor(fCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, valY, vFont, fStr, Graphics.TEXT_JUSTIFY_LEFT);
        tx += fw;
        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, valY, vFont, sepStr, Graphics.TEXT_JUSTIFY_LEFT);
        tx += sw;
        dc.setColor(rCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, valY, vFont, rStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Mode 2: Single-row "19° [dart] 2" centered inside frameless slot
    function drawWindLevel(
        dc as Graphics.Dc,
        session as TelemetrySession,
        slotL as Number,
        slotW as Number,
        slotTop as Number,
        slotH as Number,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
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
        var dartR = rm.sx(5);
        var gapL = rm.sx(3);
        var gapR = rm.sx(2);
        var tempW = dc.getTextWidthInPixels(tempStr, wFont);
        var bftW = dc.getTextWidthInPixels(bftStr, wFont);
        var totW = tempW + gapL + (dartR * 2) + gapR + bftW;
        if (totW > slotW) {
            wFont = rm.fLbl;
            wBase = rm.bLbl;
            dartR = rm.sx(4);
            gapL = rm.sx(2);
            gapR = rm.sx(2);
            tempW = dc.getTextWidthInPixels(tempStr, wFont);
            bftW = dc.getTextWidthInPixels(bftStr, wFont);
            totW = tempW + gapL + (dartR * 2) + gapR + bftW;
        }

        var x0 = slotL + ((slotW - totW) / 2);
        var tY = slotTop + ((slotH - wBase) / 2);
        dc.setColor(hasTemp ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, tY, wFont, tempStr, Graphics.TEXT_JUSTIFY_LEFT);

        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        VectorIcons.drawWindArrowIcon(
            dc, x0 + tempW + gapL + dartR, tY + (wBase / 2), dartR,
            session.windArrowDeg, windCol, session.windIsCalm, track, muted
        );
        dc.setColor((hasBft && !session.windIsCalm) ? windCol : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + totW, tY, wFont, bftStr, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    // Mode 3: Two-row inside frameless slot — top "[dart] 19°C", bottom "28km/h" (dart never hidden)
    function drawWindSpeed(
        dc as Graphics.Dc,
        session as TelemetrySession,
        slotL as Number,
        slotW as Number,
        slotTop as Number,
        slotH as Number,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
        var hasTemp = (session.weatherTempC != null);
        var tNumStr = hasTemp
            ? Math.round(rm.isStatuteTemp ? (((session.weatherTempC as Float) * 1.8) + 32.0) : (session.weatherTempC as Float)).toNumber().format("%d")
            : "--";
        var tUnitW = hasTemp ? rm.wTempUnit : 0;

        var tFont = rm.fSubVal;
        var tBase = rm.bSubVal;
        var dartR = rm.sx(5);
        var dartGap = rm.sx(2);
        var tNumW = dc.getTextWidthInPixels(tNumStr, tFont);
        var topW = (dartR * 2) + dartGap + tNumW + tUnitW;
        if (topW > slotW) {
            tFont = rm.fLbl;
            tBase = rm.bLbl;
            dartR = rm.sx(4);
            tNumW = dc.getTextWidthInPixels(tNumStr, tFont);
            topW = (dartR * 2) + dartGap + tNumW + tUnitW;
        }

        var rowGap = rm.sx(2);
        var stackH = tBase + rowGap + rm.bLbl;
        var topY = slotTop + ((slotH - stackH) / 2);
        var topBaseY = topY + tBase;
        var botY = topBaseY + rowGap;

        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        var topX0 = slotL + ((slotW - topW) / 2);
        VectorIcons.drawWindArrowIcon(
            dc, topX0 + dartR, topY + (tBase / 2), dartR,
            session.windArrowDeg, windCol, session.windIsCalm, track, muted
        );
        dc.setColor(hasTemp ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(topX0 + (dartR * 2) + dartGap, topY, tFont, tNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        if (hasTemp) {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(topX0 + topW, topBaseY - rm.bLbl, rm.fLbl, rm.tempUnitStr, Graphics.TEXT_JUSTIFY_RIGHT);
        }

        var spdDisp = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var hasSpd = (spdDisp != null);
        var spdStr = hasSpd ? (spdDisp as Number).format("%d") : "--";
        var spdW = dc.getTextWidthInPixels(spdStr, rm.fLbl);
        var botW = spdW + (hasSpd ? rm.wSpdCompactUnit : 0);
        var botX0 = slotL + ((slotW - botW) / 2);
        if (hasSpd) {
            dc.setColor(session.windIsCalm ? muted : windCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(botX0, botY, rm.fLbl, spdStr, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(botX0 + spdW, botY, rm.fLbl, rm.spdCompactUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(slotL + (slotW / 2), botY, rm.fLbl, "--", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // Modes 4 & 6: Shared two-row power-zone-colored metric card (W/kg & %FTP) centered inside frameless slot
    function drawPowerMetricCard(
        dc as Graphics.Dc,
        valStr as String,
        hasVal as Boolean,
        unitStr as String,
        powerZone as Number,
        slotL as Number,
        slotW as Number,
        slotTop as Number,
        slotH as Number,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        zoneColors as Array<Number>
    ) as Void {
        var cx = slotL + (slotW / 2);
        var valCol = resolvePowerZoneValueColor(hasVal, powerZone, zoneColors, fg, muted);
        var vFont = rm.fZoneBadge;
        var vBase = rm.bZoneBadge;
        if (dc.getTextWidthInPixels(valStr, vFont) > slotW) {
            vFont = rm.fSubVal;
            vBase = rm.bSubVal;
        }
        var gapY = rm.sx(1);
        var totalH = vBase + gapY + rm.bLbl;
        var valY = slotTop + ((slotH - totalH) / 2);
        var unitY = valY + vBase + gapY;

        dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, valY, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, unitY, rm.fLbl, unitStr, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
