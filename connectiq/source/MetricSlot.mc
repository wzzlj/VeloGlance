// [INPUT]: 依赖 Toybox.Application.Properties/Graphics/Lang/Math、TelemetrySession、TelemetryBands 单位换算、EnvironmentEngine、VectorIcons、RenderMetrics 与 LayoutMetrics
// [OUTPUT]: 导出无状态 MetricSlot 模块，统一管理 22 项遥测指标 ID 与展示秩序 METRIC_ORDER、旧版升级映射、共享 3 槽零分配描述符解析/测量/绘制（含 0..3 栏居中竖线行 drawPipedRow）与紧凑分屏格式化
// [POS]: connectiq/source 的三区 9 槽统一指标单一真源，被 TelemetrySession、UpperRightRenderer、UpperRightHeroRenderer、PowerDeckRenderer、VeloGlanceView 与 SettingsMenu 共享
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module MetricSlot {
    public const RIGHT_LAYOUT_1 = 1;
    public const RIGHT_LAYOUT_2 = 2;
    public const RIGHT_LAYOUT_3 = 3;

    // Unified 22-metric pool (0..11 match legacy PSUB_* for lossless upgrades; 17 retired Total Descent)
    public const METRIC_NP = 0;
    public const METRIC_LP = 1;
    public const METRIC_WPRIME = 2;
    public const METRIC_30S = 3;
    public const METRIC_MAX = 4;
    public const METRIC_LR = 5;
    public const METRIC_GEAR = 6;
    public const METRIC_IF = 7;
    public const METRIC_TSS = 8;
    public const METRIC_CAL = 9;
    public const METRIC_AP = 10;
    public const METRIC_WKG = 11;
    public const METRIC_PCT_FTP = 12;
    public const METRIC_GRADE = 13;
    public const METRIC_ASCENT = 14;
    public const METRIC_ALTITUDE = 15;
    public const METRIC_LAP_ASCENT = 16;
    public const METRIC_VAM = 18;
    public const METRIC_DEST = 19;
    public const METRIC_WIND_LEVEL = 20;
    public const METRIC_WIND_SPEED = 21;
    public const METRIC_DIST = 22;

    public const MAX_METRIC_ID = 22;

    // Canonical 22-metric order shared by mobile dropdowns, <group> favorites, & on-device native Menu2
    public const METRIC_ORDER = [0, 10, 1, 3, 4, 11, 12, 2, 5, 7, 8, 9, 22, 19, 13, 14, 15, 16, 18, 20, 21, 6];

    // Descriptor layout (8 slots): [0]=kind, [1]=lbl, [2]=val, [3]=suf, [4]=iconMode, [5]=iconW, [6]=flags, [7]=valCol
    public const KIND_STD = 0;
    public const KIND_GEAR = 1;
    public const KIND_WIND_LVL = 2;
    public const KIND_WIND_SPD = 3;
    public const FLAG_ALERT = 1;
    public const FLAG_STALE = 2;

    // Shared 3-slot scratch descriptor pool (reused sequentially across Upper-Right, Power Sub-Row & Bottom Bar; 0 heap allocs)
    var _s0 as Array<Object> = [0, "", "--", "", -1, 0, 0, -1];
    var _s1 as Array<Object> = [0, "", "--", "", -1, 0, 0, -1];
    var _s2 as Array<Object> = [0, "", "--", "", -1, 0, 0, -1];
    var _slotPool as Array<Array<Object>> = [_s0, _s1, _s2];

    function isValidMetricId(id as Number) as Boolean {
        return (id >= 0 && id <= MAX_METRIC_ID && id != 17);
    }

    function normalizeMetricId(id as Number, fallback as Number) as Number {
        return isValidMetricId(id) ? id : fallback;
    }

    (:extendedCode)
    function mapLegacyRightSlot(oldVal as Number) as Number {
        if (oldVal == 0 || oldVal == 5) { return METRIC_GRADE; }
        if (oldVal == 1) { return METRIC_GEAR; }
        if (oldVal == 2) { return METRIC_WIND_LEVEL; }
        if (oldVal == 3) { return METRIC_WIND_SPEED; }
        if (oldVal == 4) { return METRIC_WKG; }
        if (oldVal == 6) { return METRIC_PCT_FTP; }
        return -1;
    }

    (:extendedCode)
    function mapLegacyBottomSlot(oldVal as Number) as Number {
        if (oldVal == 1) { return METRIC_ALTITUDE; }
        if (oldVal == 2) { return METRIC_LAP_ASCENT; }
        if (oldVal == 4) { return METRIC_VAM; }
        if (oldVal == 5) { return METRIC_DEST; }
        return METRIC_ASCENT;
    }

    (:extendedCode)
    function migrateV2ToV3() as Void {
        try {
            var mTop = mapLegacyRightSlot(TelemetrySession.coerceNumberProp(Properties.getValue("rightSlotTop"), 5));
            var mBot = mapLegacyRightSlot(TelemetrySession.coerceNumberProp(Properties.getValue("gradeSubSlot"), 0));
            var rLayout = RIGHT_LAYOUT_1;
            var r1 = METRIC_GRADE;
            if (mTop >= 0 && mBot >= 0 && !(mTop == METRIC_GRADE && mBot == METRIC_GRADE)) {
                rLayout = RIGHT_LAYOUT_2;
                r1 = mTop;
                Properties.setValue("rightSlot2", mBot);
            } else if (mTop >= 0) {
                r1 = mTop;
            } else if (mBot >= 0) {
                r1 = mBot;
            }
            Properties.setValue("rightLayout", rLayout);
            Properties.setValue("rightSlot1", r1);
            Properties.setValue("bottomSlotCount", 3);
            Properties.setValue("bottomSlotLeft", METRIC_DIST);
            Properties.setValue("bottomSlotMid", mapLegacyBottomSlot(TelemetrySession.coerceNumberProp(Properties.getValue("bottomMid"), 0)));
            Properties.setValue("bottomSlotRight", mapLegacyBottomSlot(TelemetrySession.coerceNumberProp(Properties.getValue("bottomRight"), 1)));
            Properties.setValue("powerSubCount", 3);
        } catch (e) {}
    }

    function formatDistNum(distKm as Float?, isStatute as Boolean) as String {
        var val = TelemetryBands.toDisplayDist(distKm, isStatute);
        if (val == null) { return "--"; }
        var dv = val as Float;
        return (dv >= 99.95) ? Math.round(dv).toNumber().format("%d") : dv.format("%.1f");
    }

    function formatGradeNumStr(gradeVal as Float?) as String {
        if (gradeVal == null) { return "--"; }
        var gv = gradeVal as Float;
        var mag = gv.abs();
        if (mag < 0.05) { return "0.0"; }
        var sign = (gv < 0.0) ? "-" : "+";
        return (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
    }

    function resolveGradeTextColor(gradeVal as Float?, fg as Number, muted as Number, isNight as Boolean) as Number {
        if (gradeVal == null) { return muted; }
        var gv = gradeVal as Float;
        return (gv.abs() < 1.0) ? fg : VectorIcons.getGradeWedgeColor(gv, isNight);
    }

    function resolvePowerZoneValueColor(hasVal as Boolean, powerZone as Number, zoneColors as Array<Number>, fg as Number, muted as Number) as Number {
        if (!hasVal) { return muted; }
        return (powerZone >= 1 && powerZone <= LayoutMetrics.POWER_ZONE_COUNT) ? zoneColors[powerZone - 1] : fg;
    }

    function isCrossChain(frontIdx as Number?, frontMax as Number?, rearIdx as Number?, rearMax as Number?) as Boolean {
        if (frontIdx == null || rearIdx == null) { return false; }
        var fMax = (frontMax != null) ? (frontMax as Number) : 2;
        var rMax = (rearMax != null) ? (rearMax as Number) : 12;
        if (fMax < 2 || rMax < 7) { return false; }
        var fi = frontIdx as Number;
        var ri = rearIdx as Number;
        return ((fi == fMax && ri <= 2) || (fi == 1 && ri >= rMax - 1));
    }

    function resolveFrontGearColor(frontIdx as Number?, frontMax as Number?, fg as Number, isNight as Boolean) as Number {
        if (frontIdx == null) { return fg; }
        var fMax = (frontMax != null && (frontMax as Number) >= 1 && (frontMax as Number) <= 3) ? (frontMax as Number) : 2;
        if (fMax < 2) { return fg; }
        var fi = frontIdx as Number;
        if (fi >= fMax) { return isNight ? LayoutMetrics.NIGHT_GEAR_BIG : LayoutMetrics.DAY_GEAR_BIG; }
        if (fi <= 1) { return isNight ? LayoutMetrics.NIGHT_GEAR_SMALL : LayoutMetrics.DAY_GEAR_SMALL; }
        return isNight ? LayoutMetrics.NIGHT_GEAR_MID : LayoutMetrics.DAY_GEAR_MID;
    }

    // Shared 2x/1x gear parts helper: returns [fStr, sep, rStr, fCol, rCol] (caller only invokes when rearGearIdx != null)
    function resolveGearParts(session as TelemetrySession, fg as Number, muted as Number, isNight as Boolean) as Array<Object> {
        var is2x = (session.frontGearIdx != null && (session.frontGearMax == null || (session.frontGearMax as Number) > 1));
        var fStr = is2x ? (session.frontGearIdx as Number).format("%d") : (session.rearGearIdx as Number).format("%d");
        var sep = is2x ? "-" : "/";
        var rStr = is2x ? (session.rearGearIdx as Number).format("%d") : (((session.rearGearMax != null) ? (session.rearGearMax as Number) : 12).format("%d"));
        var fCol = is2x ? resolveFrontGearColor(session.frontGearIdx, session.frontGearMax, fg, isNight) : fg;
        var rCol = is2x
            ? (isCrossChain(session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax)
                ? (isNight ? LayoutMetrics.NIGHT_GEAR_CROSS : LayoutMetrics.DAY_GEAR_CROSS) : fg)
            : muted;
        return [fStr, sep, rStr, fCol, rCol] as Array<Object>;
    }

    function drawRouteIcon(dc as Graphics.Dc, mode as Number, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        if (mode == METRIC_DIST) { VectorIcons.drawDistIcon(dc, x, midY, col, rm); }
        else if (mode == METRIC_DEST) { VectorIcons.drawDestIcon(dc, x, midY, col, rm); }
        else if (mode == METRIC_ALTITUDE) { VectorIcons.drawAltitudeIcon(dc, x, midY, col, rm); }
        else if (mode == METRIC_LAP_ASCENT) { VectorIcons.drawLapAscentIcon(dc, x, midY, col, rm); }
        else if (mode == METRIC_VAM) { VectorIcons.drawVamIcon(dc, x, midY, col, rm); }
        else { VectorIcons.drawAscentIcon(dc, x, midY, col, rm); }
    }

    function setNum(out as Array<Object>, v as Number?) as Void {
        if (v != null) { out[2] = (v as Number).format("%d"); }
    }

    function setElev(out as Array<Object>, mode as Number, iconW as Number, raw as Number?, unit as String, isStatute as Boolean) as Void {
        out[4] = mode; out[5] = iconW; out[3] = unit;
        setNum(out, TelemetryBands.toDisplayElev(raw, isStatute));
    }

    // Single source of truth populating an 8-slot descriptor (0 heap allocs) for ANY of the 22 unified metrics.
    function fillInline(
        mode as Number,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        zoneColors as Array<Number>,
        isNight as Boolean,
        out as Array<Object>
    ) as Void {
        out[0] = KIND_STD; out[1] = ""; out[2] = "--"; out[3] = "";
        out[4] = -1; out[5] = 0; out[6] = 0; out[7] = -1;

        if (mode == METRIC_AP) { out[1] = "AP"; setNum(out, session.avgPowerVal); }
        else if (mode == METRIC_LP) { out[1] = "LP"; setNum(out, session.lapAvgPower); }
        else if (mode == METRIC_WPRIME) {
            out[1] = "W'";
            if (session.wPrimePct != null) { out[2] = (session.wPrimePct as Number).format("%d") + "%"; }
            if (session.wPrimeLowAlert) { out[6] = FLAG_ALERT; }
        } else if (mode == METRIC_30S) { out[1] = "30s"; setNum(out, session.power30s); }
        else if (mode == METRIC_MAX) { out[1] = "MAX"; setNum(out, session.maxPowerVal); }
        else if (mode == METRIC_LR) {
            if (session.lrLeftPct != null && session.lrRightPct != null) {
                out[2] = (session.lrLeftPct as Number).format("%d") + "%-" + (session.lrRightPct as Number).format("%d") + "%";
            }
        } else if (mode == METRIC_GEAR) { out[0] = KIND_GEAR; out[1] = "G"; }
        else if (mode == METRIC_IF) {
            out[1] = "IF";
            if (session.intensityFactor != null) { out[2] = (session.intensityFactor as Float).format("%.2f"); }
            if (session.npStale) { out[6] = FLAG_STALE; }
        } else if (mode == METRIC_TSS) {
            out[1] = "TSS"; setNum(out, session.tssVal);
            if (session.npStale) { out[6] = FLAG_STALE; }
        } else if (mode == METRIC_CAL) {
            if (session.caloriesVal != null) { setNum(out, session.caloriesVal); out[3] = "kcal"; }
        } else if (mode == METRIC_WKG) {
            if (session.wkgVal != null) {
                out[2] = (session.wkgVal as Float).format("%.1f"); out[3] = "W/kg";
                out[7] = resolvePowerZoneValueColor(true, session.powerZone, zoneColors, fg, muted);
            }
        } else if (mode == METRIC_PCT_FTP) {
            if (session.pctFtpVal != null) {
                setNum(out, session.pctFtpVal); out[3] = "%FTP";
                out[7] = resolvePowerZoneValueColor(true, session.powerZone, zoneColors, fg, muted);
            }
        } else if (mode == METRIC_GRADE) {
            out[2] = formatGradeNumStr(session.gradeVal); out[3] = "%";
            out[7] = resolveGradeTextColor(session.gradeVal, fg, muted, isNight);
        } else if (mode == METRIC_ASCENT) { setElev(out, METRIC_ASCENT, rm.sx(8), session.ascentM, rm.elevUnitStr, rm.isStatuteElev); }
        else if (mode == METRIC_ALTITUDE) { setElev(out, METRIC_ALTITUDE, rm.sx(12), session.altitudeM, rm.elevUnitStr, rm.isStatuteElev); }
        else if (mode == METRIC_LAP_ASCENT) { setElev(out, METRIC_LAP_ASCENT, rm.sx(9), session.lapAscentM, rm.elevUnitStr, rm.isStatuteElev); }
        else if (mode == METRIC_VAM) { setElev(out, METRIC_VAM, rm.sx(9), session.vamMph, rm.vamUnitStr, rm.isStatuteElev); }
        else if (mode == METRIC_DEST) {
            out[4] = METRIC_DEST; out[5] = rm.sx(9); out[3] = rm.distUnitStr;
            out[2] = formatDistNum(session.destDistKm, rm.isStatuteDist);
        } else if (mode == METRIC_DIST) {
            out[4] = METRIC_DIST; out[5] = rm.sx(11); out[3] = rm.distUnitStr;
            out[2] = formatDistNum(session.distanceKm, rm.isStatuteDist);
        } else if (mode == METRIC_WIND_LEVEL) { out[0] = KIND_WIND_LVL; }
        else if (mode == METRIC_WIND_SPEED) { out[0] = KIND_WIND_SPD; }
        else {
            out[1] = "NP"; setNum(out, session.npVal);
            if (session.npStale) { out[6] = FLAG_STALE; }
        }
    }

    function formatWindTempNum(tempC as Float?, isStatuteTemp as Boolean) as String {
        return formatWindTemp(tempC, isStatuteTemp, true);
    }

    function formatWindTemp(tempC as Float?, isStatuteTemp as Boolean, withDeg as Boolean) as String {
        if (tempC == null) { return "--"; }
        var tc = tempC as Float;
        var s = Math.round(isStatuteTemp ? ((tc * 1.8) + 32.0) : tc).toNumber().format("%d");
        return withDeg ? (s + "°") : s;
    }

    function measureInline(
        dc as Graphics.Dc,
        slot as Array<Object>,
        session as TelemetrySession,
        rm as RenderMetrics,
        vFont as Graphics.FontType,
        lblGap as Number,
        sufGap as Number,
        padW as Number
    ) as Number {
        var kind = slot[0] as Number;
        if (kind == KIND_GEAR) {
            var gStr = EnvironmentEngine.formatGearText(session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax, "");
            return dc.getTextWidthInPixels("G", rm.fLbl) + lblGap + dc.getTextWidthInPixels(gStr, vFont);
        }
        if (kind == KIND_WIND_LVL || kind == KIND_WIND_SPD) {
            var tStr = formatWindTempNum(session.weatherTempC, rm.isStatuteTemp);
            var nStr = "--";
            if (kind == KIND_WIND_LVL) {
                if (session.windBeaufort != null) { nStr = (session.windBeaufort as Number).format("%d"); }
            } else {
                var spd = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
                if (spd != null) { nStr = (spd as Number).format("%d"); }
            }
            return dc.getTextWidthInPixels(tStr, vFont) + (rm.sx(2) * 2) + (rm.sx(4) * 2) + dc.getTextWidthInPixels(nStr, vFont);
        }
        var lbl = slot[1] as String;
        var suf = slot[3] as String;
        var iw = slot[5] as Number;
        var pad = (((slot[6] as Number) & FLAG_ALERT) != 0) ? (padW * 2) : 0;
        var lw = (lbl.length() > 0) ? (dc.getTextWidthInPixels(lbl, rm.fLbl) + lblGap) : 0;
        var sw = (suf.length() > 0) ? (sufGap + dc.getTextWidthInPixels(suf, rm.fLbl)) : 0;
        return pad + ((iw > 0) ? (iw + lblGap) : 0) + lw + dc.getTextWidthInPixels(slot[2] as String, vFont) + sw;
    }

    function drawInline(
        dc as Graphics.Dc,
        slot as Array<Object>,
        session as TelemetrySession,
        x as Number,
        subY as Number,
        lblY as Number,
        vFont as Graphics.FontType,
        vBase as Number,
        lblGap as Number,
        sufGap as Number,
        padW as Number,
        fg as Number,
        muted as Number,
        divCol as Number,
        track as Number,
        isNight as Boolean,
        rm as RenderMetrics
    ) as Number {
        var kind = slot[0] as Number;
        if (kind == KIND_GEAR) {
            return drawInlineGear(dc, session, x, subY, lblY, vFont, lblGap, fg, muted, divCol, isNight, rm);
        }
        if (kind == KIND_WIND_LVL) {
            return drawInlineWindLvl(dc, session, x, subY, vFont, vBase, rm.sx(4), rm.sx(2), fg, muted, track, isNight, rm);
        }
        if (kind == KIND_WIND_SPD) {
            return drawInlineWindSpd(dc, session, x, subY, vFont, vBase, fg, muted, track, isNight, rm);
        }
        var lbl = slot[1] as String;
        var val = slot[2] as String;
        var suf = slot[3] as String;
        var iw = slot[5] as Number;
        var flags = slot[6] as Number;
        var ovCol = slot[7] as Number;
        var hasLbl = (lbl.length() > 0);
        var valW = dc.getTextWidthInPixels(val, vFont);
        var valOff = ((iw > 0) ? (iw + lblGap) : 0) + (hasLbl ? (dc.getTextWidthInPixels(lbl, rm.fLbl) + lblGap) : 0);
        var contentW = valOff + valW + ((suf.length() > 0) ? (sufGap + dc.getTextWidthInPixels(suf, rm.fLbl)) : 0);

        if ((flags & FLAG_ALERT) != 0) {
            dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, subY - rm.sx(1), contentW + (padW * 2), vBase + rm.sx(3), rm.sx(4));
            dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
            if (hasLbl) { dc.drawText(x + padW, lblY, rm.fLbl, lbl, Graphics.TEXT_JUSTIFY_LEFT); }
            dc.drawText(x + padW + valOff, subY, vFont, val, Graphics.TEXT_JUSTIFY_LEFT);
            return contentW + (padW * 2);
        }
        if (iw > 0) {
            drawRouteIcon(dc, slot[4] as Number, x, subY + (vBase / 2) + rm.sx(1), muted, rm);
        }
        if (hasLbl) {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + ((iw > 0) ? (iw + lblGap) : 0), lblY, rm.fLbl, lbl, Graphics.TEXT_JUSTIFY_LEFT);
        }
        var vCol = (ovCol >= 0) ? ovCol : (((flags & FLAG_STALE) != 0) ? muted : fg);
        dc.setColor(vCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + valOff, subY, vFont, val, Graphics.TEXT_JUSTIFY_LEFT);
        if (suf.length() > 0) {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + valOff + valW + sufGap, lblY, rm.fLbl, suf, Graphics.TEXT_JUSTIFY_LEFT);
        }
        return contentW;
    }

    function drawInlineGear(
        dc as Graphics.Dc,
        session as TelemetrySession,
        x as Number,
        subY as Number,
        lblY as Number,
        vFont as Graphics.FontType,
        lblGap as Number,
        fg as Number,
        muted as Number,
        divCol as Number,
        isNight as Boolean,
        rm as RenderMetrics
    ) as Number {
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, lblY, rm.fLbl, "G", Graphics.TEXT_JUSTIFY_LEFT);
        var cx = x + dc.getTextWidthInPixels("G", rm.fLbl) + lblGap;
        if (session.rearGearIdx == null) {
            dc.drawText(cx, subY, vFont, "--", Graphics.TEXT_JUSTIFY_LEFT);
            return (cx - x) + dc.getTextWidthInPixels("--", vFont);
        }
        var p = resolveGearParts(session, fg, muted, isNight);
        var fStr = p[0] as String;
        var sep = p[1] as String;
        var rStr = p[2] as String;
        dc.setColor(p[3] as Number, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, fStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += dc.getTextWidthInPixels(fStr, vFont);
        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, sep, Graphics.TEXT_JUSTIFY_LEFT);
        cx += dc.getTextWidthInPixels(sep, vFont);
        dc.setColor(p[4] as Number, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, rStr, Graphics.TEXT_JUSTIFY_LEFT);
        return (cx - x) + dc.getTextWidthInPixels(rStr, vFont);
    }

    function drawInlineWindLvl(
        dc as Graphics.Dc,
        session as TelemetrySession,
        x as Number,
        subY as Number,
        vFont as Graphics.FontType,
        vBase as Number,
        dartR as Number,
        gap as Number,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean,
        rm as RenderMetrics
    ) as Number {
        var tStr = formatWindTempNum(session.weatherTempC, rm.isStatuteTemp);
        var bStr = (session.windBeaufort != null) ? (session.windBeaufort as Number).format("%d") : "--";
        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        dc.setColor((session.weatherTempC != null) ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, subY, vFont, tStr, Graphics.TEXT_JUSTIFY_LEFT);
        var cx = x + dc.getTextWidthInPixels(tStr, vFont) + gap;
        VectorIcons.drawWindArrowIcon(dc, cx + dartR, subY + (vBase / 2), dartR, session.windArrowDeg, windCol, session.windIsCalm, track, muted);
        cx += (dartR * 2) + gap;
        dc.setColor((session.windBeaufort != null && !session.windIsCalm) ? windCol : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, bStr, Graphics.TEXT_JUSTIFY_LEFT);
        return (cx - x) + dc.getTextWidthInPixels(bStr, vFont);
    }

    function drawInlineWindSpd(
        dc as Graphics.Dc,
        session as TelemetrySession,
        x as Number,
        subY as Number,
        vFont as Graphics.FontType,
        vBase as Number,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean,
        rm as RenderMetrics
    ) as Number {
        var tStr = formatWindTempNum(session.weatherTempC, rm.isStatuteTemp);
        var spd = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
        var sStr = (spd != null) ? (spd as Number).format("%d") : "--";
        var dartR = rm.sx(4);
        var gap = rm.sx(2);
        var windCol = VectorIcons.resolveWindColor(session.windType, session.windIsRelative, session.windIsCalm, muted, isNight);
        VectorIcons.drawWindArrowIcon(dc, x + dartR, subY + (vBase / 2), dartR, session.windArrowDeg, windCol, session.windIsCalm, track, muted);
        var cx = x + (dartR * 2) + gap;
        dc.setColor((session.weatherTempC != null) ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, tStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += dc.getTextWidthInPixels(tStr, vFont) + gap;
        dc.setColor((spd != null && !session.windIsCalm) ? windCol : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, sStr, Graphics.TEXT_JUSTIFY_LEFT);
        return (cx - x) + dc.getTextWidthInPixels(sStr, vFont);
    }

    // Unified 0..3 slot centered vertical-pipe row renderer (shared by Power Sub-Row & Bottom Bar)
    function drawPipedRow(
        dc as Graphics.Dc,
        isBottom as Boolean,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var count = isBottom ? session.bottomSlotCount : session.powerSubCount;
        if (count <= 0) { return; }
        fillInline(isBottom ? session.bottomSlotLeft : session.powerSubLeft, session, rm, fg, muted, zoneColors, isNight, _s0);
        if (count >= 2) { fillInline(isBottom ? session.bottomSlotMid : session.powerSubMid, session, rm, fg, muted, zoneColors, isNight, _s1); }
        if (count >= 3) { fillInline(isBottom ? session.bottomSlotRight : session.powerSubRight, session, rm, fg, muted, zoneColors, isNight, _s2); }

        var maxRowW = isBottom ? (rm.canvasW - (rm.barMarginX * 2) - rm.sx(2)) : rm.sx(222);
        var edgeX = isBottom ? rm.barMarginX : rm.sx(10);
        var padW = rm.sx(isBottom ? 3 : 4);
        var sufGap = rm.sx(isBottom ? 1 : 2);
        var sepGap = rm.sx(isBottom ? 6 : 7);
        var rowY = isBottom ? rm.bottomY : rm.powerSubY;

        var vFont = rm.fSubVal;
        var vBase = rm.bSubVal;
        var lblGap = rm.sx(3);
        var pipeW = (rm.canvasW >= 380) ? 2 : 1;

        var totalW = measurePipedRow(dc, count, session, rm, vFont, lblGap, sufGap, padW, sepGap, pipeW);
        if (totalW > maxRowW) {
            lblGap = rm.sx(2);
            sepGap = (sepGap > rm.sx(2)) ? (sepGap - rm.sx(2)) : rm.sx(1);
            totalW = measurePipedRow(dc, count, session, rm, vFont, lblGap, sufGap, padW, sepGap, pipeW);
        }
        if (totalW > maxRowW) {
            vFont = rm.fLbl; vBase = rm.bLbl;
            sepGap = (sepGap > rm.sx(1)) ? (sepGap - rm.sx(1)) : rm.sx(1);
            totalW = measurePipedRow(dc, count, session, rm, vFont, lblGap, sufGap, padW, sepGap, pipeW);
        }

        var y = rowY + ((rm.bSubVal - vBase) / 2);
        var lblY = y + vBase - rm.bLbl;
        var cx = rm.centerX - (totalW / 2);
        if (cx < edgeX) { cx = edgeX; }
        var pipeTop = y + rm.sx(2);
        var pipeBot = y + vBase - rm.sx(1);

        for (var j = 0; j < count; j += 1) {
            cx += drawInline(dc, _slotPool[j], session, cx, y, lblY, vFont, vBase, lblGap, sufGap, padW, fg, muted, divCol, track, isNight, rm);
            if (j + 1 < count) {
                cx += sepGap;
                dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(pipeW);
                dc.drawLine(cx, pipeTop, cx, pipeBot);
                dc.setPenWidth(1);
                cx += pipeW + sepGap;
            }
        }
    }

    function measurePipedRow(
        dc as Graphics.Dc,
        count as Number,
        session as TelemetrySession,
        rm as RenderMetrics,
        vFont as Graphics.FontType,
        lblGap as Number,
        sufGap as Number,
        padW as Number,
        sepGap as Number,
        pipeW as Number
    ) as Number {
        var total = 0;
        for (var i = 0; i < count; i += 1) {
            total += measureInline(dc, _slotPool[i], session, rm, vFont, lblGap, sufGap, padW);
            if (i + 1 < count) { total += (sepGap * 2) + pipeW; }
        }
        return total;
    }

    // Compact split-screen footer helper reusing fillInline (single source of truth for all 22 metrics)
    function formatCompactText(mode as Number, session as TelemetrySession, rm as RenderMetrics) as String {
        if (mode == METRIC_GEAR) {
            return (session.rearGearIdx != null) ? EnvironmentEngine.formatGearText(session.frontGearIdx, session.frontGearMax, session.rearGearIdx, session.rearGearMax, "G") : "";
        }
        if (mode == METRIC_WIND_LEVEL) {
            return (session.weatherTempC != null && session.windBeaufort != null)
                ? (formatWindTempNum(session.weatherTempC, rm.isStatuteTemp) + " B" + (session.windBeaufort as Number).format("%d")) : "";
        }
        if (mode == METRIC_WIND_SPEED) {
            if (session.weatherTempC == null) { return ""; }
            var sp = EnvironmentEngine.toWindSpeedDisplay(session.windSpeedMps, rm.isStatuteDist);
            return formatWindTempNum(session.weatherTempC, rm.isStatuteTemp) + ((sp != null) ? (" " + (sp as Number).format("%d")) : "");
        }
        if (mode == METRIC_WPRIME && !session.wPrimeEnabled) { return ""; }
        fillInline(mode, session, rm, 0x000000, 0x555555, LayoutMetrics.DAY_ZONE_COLORS, false, _s0);
        var val = _s0[2] as String;
        if (val.equals("--")) { return ""; }
        return (_s0[1] as String) + val + (_s0[3] as String);
    }
}
