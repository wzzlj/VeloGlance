// [INPUT]: 依赖 Toybox.Graphics/Lang、TelemetrySession、RenderMetrics 响应式度量与 LayoutMetrics 调色板常量
// [OUTPUT]: 导出无状态 PowerDeckRenderer 模块（自适应 Zwift 6 区时间堆叠条、固定右锚点防抖 drawHero 与 7 项可扩展右槽 drawSubRow），严控 DataField VM 栈深度
// [POS]: connectiq/source 的功率主区专用渲染模块，由 VeloGlanceView.onUpdate 直接扁平调度，并向 TelemetryBands 提供堆叠条绘制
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
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            var sec = (i < zoneSec.size() && zoneSec[i] > 0) ? zoneSec[i] : 0;
            if (i == activeSlot && sec == 0) {
                sec = 1;
            }
            _barEff[i] = sec;
            totalSec += sec;
            outWidths[i] = 0;
            _barRems[i] = 0;
        }
        if (totalSec <= 0 || totalW <= 0) {
            return 0;
        }

        var minActive = (totalW >= 120) ? (((totalW * 12) + 110) / 220) : 8;
        var minInactive = (totalW >= 120) ? (((totalW * 3) + 110) / 220) : 2;
        var baseSum = 0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barEff[i] > 0) {
                var minW = (i == activeSlot) ? minActive : minInactive;
                outWidths[i] = minW;
                baseSum += minW;
            }
        }

        if (baseSum > totalW) {
            var excess = baseSum - totalW;
            for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES && excess > 0; i += 1) {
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
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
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
            for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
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
        var sumW = computeZoneBarWidths(zoneSec, activeZone, totalW, _barWidths);
        if (sumW <= 0) {
            dc.setColor(track, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x0, baseY, totalW, baseH, r);
            return;
        }

        // Find first & last visible segments for crisp rounded pill ends without DC clip
        var firstIdx = -1;
        var lastIdx = -1;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barWidths[i] > 0) {
                if (firstIdx < 0) { firstIdx = i; }
                lastIdx = i;
            }
        }

        var cx = x0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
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
                for (var k = 0; k < activeSlot; k += 1) {
                    ax += _barWidths[k];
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

    // 3a. Zwift 6-zone time-stacked bar + italic hero power + baseline-grounded Z-pill & "<win> W"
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
        drawZoneTimeBar(
            dc,
            session.zoneSec,
            curZ,
            rm.p2BarX,
            rm.p2Y,
            rm.p2BarW,
            rm.p2BarH,
            rm.p2BarActiveH,
            rm.p2BarR,
            track,
            zoneColors,
            isNight
        );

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
        var pW = dc.getTextWidthInPixels(pStr, pFont);
        if (pW > (pRightX - edgePad)) {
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

    // 3b. Power Sub-Row: single-line vertical-pipe telemetry "NP 192 | LP 256 | <Slot 3>" (7 extensible right-slot modes)
    function drawSubRow(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var subY = rm.powerSubY;
        var is30s = (session.powerSubSlot == 1);
        var wMidLbl = is30s ? rm.w30sMicro : rm.wLpMicro;
        var midRaw = is30s ? session.power30s : session.lapAvgPower;

        var npStr = (session.npVal != null) ? (session.npVal as Number).format("%d") : "--";
        var midStr = (midRaw != null) ? (midRaw as Number).format("%d") : "--";

        // Extensible Slot 3 descriptor supporting prefix label, suffix unit, or alert pill
        var slot3Lbl = "";
        var slot3LblW = 0;
        var slot3Val = "--";
        var slot3Suf = "";
        var slot3SufW = 0;
        var slot3Alert = false;
        var thirdSlot = session.powerThirdSlot;
        if (thirdSlot == TelemetrySession.SLOT3_LR_BALANCE) {
            slot3Val = (session.lrLeftPct != null && session.lrRightPct != null)
                ? ((session.lrLeftPct as Number).format("%d") + "%-" + (session.lrRightPct as Number).format("%d") + "%")
                : "--";
        } else if (thirdSlot == TelemetrySession.SLOT3_GEAR) {
            slot3Lbl = "G";
            slot3LblW = rm.wGearMicro;
            if (session.rearGearIdx != null) {
                if (session.frontGearIdx != null && (session.frontGearMax == null || (session.frontGearMax as Number) > 1)) {
                    slot3Val = (session.frontGearIdx as Number).format("%d") + "-" + (session.rearGearIdx as Number).format("%d");
                } else {
                    var rMax = (session.rearGearMax != null) ? (session.rearGearMax as Number) : 12;
                    slot3Val = (session.rearGearIdx as Number).format("%d") + "/" + rMax.format("%d");
                }
            }
        } else if (thirdSlot == TelemetrySession.SLOT3_IF) {
            slot3Lbl = "IF";
            slot3LblW = rm.wIfMicro;
            slot3Val = (session.intensityFactor != null) ? (session.intensityFactor as Float).format("%.2f") : "--";
        } else if (thirdSlot == TelemetrySession.SLOT3_TSS) {
            slot3Lbl = "TSS";
            slot3LblW = rm.wTssMicro;
            slot3Val = (session.tssVal != null) ? (session.tssVal as Number).format("%d") : "--";
        } else if (thirdSlot == TelemetrySession.SLOT3_MAX_POWER) {
            slot3Lbl = "MAX";
            slot3LblW = rm.wMaxMicro;
            slot3Val = (session.maxPowerVal != null) ? (session.maxPowerVal as Number).format("%d") : "--";
        } else if (thirdSlot == TelemetrySession.SLOT3_CALORIES) {
            if (session.caloriesVal != null) {
                slot3Val = (session.caloriesVal as Number).format("%d");
                slot3Suf = "kcal";
                slot3SufW = rm.wKcalMicro;
            }
        } else {
            slot3Lbl = "W'";
            slot3LblW = rm.wWPrimeMicro;
            slot3Val = (session.wPrimePct != null) ? ((session.wPrimePct as Number).format("%d") + "%") : "--";
            slot3Alert = session.wPrimeLowAlert;
        }

        var vFont = rm.fSubVal;
        var vBase = rm.bSubVal;
        var npW = dc.getTextWidthInPixels(npStr, vFont);
        var midW = dc.getTextWidthInPixels(midStr, vFont);
        var slot3W = dc.getTextWidthInPixels(slot3Val, vFont);
        var slot3Pad = slot3Alert ? rm.sx(4) : 0;
        var lblGap = rm.sx(3);
        var sufGap = rm.sx(2);
        var sepGap = rm.sx(7);
        var pipeW = (rm.canvasW >= 380) ? 2 : 1;
        var maxRowW = rm.sx(222);

        var slot3ContentW = ((slot3LblW > 0) ? (slot3LblW + lblGap) : 0) + slot3W + ((slot3SufW > 0) ? (sufGap + slot3SufW) : 0);
        var totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + pipeW + wMidLbl + lblGap + midW + (sepGap * 2) + pipeW + (slot3Pad * 2) + slot3ContentW;
        if (totalW > maxRowW) {
            sepGap = rm.sx(5);
            lblGap = rm.sx(2);
            sufGap = rm.sx(1);
            slot3ContentW = ((slot3LblW > 0) ? (slot3LblW + lblGap) : 0) + slot3W + ((slot3SufW > 0) ? (sufGap + slot3SufW) : 0);
            totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + pipeW + wMidLbl + lblGap + midW + (sepGap * 2) + pipeW + (slot3Pad * 2) + slot3ContentW;
        }
        if (totalW > maxRowW) {
            vFont = rm.fLbl;
            vBase = rm.bLbl;
            sepGap = rm.sx(4);
            npW = dc.getTextWidthInPixels(npStr, vFont);
            midW = dc.getTextWidthInPixels(midStr, vFont);
            slot3W = dc.getTextWidthInPixels(slot3Val, vFont);
            slot3ContentW = ((slot3LblW > 0) ? (slot3LblW + lblGap) : 0) + slot3W + ((slot3SufW > 0) ? (sufGap + slot3SufW) : 0);
            totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + pipeW + wMidLbl + lblGap + midW + (sepGap * 2) + pipeW + (slot3Pad * 2) + slot3ContentW;
        }

        var lblY = subY + vBase - rm.bLbl;
        var edgePad = rm.sx(10);
        var cx = rm.centerX - (totalW / 2);
        if (cx < edgePad) { cx = edgePad; }
        var pipeTop = subY + rm.sx(2);
        var pipeBot = subY + vBase - rm.sx(1);

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, rm.fLbl, "NP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += rm.wNpMicro + lblGap;
        dc.setColor(session.npStale ? muted : fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, npStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += npW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pipeW);
        dc.drawLine(cx, pipeTop, cx, pipeBot);
        dc.setPenWidth(1);
        cx += pipeW + sepGap;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, rm.fLbl, is30s ? "30s" : "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += wMidLbl + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, midStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += midW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pipeW);
        dc.drawLine(cx, pipeTop, cx, pipeBot);
        dc.setPenWidth(1);
        cx += pipeW + sepGap;

        var valOffX = (slot3LblW > 0) ? (slot3LblW + lblGap) : 0;
        if (slot3Alert) {
            var pillPadY = rm.sx(1);
            dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx, subY - pillPadY, slot3ContentW + (slot3Pad * 2), vBase + rm.sx(3), rm.sx(4));
            dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
            if (slot3LblW > 0) {
                dc.drawText(cx + slot3Pad, lblY, rm.fLbl, slot3Lbl, Graphics.TEXT_JUSTIFY_LEFT);
            }
            dc.drawText(cx + slot3Pad + valOffX, subY, vFont, slot3Val, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            if (slot3LblW > 0) {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, lblY, rm.fLbl, slot3Lbl, Graphics.TEXT_JUSTIFY_LEFT);
            }
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + valOffX, subY, vFont, slot3Val, Graphics.TEXT_JUSTIFY_LEFT);
            if (slot3SufW > 0) {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + valOffX + slot3W + sufGap, lblY, rm.fLbl, slot3Suf, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
    }
}
