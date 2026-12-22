// [INPUT]: 依赖 Toybox.Graphics/Lang/Math、TelemetrySession、MetricSlot、EnvironmentEngine、VectorIcons、RenderMetrics 与 LayoutMetrics
// [OUTPUT]: 导出无状态 UpperRightHeroRenderer 模块，渲染右上区 1 栏模式全部 22 项指标最大字号（fGrade 24px）与专属图形/排版表达
// [POS]: connectiq/source 的右上区 1 栏大卡片专用渲染层，由 VeloGlanceView.onUpdate 扁平调度以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module UpperRightHeroRenderer {
    // Reusable scratch geometry & palette context set once per drawHeroSlot call (slashes 11-13 param bytecode tax)
    var _l as Number = 0; var _w as Number = 0; var _t as Number = 0; var _h as Number = 0; var _cx as Number = 0;
    var _fg as Number = 0; var _muted as Number = 0; var _track as Number = 0; var _bg as Number = 0; var _night as Boolean = false;

    function drawHeroSlot(
        dc as Graphics.Dc,
        mode as Number,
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
        _l = UpperRightRenderer.getSlotL(rm); _w = rm.marginRight - _l;
        _t = UpperRightRenderer.getAreaTop(rm); _h = UpperRightRenderer.getAreaBot(rm) - _t;
        _cx = _l + (_w / 2);
        _fg = fg; _muted = muted; _track = track; _bg = bg; _night = isNight;

        if (mode == MetricSlot.METRIC_GRADE) {
            drawGradeHero(dc, session.gradeVal, rm);
        } else if (mode == MetricSlot.METRIC_PCT_FTP) {
            drawPctFtpArc(dc, session.pctFtpVal, session.powerZone, rm, zoneColors);
        } else if (mode == MetricSlot.METRIC_WKG) {
            drawWkgHero(dc, session.wkgVal, session.powerZone, rm, zoneColors);
        } else if (mode == MetricSlot.METRIC_WPRIME) {
            drawWPrimeHero(dc, session.wPrimePct, session.wPrimeLowAlert, rm);
        } else if (mode == MetricSlot.METRIC_LR) {
            drawLrHero(dc, session.lrLeftPct, session.lrRightPct, rm);
        } else if (mode == MetricSlot.METRIC_EF) {
            var ef = session.efficiencyText();
            var faded = ef.equals("--") || session.npStale || session.hrVal == null;
            drawThreeRowCard(dc, "EF", ef, faded ? _muted : _fg, "W/bpm", -1, 0, rm);
        } else if (mode == MetricSlot.METRIC_IF) {
            drawIfHero(dc, session.intensityFactor, session.npStale, rm);
        } else if (mode == MetricSlot.METRIC_TSS) {
            drawTssHero(dc, session.tssVal, session.npStale, rm);
        } else if (mode == MetricSlot.METRIC_CAL) {
            drawCalHero(dc, session.caloriesVal, rm);
        } else if (mode == MetricSlot.METRIC_GEAR) {
            drawGearHero(dc, session, rm, divCol);
        } else if (mode == MetricSlot.METRIC_WIND_SPEED) {
            drawWindHero(dc, session, rm);
        } else if (mode == MetricSlot.METRIC_DIST || mode == MetricSlot.METRIC_DEST ||
                   mode == MetricSlot.METRIC_ASCENT || mode == MetricSlot.METRIC_ALTITUDE ||
                   mode == MetricSlot.METRIC_LAP_ASCENT || mode == MetricSlot.METRIC_VAM) {
            drawRouteHero(dc, mode, session, rm, zoneColors);
        } else {
            drawPowerWattHero(dc, mode, session, rm, zoneColors);
        }
    }

    // Core Power watt heroes (NP/AP/LP/30s/MAX): minimal 3-row (tag / 24px zone-colored number / W) — zero 7-seg bars
    function drawPowerWattHero(dc as Graphics.Dc, mode as Number, session as TelemetrySession, rm as RenderMetrics, zoneColors as Array<Number>) as Void {
        var tag = "NP"; var wVal = session.npVal; var stale = session.npStale;
        if (mode == MetricSlot.METRIC_AP) { tag = "AP"; wVal = session.avgPowerVal; stale = false; }
        else if (mode == MetricSlot.METRIC_LP) { tag = "LP"; wVal = session.lapAvgPower; stale = false; }
        else if (mode == MetricSlot.METRIC_30S) { tag = "30s"; wVal = session.power30s; stale = false; }
        else if (mode == MetricSlot.METRIC_MAX) { tag = "MAX"; wVal = session.maxPowerVal; stale = false; }
        var valStr = (wVal != null) ? (wVal as Number).format("%d") : "--";
        var z = (wVal != null && !stale) ? session.powerEngine.getZoneForWatts(wVal) : 0;
        var vCol = stale ? _muted : MetricSlot.resolvePowerZoneValueColor(wVal != null, z, zoneColors, _fg, _muted);
        drawThreeRowCard(dc, tag, valStr, vCol, "W", -1, 0, rm);
    }

    // Route & Climbing 1-slot heroes: reuses MetricSlot.fillInline + drawThreeRowCard ([icon] FullTitle / 24px / unit)
    function drawRouteHero(dc as Graphics.Dc, mode as Number, session as TelemetrySession, rm as RenderMetrics, zoneColors as Array<Number>) as Void {
        var s = MetricSlot._s0;
        MetricSlot.fillInline(mode, session, rm, _fg, _muted, zoneColors, _night, s);
        var title = "Ascent";
        if (mode == MetricSlot.METRIC_DIST) { title = "Distance"; }
        else if (mode == MetricSlot.METRIC_DEST) { title = "To Dest"; }
        else if (mode == MetricSlot.METRIC_ALTITUDE) { title = "Altitude"; }

        else if (mode == MetricSlot.METRIC_VAM) { title = "VAM"; }
        var valStr = s[2] as String;
        drawThreeRowCard(dc, title, valStr, valStr.equals("--") ? _muted : _fg, s[3] as String, s[4] as Number, s[5] as Number, rm);
    }

    // Shared 3-row card helper ([optional icon] topLbl / auto-fit 24px hero number / unitLbl)
    function drawThreeRowCard(
        dc as Graphics.Dc, topLbl as String, valStr as String, valCol as Number,
        unitLbl as String, iconMode as Number, iconW as Number, rm as RenderMetrics
    ) as Void {
        var vFont = rm.fGrade; var vBase = rm.bGrade;
        if (dc.getTextWidthInPixels(valStr, vFont) > _w) { vFont = rm.fZoneBadge; vBase = rm.bZoneBadge; }
        if (dc.getTextWidthInPixels(valStr, vFont) > _w) { vFont = rm.fSubVal; vBase = rm.bSubVal; }
        var gap = rm.sx(3);
        var y0 = _t + ((_h - (rm.bLbl + gap + vBase + gap + rm.bLbl)) / 2);
        if (iconMode >= 0) {
            var tGap = rm.sx(3);
            var tx = _l + ((_w - (iconW + tGap + dc.getTextWidthInPixels(topLbl, rm.fLbl))) / 2);
            MetricSlot.drawRouteIcon(dc, iconMode == MetricSlot.METRIC_LAP_ASCENT ? MetricSlot.METRIC_ASCENT : iconMode, tx, y0 + (rm.bLbl / 2), _muted, rm);
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(tx + iconW + tGap, y0, rm.fLbl, topLbl, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_cx, y0, rm.fLbl, topLbl, Graphics.TEXT_JUSTIFY_CENTER);
        }
        dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, y0 + rm.bLbl + gap, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        var uy = y0 + rm.bLbl + gap + vBase + gap;
        var ux = _cx;
        if (iconMode == MetricSlot.METRIC_LAP_ASCENT) {
            var badge = dc.getTextWidthInPixels("LAP", rm.fLbl) + rm.sx(6);
            var left = _cx - (badge + gap + dc.getTextWidthInPixels(unitLbl, rm.fLbl)) / 2;
            dc.fillRoundedRectangle(left, uy - 1, badge, rm.bLbl + 3, rm.sx(2));
            dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + badge / 2, uy, rm.fLbl, "LAP", Graphics.TEXT_JUSTIFY_CENTER);
            ux += (badge + gap) / 2;
        }
        dc.setColor(_night ? _muted : 0x686868, Graphics.COLOR_TRANSPARENT);
        dc.drawText(ux, uy, rm.fLbl, unitLbl, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Shared top-label + hero-value skeleton for W'/L/R/IF/TSS bar cards; returns barY
    function drawBarHeroTop(dc as Graphics.Dc, tag as String, valStr as String, valCol as Number, preferGrade as Boolean, barH as Number, gap as Number, rm as RenderMetrics) as Number {
        var vFont = preferGrade ? rm.fGrade : rm.fZoneBadge;
        if (preferGrade && dc.getTextWidthInPixels(valStr, vFont) > _w) { vFont = rm.fZoneBadge; }
        var y0 = _t + ((_h - (rm.bLbl + gap + rm.bGrade + gap + barH)) / 2);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, y0, rm.fLbl, tag, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, y0 + rm.bLbl + gap, vFont, valStr, Graphics.TEXT_JUSTIFY_CENTER);
        return y0 + rm.bLbl + gap + rm.bGrade + gap;
    }

    function drawGradeHero(dc as Graphics.Dc, gradeVal as Float?, rm as RenderMetrics) as Void {
        var gStr = MetricSlot.formatGradeNumStr(gradeVal);
        var pctW = dc.getTextWidthInPixels("%", rm.fLbl);
        var vFont = rm.fGrade; var vBase = rm.bGrade;
        var over = RenderMetrics.italicOverhang(rm.hGrade);
        var gap = rm.sx(2);
        var numW = dc.getTextWidthInPixels(gStr, vFont);
        var totW = numW + over + gap + pctW;
        if (totW > _w) {
            vFont = rm.fZoneBadge; vBase = rm.bZoneBadge;
            over = RenderMetrics.italicOverhang(rm.hZoneBadge);
            numW = dc.getTextWidthInPixels(gStr, vFont);
            totW = numW + over + gap + pctW;
        }
        var x0 = _l + ((_w - totW) / 2);
        var numY = _t + rm.sx(5);
        dc.setColor(MetricSlot.resolveGradeTextColor(gradeVal, _fg, _muted, _night), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, numY, vFont, gStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + numW + over + gap, numY + vBase - rm.bLbl, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);
        var wedgeBot = _t + _h - rm.sx(4);
        var inset = rm.sx(4);
        VectorIcons.drawGradeWedge(dc, gradeVal, _l + inset, _l + _w - inset, wedgeBot, wedgeBot - (numY + vBase + rm.sx(4)), rm.sx(4), _track, _night);
    }

    function drawPctFtpArc(dc as Graphics.Dc, pctFtpVal as Number?, powerZone as Number, rm as RenderMetrics, zoneColors as Array<Number>) as Void {
        var pen = (rm.canvasW >= 380) ? 7 : 4;
        var rad = (_w / 2) - pen - rm.sx(4);
        var maxRad = _h - rm.bLbl - rm.sx(8);
        if (rad > maxRad) { rad = maxRad; }
        if (rad < 16) { rad = 16; }
        var cy = _t + rad + pen + rm.sx(6);
        dc.setPenWidth(pen);
        dc.setColor(_track, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx, cy, rad, Graphics.ARC_CLOCKWISE, 180, 0);
        var hasVal = (pctFtpVal != null);
        var valCol = MetricSlot.resolvePowerZoneValueColor(hasVal, powerZone, zoneColors, _fg, _muted);
        if (hasVal) {
            var p = pctFtpVal as Number;
            if (p > 150) { p = 150; }
            if (p > 0) {
                var endDeg = 180 - ((180 * p) / 150);
                if (endDeg >= 180) { endDeg = 179; }
                dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(_cx, cy, rad, Graphics.ARC_CLOCKWISE, 180, endDeg);
            }
        }
        var radMark = (60.0d * Math.PI) / 180.0d;
        var c = Math.cos(radMark); var s = Math.sin(radMark);
        dc.setPenWidth((rm.canvasW >= 380) ? 2 : 1);
        dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(
            _cx + Math.round(c * (rad - pen / 2 - 1).toDouble()).toNumber(), cy - Math.round(s * (rad - pen / 2 - 1).toDouble()).toNumber(),
            _cx + Math.round(c * (rad + pen / 2 + 1).toDouble()).toNumber(), cy - Math.round(s * (rad + pen / 2 + 1).toDouble()).toNumber()
        );
        dc.setPenWidth(1);
        dc.setColor(valCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, cy - rm.bZoneBadge + rm.sx(2), rm.fZoneBadge, hasVal ? (pctFtpVal as Number).format("%d") : "--", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        var split = _cx + (dc.getTextWidthInPixels("%", rm.fLbl) - dc.getTextWidthInPixels("FTP", rm.fLbl)) / 2;
        dc.drawText(split - rm.sx(1), cy + rm.sx(6), rm.fLbl, "%", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(split + rm.sx(1), cy + rm.sx(6), rm.fLbl, "FTP", Graphics.TEXT_JUSTIFY_LEFT);
    }

    function drawWkgHero(dc as Graphics.Dc, wkgVal as Float?, powerZone as Number, rm as RenderMetrics, zoneColors as Array<Number>) as Void {
        var hasVal = (wkgVal != null);
        var col = MetricSlot.resolvePowerZoneValueColor(hasVal, powerZone, zoneColors, _fg, _muted);
        var gap = rm.sx(2);
        var y0 = _t + ((_h - (rm.bGrade + gap + rm.bLbl + gap + rm.sx(17))) / 2);
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, y0, rm.fGrade, hasVal ? (wkgVal as Float).format("%.1f") : "--", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, y0 + rm.bGrade + gap, rm.fLbl, "W/kg", Graphics.TEXT_JUSTIFY_CENTER);
        var inset = rm.sx(3);
        VectorIcons.drawWkgSlider(dc, _l + inset, y0 + rm.bGrade + gap + rm.bLbl + rm.sx(12), _w - (inset * 2), wkgVal, col, _track, _muted, rm);
    }

    function drawWPrimeHero(dc as Graphics.Dc, wpPct as Number?, isLow as Boolean, rm as RenderMetrics) as Void {
        var col = _muted;
        if (wpPct != null) {
            var p = wpPct as Number;
            col = (isLow || p < 20) ? LayoutMetrics.W4_BG
                : ((p < 50) ? (_night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4])
                : (_night ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL));
        }
        var barH = rm.sx(8); var inset = rm.sx(3);
        var barY = drawBarHeroTop(dc, "W'", (wpPct != null) ? ((wpPct as Number).format("%d") + "%") : "--", (wpPct != null) ? (isLow ? LayoutMetrics.W4_BG : _fg) : _muted, true, barH, rm.sx(5), rm);
        VectorIcons.drawBatteryBar(dc, _l + inset, barY, _w - (inset * 2), barH, wpPct, col, _track, _bg, rm);
    }

    function drawLrHero(dc as Graphics.Dc, lPct as Number?, rPct as Number?, rm as RenderMetrics) as Void {
        var hasVal = (lPct != null && rPct != null);
        var col = _muted;
        if (hasVal) {
            var diff = ((lPct as Number) - 50).abs();
            col = (diff <= 2) ? (_night ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL)
                : ((diff <= 4) ? (_night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4])
                : (_night ? LayoutMetrics.NIGHT_WIND_HEAD : LayoutMetrics.DAY_WIND_HEAD));
        }
        var barH = rm.sx(8); var inset = rm.sx(3);
        var barY = drawBarHeroTop(dc, "L  /  R", hasVal ? "" : "--", hasVal ? _fg : _muted, false, barH, rm.sx(5), rm);
        if (hasVal) {
            var y = barY - rm.sx(5) - (rm.bGrade + rm.bZoneBadge) / 2;
            var mid = _cx + ((lPct == 100) ? rm.sx(13) : ((rPct == 100) ? -rm.sx(13) : 0));
            var pad = dc.getTextWidthInPixels("-", rm.fZoneBadge) / 2 + rm.sx(2);
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(mid - pad, y, rm.fZoneBadge, (lPct as Number).format("%d"), Graphics.TEXT_JUSTIFY_RIGHT);
            dc.drawText(mid + pad, y, rm.fZoneBadge, (rPct as Number).format("%d"), Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(_track, Graphics.COLOR_TRANSPARENT);
            dc.drawText(mid, y, rm.fZoneBadge, "-", Graphics.TEXT_JUSTIFY_CENTER);
        }
        VectorIcons.drawBalanceBar(dc, _l + inset, barY, _w - (inset * 2), barH, lPct, col, _track, _fg);
    }

    function drawIfHero(dc as Graphics.Dc, ifVal as Float?, stale as Boolean, rm as RenderMetrics) as Void {
        var hasVal = (ifVal != null); var col = _muted;
        if (hasVal && !stale) {
            var v = ifVal as Float;
            col = (v < 0.75) ? (_night ? LayoutMetrics.NIGHT_WIND_CROSS : LayoutMetrics.DAY_WIND_CROSS)
                : ((v < 0.90) ? (_night ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL)
                : ((v <= 1.05) ? (_night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4])
                : (_night ? LayoutMetrics.NIGHT_WIND_HEAD : LayoutMetrics.DAY_WIND_HEAD)));
        }
        var barH = rm.sx(8); var inset = rm.sx(3);
        var barY = drawBarHeroTop(dc, "IF", hasVal ? (ifVal as Float).format("%.2f") : "--", (hasVal && !stale) ? _fg : _muted, true, barH, rm.sx(5), rm);
        VectorIcons.drawThresholdBar(dc, _l + inset, barY, _w - (inset * 2), barH, hasVal ? ((ifVal as Float) / 1.20) : null, 0.833, col, _track, _fg);
    }

    function drawTssHero(dc as Graphics.Dc, tssVal as Number?, stale as Boolean, rm as RenderMetrics) as Void {
        var hasVal = (tssVal != null); var lit = 0; var col = _muted;
        if (hasVal && !stale) {
            var tv = tssVal as Number;
            if (tv >= 300) { lit = 4; col = _night ? LayoutMetrics.NIGHT_WIND_HEAD : LayoutMetrics.DAY_WIND_HEAD; }
            else if (tv >= 200) { lit = 3; col = _night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4]; }
            else if (tv >= 100) { lit = 2; col = _night ? LayoutMetrics.NIGHT_WIND_CROSS : LayoutMetrics.DAY_WIND_CROSS; }
            else if (tv > 0) { lit = 1; col = _night ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL; }
        }
        var barH = rm.sx(8); var inset = rm.sx(3);
        var barY = drawBarHeroTop(dc, "TSS", hasVal ? (tssVal as Number).format("%d") : "--", (hasVal && !stale) ? _fg : _muted, true, barH, rm.sx(5), rm);
        VectorIcons.drawStepBlocks(dc, _l + inset, barY, _w - (inset * 2), barH, lit, col, _track, rm);
    }

    function drawCalHero(dc as Graphics.Dc, calVal as Number?, rm as RenderMetrics) as Void {
        var hasVal = (calVal != null);
        var valStr = hasVal ? (calVal as Number).format("%d") : "--";
        drawThreeRowCard(dc, "", valStr, hasVal ? _fg : _muted, "kcal", -1, 0, rm);
        var base = dc.getTextWidthInPixels(valStr, rm.fGrade) <= _w ? rm.bGrade : rm.bZoneBadge;
        VectorIcons.drawFlameIcon(dc, _cx, _t + (_h - base - rm.bLbl) / 2 - rm.sx(3),
            _night ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4], rm);
    }

    function drawGearHero(dc as Graphics.Dc, session as TelemetrySession, rm as RenderMetrics, divCol as Number) as Void {
        var cross = (session.rearGearIdx != null) && MetricSlot.isCrossChain(session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax);
        var activeCol = cross ? (_night ? LayoutMetrics.NIGHT_GEAR_CROSS : LayoutMetrics.DAY_GEAR_CROSS)
            : (_night ? LayoutMetrics.NIGHT_GEAR_ACTIVE : LayoutMetrics.DAY_GEAR_ACTIVE);
        var topH = (_h * 52) / 100;
        UpperRightRenderer.drawGear(dc, session, _l, _w, _t, topH, rm, _fg, _muted, divCol, _track, _bg, _night);
        var inset = rm.sx(3);
        var barMaxH = _h - topH - rm.sx(6);
        if (barMaxH < 8) { barMaxH = 8; }
        VectorIcons.drawCassetteBars(dc, _l + inset, _t + _h - rm.sx(3), _w - (inset * 2), barMaxH,
            session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax, activeCol, _fg, _track, rm);
    }

    // Temperature and wind speed with direction arrow
    function drawWindHero(dc as Graphics.Dc, session as TelemetrySession, rm as RenderMetrics) as Void {
        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, _muted, _night);
        var hasTemp = (session.weatherTempC != null);
        var temp = MetricSlot.formatWindTemp(session.weatherTempC, rm.isStatuteTemp, false);
        var unit = hasTemp ? rm.tempUnitStr : "";
        var tf = rm.fZoneBadge;
        var tb = rm.bZoneBadge;
        var extra = rm.sx(15) + dc.getTextWidthInPixels(unit, rm.fLbl);
        if (extra + dc.getTextWidthInPixels(temp, tf) > _w) { tf = rm.fSubVal; tb = rm.bSubVal; }
        var x = _cx - (extra + dc.getTextWidthInPixels(temp, tf)) / 2;
        var y = _t + rm.sx(4);
        var bulb = x + rm.sx(5);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(bulb - rm.sx(3), y, rm.sx(6), tb - rm.sx(3), rm.sx(3));
        dc.fillCircle(bulb, y + tb - rm.sx(5), rm.sx(5));
        dc.setColor(_bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(bulb - 1, y + rm.sx(2), 3, tb / 2);
        dc.setColor(hasTemp ? _fg : _muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + rm.sx(14), y, tf, temp, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(2 * _cx - x, y + tb - rm.bLbl, rm.fLbl, unit, Graphics.TEXT_JUSTIFY_RIGHT);

        var wind = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var value = wind == null ? "--" : (wind as Number).format("%d");
        var right = _cx + _w / 5;
        var font = rm.fGrade;
        var base = rm.bGrade;
        if (dc.getTextWidthInPixels(value, font) > _w * 3 / 5) { font = rm.fZoneBadge; base = rm.bZoneBadge; }
        var bottom = _t + _h - rm.sx(4);
        var top = bottom - rm.bLbl - rm.sx(3) - base;
        VectorIcons.drawWindArrowIcon(dc, _l + _w / 5, (top + bottom) / 2, _w / 5 - rm.sx(1),
            session.windArrowDeg, windCol, session.windIsCalm, _track, _muted);
        dc.setColor(wind != null && !session.windIsCalm ? windCol : _muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(right, top, font, value, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(_muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(right, bottom - rm.bLbl, rm.fLbl, rm.spdCompactUnitStr, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
