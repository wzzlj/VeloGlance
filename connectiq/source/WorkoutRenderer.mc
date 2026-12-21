// [INPUT]: 依赖 Toybox.Graphics/Lang、WorkoutTracker、TelemetrySession、RenderMetrics 与 LayoutMetrics 纯 64 色 MIP 调色板
// [OUTPUT]: 导出无状态 WorkoutRenderer 模块，渲染 Band 2 速度副行课程模式（倒计时 / 功率目标带、三态着色、末 10s > 预告与待机 --:-- / --）
// [POS]: connectiq/source 的课程速度副行渲染层，由 VeloGlanceView.onUpdate 扁平调度（不碰 Zwift 6 区条与 2px 速度条）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;

module WorkoutRenderer {
    // Module-level zero-allocation formatting cache (rebuilt only when seconds or target values change)
    var _lastActive as Boolean = false;
    var _lastPreview as Boolean = false;
    var _lastLeftKey as Number = -999;
    var _lastLow as Number? = -999;
    var _lastHigh as Number? = -999;
    var _lastStage as Number = -999;
    var _lastHasNext as Boolean = false;
    var _cachedLeftStr as String = "--:--";
    var _cachedRightStr as String = "--";
    var _cachedRightHasW as Boolean = false;

    function formatCountdown(sec as Number) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        var m = (sVal % 3600) / 60;
        var s = sVal % 60;
        if (h > 0) {
            return h.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return m.format("%02d") + ":" + s.format("%02d");
    }

    function formatPowerTargetNum(low as Number?, high as Number?) as String {
        if (low != null && high != null) {
            if ((low as Number) == (high as Number)) {
                return (low as Number).format("%d");
            }
            return (low as Number).format("%d") + "-" + (high as Number).format("%d");
        }
        if (low != null) {
            return (low as Number).format("%d") + "+";
        }
        if (high != null) {
            return "0-" + (high as Number).format("%d");
        }
        return "";
    }

    function formatStageCode(stage as Number) as String {
        if (stage == WorkoutTracker.STAGE_WU)   { return "WU"; }
        if (stage == WorkoutTracker.STAGE_ACT)  { return "ACT"; }
        if (stage == WorkoutTracker.STAGE_REC)  { return "REC"; }
        if (stage == WorkoutTracker.STAGE_CD)   { return "CD"; }
        if (stage == WorkoutTracker.STAGE_OPEN) { return "OPEN"; }
        return "--";
    }

    function resolveTargetColor(compliance as Number, fg as Number, isNight as Boolean) as Number {
        if (compliance == WorkoutTracker.TGT_LOW) {
            return isNight ? LayoutMetrics.NIGHT_WIND_CROSS : LayoutMetrics.DAY_WIND_CROSS;
        }
        if (compliance == WorkoutTracker.TGT_OK) {
            return isNight ? LayoutMetrics.NIGHT_WIND_TAIL : LayoutMetrics.DAY_WIND_TAIL;
        }
        if (compliance == WorkoutTracker.TGT_HIGH) {
            return isNight ? LayoutMetrics.NIGHT_WIND_HEAD : LayoutMetrics.DAY_WIND_HEAD;
        }
        return fg;
    }

    function resolveLivePowerForTarget(tgtType as Number, session as TelemetrySession) as Number? {
        if (tgtType == WorkoutTracker.TGT_TYPE_POWER_LAP) { return session.lapAvgPower; }
        if (tgtType == WorkoutTracker.TGT_TYPE_POWER_30S) { return session.power30s; }
        if (tgtType == WorkoutTracker.TGT_TYPE_POWER_10S) { return session.powerEngine.getPower10s(); }
        return session.powerVal;
    }

