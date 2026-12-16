// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.Math、EnvironmentEngine、LayoutMetrics 调色板常量与 RenderMetrics 响应式比例尺
// [OUTPUT]: 导出零帧分配且按屏宽等比缩放的矢量图元绘制函数（顶栏速度条、心形、曲柄、底栏 6 项图标、ClimbPro 坡度楔、严格单调平滑电变档位图与无框飞镖风向箭头）
// [POS]: connectiq/source 的无状态矢量图元渲染模块，被 VeloGlanceView、TelemetryBands 与 BottomBarRenderer 调用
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
        if (spd >= LayoutMetrics.SPEED_BAR_MAX_KMH && barW >= canvasW) {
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

    // Lap Ascent icon (9x9px @ 246w upward triangle over lap baseline bar)
    function drawLapAscentIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        var barH = rm.sx(1);
        var triBot = botY - barH - rm.sx(1);
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x + rm.sx(4), topY, x, triBot, x + rm.sx(8), triBot);
        dc.fillRectangle(x, botY - barH, rm.sx(9), barH);
    }

    // Total Descent icon (8x8px @ 246w downward solid triangle, mirror of drawAscentIcon)
    function drawDescentIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x, topY, x + rm.sx(8), topY, x + rm.sx(4), botY);
    }

    // VAM vertical climb speed icon (9x9px @ 246w stacked double upward chevrons)
    function drawVamIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        var w = rm.sx(8);
        var cx = x + (w / 2);
        var pen = (rm.canvasW >= 380) ? 2 : 1;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        dc.drawLine(x, midY, cx, topY);
        dc.drawLine(cx, topY, x + w, midY);
        dc.drawLine(x, botY, cx, midY);
        dc.drawLine(cx, midY, x + w, botY);
        dc.setPenWidth(1);
    }

    // Distance-to-Destination finish flag icon (9x9px @ 246w pole + tapered pennant)
    function drawDestIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var halfH = rm.sx(4);
        var topY = midY - halfH;
        var botY = midY + halfH;
        var poleW = (rm.canvasW >= 380) ? 2 : 1;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, topY, poleW, botY - topY + 1);
        fillTri(dc, x + poleW, topY, x + rm.sx(9), topY + rm.sx(2), x + poleW, topY + rm.sx(5));
    }

    // Resolves semantic wind color shared by dart arrow & wind speed/level numerals (Calm/0 -> muted gray)
    function resolveWindColor(
        windType as Number,
        isRelative as Boolean,
        isCalm as Boolean,
        mutedCol as Number,
        isNight as Boolean
    ) as Number {
        if (isCalm || !isRelative) {
            return mutedCol;
        }
        if (windType == EnvironmentEngine.WIND_HEAD) {
            return isNight ? LayoutMetrics.NIGHT_WIND_HEAD : LayoutMetrics.DAY_WIND_HEAD;
        }
        if (windType == EnvironmentEngine.WIND_TAIL) {
            return isNight ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL;
        }
        return isNight ? LayoutMetrics.NIGHT_WIND_CROSS : LayoutMetrics.DAY_WIND_CROSS;
    }

    // Frameless crisp solid wind dart arrow (Calm/0 or missing bearing -> muted dot; mutates _p0.._p3 directly to save VM stack)
    function drawWindArrowIcon(
        dc as Graphics.Dc,
        cx as Number,
        cy as Number,
        r as Number,
        arrowDeg as Number?,
        col as Number,
        isCalm as Boolean,
        trackCol as Number,
        mutedCol as Number
    ) as Void {
        if (isCalm || arrowDeg == null) {
            dc.setColor(isCalm ? mutedCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, cy, (r >= 9) ? 3 : 2);
            return;
        }

        // Convert clockwise-from-up degrees to screen-space unit vector (sin, -cos)
        var rad = ((arrowDeg as Number).toDouble() * Math.PI) / 180.0d;
        var ux = Math.sin(rad);
        var uy = -Math.cos(rad);
        var rf = r.toDouble();
        var tail = rf * 0.85d;
        var wing = rf * 0.62d;

        _p0[0] = cx + Math.round(ux * rf).toNumber();
        _p0[1] = cy + Math.round(uy * rf).toNumber();
        _p1[0] = cx + Math.round((-ux * tail) + (-uy * wing)).toNumber();
        _p1[1] = cy + Math.round((-uy * tail) + (ux * wing)).toNumber();
        _p2[0] = cx + Math.round(-ux * (rf * 0.25d)).toNumber();
        _p2[1] = cy + Math.round(-uy * (rf * 0.25d)).toNumber();
        _p3[0] = cx + Math.round((-ux * tail) - (-uy * wing)).toNumber();
        _p3[1] = cy + Math.round((-uy * tail) - (ux * wing)).toNumber();
        if (_quad == null) {
            _quad = [_p0, _p1, _p2, _p3] as Array<Graphics.Point2D>;
        }
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(_quad as Array<Graphics.Point2D>);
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

    // Computes smoothly tapered rear cassette cog bar height using rounded linear interpolation
    // Guarantees strictly monotonic bar-by-bar taper across 7..13-speed cassettes when (baseMaxH - baseMinH) >= (rMax - 1).
    function computeCassetteBarHeight(r as Number, rMax as Number, baseMaxH as Number, baseMinH as Number) as Number {
        if (rMax <= 1) {
            return baseMaxH;
        }
        var span = rMax - 1;
        var drop = Math.round(((r - 1) * (baseMaxH - baseMinH)).toFloat() / span.toFloat()).toNumber();
        var h = baseMaxH - drop;
        return (h < baseMinH) ? baseMinH : h;
    }

    // Draws graphic electronic shifting silhouette: left 1..3 chainring bars + right 7..13 smoothly tapered cassette bars.
    // Active chainring & cog pop taller (+sx(3)) in vivid MIP Blue/Sky Blue; disconnected renders muted silhouette.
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

        // 1x drivetrain detection (SRAM AXS XPLR/Eagle, Campagnolo Ekar): no front derailleur -> single active chainring
        var isSingle1x = (rearIdx != null && frontIdx == null && (frontMax == null || (frontMax as Number) <= 1));
        var fMax = isSingle1x
            ? 1
            : ((frontMax != null && (frontMax as Number) >= 1 && (frontMax as Number) <= 3) ? (frontMax as Number) : 2);
        var rMax = (rearMax != null && (rearMax as Number) >= 7 && (rearMax as Number) <= 13)
            ? (rearMax as Number)
            : 12;

        var hiPop = rm.sx(3);
        var capH = rm.sx(18);
        if (maxH < capH) { capH = maxH; }
        var baseMaxH = capH - hiPop;
        var baseMinH = rm.sx(3);
        if (baseMaxH < baseMinH + 2) {
            baseMinH = (baseMaxH > 3) ? (baseMaxH - 2) : 1;
        }

        var gapFR = rm.sx(4);
        var fBarW = rm.sx(5);
        var fGap = rm.sx(2);
        var fTotalW = (fMax * fBarW) + ((fMax - 1) * fGap);
        var rAvail = availW - fTotalW - gapFR;
        if (rAvail < rMax) { return; }

        var rGap = (rAvail >= 76) ? 2 : 1;
        var rBarW = (rAvail - ((rMax - 1) * rGap)) / rMax;
        if (rBarW < 1) {
            rGap = 1;
            rBarW = (rAvail - ((rMax - 1) * rGap)) / rMax;
            if (rBarW < 1) { rBarW = 1; }
        }
        var maxRBarW = rm.sx(4);
        if (rBarW > maxRBarW) { rBarW = maxRBarW; }
        var rTotalW = (rMax * rBarW) + ((rMax - 1) * rGap);

        var totalW = fTotalW + gapFR + rTotalW;
        var startX = boxR - totalW;
        if (startX < boxL) { startX = boxL; }

        var activeCol = isNight ? LayoutMetrics.NIGHT_GEAR_ACTIVE : LayoutMetrics.DAY_GEAR_ACTIVE;
        var cx = startX;

        // Left: front chainrings (inner/small ~67% height -> outer/big 100% height; 1x single ring stays active)
        for (var f = 1; f <= fMax; f += 1) {
            var fh = (fMax == 1)
                ? baseMaxH
                : (baseMinH + Math.round(((baseMaxH - baseMinH) * (58 + ((f - 1) * 42) / (fMax - 1))).toFloat() / 100.0).toNumber());
            var isActF = isSingle1x || (frontIdx != null && (frontIdx as Number) == f);
            if (isActF) { fh += hiPop; }
            dc.setColor(isActF ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(cx, baseY - fh, fBarW, fh);
            cx += fBarW + fGap;
        }

        cx = startX + fTotalW + gapFR;

        // Right: rear cassette strictly tapered bar-by-bar from largest cog (1, left) down to smallest cog (rMax, right)
        for (var r = 1; r <= rMax; r += 1) {
            var rh = computeCassetteBarHeight(r, rMax, baseMaxH, baseMinH);
            var isActR = (rearIdx != null && (rearIdx as Number) == r);
            if (isActR) { rh += hiPop; }
            dc.setColor(isActR ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(cx, baseY - rh, rBarW, rh);
            cx += rBarW + rGap;
        }
    }
}
