// [INPUT]: 依赖 Toybox.Graphics/Lang/Math、TelemetrySession、TelemetryBands 单位换算、RenderMetrics 与 VectorIcons
// [OUTPUT]: 导出无状态 BottomBarRenderer 模块，渲染底部三槽（左里程固定 + 中/右统一 6 项自定义：总爬升/海拔/圈爬升/总下降/VAM/距离终点）
// [POS]: connectiq/source 的底部遥测栏专用渲染模块，由 VeloGlanceView.onUpdate 直接扁平调度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module BottomBarRenderer {
    // Scratch tuples: [0]=iconKind, [1]=iconW, [2]=numStr, [3]=unitStr, [4]=unitW
    var _mid as Array<Object> = [0, 8, "--", "m", 12];
    var _rgt as Array<Object> = [1, 12, "--", "m", 12];

    function formatDistNum(distKm as Float?, isStatute as Boolean) as String {
        var val = TelemetryBands.toDisplayDist(distKm, isStatute);
        if (val == null) { return "--"; }
        var dv = val as Float;
        return (dv >= 99.95) ? Math.round(dv).toNumber().format("%d") : dv.format("%.1f");
    }

    function fillBottomSlot(
        mode as Number,
        session as TelemetrySession,
        rm as RenderMetrics,
        out as Array<Object>
    ) as Void {
        out[0] = mode;
        if (mode == TelemetrySession.BOT_ALTITUDE) {
            var alt = TelemetryBands.toDisplayElev(session.altitudeM, rm.isStatuteElev);
            out[1] = rm.sx(12);
            out[2] = (alt != null) ? (alt as Number).format("%d") : "--";
            out[3] = rm.elevUnitStr;
            out[4] = rm.wElevUnit;
        } else if (mode == TelemetrySession.BOT_LAP_ASCENT) {
            var la = TelemetryBands.toDisplayElev(session.lapAscentM, rm.isStatuteElev);
            out[1] = rm.sx(9);
            out[2] = (la != null) ? (la as Number).format("%d") : "--";
            out[3] = rm.elevUnitStr;
            out[4] = rm.wElevUnit;
        } else if (mode == TelemetrySession.BOT_DESCENT) {
            var desc = TelemetryBands.toDisplayElev(session.descentM, rm.isStatuteElev);
            out[1] = rm.sx(8);
            out[2] = (desc != null) ? (desc as Number).format("%d") : "--";
            out[3] = rm.elevUnitStr;
            out[4] = rm.wElevUnit;
        } else if (mode == TelemetrySession.BOT_VAM) {
            var vam = TelemetryBands.toDisplayElev(session.vamMph, rm.isStatuteElev);
            out[1] = rm.sx(9);
            out[2] = (vam != null) ? (vam as Number).format("%d") : "--";
            out[3] = rm.vamUnitStr;
            out[4] = rm.wVamUnit;
        } else if (mode == TelemetrySession.BOT_DEST) {
            out[1] = rm.sx(9);
            out[2] = formatDistNum(session.destDistKm, rm.isStatuteDist);
            out[3] = rm.distUnitStr;
            out[4] = rm.wDistUnit;
        } else {
            var asc = TelemetryBands.toDisplayElev(session.ascentM, rm.isStatuteElev);
            out[1] = rm.sx(8);
            out[2] = (asc != null) ? (asc as Number).format("%d") : "--";
            out[3] = rm.elevUnitStr;
            out[4] = rm.wElevUnit;
        }
    }

    function drawSlotIcon(
        dc as Graphics.Dc,
        mode as Number,
        x as Number,
        midY as Number,
        col as Number,
        rm as RenderMetrics
    ) as Void {
        if (mode == TelemetrySession.BOT_ALTITUDE) {
            VectorIcons.drawAltitudeIcon(dc, x, midY, col, rm);
        } else if (mode == TelemetrySession.BOT_LAP_ASCENT) {
            VectorIcons.drawLapAscentIcon(dc, x, midY, col, rm);
        } else if (mode == TelemetrySession.BOT_DESCENT) {
            VectorIcons.drawDescentIcon(dc, x, midY, col, rm);
        } else if (mode == TelemetrySession.BOT_VAM) {
            VectorIcons.drawVamIcon(dc, x, midY, col, rm);
        } else if (mode == TelemetrySession.BOT_DEST) {
            VectorIcons.drawDestIcon(dc, x, midY, col, rm);
        } else {
            VectorIcons.drawAscentIcon(dc, x, midY, col, rm);
        }
    }

    // 5. Bottom 3-Icon Telemetry Bar: Left=Distance (fixed) | Mid (6 modes) | Right (6 modes)
    function draw(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var distNum = formatDistNum(session.distanceKm, rm.isStatuteDist);
        fillBottomSlot(session.bottomMid, session, rm, _mid);
        fillBottomSlot(session.bottomRight, session, rm, _rgt);

        var bFont = rm.fSubVal;
        var bBase = rm.bSubVal;
        var iconGap = rm.sx(3);
        var sepPad = rm.sx(6);
        var wDistIco = rm.sx(11);
        var wMidIco = _mid[1] as Number;
        var wRgtIco = _rgt[1] as Number;
        var pipeW = (rm.canvasW >= 380) ? 2 : 1;
        var icoAndPipes = wDistIco + wMidIco + wRgtIco + (pipeW * 2);
        var unitsW = rm.wDistUnit + (_mid[4] as Number) + (_rgt[4] as Number);
        var maxBarW = rm.canvasW - (rm.barMarginX * 2) - rm.sx(2);

        var distW = dc.getTextWidthInPixels(distNum, bFont);
        var midW = dc.getTextWidthInPixels(_mid[2] as String, bFont);
        var rgtW = dc.getTextWidthInPixels(_rgt[2] as String, bFont);
        var totalW = icoAndPipes + unitsW + (iconGap * 3) + distW + midW + rgtW + (sepPad * 4);

        if (totalW > maxBarW) {
            iconGap = rm.sx(2);
            sepPad = rm.sx(4);
            totalW = icoAndPipes + unitsW + (iconGap * 3) + distW + midW + rgtW + (sepPad * 4);
        }
        if (totalW > maxBarW) {
            bFont = rm.fLbl;
            bBase = rm.bLbl;
            iconGap = rm.sx(2);
            sepPad = rm.sx(3);
            distW = dc.getTextWidthInPixels(distNum, bFont);
            midW = dc.getTextWidthInPixels(_mid[2] as String, bFont);
            rgtW = dc.getTextWidthInPixels(_rgt[2] as String, bFont);
            totalW = icoAndPipes + unitsW + (iconGap * 3) + distW + midW + rgtW + (sepPad * 4);
        }

        var y = rm.bottomY + ((rm.bSubVal - bBase) / 2);
        var uY = y + bBase - rm.bLbl;
        var iconMidY = y + (bBase / 2) + rm.sx(1);
        var x = rm.centerX - (totalW / 2);
        if (x < rm.barMarginX) { x = rm.barMarginX; }
        var pipeTop = y + rm.sx(2);
        var pipeBot = y + bBase - rm.sx(1);

        VectorIcons.drawDistIcon(dc, x, iconMidY, muted, rm);
        x += wDistIco + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, distNum, Graphics.TEXT_JUSTIFY_LEFT);
        x += distW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, rm.distUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += rm.wDistUnit + sepPad;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pipeW);
        dc.drawLine(x, pipeTop, x, pipeBot);
        dc.setPenWidth(1);
        x += pipeW + sepPad;

        drawSlotIcon(dc, _mid[0] as Number, x, iconMidY, muted, rm);
        x += wMidIco + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, _mid[2] as String, Graphics.TEXT_JUSTIFY_LEFT);
        x += midW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, _mid[3] as String, Graphics.TEXT_JUSTIFY_LEFT);
        x += (_mid[4] as Number) + sepPad;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pipeW);
        dc.drawLine(x, pipeTop, x, pipeBot);
        dc.setPenWidth(1);
        x += pipeW + sepPad;

        drawSlotIcon(dc, _rgt[0] as Number, x, iconMidY, muted, rm);
        x += wRgtIco + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, _rgt[2] as String, Graphics.TEXT_JUSTIFY_LEFT);
        x += rgtW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, _rgt[3] as String, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
