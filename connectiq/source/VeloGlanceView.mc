// [INPUT]: 依赖 Toybox.Activity/Graphics/Lang/WatchUi、TelemetrySession、RenderMetrics、TelemetryBands、PowerDeckRenderer、SparklineRenderer、BottomBarRenderer、VectorIcons 与 LayoutMetrics
// [OUTPUT]: 导出 VeloGlanceView 类（WatchUi.DataField 视图壳），面向 Edge 540/840/1040/550/850/1050/1060 扁平调度带级渲染
// [POS]: connectiq/source 的 DataField 顶层视图壳，由 VeloGlanceApp 实例化并驱动
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// VeloGlanceView: Thin Edge Series Complex DataField shell (540/840/1040/550/850/1050/1060) — v2.6.6 Motorsport-Italic
// Flat band-level dispatch directly from onUpdate() keeps DataField VM peak stack depth minimal.
class VeloGlanceView extends WatchUi.DataField {
    private var _session as TelemetrySession;
    private var _rm as RenderMetrics;

    function initialize() {
        DataField.initialize();
        _session = new TelemetrySession();
        _session.setWeightUnsetTag(WatchUi.loadResource(Rez.Strings.SourceUnset) as String);
        _session.setSourceTags(
            WatchUi.loadResource(Rez.Strings.SourceGarmin) as String,
            WatchUi.loadResource(Rez.Strings.SourceDefault) as String,
            WatchUi.loadResource(Rez.Strings.SourceAuto) as String
        );
        _rm = new RenderMetrics();
    }

    function reloadSettings() as Void {
        _session.reloadSettings();
        _rm.refreshDeviceSettings(true);
    }

    function onLayout(dc as Graphics.Dc) as Void {
        _rm.cacheMetrics(dc);
    }

    function onTimerStart() as Void {
        _session.onTimerStart();
    }

    function onTimerLap() as Void {
        _session.onTimerLap();
    }

    function onWorkoutStarted() as Void {
        _session.onWorkoutStarted();
    }

    function onWorkoutStepComplete() as Void {
        _session.onWorkoutStepComplete();
    }

    function onNextMultisportLeg() as Void {
        _session.onNextMultisportLeg();
    }

    function onTimerReset() as Void {
        _session.onTimerReset();
    }

    function onAppStop() as Void {
        _session.flushCheckpoint();
    }

    function compute(info as Activity.Info) as Void {
        _session.compute(info);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        // Throttled 15s device-settings poll (immediate on layout/settings reload) avoids 1 Hz DeviceSettings heap churn
        _rm.refreshDeviceSettings(false);
        if (!_rm.metricsCached || dc.getWidth() != _rm.canvasW || dc.getHeight() != _rm.canvasH) {
            _rm.cacheMetrics(dc);
        } else if (!_rm.unitsMeasured) {
            _rm.syncUnitWidths(dc);
        }

        var isNight = (getBackgroundColor() == Graphics.COLOR_BLACK);
        var fg = isNight ? LayoutMetrics.NIGHT_FG : LayoutMetrics.DAY_FG;
        var muted = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        var divCol = isNight ? LayoutMetrics.NIGHT_DIVIDER : LayoutMetrics.DAY_DIVIDER;
        var track = isNight ? LayoutMetrics.NIGHT_TRACK : LayoutMetrics.DAY_TRACK;
        var zoneColors = isNight ? LayoutMetrics.NIGHT_ZONE_COLORS : LayoutMetrics.DAY_ZONE_COLORS;

        dc.setColor(fg, isNight ? LayoutMetrics.NIGHT_BG : LayoutMetrics.DAY_BG);
        dc.clear();

        if (_rm.isCompact) {
            // Flat top-level dispatch keeps drawZoneTimeBar off drawCompactLayout's stack frame (-35 VM stack slots)
            if (_rm.compactHasBar) {
                PowerDeckRenderer.drawCompactZoneBar(dc, _session, _rm, track, zoneColors, isNight);
            }
            TelemetryBands.drawCompactLayout(dc, _session, _rm, fg, muted, zoneColors);
            return;
        }

        // Flat top-level dispatch: each band pops its stack frame before the next begins
        TelemetryBands.drawTopTimeBar(dc, _session, _rm, isNight);
        VectorIcons.drawSpeedBar(dc, _session.speedKmh, _rm.speedBarY, _rm.canvasW, _rm.speedBarH, isNight);
        TelemetryBands.drawSpeed(dc, _session, _rm, fg, muted);
        if (_session.speedSubLeft == TelemetrySession.SPEED_LEFT_WORKOUT) {
            WorkoutRenderer.drawSpeedSubRow(dc, _session, _rm, fg, muted, divCol, isNight);
        } else {
            TelemetryBands.drawSpeedSubRow(dc, _session, _rm, fg, muted, divCol);
        }
        TelemetryBands.drawGrade(dc, _session, _rm, fg, muted);
        if (_session.gradeSubSlot == TelemetrySession.GRADE_SUB_GEAR) {
            TelemetryBands.drawGradeGear(dc, _session, _rm, fg, muted, track, isNight);
        } else if (_session.gradeSubSlot == TelemetrySession.GRADE_SUB_WIND_LEVEL) {
            TelemetryBands.drawGradeWindLevel(dc, _session, _rm, fg, muted, track, isNight);
        } else if (_session.gradeSubSlot == TelemetrySession.GRADE_SUB_WIND_SPEED) {
            TelemetryBands.drawGradeWindSpeed(dc, _session, _rm, fg, muted, track, isNight);
        } else {
            TelemetryBands.drawGradeWedge(dc, _session, _rm, track, isNight);
        }
        PowerDeckRenderer.drawFullZoneBar(dc, _session, _rm, track, zoneColors, isNight);
        PowerDeckRenderer.drawHero(dc, _session, _rm, fg, muted, track, zoneColors, isNight);
        PowerDeckRenderer.drawSubRow(dc, _session, _rm, fg, muted, divCol);
        SparklineRenderer.draw(dc, _session, _rm, track, zoneColors, isNight);
        TelemetryBands.drawHrAndCadence(dc, _session, _rm, fg, muted, divCol, isNight);
        BottomBarRenderer.draw(dc, _session, _rm, fg, muted, divCol);
    }
}
