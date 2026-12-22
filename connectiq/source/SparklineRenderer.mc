// [INPUT]: 依赖 Toybox.Graphics/Lang、TelemetrySession、TrendEngine、RenderMetrics 与 LayoutMetrics 调色板常量
// [OUTPUT]: 导出无状态 SparklineRenderer 模块，绘制 E3 36s 悬浮心率折线与 P2 Zwift 风格 44s 彩色功率微柱状图
// [POS]: connectiq/source 的波形分割线专用渲染模块，与 TrendEngine 一一对偶，由 VeloGlanceView.onUpdate 直接扁平调度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;

module SparklineRenderer {
    // Dispatches Divider Sparkline corridor between E3 HR Sparkline and Zwift-style P2 Power Micro-Bars
    function draw(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        if (session.sparklineMode == TelemetrySession.SPARK_POWER) {
            drawPowerBars(dc, session, rm, track, zoneColors);
        } else {
            drawHrSparkline(dc, session, rm, isNight);
        }
    }

    // Floating E3 36s HR Zone Sparkline (no gray horizontal baseline; dynamic >=20bpm span; 1 Hz endpoint pulse)
    function drawHrSparkline(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        var tr = session.trendEngine;
        var cnt = tr.hrHistCnt;
        if (cnt <= 0) {
            return;
        }
        var hrPalette = isNight ? LayoutMetrics.NIGHT_HR_ZONE_COLORS : LayoutMetrics.HR_ZONE_COLORS;
        var cap = TrendEngine.HR_HIST_SIZE;
        var startIdx = (cnt < cap) ? 0 : tr.hrHistIdx;
        var xLeft = rm.marginX;
        var spanW = rm.marginRight - xLeft;
        var plotH = rm.sx(12);
        var yTop = rm.dividerY - (plotH / 2);

        if (cnt == 1) {
            var z0 = tr.hrZoneHist[startIdx];
            var c0 = (z0 >= 1 && z0 <= 5) ? hrPalette[z0 - 1] : (isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED);
            dc.setColor(c0, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(rm.marginRight, rm.dividerY, rm.sx(2));
            return;
        }

        // Dynamic auto-range over visible samples with minimum 20 bpm vertical span
        var minH = 999;
        var maxH = 0;
        for (var i = 0; i < cnt; i += 1) {
            var v = tr.hrHist[(startIdx + i) % cap];
            if (v < minH && v > 0) { minH = v; }
            if (v > maxH) { maxH = v; }
        }
        var spanH = maxH - minH;
        if (spanH < 20) {
            var pad = (20 - spanH) / 2;
            minH -= pad;
            spanH = 20;
        }

        var denom = cnt - 1;
        var firstV = tr.hrHist[startIdx];
        var prevX = (firstV > 0) ? xLeft : -1;
        var prevY = yTop + plotH - (((firstV - minH) * plotH) / spanH);

        dc.setPenWidth(rm.sx(2));
        var fallbackCol = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        var lastCol = fallbackCol;
        var setCol = -1;
        for (var k = 1; k < cnt; k += 1) {
            var idx = (startIdx + k) % cap;
            var v = tr.hrHist[idx];
            if (v == 0) { prevX = -1; continue; }
            var curX = xLeft + ((k * spanW) / denom);
            var curY = yTop + plotH - (((v - minH) * plotH) / spanH);
            if (curY < yTop) { curY = yTop; }
            if (curY > yTop + plotH) { curY = yTop + plotH; }
            var z = tr.hrZoneHist[idx];
            lastCol = (z >= 1 && z <= 5) ? hrPalette[z - 1] : fallbackCol;
            if (lastCol != setCol) {
                dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
                setCol = lastCol;
            }
            if (prevX >= 0) {
                dc.drawLine(prevX, prevY, curX, curY);
            } else { dc.fillCircle(curX, curY, 1); }
            prevX = curX;
            prevY = curY;
        }
        dc.setPenWidth(1);

        // 1 Hz subtle breathing heartbeat dot at rightmost live HR sample
        if (prevX >= 0) {
            var pulseR = ((tr.hrHistIdx % 2) == 0) ? rm.sx(3) : rm.sx(2);
            if (lastCol != setCol) {
                dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
            }
            dc.fillCircle(prevX, prevY, pulseR);
        }
    }

    // Zwift-style P2 44s Z1..Z7 Color Micro-Bar Graph (newest bar anchored right; 0W leaves muted tick)
    function drawPowerBars(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        track as Number,
        zoneColors as Array<Number>
    ) as Void {
        var tr = session.trendEngine;
        var cnt = tr.pwrHistCnt;
        if (cnt <= 0) {
            return;
        }
        var cap = TrendEngine.PWR_HIST_SIZE;
        var startIdx = (cnt < cap) ? 0 : tr.pwrHistIdx;
        var xLeft = rm.marginX;
        var spanW = rm.marginRight - xLeft;
        var plotH = rm.sx(13);
        var yBot = rm.dividerY + ((plotH + 1) / 2);

        var maxP = (session.activeFtp * 115) / 100;
        if (maxP < 150) { maxP = 150; }
        for (var i = 0; i < cnt; i += 1) {
            var pv = tr.pwrHist[(startIdx + i) % cap];
            if (pv > maxP) { maxP = pv; }
        }

        var barGap = (rm.canvasW >= 380) ? 2 : 1;
        var barW = (spanW - ((cap - 1) * barGap)) / cap;
        if (barW < 2) {
            barGap = 1;
            barW = (spanW - ((cap - 1) * barGap)) / cap;
            if (barW < 1) { barW = 1; }
        }
        var totalW = (cap * barW) + ((cap - 1) * barGap);
        var startX = xLeft + ((spanW - totalW) / 2);
        var zeroH = (rm.canvasW >= 380) ? 2 : 1;
        var minBarH = (rm.canvasW >= 380) ? 3 : 2;
        var stepX = barW + barGap;
        var slotOffset = cap - cnt;

        var setCol = -1;
        for (var k = 0; k < cnt; k += 1) {
            var idx = (startIdx + k) % cap;
            var w = tr.pwrHist[idx];
            if (w < 0) { continue; } // Explicit dropout gap: leave blank slot instead of faking 0W
            var bx = startX + ((slotOffset + k) * stepX);
            if (w == 0) {
                if (track != setCol) {
                    dc.setColor(track, Graphics.COLOR_TRANSPARENT);
                    setCol = track;
                }
                dc.fillRectangle(bx, yBot - zeroH, barW, zeroH);
            } else {
                var bh = ((w * plotH) + (maxP / 2)) / maxP;
                if (bh < minBarH) { bh = minBarH; }
                if (bh > plotH) { bh = plotH; }
                var z = tr.pwrZoneHist[idx];
                var col = (z >= 1 && z <= LayoutMetrics.POWER_ZONE_COUNT) ? zoneColors[z - 1] : track;
                if (col != setCol) {
                    dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                    setCol = col;
                }
                dc.fillRectangle(bx, yBot - bh, barW, bh);
            }
        }
    }
}
