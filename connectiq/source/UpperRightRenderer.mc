// [INPUT]: 依赖 Toybox.Graphics/Lang/Math、TelemetrySession、MetricSlot、EnvironmentEngine、RenderMetrics、VectorIcons 与 LayoutMetrics
// [OUTPUT]: 导出无状态 UpperRightRenderer 模块，绘制速度-右上区灰色竖向分隔线、2 栏放大双槽（复用 MetricSlot.fillInline/resolveGearParts/fillCompact，无坡度图）与 3 栏紧凑三槽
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
            var left = session.lrLeftPct;
            var right = session.lrRightPct;
            var valid = left != null && right != null;
            var l = valid ? (left as Number).toString() : "--";
            var r = valid ? (right as Number).toString() : "--";
            var font = rm.fZoneBadge;
            var base = rm.bZoneBadge;
            if (dc.getTextWidthInPixels(l + "-" + r, font) > _w) { font = rm.fSubVal; base = rm.bSubVal; }
            var x = _l + (_w - dc.getTextWidthInPixels(l + "-" + r, font)) / 2;
            var y = _t + (_h - base - rm.bLbl - rm.sx(2)) / 2;
            dc.setColor(valid ? fg : muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, l, Graphics.TEXT_JUSTIFY_LEFT);
            x += dc.getTextWidthInPixels(l, font);
            dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, "-", Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(valid ? fg : muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + dc.getTextWidthInPixels("-", font), y, font, r, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_l + _w / 2, y + base + rm.sx(2), rm.fLbl, "L / R", Graphics.TEXT_JUSTIFY_CENTER);
        } else if (mode == MetricSlot.METRIC_WIND_SPEED) {
            drawWindRows(dc, session, rm, bg);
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
        MetricSlot.fillCompact(mode, session, rm, fg, muted, zoneColors, isNight, slot);
        var vFont = rm.fSubVal; var vBase = rm.bSubVal;
        var lblGap = rm.sx(2); var sufGap = rm.sx(2); var padW = rm.sx(3);
        var w = MetricSlot.measureInline(dc, slot, session, rm, vFont, lblGap, sufGap, padW);
        if (w > slotW) {
            vFont = rm.fLbl; vBase = rm.bLbl; lblGap = rm.sx(1);
            w = MetricSlot.measureInline(dc, slot, session, rm, vFont, lblGap, sufGap, padW);
        }
        if (w > slotW && mode == MetricSlot.METRIC_LAP_ASCENT) {
            slot[5] = 0;
            w = MetricSlot.measureInline(dc, slot, session, rm, vFont, lblGap, sufGap, padW);
        }
        var y = slotTop + ((slotH - vBase) / 2);
        if ((slot[5] as Number) > 0) {
            MetricSlot.drawRouteIcon(dc, slot[4] as Number, slotL + ((slotW - w) / 2) + MetricSlot.compactIconOffset(dc, slot, lblGap, rm), y + vBase / 2, muted, rm);
        }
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
        var watts = mode == MetricSlot.METRIC_NP || mode == MetricSlot.METRIC_AP || mode == MetricSlot.METRIC_LP || mode == MetricSlot.METRIC_30S || mode == MetricSlot.METRIC_MAX;
        if (watts && !valStr.equals("--") && (flags & MetricSlot.FLAG_STALE) == 0) {
            var zone = session.powerEngine.getZoneForWatts(valStr.toNumber());
            valCol = MetricSlot.resolvePowerZoneValueColor(true, zone, zoneColors, _fg, _muted);
        }
        var pct = mode == MetricSlot.METRIC_WPRIME && session.wPrimePct != null;
        if (pct && !isAlert) { valStr = (session.wPrimePct as Number).toString(); }
        var gapY = rm.sx(2);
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
        if (pct && !isAlert) {
            var pw = dc.getTextWidthInPixels("%", rm.fLbl) + rm.sx(2);
            var nw = dc.getTextWidthInPixels(valStr, vFont);
            dc.drawText(cx - pw / 2, valY, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + (nw + pw) / 2, valY + vBase - rm.bLbl, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_RIGHT);
        } else {
            dc.drawText(cx, valY, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
        }
        if (watts || mode == MetricSlot.METRIC_PCT_FTP) {
            var tag = watts ? lbl : "%";
            var unit = watts ? "W" : "FTP";
            var tw = dc.getTextWidthInPixels(tag, rm.fLbl);
            var gap = rm.sx(watts ? 3 : 2);
            var tx = cx - (tw + gap + dc.getTextWidthInPixels(unit, rm.fLbl)) / 2;
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(tx, unitY, rm.fLbl, tag, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(watts && !_night ? 0x686868 : _muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(tx + tw + gap, unitY, rm.fLbl, unit, Graphics.TEXT_JUSTIFY_LEFT);
            return;
        }
        if (mode == MetricSlot.METRIC_CAL) {
            var fx = cx - (rm.sx(11) + dc.getTextWidthInPixels("kcal", rm.fLbl)) / 2;
            VectorIcons.drawFlameIcon(dc, fx + rm.sx(4), unitY + rm.bLbl / 2, _night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4], rm);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(fx + rm.sx(11), unitY, rm.fLbl, "kcal", Graphics.TEXT_JUSTIFY_LEFT);
            return;
        }
        if (iconMode >= 0) {
            var igap = rm.sx(2);
            if (mode == MetricSlot.METRIC_ASCENT) { subLbl = "Asc " + suf; }
            if (mode == MetricSlot.METRIC_ALTITUDE) { subLbl = "Alt " + suf; }
            if (mode == MetricSlot.METRIC_LAP_ASCENT) {
                var badge = dc.getTextWidthInPixels("LAP", rm.fLbl) + rm.sx(6);
                var bx = cx - (iconW + badge + 2 * igap + dc.getTextWidthInPixels(suf, rm.fLbl)) / 2;
                VectorIcons.drawAscentIcon(dc, bx, unitY + rm.bLbl / 2, _muted, rm);
                bx += iconW + igap;
                dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(bx, unitY - 1, badge, rm.bLbl + 3, rm.sx(2));
                dc.setColor(_night ? 0 : 0xffffff, Graphics.COLOR_TRANSPARENT);
                dc.drawText(bx + badge / 2, unitY, rm.fLbl, "LAP", Graphics.TEXT_JUSTIFY_CENTER);
                dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(bx + badge + igap, unitY, rm.fLbl, suf, Graphics.TEXT_JUSTIFY_LEFT);
                return;
            }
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
        var sign = "";
        if (gradeVal != null && !gNumStr.equals("0.0")) {
            sign = gNumStr.substring(0, 1) as String;
            gNumStr = gNumStr.substring(1, gNumStr.length()) as String;
        }
        var signW = dc.getTextWidthInPixels(sign, rm.fLbl);
        var pctW = dc.getTextWidthInPixels("%", rm.fLbl);
        var vFont = rm.fZoneBadge; var vBase = rm.bZoneBadge;
        var vOver = RenderMetrics.italicOverhang(rm.hZoneBadge);
        var gap = rm.sx(2);
        var numW = dc.getTextWidthInPixels(gNumStr, vFont);
        var totW = signW + numW + vOver + gap + pctW;
        if (totW > _w) { gap = rm.sx(1); totW = signW + numW + vOver + gap + pctW; }
        if (totW > _w) {
            vFont = rm.fSubVal; vBase = rm.bSubVal;
            vOver = RenderMetrics.italicOverhang(rm.hSubVal);
            numW = dc.getTextWidthInPixels(gNumStr, vFont);
            totW = signW + numW + vOver + gap + pctW;
        }
        var x0 = _l + ((_w - totW) / 2);
        var numY = _t + ((_h - vBase) / 2);
        dc.setColor(MetricSlot.resolveGradeTextColor(gradeVal, _fg, _muted, _night), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, numY + (vBase - rm.bLbl) / 2, rm.fLbl, sign, Graphics.TEXT_JUSTIFY_LEFT);
        x0 += signW;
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
        var vFont = rm.fZoneBadge; var vBase = rm.bZoneBadge; var gap = rm.sx(session.rightLayout == MetricSlot.RIGHT_LAYOUT_1 ? 2 : 3);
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
        pillH = vBase;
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

    function drawWindRows(dc as Graphics.Dc, session as TelemetrySession, rm as RenderMetrics, bg as Number) as Void {
        var temp = MetricSlot.formatWindTemp(session.weatherTempC, rm.isStatuteTemp, false);
        var wind = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var val = wind == null ? "--" : wind.toString();
        var unit = rm.spdCompactUnitStr;
        var col = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, _muted, _night);
        var font = rm.fSubVal;
        var base = rm.bSubVal;
        var width = 0;
        for (var i = 0; i < 2; i++) {
            var a = dc.getTextWidthInPixels(temp, font) + dc.getTextWidthInPixels(rm.tempUnitStr, rm.fLbl);
            var b = dc.getTextWidthInPixels(val, font) + dc.getTextWidthInPixels(unit, rm.fLbl);
            width = (a > b ? a : b) + rm.sx(17);
            if (width <= _w && 2 * base + rm.sx(2) <= _h) { break; }
            font = rm.fLbl; base = rm.bLbl;
        }
        var x = _l + (_w - width) / 2 + rm.sx(6);
        var y = _t + (_h - base * 2 - rm.sx(2)) / 2;
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x - rm.sx(3), y, rm.sx(6), base - rm.sx(3), rm.sx(3));
        dc.fillCircle(x, y + base - rm.sx(4), rm.sx(4));
        dc.setColor(bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x - 1, y + rm.sx(2), 2, base / 2);
        VectorIcons.drawWindArrowIcon(dc, x, y + base + rm.sx(2) + base / 2, rm.sx(6), session.windArrowDeg, col, session.windIsCalm, _track, _muted);
        x += rm.sx(9);
        for (var row = 0; row < 2; row++) {
            var str = row == 0 ? temp : val;
            dc.setColor(str.equals("--") ? _muted : (row == 0 ? _fg : (session.windIsCalm ? _muted : col)), Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, str, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + dc.getTextWidthInPixels(str, font) + rm.sx(2), y + base - rm.bLbl, rm.fLbl, row == 0 ? rm.tempUnitStr : unit, Graphics.TEXT_JUSTIFY_LEFT);
            y += base + rm.sx(2);
        }
    }
}