    function syncDisplayCache(wt as WorkoutTracker, isPreview as Boolean) as Void {
        var act = wt.isActive;
        var leftKey = -1;
        if (act) {
            if (wt.curDurKind == WorkoutTracker.DUR_TIME && wt.stepRemSec != null) {
                leftKey = wt.stepRemSec as Number;
            } else if (wt.curDurKind == WorkoutTracker.DUR_OPEN) {
                leftKey = -2;
            }
        }
        var lo = isPreview ? wt.nextPowerLow : wt.curPowerLow;
        var hi = isPreview ? wt.nextPowerHigh : wt.curPowerHigh;
        var stg = isPreview ? wt.nextStage : wt.curStage;
        var hNxt = wt.hasNextStep;

        if (act == _lastActive && isPreview == _lastPreview && leftKey == _lastLeftKey &&
            lo == _lastLow && hi == _lastHigh && stg == _lastStage && hNxt == _lastHasNext) {
            return;
        }
        _lastActive = act; _lastPreview = isPreview; _lastLeftKey = leftKey;
        _lastLow = lo; _lastHigh = hi; _lastStage = stg; _lastHasNext = hNxt;

        if (!act) {
            _cachedLeftStr = "--:--";
            _cachedRightStr = "--";
            _cachedRightHasW = false;
            return;
        }
        _cachedLeftStr = (leftKey >= 0) ? formatCountdown(leftKey) : ((leftKey == -2) ? "OPEN" : "--:--");
        if (isPreview && !hNxt) {
            _cachedRightStr = "END";
            _cachedRightHasW = false;
        } else if (lo != null || hi != null) {
            _cachedRightStr = formatPowerTargetNum(lo, hi);
            _cachedRightHasW = true;
        } else if (isPreview) {
            _cachedRightStr = (stg == WorkoutTracker.STAGE_NONE) ? "OPEN" : formatStageCode(stg);
            _cachedRightHasW = false;
        } else {
            _cachedRightStr = formatStageCode(stg);
            _cachedRightHasW = false;
        }
    }

    // Draws Band 2 Speed Sub-Row when user explicitly selects Workout mode (speedSubLeft == 2)
    function drawSpeedSubRow(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        isNight as Boolean
    ) as Void {
        var wt = session.workoutTracker;
        var isPreview = wt.isPreviewActive();
        syncDisplayCache(wt, isPreview);

        var leftStr = _cachedLeftStr;
        var rightStr = _cachedRightStr;
        var hasW = _cachedRightHasW;
        var sepStr = isPreview ? ">" : "/";
        var sFont = rm.fWorkout;
        var sepFont = rm.fWorkout;
        var sepW = isPreview ? rm.wGtWo : rm.wSlashWo;
        var wattW = hasW ? rm.wWattWo : 0;
        var leftW = dc.getTextWidthInPixels(leftStr, sFont);
        var rightW = dc.getTextWidthInPixels(rightStr, sFont);
        var sepGap = rm.sx(2);
        var maxSubW = rm.speedSubMaxW;
        var rowW = leftW + (sepGap * 2) + sepW + rightW + wattW;

        if (rowW > maxSubW) {
            sepGap = rm.sx(1);
            rowW = leftW + (sepGap * 2) + sepW + rightW + wattW;
        }
        if (rowW > maxSubW) {
            sFont = rm.fLbl;
            sepFont = rm.fLbl;
            sepW = isPreview ? rm.wGtMicro : rm.wSlashMicro;
            wattW = hasW ? rm.wWattLbl : 0;
            leftW = dc.getTextWidthInPixels(leftStr, sFont);
            rightW = dc.getTextWidthInPixels(rightStr, sFont);
            sepGap = rm.sx(1);
            rowW = leftW + (sepGap * 2) + sepW + rightW + wattW;
            if (rowW > maxSubW) {
                sepGap = 0;
            }
        }

        var leftCol = muted;
        var rightCol = muted;
        if (wt.isActive) {
            if (isPreview) {
                leftCol = isNight ? LayoutMetrics.NIGHT_ZONE_COLORS[4] : LayoutMetrics.DAY_ZONE_COLORS[4];
                rightCol = hasW ? fg : muted;
            } else {
                leftCol = (wt.curDurKind == WorkoutTracker.DUR_TIME && wt.stepRemSec != null) ? fg : muted;
                if (hasW) {
                    var comp = WorkoutTracker.evaluatePowerCompliance(
                        resolveLivePowerForTarget(wt.curPowerTgtType, session),
                        wt.curPowerLow,
                        wt.curPowerHigh
                    );
                    rightCol = resolveTargetColor(comp, fg, isNight);
                }
            }
        }

        var drawY = (sFont == rm.fLbl) ? (rm.spdSubY + rm.bSubVal - rm.bLbl) : rm.spdSubY;
        var rx = rm.marginX;
        dc.setColor(leftCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, drawY, sFont, leftStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += leftW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, drawY, sepFont, sepStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += sepW + sepGap;

        dc.setColor(rightCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, drawY, sFont, rightStr, Graphics.TEXT_JUSTIFY_LEFT);
        if (hasW) {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(rx + rightW, drawY, sepFont, "W", Graphics.TEXT_JUSTIFY_LEFT);
        }
    }
}
