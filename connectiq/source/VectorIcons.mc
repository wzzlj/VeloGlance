// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.Math、LayoutMetrics 调色板常量与 RenderMetrics 响应式比例尺
// [OUTPUT]: 导出零帧分配且按屏宽等比缩放的矢量图元绘制函数（顶栏斜切速度条、心电波形心形、曲柄、里程、爬升、海拔、ClimbPro 坡度楔与电子变速档位图）
// [POS]: connectiq/source 的无状态矢量图元渲染模块，被 VeloGlanceView 与 TelemetryBands 调用
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module VectorIcons {
    // Reusable scratch vertices & polygon views mutated in-place (0 per-frame Array allocations)
    var _p0 as Graphics.Point2D = [0, 0];
    var _p1 as Graphics.Point2D = [0, 0];
    var _p2 as Graphics.Point2D = [0, 0];
    var _p3 as Graphics.Point2D = [0, 0];
    var _tri as Array<Graphics.Point2D>? = null;
    var _quad as Array<Graphics.Point2D>? = null;

    function fillTri(
        dc as Graphics.Dc,
        x0 as Number,
        y0 as Number,
        x1 as Number,
        y1 as Number,
        x2 as Number,
        y2 as Number
    ) as Void {
        _p0[0] = x0; _p0[1] = y0;
        _p1[0] = x1; _p1[1] = y1;
        _p2[0] = x2; _p2[1] = y2;
        if (_tri == null) {
            _tri = [_p0, _p1, _p2] as Array<Graphics.Point2D>;
        }
        dc.fillPolygon(_tri as Array<Graphics.Point2D>);
    }

    function fillQuad(
        dc as Graphics.Dc,
        x0 as Number,
        y0 as Number,
        x1 as Number,
        y1 as Number,
        x2 as Number,
        y2 as Number,
        x3 as Number,
        y3 as Number
    ) as Void {
        _p0[0] = x0; _p0[1] = y0;
        _p1[0] = x1; _p1[1] = y1;
        _p2[0] = x2; _p2[1] = y2;
        _p3[0] = x3; _p3[1] = y3;
        if (_quad == null) {
            _quad = [_p0, _p1, _p2, _p3] as Array<Graphics.Point2D>;
        }
        dc.fillPolygon(_quad as Array<Graphics.Point2D>);
    }

    // Exact scaled slanted Live Speed accent bar flush under the obsidian top bar (0..50 km/h -> 0..canvasW)
    function drawSpeedBar(
        dc as Graphics.Dc,
        speedKmh as Float?,
        y as Number,
        canvasW as Number,
        barH as Number,
        isNight as Boolean
    ) as Void {
        if (speedKmh == null) {
            return;
        }
        var spd = speedKmh as Float;
        if (spd <= 0.1) {
            return;
        }
        var ratio = spd / LayoutMetrics.SPEED_BAR_MAX_KMH;
        if (ratio > 1.0) { ratio = 1.0; }
        var barW = Math.round(ratio * canvasW.toFloat()).toNumber();
        var minW = (barH * 2 > 4) ? (barH * 2) : 4;
        if (barW < minW) { barW = minW; }

        var barCol = isNight ? LayoutMetrics.NIGHT_SPD_BAR_BASE : LayoutMetrics.DAY_SPD_BAR_BASE;
        dc.setColor(barCol, Graphics.COLOR_TRANSPARENT);
        if (barW >= canvasW) {
            dc.fillRectangle(0, y, canvasW, barH);
        } else {
            // Exact 1px horizontal rows with crisp 45-deg slant tip (avoids CIQ polygon +1px inclusive-edge bloat)
            for (var r = 0; r < barH; r += 1) {
                var rowW = (barW > r) ? (barW - r) : 1;
                dc.fillRectangle(0, y + r, rowW, 1);
            }
        }
    }

    // Vibrant 5-zone colored Heart icon (22x21px @ 246w, scaled cleanly) with crisp ECG pulse waveform inside
    function drawHeartIcon(
        dc as Graphics.Dc,
        cx as Number,
        cy as Number,
        col as Number,
        ecgCol as Number,
        rm as RenderMetrics
    ) as Void {
        var r = rm.sx(6);
        var dx = rm.sx(5);
        var dy = rm.sx(3);
        var rectH = rm.sx(4);
        var triW = rm.sx(10);
        var triBot = rm.sx(11);
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - dx, cy - dy, r);
        dc.fillCircle(cx + dx, cy - dy, r);
        dc.fillRectangle(cx - dx, cy - dy, dx * 2, rectH);
        fillTri(dc, cx - triW, cy, cx + triW, cy, cx, cy + triBot);

        // Crisp ECG pulse line (1px on MIP 540/840/1040, 2px on high-PPI 550/850/1050/1060)
        var pen = (rm.canvasW >= 380) ? 2 : 1;
        var e7 = rm.sx(7);
        var e4 = rm.sx(4);
        var e2 = rm.sx(2);
        var e1 = rm.sx(1);
        var e3 = rm.sx(3);
        dc.setColor(ecgCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        dc.drawLine(cx - e7, cy, cx - e4, cy);
        dc.drawLine(cx - e4, cy, cx - e2, cy - e4);
        dc.drawLine(cx - e2, cy - e4, cx + e1, cy + e4);
        dc.drawLine(cx + e1, cy + e4, cx + e3, cy - e1);
        dc.drawLine(cx + e3, cy - e1, cx + e7, cy);
        dc.setPenWidth(1);
    }

    // Static classic single-arm bicycle Crank + horizontal pedal bar icon (steady 1:30 pose, scaled cleanly)
    function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, rm as RenderMetrics) as Void {
        var offY = rm.sx(1);
        var endX = cx + rm.sx(6);
        var endY = cy - rm.sx(9);
        var pedHalf = rm.sx(4);

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(rm.sx(2));
        dc.drawCircle(cx, cy + offY, rm.sx(6));
        dc.fillCircle(cx, cy + offY, rm.sx(2));
        dc.drawLine(cx, cy + offY, endX, endY);
        dc.setPenWidth(rm.sx(3));
        dc.drawLine(endX - pedHalf, endY, endX + pedHalf, endY);
        dc.setPenWidth(1);
    }

    // Crisp vector Distance route icon (11x10px @ 246w, scaled cleanly)
    function drawDistIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        var d1 = rm.sx(1);
        var x2 = x + rm.sx(2);
        var x5 = x + rm.sx(5);
        var x6 = x + rm.sx(6);
        var x9 = x + rm.sx(9);
        var r = rm.sx(2);
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x2, botY - d1, r);
        dc.fillCircle(x9, topY + d1, r);
        dc.setPenWidth(rm.sx(2));
        dc.drawLine(x2, botY - d1, x5, midY + d1);
        dc.drawLine(x5, midY + d1, x6, midY - d1);
        dc.drawLine(x6, midY - d1, x9, topY + d1);
        dc.setPenWidth(1);
    }

    // Crisp vector Ascent icon (8x8px @ 246w solid upward triangle, scaled cleanly)
    function drawAscentIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x + rm.sx(4), topY, x, botY, x + rm.sx(8), botY);
    }

    // Crisp vector Altitude icon (12x9px @ 246w twin-peak mountain silhouette, scaled cleanly)
    function drawAltitudeIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x, botY, x + rm.sx(4), topY, x + rm.sx(8), botY);
        fillTri(dc, x + rm.sx(5), botY, x + rm.sx(9), topY + rm.sx(3), x + rm.sx(12), botY);
    }

    // 7-tier ClimbPro-inspired semantic color mapping for slope wedges
    function getGradeWedgeColor(gv as Float, isNight as Boolean) as Number {
        if (gv <= -1.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_DOWN : LayoutMetrics.DAY_GRADE_DOWN;
        }
        if (gv < 1.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_FLAT : LayoutMetrics.DAY_GRADE_FLAT;
        }
        if (gv < 3.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_MILD : LayoutMetrics.DAY_GRADE_MILD;
        }
        if (gv < 6.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_MOD : LayoutMetrics.DAY_GRADE_MOD;
        }
        if (gv < 9.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_STEEP : LayoutMetrics.DAY_GRADE_STEEP;
        }
        if (gv < 12.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_HARD : LayoutMetrics.DAY_GRADE_HARD;
        }
        return isNight ? LayoutMetrics.NIGHT_GRADE_EXTR : LayoutMetrics.DAY_GRADE_EXTR;
    }

    // Draws uphill/downhill/flat ClimbPro slope wedge or null-grade baseline track
    function drawGradeWedge(
        dc as Graphics.Dc,
        gradeVal as Float?,
        wedgeL as Number,
        wedgeR as Number,
        wedgeBaseY as Number,
        maxWedgeH as Number,
        baseThick as Number,
        trackCol as Number,
        isNight as Boolean
    ) as Void {
        var capH = maxWedgeH;
        if (capH < baseThick + 2) {
            capH = baseThick + 2;
        }

        if (gradeVal != null) {
            var gv = gradeVal as Float;
            var wedgeCol = getGradeWedgeColor(gv, isNight);
            var clampedMag = gv.abs();
            if (clampedMag > 12.0) {
                clampedMag = 12.0;
            }
            var riseH = baseThick + Math.round((clampedMag / 12.0) * (capH - baseThick).toFloat()).toNumber();

            dc.setColor(wedgeCol, Graphics.COLOR_TRANSPARENT);
            if (gv >= 1.0) {
                fillQuad(
                    dc,
                    wedgeL, wedgeBaseY,
                    wedgeR, wedgeBaseY,
                    wedgeR, wedgeBaseY - riseH,
                    wedgeL, wedgeBaseY - baseThick
                );
            } else if (gv <= -1.0) {
                fillQuad(
                    dc,
                    wedgeL, wedgeBaseY,
                    wedgeR, wedgeBaseY,
                    wedgeR, wedgeBaseY - baseThick,
                    wedgeL, wedgeBaseY - riseH
                );
            } else {
                dc.fillRectangle(wedgeL, wedgeBaseY - baseThick, wedgeR - wedgeL, baseThick);
            }
        } else {
            var nullThick = (baseThick > 2) ? (baseThick - 1) : 2;
            dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(wedgeL, wedgeBaseY - nullThick, wedgeR - wedgeL, nullThick);
        }
    }

    // Draws graphic electronic shifting silhouette: left 1..3 chainring bars + right 7..13 stepped cassette bars.
    // Active chainring & cog pop taller (+sx(4)) in vivid MIP Blue/Sky Blue; disconnected renders muted silhouette.
    function drawGearGraphic(
        dc as Graphics.Dc,
        frontIdx as Number?,
        frontMax as Number?,
        rearIdx as Number?,
        rearMax as Number?,
        boxL as Number,
        boxR as Number,
        baseY as Number,
        maxH as Number,
        trackCol as Number,
        isNight as Boolean,
        rm as RenderMetrics
    ) as Void {
        var availW = boxR - boxL;
        if (availW < 20) { return; }

        var fMax = (frontMax != null && (frontMax as Number) >= 1 && (frontMax as Number) <= 3)
            ? (frontMax as Number)
            : 2;
        var rMax = (rearMax != null && (rearMax as Number) >= 7 && (rearMax as Number) <= 13)
            ? (rearMax as Number)
            : 12;

        var hiPop = rm.sx(4);
        var capH = rm.sx(18);
        if (maxH < capH) { capH = maxH; }
        var baseMaxH = capH - hiPop;
        var baseMinH = rm.sx(6);
        if (baseMaxH < baseMinH + 2) { baseMaxH = baseMinH + 2; }

        var gapFR = rm.sx(4);
        var fBarW = rm.sx(4);
        var fGap = rm.sx(2);
        var fTotalW = (fMax * fBarW) + ((fMax - 1) * fGap);
        var rAvail = availW - fTotalW - gapFR;
        if (rAvail < rMax) { return; }

        var rGap = (rAvail >= 70) ? 2 : 1;
        var rBarW = (rAvail - ((rMax - 1) * rGap)) / rMax;
        if (rBarW < 1) {
            rGap = 1;
            rBarW = (rAvail - ((rMax - 1) * rGap)) / rMax;
            if (rBarW < 1) { rBarW = 1; }
        }
        var maxRBarW = rm.sx(3);
        if (rBarW > maxRBarW) { rBarW = maxRBarW; }
        var rTotalW = (rMax * rBarW) + ((rMax - 1) * rGap);

        var totalW = fTotalW + gapFR + rTotalW;
        var startX = boxR - totalW;
        if (startX < boxL) { startX = boxL; }

        var activeCol = isNight ? LayoutMetrics.NIGHT_GEAR_ACTIVE : LayoutMetrics.DAY_GEAR_ACTIVE;
        var cx = startX;

        // Left: front chainrings (inner/small shorter -> outer/big taller)
        for (var f = 1; f <= fMax; f += 1) {
            var fh = (fMax == 1)
                ? baseMaxH
                : (baseMinH + (((baseMaxH - baseMinH) * (45 + ((f - 1) * 55) / (fMax - 1))) / 100));
            var isActF = (frontIdx != null && (frontIdx as Number) == f);
            if (isActF) { fh += hiPop; }
            dc.setColor(isActF ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(cx, baseY - fh, fBarW, fh);
            cx += fBarW + fGap;
        }

        cx = startX + fTotalW + gapFR;
        var rSpan = (rMax > 1) ? (rMax - 1) : 1;

        // Right: rear cassette stepped from largest cog (1, left) down to smallest cog (rMax, right)
        for (var r = 1; r <= rMax; r += 1) {
            var rh = baseMaxH - (((r - 1) * (baseMaxH - baseMinH)) / rSpan);
            var isActR = (rearIdx != null && (rearIdx as Number) == r);
            if (isActR) { rh += hiPop; }
            dc.setColor(isActR ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(cx, baseY - rh, rBarW, rh);
            cx += rBarW + rGap;
        }
    }
}
