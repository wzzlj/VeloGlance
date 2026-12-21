// [INPUT]: 依赖 Toybox.Graphics/Lang、TelemetrySession、MetricSlot、RenderMetrics 响应式度量与 LayoutMetrics 调色板常量
// [OUTPUT]: 导出无状态 PowerDeckRenderer 模块（自适应 Zwift 6 区时间堆叠条与固定右锚点防抖 drawHero），严控 DataField VM 栈深度
// [POS]: connectiq/source 的功率主区专用渲染模块，由 VeloGlanceView.onUpdate 直接扁平调度（含紧凑分屏顶条）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;

module PowerDeckRenderer {
    // Reusable scratch buffers for zero-allocation 6-zone bar width allocation
    var _barEff as Array<Number> = [0, 0, 0, 0, 0, 0];
    var _barRems as Array<Number> = [0, 0, 0, 0, 0, 0];
    var _barWidths as Array<Number> = [0, 0, 0, 0, 0, 0];

    // Allocates exact integer pixel widths summing to totalW (0 if no active/ridden zones yet).
    // Guarantees >=3px for ridden inactive zones and >=12px (8px on narrow compact) for the active zone.
    function computeZoneBarWidths(
        zoneSec as Array<Number>,
        activeZone as Number,
        totalW as Number,
        outWidths as Array<Number>
    ) as Number {
        var activeSlot = (activeZone >= 1) ? ((activeZone >= 6) ? 5 : (activeZone - 1)) : -1;
        var totalSec = 0;
        var nonZeroCnt = 0;
        var i = 0;
        for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            var sec = (i < zoneSec.size() && zoneSec[i] > 0) ? zoneSec[i] : 0;
            if (i == activeSlot && sec == 0) {
                sec = 1;
            }
            _barEff[i] = sec;
            totalSec += sec;
            if (sec > 0) { nonZeroCnt += 1; }
            outWidths[i] = 0;
            _barRems[i] = 0;
        }
        if (totalSec <= 0 || totalW <= 0 || totalW < nonZeroCnt) {
            return 0;
        }

