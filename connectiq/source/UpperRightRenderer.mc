// [INPUT]: 依赖 Toybox.Graphics/Lang/Math、TelemetrySession、MetricSlot、EnvironmentEngine、RenderMetrics、VectorIcons 与 LayoutMetrics
// [OUTPUT]: 导出无状态 UpperRightRenderer 模块，绘制速度-右上区灰色竖向分隔线、2 栏放大双槽（复用 MetricSlot.fillInline/resolveGearParts/drawInlineWindLvl，无坡度图）与 3 栏紧凑三槽
// [POS]: connectiq/source 的右上区几何真源与 2/3 栏渲染层，由 VeloGlanceView.onUpdate 扁平调用以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module UpperRightRenderer {
    // Reusable scratch geometry & palette context set once per drawDualSlot call (cuts 11-13 arg bytecode tax)
    var _l as Number = 0; var _w as Number = 0; var _t as Number = 0; var _h as Number = 0;
    var _fg as Number = 0; var _muted as Number = 0; var _track as Number = 0; var _night as Boolean = false;

    function getDividerX(rm as RenderMetrics) as Number { return rm.speedRightX + rm.sx(4); }
    function getDividerW(rm as RenderMetrics) as Number { return (rm.canvasW >= 380) ? 2 : 1; }
    function getSlotL(rm as RenderMetrics) as Number { return getDividerX(rm) + getDividerW(rm) + rm.sx(4); }
    function getAreaTop(rm as RenderMetrics) as Number { return rm.speedY; }
    function getAreaBot(rm as RenderMetrics) as Number { return rm.spdSubY + rm.bSubVal + rm.sx(4); }
    function getDualGap(rm as RenderMetrics) as Number { return rm.sx(6); }
    function getDualSlotH(rm as RenderMetrics) as Number { return (getAreaBot(rm) - getAreaTop(rm) - getDualGap(rm)) / 2; }
    function getDualSlotTop(rm as RenderMetrics, isTop as Boolean) as Number { return isTop ? getAreaTop(rm) : (getAreaBot(rm) - getDualSlotH(rm)); }
    function getTripleSlotH(rm as RenderMetrics) as Number { return (getAreaBot(rm) - getAreaTop(rm)) / 3; }
    function getTripleSlotTop(rm as RenderMetrics, idx as Number) as Number {
        var areaTop = getAreaTop(rm);
        return areaTop + (((getAreaBot(rm) - areaTop) * idx) / 3);
    }

    function drawDivider(dc as Graphics.Dc, rm as RenderMetrics, divCol as Number) as Void {
        var pad = rm.sx(2);
        var topY = getAreaTop(rm) + pad;
        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(getDividerX(rm), topY, getDividerW(rm), (getAreaBot(rm) - pad) - topY);
    }

    // Mode 2-slot: Enlarged frameless dual slots (fZoneBadge 18px, NO slope graphic)
    function drawDualSlot(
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
        _l = getSlotL(rm); _w = rm.marginRight - _l;
        _t = getDualSlotTop(rm, isTop); _h = getDualSlotH(rm);
        _fg = fg; _muted = muted; _track = track; _night = isNight;

        if (mode == MetricSlot.METRIC_GRADE) {
            drawGradeNum(dc, session.gradeVal, rm);
        } else if (mode == MetricSlot.METRIC_GEAR) {
            drawGear(dc, session, _l, _w, _t, _h, rm, fg, muted, divCol, track, bg, isNight);
        } else if (mode == MetricSlot.METRIC_LR) {
            var hasVal = (session.lrLeftPct != null && session.lrRightPct != null);
            var lrStr = hasVal ? ((session.lrLeftPct as Number).format("%d") + "-" + (session.lrRightPct as Number).format("%d")) : "--";
            var vf = (dc.getTextWidthInPixels(lrStr, rm.fZoneBadge) <= _w) ? rm.fZoneBadge : rm.fSubVal;
            var vb = (vf == rm.fZoneBadge) ? rm.bZoneBadge : rm.bSubVal;
            dc.setColor(hasVal ? fg : muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_l + (_w / 2), _t + ((_h - vb) / 2), vf, lrStr, Graphics.TEXT_JUSTIFY_CENTER);
        } else if (mode == MetricSlot.METRIC_WIND_LEVEL) {
            var wFont = rm.fSubVal; var wBase = rm.bSubVal; var dartR = rm.sx(5); var gap = rm.sx(2);
            var tStr = MetricSlot.formatWindTempNum(session.weatherTempC, rm.isStatuteTemp);
            var bStr = (session.windBeaufort != null) ? (session.windBeaufort as Number).format("%d") : "--";
            var totW = dc.getTextWidthInPixels(tStr, wFont) + (gap * 2) + (dartR * 2) + dc.getTextWidthInPixels(bStr, wFont);
            if (totW > _w) {
                wFont = rm.fLbl; wBase = rm.bLbl; dartR = rm.sx(4);
                totW = dc.getTextWidthInPixels(tStr, wFont) + (gap * 2) + (dartR * 2) + dc.getTextWidthInPixels(bStr, wFont);
            }
            MetricSlot.drawInlineWindLvl(dc, session, _l + ((_w - totW) / 2), _t + ((_h - wBase) / 2), wFont, wBase, dartR, gap, fg, muted, track, isNight, rm);
        } else if (mode == MetricSlot.METRIC_WIND_SPEED) {
            drawWindSpeed(dc, session, rm);
        } else {
            drawDualMetricCard(dc, mode, session, rm, zoneColors);
        }
    }

    // Mode 3-slot: Compact triple slots matching Power Sub-Row & Bottom Bar (reuses MetricSlot._s0)
    function drawTripleSlot(
        dc as Graphics.Dc,
        mode as Number,
        idx as Number,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var slotL = getSlotL(rm);
        var slotW = rm.marginRight - slotL;
        var slotTop = getTripleSlotTop(rm, idx);
        var slotH = getTripleSlotH(rm);
        var slot = MetricSlot._s0;
        MetricSlot.fillInline(mode, session, rm, fg, muted, zoneColors, isNight, slot);
        var vFont = rm.fSubVal; var vBase = rm.bSubVal;
        var lblGap = rm.sx(2); var sufGap = rm.sx(1); var padW = rm.sx(3);
        var w = MetricSlot.measureInline(dc, slot, session, rm, vFont, lblGap, sufGap, padW);
        if (w > slotW) {
            vFont = rm.fLbl; vBase = rm.bLbl; lblGap = rm.sx(1);
            w = MetricSlot.measureInline(dc, slot, session, rm, vFont, lblGap, sufGap, padW);
        }
        var y = slotTop + ((slotH - vBase) / 2);
        MetricSlot.drawInline(dc, slot, session, slotL + ((slotW - w) / 2), y, y + vBase - rm.bLbl, vFont, vBase, lblGap, sufGap, padW, fg, muted, divCol, track, isNight, rm);
    }

    // Enlarged 2-slot stacked card reusing MetricSlot.fillInline (eliminates duplicate 17-branch switch!)
    function drawDualMetricCard(
        dc as Graphics.Dc,
        mode as Number,
        session as TelemetrySession,
        rm as RenderMetrics,
        zoneColors as Array<Number>
    ) as Void {
        var s = MetricSlot._s0;
        MetricSlot.fillInline(mode, session, rm, _fg, _muted, zoneColors, _night, s);
        var lbl = s[1] as String;
        var valStr = s[2] as String;
        var suf = s[3] as String;
        var subLbl = (lbl.length() > 0) ? lbl : suf;
        var iconMode = s[4] as Number;
        var iconW = s[5] as Number;
        var flags = s[6] as Number;
        var ovCol = s[7] as Number;
        var isAlert = ((flags & MetricSlot.FLAG_ALERT) != 0);
        var valCol = (ovCol >= 0) ? ovCol : (((flags & MetricSlot.FLAG_STALE) != 0 || valStr.equals("--")) ? _muted : _fg);

        var cx = _l + (_w / 2);
        var vFont = rm.fZoneBadge; var vBase = rm.bZoneBadge;
        if (dc.getTextWidthInPixels(valStr, vFont) > _w) { vFont = rm.fSubVal; vBase = rm.bSubVal; }
        var gapY = rm.sx(1);
        var valY = _t + ((_h - (vBase + gapY + rm.bLbl)) / 2);
        var unitY = valY + vBase + gapY;

        if (isAlert) {
            var aw = dc.getTextWidthInPixels(valStr, vFont) + (rm.sx(4) * 2);
            if (aw > _w) { aw = _w; }
            dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx - (aw / 2), valY - rm.sx(1), aw, vBase + rm.sx(2), rm.sx(3));
            valCol = LayoutMetrics.W4_FG;
        }
        dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, valY, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
        if (iconMode >= 0) {
            var igap = rm.sx(2);
            var subW = iconW + igap + dc.getTextWidthInPixels(subLbl, rm.fLbl);
            var ix = _l + ((_w - subW) / 2);
            MetricSlot.drawRouteIcon(dc, iconMode, ix, unitY + (rm.bLbl / 2), _muted, rm);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(ix + iconW + igap, unitY, rm.fLbl, subLbl, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, unitY, rm.fLbl, subLbl, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function drawGradeNum(dc as Graphics.Dc, gradeVal as Float?, rm as RenderMetrics) as Void {
        var gNumStr = MetricSlot.formatGradeNumStr(gradeVal);
        var pctW = dc.getTextWidthInPixels("%", rm.fLbl);
        var vFont = rm.fZoneBadge; var vBase = rm.bZoneBadge;
        var vOver = RenderMetrics.italicOverhang(rm.hZoneBadge);
        var gap = rm.sx(2);
        var numW = dc.getTextWidthInPixels(gNumStr, vFont);
        var totW = numW + vOver + gap + pctW;
        if (totW > _w) { gap = rm.sx(1); totW = numW + vOver + gap + pctW; }
        if (totW > _w) {
            vFont = rm.fSubVal; vBase = rm.bSubVal;
            vOver = RenderMetrics.italicOverhang(rm.hSubVal);
            numW = dc.getTextWidthInPixels(gNumStr, vFont);
            totW = numW + vOver + gap + pctW;
        }
        var x0 = _l + ((_w - totW) / 2);
        var numY = _t + ((_h - vBase) / 2);
        dc.setColor(MetricSlot.resolveGradeTextColor(gradeVal, _fg, _muted, _night), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, numY, vFont, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + numW + vOver + gap, numY + vBase - rm.bLbl, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Solid rounded [G] badge + color-coded front/rear gear numbers (shared by 1-slot & 2-slot)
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
        var pillW = dc.getTextWidthInPixels("G", rm.fLbl) + (rm.sx(2) * 2);
        var pillH = rm.bLbl + rm.sx(4);
        var pillCol = hasRear ? (isNight ? LayoutMetrics.NIGHT_GEAR_ACTIVE : LayoutMetrics.DAY_GEAR_ACTIVE) : track;
        var pillFg = hasRear ? (isNight ? 0x000000 : 0xFFFFFF) : bg;
        var fStr = "--"; var sepStr = ""; var rStr = "";
        var fCol = muted; var rCol = muted;
        if (hasRear) {
            var p = MetricSlot.resolveGearParts(session, fg, muted, isNight);
            fStr = p[0] as String; sepStr = p[1] as String; rStr = p[2] as String;
            fCol = p[3] as Number; rCol = p[4] as Number;
        }
        var vFont = rm.fZoneBadge; var vBase = rm.bZoneBadge; var gap = rm.sx(3);
        var fw = 0; var sw = 0; var totalW = 0;
        for (var pass = 0; pass < 3; pass += 1) {
            if (pass == 1) { vFont = rm.fSubVal; vBase = rm.bSubVal; gap = rm.sx(2); }
            else if (pass == 2) { vFont = rm.fLbl; vBase = rm.bLbl; }
            fw = dc.getTextWidthInPixels(fStr, vFont);
            sw = hasRear ? dc.getTextWidthInPixels(sepStr, vFont) : 0;
            totalW = pillW + gap + fw + sw + (hasRear ? dc.getTextWidthInPixels(rStr, vFont) : 0);
            if (totalW <= slotW) { break; }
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
        if (hasRear) {
            tx += fw;
            dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(tx, valY, vFont, sepStr, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(rCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(tx + sw, valY, vFont, rStr, Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

    function drawWindSpeed(dc as Graphics.Dc, session as TelemetrySession, rm as RenderMetrics) as Void {
        var hasTemp = (session.weatherTempC != null);
        var tNumStr = MetricSlot.formatWindTemp(session.weatherTempC, rm.isStatuteTemp, false);
        var tUnitW = hasTemp ? rm.wTempUnit : 0;
        var tFont = rm.fSubVal; var tBase = rm.bSubVal; var dartR = rm.sx(5); var dartGap = rm.sx(2);
        var topW = (dartR * 2) + dartGap + dc.getTextWidthInPixels(tNumStr, tFont) + tUnitW;
        if (topW > _w) {
            tFont = rm.fLbl; tBase = rm.bLbl; dartR = rm.sx(4);
            topW = (dartR * 2) + dartGap + dc.getTextWidthInPixels(tNumStr, tFont) + tUnitW;
        }
        var rowGap = rm.sx(2);
        var topY = _t + ((_h - (tBase + rowGap + rm.bLbl)) / 2);
        var botY = topY + tBase + rowGap;
        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, _muted, _night);
        var topX0 = _l + ((_w - topW) / 2);
        VectorIcons.drawWindArrowIcon(dc, topX0 + dartR, topY + (tBase / 2), dartR, session.windArrowDeg, windCol, session.windIsCalm, _track, _muted);
        dc.setColor(hasTemp ? _fg : _muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(topX0 + (dartR * 2) + dartGap, topY, tFont, tNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        if (hasTemp) {
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(topX0 + topW, topY + tBase - rm.bLbl, rm.fLbl, rm.tempUnitStr, Graphics.TEXT_JUSTIFY_RIGHT);
        }
        var spdDisp = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var hasSpd = (spdDisp != null);
        var spdStr = hasSpd ? (spdDisp as Number).format("%d") : "--";
        var spdW = dc.getTextWidthInPixels(spdStr, rm.fLbl);
        if (hasSpd) {
            var botX0 = _l + ((_w - (spdW + rm.wSpdCompactUnit)) / 2);
            dc.setColor(session.windIsCalm ? _muted : windCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(botX0, botY, rm.fLbl, spdStr, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(botX0 + spdW, botY, rm.fLbl, rm.spdCompactUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_l + (_w / 2), botY, rm.fLbl, "--", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}
