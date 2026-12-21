// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.Math、EnvironmentEngine、LayoutMetrics 调色板常量与 RenderMetrics 响应式比例尺
// [OUTPUT]: 导出零帧分配且按屏宽等比缩放的矢量图元绘制函数（顶栏速度条、心形、曲柄、底栏/路线图标、ClimbPro 坡度楔、飞镖风向箭头及 1 栏专属轻量化仪表图元）
// [POS]: connectiq/source 的无状态矢量图元渲染模块，被 VeloGlanceView、UpperRightRenderer、UpperRightHeroRenderer、TelemetryBands 与 MetricSlot 调用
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

    // Minimalist pure-MIP vector flame icon for 1-slot kcal hero
    function drawFlameIcon(dc as Graphics.Dc, cx as Number, midY as Number, col as Number, rm as RenderMetrics) as Void {
        var r = rm.sx(4);
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, midY + rm.sx(2), r);
        fillTri(dc, cx - r, midY + rm.sx(1), cx + r, midY + rm.sx(1), cx, midY - rm.sx(6));
    }

    // Horizontal battery capsule bar with positive terminal nub (for 1-slot W' balance)
    function drawBatteryBar(
        dc as Graphics.Dc,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        pct as Number?,
        fillCol as Number,
        trackCol as Number,
        bgCol as Number,
        rm as RenderMetrics
    ) as Void {
        var nubW = rm.sx(3);
        var bodyW = w - nubW - 1;
        if (bodyW < 8) { return; }
        var pen = (rm.canvasW >= 380) ? 2 : 1;
        dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        dc.drawRoundedRectangle(x, y, bodyW, h, rm.sx(2));
        dc.setPenWidth(1);
        var nubH = h / 2;
        if (nubH < 3) { nubH = 3; }
        dc.fillRectangle(x + bodyW + 1, y + ((h - nubH) / 2), nubW, nubH);
        if (pct == null) { return; }
        var p = pct as Number;
        if (p < 0) { p = 0; } else if (p > 100) { p = 100; }
        var innerX = x + pen + 1;
        var innerY = y + pen + 1;
        var maxFillW = bodyW - ((pen + 1) * 2);
        var innerH = h - ((pen + 1) * 2);
        if (maxFillW > 0 && innerH > 0) {
            dc.setColor(bgCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(innerX, innerY, maxFillW, innerH);
            var fw = (maxFillW * p) / 100;
            if (p > 0 && fw < 2) { fw = 2; }
            if (fw > 0) {
                dc.setColor(fillCol, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(innerX, innerY, fw, innerH);
            }
        }
    }

    // Center-balanced L/R force bar extending left or right from 0-offset center axis
    function drawBalanceBar(
        dc as Graphics.Dc,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        leftPct as Number?,
        col as Number,
        trackCol as Number,
        fgCol as Number
    ) as Void {
        var r = h / 2;
        dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, w, h, r);
        var midX = x + (w / 2);
        if (leftPct != null) {
            var diff = (leftPct as Number) - 50; // >0 = left-heavy, <0 = right-heavy
            var clamped = diff.abs();
            if (clamped > 10) { clamped = 10; }
            var halfW = (w / 2) - 1;
            var barLen = (halfW * clamped) / 10;
            if (barLen > 0) {
                dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                if (diff > 0) {
                    dc.fillRectangle(midX - barLen, y, barLen, h);
                } else {
                    dc.fillRectangle(midX, y, barLen, h);
                }
            }
        }
        dc.setColor(fgCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(midX, y - 2, 1, h + 4);
    }

    // Horizontal progress bar with vertical reference tick (for IF 0..1.20 with tick at 1.00)
    function drawThresholdBar(
        dc as Graphics.Dc,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        ratio as Float?,
        markRatio as Float,
        col as Number,
        trackCol as Number,
        fgCol as Number
    ) as Void {
        dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, w, h, h / 2);
        if (ratio != null) {
            var r = ratio as Float;
            if (r < 0.0) { r = 0.0; } else if (r > 1.0) { r = 1.0; }
            var fw = Math.round(r * w.toFloat()).toNumber();
            if (r > 0.0 && fw < 2) { fw = 2; }
            if (fw > 0) {
                dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, y, fw, h, h / 2);
            }
        }
        var mx = x + Math.round(markRatio * w.toFloat()).toNumber();
        dc.setColor(fgCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(mx, y - 2, 1, h + 4);
    }

    // Minimalist 0..6.0 W/kg tick rail with downward pointer triangle
    function drawWkgSlider(
        dc as Graphics.Dc,
        x as Number,
        y as Number,
        w as Number,
        wkg as Float?,
        col as Number,
        trackCol as Number,
        mutedCol as Number,
        rm as RenderMetrics
    ) as Void {
        var railH = (rm.canvasW >= 380) ? 3 : 2;
        dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y, w, railH);
        // Subtle ticks at 3.0, 4.0, 5.0 W/kg
        var tickH = rm.sx(4);
        dc.setColor(mutedCol, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x + (w / 2), y + railH, 1, tickH);
        dc.fillRectangle(x + ((w * 2) / 3), y + railH, 1, tickH);
        dc.fillRectangle(x + ((w * 5) / 6), y + railH, 1, tickH);
        if (wkg != null) {
            var r = (wkg as Float) / 6.0;
            if (r < 0.0) { r = 0.0; } else if (r > 1.0) { r = 1.0; }
            var px = x + Math.round(r * w.toFloat()).toNumber();
            var triHalf = rm.sx(4);
            var triH = rm.sx(5);
            dc.setColor(col, Graphics.COLOR_TRANSPARENT);
            fillTri(dc, px - triHalf, y - triH, px + triHalf, y - triH, px, y);
        }
    }

    // 4-step segmented load blocks (for 1-slot TSS)
    function drawStepBlocks(
        dc as Graphics.Dc,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        activeCount as Number,
        activeCol as Number,
        trackCol as Number,
        rm as RenderMetrics
    ) as Void {
        var gap = rm.sx(3);
        var segW = (w - (gap * 3)) / 4;
        if (segW < 3) { return; }
        for (var i = 0; i < 4; i += 1) {
            var sx = x + (i * (segW + gap));
            dc.setColor((i < activeCount) ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(sx, y, segW, h, rm.sx(1));
        }
    }

    // Stepped Beaufort wind bars (0..12 mapped cleanly onto 5 rising vertical bars)
    function drawWindBars(
        dc as Graphics.Dc,
        x as Number,
        baseY as Number,
        w as Number,
        maxH as Number,
        bft as Number?,
        col as Number,
        trackCol as Number,
        rm as RenderMetrics
    ) as Void {
        var gap = rm.sx(2);
        var bw = (w - (gap * 4)) / 5;
        if (bw < 2) { bw = 2; }
        var lit = 0;
        if (bft != null) {
            var b = bft as Number;
            if (b >= 8) { lit = 5; }
            else if (b >= 6) { lit = 4; }
            else if (b >= 4) { lit = 3; }
            else if (b >= 2) { lit = 2; }
            else if (b >= 1) { lit = 1; }
        }
        for (var i = 0; i < 5; i += 1) {
            var bh = ((maxH * (i + 1)) / 5);
            if (bh < 2) { bh = 2; }
            dc.setColor((i < lit) ? col : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + (i * (bw + gap)), baseY - bh, bw, bh);
        }
    }

    // Electronic shifting stepped cassette graphic + optional 2x chainring indicator dots
    function drawCassetteBars(
        dc as Graphics.Dc,
        x as Number,
        baseY as Number,
        w as Number,
        maxH as Number,
        frontIdx as Number?,
        frontMax as Number?,
        rearIdx as Number?,
        rearMax as Number?,
        activeCol as Number,
        fgCol as Number,
        trackCol as Number,
        rm as RenderMetrics
    ) as Void {
        var startX = x;
        var remW = w;
        var is2x = (frontIdx != null && (frontMax == null || (frontMax as Number) > 1));
        if (is2x) {
            var fMax = (frontMax != null) ? (frontMax as Number) : 2;
            var fi = frontIdx as Number;
            var dotR = rm.sx(2);
            var dotCx = x + dotR + 1;
            var stepY = maxH / (fMax + 1);
            for (var f = 1; f <= fMax; f += 1) {
                var dy = baseY - (stepY * f);
                dc.setColor((f == fi) ? fgCol : trackCol, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(dotCx, dy, dotR);
            }
            var off = (dotR * 2) + rm.sx(4);
            startX += off;
            remW -= off;
        }
        var cogs = (rearMax != null && (rearMax as Number) >= 7 && (rearMax as Number) <= 13) ? (rearMax as Number) : 12;
        var gap = (rm.canvasW >= 380) ? 2 : 1;
        var barW = (remW - (gap * (cogs - 1))) / cogs;
        if (barW < 2) { barW = 2; gap = 1; barW = (remW - (gap * (cogs - 1))) / cogs; }
        if (barW < 1) { barW = 1; }
        var totalW = (cogs * barW) + ((cogs - 1) * gap);
        var ox = startX + ((remW - totalW) / 2);
        var ri = (rearIdx != null) ? (rearIdx as Number) : -1;
        for (var i = 1; i <= cogs; i += 1) {
            // Index 1 = largest climbing cog (tallest bar on left); index cogs = smallest cog (shortest bar on right)
            var t = cogs - i + 1;
            var bh = 3 + (((maxH - 3) * t) / cogs);
            dc.setColor((i == ri) ? activeCol : trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(ox + ((i - 1) * (barW + gap)), baseY - bh, barW, bh);
        }
    }
}