        var minActive = (totalW >= 120) ? (((totalW * 12) + 110) / 220) : 8;
        var minInactive = (totalW >= 120) ? (((totalW * 3) + 110) / 220) : 2;
        var baseSum = 0;
        for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barEff[i] > 0) {
                var minW = (i == activeSlot) ? minActive : minInactive;
                outWidths[i] = minW;
                baseSum += minW;
            }
        }

        if (baseSum > totalW) {
            var excess = baseSum - totalW;
            for (i = 0; i < LayoutMetrics.P2_BAR_ZONES && excess > 0; i += 1) {
                if (outWidths[i] > 1) {
                    var cut = (outWidths[i] - 1 < excess) ? (outWidths[i] - 1) : excess;
                    outWidths[i] -= cut;
                    excess -= cut;
                }
            }
            return totalW;
        }

        var remain = totalW - baseSum;
        var assigned = 0;
        for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barEff[i] > 0) {
                var num = _barEff[i].toLong() * remain.toLong();
                var add = (num / totalSec.toLong()).toNumber();
                outWidths[i] += add;
                assigned += add;
                _barRems[i] = (num % totalSec.toLong()).toNumber();
            }
        }

        var leftover = remain - assigned;
        while (leftover > 0) {
            var bestIdx = -1;
            var bestRem = -1;
            for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
                if (_barEff[i] > 0 && _barRems[i] > bestRem) {
                    bestRem = _barRems[i];
                    bestIdx = i;
                }
            }
            if (bestIdx < 0) { break; }
            outWidths[bestIdx] += 1;
            _barRems[bestIdx] = -1;
            leftover -= 1;
        }
        return totalW;
    }

    // Equal-width 6-zone standby preview allocator (exact pixel conservation: sum == totalW when totalW >= 6)
    function fillStandbyBarWidths(totalW as Number, outWidths as Array<Number>) as Boolean {
        if (totalW < LayoutMetrics.P2_BAR_ZONES) {
            return false;
        }
        var baseSeg = totalW / LayoutMetrics.P2_BAR_ZONES;
        var remSeg = totalW % LayoutMetrics.P2_BAR_ZONES;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            outWidths[i] = baseSeg + ((i < remSeg) ? 1 : 0);
        }
        return true;
    }

    // Draws Zwift-style 6-zone time-stacked bar with Style A active pop-out (Day: black+white double frame; Night: white frame)
    function drawZoneTimeBar(
        dc as Graphics.Dc,
        zoneSec as Array<Number>,
        activeZone as Number,
        x0 as Number,
        baseY as Number,
        totalW as Number,
        baseH as Number,
        activeH as Number,
        r as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var i = 0;
        var sumW = computeZoneBarWidths(zoneSec, activeZone, totalW, _barWidths);
        if (sumW <= 0) {
            if (!fillStandbyBarWidths(totalW, _barWidths)) {
                if (totalW > 0) {
                    dc.setColor(track, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(x0, baseY, totalW, baseH);
                }
                return;
            }
        }

        // Find first & last visible segments for crisp rounded pill ends without DC clip
        var firstIdx = -1;
        var lastIdx = -1;
        for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barWidths[i] > 0) {
                if (firstIdx < 0) { firstIdx = i; }
                lastIdx = i;
            }
        }

        var cx = x0;
        for (i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            var sw = _barWidths[i];
            if (sw <= 0) { continue; }
            dc.setColor(zoneColors[i], Graphics.COLOR_TRANSPARENT);
            if (i == firstIdx && i == lastIdx) {
                dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
            } else if (i == firstIdx) {
                if (sw >= r * 2) {
                    dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
                    dc.fillRectangle(cx + sw - r, baseY, r, baseH);
                } else {
                    dc.fillRectangle(cx, baseY, sw, baseH);
                }
            } else if (i == lastIdx) {
                if (sw >= r * 2) {
                    dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
                    dc.fillRectangle(cx, baseY, r, baseH);
                } else {
                    dc.fillRectangle(cx, baseY, sw, baseH);
                }
            } else {
                dc.fillRectangle(cx, baseY, sw, baseH);
            }
            cx += sw;
        }

        // Style A active zone highlight: height bump + Day outer-black/inner-white frame or Night white frame
        if (activeZone >= 1 && activeZone <= LayoutMetrics.POWER_ZONE_COUNT) {
            var activeSlot = (activeZone >= 6) ? 5 : (activeZone - 1);
            var aw = _barWidths[activeSlot];
            if (aw > 0) {
                var ax = x0;
                for (i = 0; i < activeSlot; i += 1) {
                    ax += _barWidths[i];
                }
                var activeY = baseY - ((activeH - baseH) / 2);
                var activeCol = zoneColors[activeZone - 1];
                var bdr = (baseH >= 10) ? 2 : 1;

                if (!isNight) {
                    dc.setColor(0x000000, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax - bdr, activeY, aw + (bdr * 2), activeH);
                    dc.setColor(0xFFFFFF, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax, activeY + bdr, aw, activeH - (bdr * 2));
                    dc.setColor(activeCol, Graphics.COLOR_TRANSPARENT);
                    var innerW = (aw > bdr * 2) ? (aw - (bdr * 2)) : 1;
                    var innerH = (activeH > bdr * 4) ? (activeH - (bdr * 4)) : 2;
                    dc.fillRectangle(ax + bdr, activeY + (bdr * 2), innerW, innerH);
                } else {
                    dc.setColor(0xFFFFFF, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax - bdr, activeY, aw + (bdr * 2), activeH);
                    dc.setColor(activeCol, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax, activeY + bdr, aw, activeH - (bdr * 2));
                }
            }
        }
    }

    // Flat top-level entrypoints invoked directly from VeloGlanceView.onUpdate() so drawZoneTimeBar
    // never shares a stack frame with drawHero() or drawCompactLayout() (-31..-35 VM stack slots).
    // Before activity starts (!isRecording && timerSec==0), suppress activeZone so pre-start crank spins
    // keep the calm 6-zone rainbow standby preview bar intact until actual recording begins.
    function drawFullZoneBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var barZone = (session.isRecording || session.timerSec > 0) ? session.powerZone : 0;
        drawZoneTimeBar(
            dc, session.zoneSec, barZone,
            rm.p2BarX, rm.p2Y, rm.p2BarW, rm.p2BarH, rm.p2BarActiveH, rm.p2BarR,
            track, zoneColors, isNight
        );
    }

    function drawCompactZoneBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var margin = (rm.canvasW >= (rm.hPower * 2)) ? rm.sx(8) : rm.sx(4);
        var barZone = (session.isRecording || session.timerSec > 0) ? session.powerZone : 0;
        drawZoneTimeBar(
            dc, session.zoneSec, barZone,
            margin, rm.sx(9), rm.canvasW - (margin * 2), rm.p2BarH, rm.p2BarActiveH, rm.p2BarR,
            track, zoneColors, isNight
        );
    }

    // 3a. Italic hero power + baseline-grounded Z-pill & "<win> W" (zone bar rendered flatly prior in onUpdate)
    function drawHero(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var curZ = session.powerZone;
        var pStr = (session.powerVal != null) ? (session.powerVal as Number).format("%d") : "--";
        var hasZone = (curZ >= 1 && curZ <= LayoutMetrics.POWER_ZONE_COUNT);
        var powerCol = hasZone ? zoneColors[curZ - 1] : fg;
        var pFont = (pStr.length() >= 4) ? rm.fPower4 : rm.fPower;
        var pFontH = (pStr.length() >= 4) ? rm.hPower4 : rm.hPower;

        // Fixed right-aligned anchor locked to 3-digit tabular width: Z-pill & "<win> W" never shift across 1/2/3/4-digit power
        rm.syncWindowUnit(dc, session.powerWinLabel);
        var badgeH = rm.hZoneBadge + rm.sx(8);
        var badgeW = rm.wZoneBadgeMax + rm.sx(15);
        var minBadgeW = rm.sx(46);
        if (badgeW < minBadgeW) { badgeW = minBadgeW; }
        var rightColW = (badgeW > rm.wWinUnit) ? badgeW : rm.wWinUnit;
        var colGap = rm.sx(8);
        var maxGroupW = rm.sx(224);
        var anchorW = rm.wPower3Anchor;
        var anchorOver = RenderMetrics.italicOverhang(rm.hPower);
        var anchorGroupW = anchorW + anchorOver + colGap + rightColW;
        if (anchorGroupW > maxGroupW) {
            colGap = rm.sx(5);
            anchorGroupW = anchorW + anchorOver + colGap + rightColW;
        }

        var edgePad = rm.sx(10);
        var anchorStartX = rm.centerX - (anchorGroupW / 2);
        if (anchorStartX < edgePad) { anchorStartX = edgePad; }
        if (anchorStartX + anchorGroupW > rm.canvasW - edgePad) {
            anchorStartX = rm.canvasW - edgePad - anchorGroupW;
            if (anchorStartX < edgePad) { anchorStartX = edgePad; }
        }
        var pRightX = anchorStartX + anchorW;
        // Skip per-frame text width measurement for <=3-digit tabular power (guaranteed <= wPower3Anchor)
        if (pStr.length() >= 4 && dc.getTextWidthInPixels(pStr, pFont) > (pRightX - edgePad)) {
            pFont = rm.fSpeed;
            pFontH = rm.hSpeed;
        }
        var pTopY = rm.powerY + ((rm.hPower - pFontH) / 2);

        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(pRightX, pTopY, pFont, pStr, Graphics.TEXT_JUSTIFY_RIGHT);

        // Fixed X & Y right stack: "<win> W" flush with 3-digit hero baseline, bold italic Z-pill locked above
        var rightColCx = pRightX + anchorOver + colGap + (rightColW / 2);
        var unitY = (rm.powerY + rm.hPower - rm.sx(2)) - rm.bLbl;
        var badgeY = unitY - rm.sx(6) - badgeH;
        if (badgeY < rm.powerY) { badgeY = rm.powerY; }

        dc.setColor(hasZone ? powerCol : track, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(rightColCx - (badgeW / 2), badgeY, badgeW, badgeH, rm.sx(6));
        dc.setColor(hasZone ? LayoutMetrics.getZoneBadgeTextColor(curZ, isNight) : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            rightColCx,
            badgeY + ((badgeH - rm.hZoneBadge) / 2),
            rm.fZoneBadge,
            RenderMetrics.POWER_ZONE_LABELS[hasZone ? curZ : 0],
            Graphics.TEXT_JUSTIFY_CENTER
        );

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightColCx, unitY, rm.fLbl, rm.winUnitStr, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
