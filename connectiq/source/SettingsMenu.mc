// [INPUT]: 依赖 Toybox.Application.Properties/Lang/WatchUi、PowerEngine、TelemetrySession、MetricSlot、VeloGlanceView 与 Rez.Strings
// [OUTPUT]: 导出 VeloGlanceSettingsMenu 与 VeloGlanceSettingsDelegate，提供纯单层原生 Menu2、ToggleMenuItem 常用筛选开关（动态勾选计数）、增量槽位增删、表驱动三语标签、算术档位步进与原地单向循环切换
// [POS]: connectiq/source 的机上单层原生设置菜单模块，由 VeloGlanceApp.getSettingsView 按需实例化（不常驻 DataField 堆内存）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.WatchUi;

// On-device native Menu2 settings screen kept in strict semantic parity with settings.xml (22 top-level settings).
class VeloGlanceSettingsMenu extends WatchUi.Menu2 {
    // Table-driven metric string IDs indexed by MetricSlot ID (17 retired Total Descent -> MetricAscent fallback)
    static const METRIC_RES = [
        Rez.Strings.MetricNp, Rez.Strings.MetricLp, Rez.Strings.MetricWPrime, Rez.Strings.Metric30s,
        Rez.Strings.MetricMax, Rez.Strings.MetricLr, Rez.Strings.MetricGear, Rez.Strings.MetricIf,
        Rez.Strings.MetricTss, Rez.Strings.MetricCal, Rez.Strings.MetricAp, Rez.Strings.MetricWkg,
        Rez.Strings.MetricPctFtp, Rez.Strings.MetricGrade, Rez.Strings.MetricAscent, Rez.Strings.MetricAltitude,
        Rez.Strings.MetricLapAscent, Rez.Strings.MetricAscent, Rez.Strings.MetricVam, Rez.Strings.MetricDest,
        Rez.Strings.MetricWindSpeed, Rez.Strings.MetricWindSpeed, Rez.Strings.MetricDist, Rez.Strings.MetricEf
    ];

    private var _itemCount as Number = 0;

    (:extendedCode)
    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.SettingsTitle) as String });
        MetricSlot.ensureSchema(3);
        appendFromStage(0);
    }

    // stage: 0=full build, 1=tail after :rightLayout, 2=tail after :powerSubCount, 3=tail after :bottomSlotCount
    (:extendedCode)
    private function appendFromStage(stage as Number) as Void {
        if (stage <= 0) {
            var profileInfo = readNativeProfileStrings();
            pushItem(Rez.Strings.FtpTitle, profileInfo[0], :detectedFtp);
            pushItem(Rez.Strings.PowerZonesTitle, profileInfo[1], :detectedPowerZones);
            pushItem(Rez.Strings.WeightTitle, profileInfo[2], :detectedWeight);

            pushItem(Rez.Strings.TopTimeTitle, formatTopTimeLabel(TelemetrySession.resolveBoundedProp("topTimeMode", TelemetrySession.TOP_TIME_LAP_RIDE, 0, 1)), :topTimeMode);
            pushItem(Rez.Strings.PowerModeTitle, formatWindowLabel(TelemetrySession.resolvePowerWindowProp()), :powerWindow);
            pushItem(Rez.Strings.SpeedSubLeftTitle, formatSpeedLeftLabel(TelemetrySession.resolveBoundedProp("speedSubLeft", TelemetrySession.SPEED_LEFT_LP, 0, 2)), :speedSubLeft);
            pushToggle(Rez.Strings.QuickMetricsOnlyTitle, isQuickMetricsOnly(), :quickMetricsOnly);

            var rLayout0 = TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3);
            pushItem(Rez.Strings.RightLayoutTitle, formatRightLayoutLabel(rLayout0), :rightLayout);
        }
        if (stage <= 1) {
            var rLayout = TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3);
            pushMetric(Rez.Strings.RightSlot1Title, "rightSlot1", MetricSlot.METRIC_GRADE, :rightSlot1);
            if (rLayout >= 2) { pushMetric(Rez.Strings.RightSlot2Title, "rightSlot2", MetricSlot.METRIC_GEAR, :rightSlot2); }
            if (rLayout >= 3) { pushMetric(Rez.Strings.RightSlot3Title, "rightSlot3", MetricSlot.METRIC_WIND_SPEED, :rightSlot3); }

            var pCount0 = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
            pushItem(Rez.Strings.PowerSubCountTitle, formatCountLabel(pCount0), :powerSubCount);
        }
        if (stage <= 2) {
            var pCount = TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3);
            if (pCount >= 1) { pushMetric(Rez.Strings.PowerSubLeftTitle, "powerSubLeft", MetricSlot.METRIC_NP, :powerSubLeft); }
            if (pCount >= 2) { pushMetric(Rez.Strings.PowerSubMidTitle, "powerSubMid", MetricSlot.METRIC_LP, :powerSubMid); }
            if (pCount >= 3) { pushMetric(Rez.Strings.PowerSubRightTitle, "powerSubRight", MetricSlot.METRIC_WPRIME, :powerSubRight); }

            pushItem(Rez.Strings.SparklineTitle, formatSparklineLabel(TelemetrySession.resolveBoundedProp("sparklineMode", TelemetrySession.SPARK_HR, 0, 1)), :sparklineMode);

            var bCount0 = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
            pushItem(Rez.Strings.BottomCountTitle, formatCountLabel(bCount0), :bottomSlotCount);
        }
        var bCount = TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        if (bCount >= 1) { pushMetric(Rez.Strings.BottomLeftTitle, "bottomSlotLeft", MetricSlot.METRIC_DIST, :bottomSlotLeft); }
        if (bCount >= 2) { pushMetric(Rez.Strings.BottomMidTitle, "bottomSlotMid", MetricSlot.METRIC_ASCENT, :bottomSlotMid); }
        if (bCount >= 3) { pushMetric(Rez.Strings.BottomRightTitle, "bottomSlotRight", MetricSlot.METRIC_ALTITUDE, :bottomSlotRight); }

        pushItem(Rez.Strings.CpTitle, formatCpLabel(readCpNorm()), :criticalPower);
        pushItem(Rez.Strings.WPrimeTitle, readWpNorm().format("%d") + " J", :wPrimeJoules);
    }

    // Truncate & re-append strictly AFTER anchorId so 0..anchorIdx (focus & viewport) stay untouched
    (:extendedCode)
    function syncTailAfter(anchorId as Symbol, stage as Number) as Void {
        var anchorIdx = findItemById(anchorId);
        if (anchorIdx < 0) { return; }
        while (_itemCount > anchorIdx + 1) {
            deleteItem(anchorIdx + 1);
            _itemCount -= 1;
        }
        appendFromStage(stage);
    }

    (:extendedCode)
    private function pushItem(titleRes as ResourceId, subLbl as String, id as Symbol) as Void {
        addItem(new WatchUi.MenuItem(WatchUi.loadResource(titleRes) as String, subLbl, id, null));
        _itemCount += 1;
    }

    (:extendedCode)
    private function pushToggle(titleRes as ResourceId, enabled as Boolean, id as Symbol) as Void {
        var favCount = countFavoriteBits(readFavoriteMask());
        addItem(new WatchUi.ToggleMenuItem(
            WatchUi.loadResource(titleRes) as String,
            {
                :enabled => formatQuickMetricsOnLabel(favCount),
                :disabled => WatchUi.loadResource(Rez.Strings.QuickMetricsOff) as String
            },
            id,
            enabled,
            null
        ));
        _itemCount += 1;
    }

    (:extendedCode)
    private function pushMetric(titleRes as ResourceId, propKey as String, defId as Number, id as Symbol) as Void {
        pushItem(titleRes, formatMetricLabel(TelemetrySession.resolveMetricProp(propKey, defId)), id);
    }

    (:extendedCode)
    static function isQuickMetricsOnly() as Boolean {
        try {
            var v = Properties.getValue("quickMetricsOnly");
            if (v instanceof Boolean) { return v; }
        } catch (e) {}
        return false;
    }

    (:extendedCode)
    static function readFavoriteMask() as Number {
        var mask = 0;
        var order = MetricSlot.METRIC_ORDER;
        for (var i = 0; i < order.size(); i += 1) {
            var mid = order[i];
            try {
                var v = Properties.getValue("qm" + mid.format("%d"));
                if (v instanceof Boolean && v) {
                    mask |= (1 << mid);
                }
            } catch (e) {}
        }
        return mask;
    }

    (:extendedCode)
    static function countFavoriteBits(mask as Number) as Number {
        var c = 0;
        var m = mask;
        while (m != 0) {
            c += (m & 1);
            m = (m >> 1) & 0x7FFFFFFF;
        }
        return c;
    }

    (:extendedCode)
    static function formatQuickMetricsOnLabel(favCount as Number) as String {
        if (favCount <= 0) {
            return WatchUi.loadResource(Rez.Strings.QuickMetricsNone) as String;
        }
        return Lang.format(WatchUi.loadResource(Rez.Strings.QuickMetricsOnFmt) as String, [favCount]);
    }

    // Single-level inline cycle over METRIC_ORDER; filters by favorite mask when enabled (0-mask falls back to all 22).
    // If curId is unchecked while filter is on, advances to the next checked metric in METRIC_ORDER.
    (:extendedCode)
    static function nextMetricId(curId as Number, onlyFav as Boolean, mask as Number) as Number {
        var order = MetricSlot.METRIC_ORDER as Array<Number>;
        var n = order.size();
        var useFilter = (onlyFav && mask != 0);
        var startIdx = -1;
        for (var i = 0; i < n; i += 1) {
            if (order[i] == curId) {
                startIdx = i;
                break;
            }
        }
        for (var step = 1; step <= n; step += 1) {
            var cand = order[(startIdx + step) % n];
            if (!useFilter || (mask & (1 << cand)) != 0) {
                return cand;
            }
        }
        return order[(startIdx + 1) % n];
    }

    (:extendedCode)
    static function readNativeProfileStrings() as Array<String> {
        var profile = TelemetrySession.readNativeFtpAndZones();
        var ftp = profile[0] as Number;
        var garminTag = WatchUi.loadResource(Rez.Strings.SourceGarmin) as String;
        var ftpStr = TelemetrySession.formatNativeFtpStr(ftp, profile[1] as Boolean, garminTag, WatchUi.loadResource(Rez.Strings.SourceDefault) as String);
        var zRes = PowerEngine.summarizeZones(ftp, profile[2] as Array<Number>?);
        var zoneStr = TelemetrySession.formatNativeZonesStr(zRes[1] as String, zRes[0] as Boolean, garminTag, WatchUi.loadResource(Rez.Strings.SourceAuto) as String);
        var weightStr = TelemetrySession.formatNativeWeightStr(TelemetrySession.readNativeWeightKg(), garminTag, WatchUi.loadResource(Rez.Strings.SourceUnset) as String);
        TelemetrySession.syncReadOnlyProp("detectedFtp", ftpStr);
        TelemetrySession.syncReadOnlyProp("detectedPowerZones", zoneStr);
        TelemetrySession.syncReadOnlyProp("detectedWeight", weightStr);
        return [ftpStr, zoneStr, weightStr] as Array<String>;
    }

    (:extendedCode)
    static function readCpNorm() as Number {
        try { return TelemetrySession.normalizeCpProp(Properties.getValue("criticalPower")); } catch (e) {}
        return 0;
    }

    (:extendedCode)
    static function readWpNorm() as Number {
        try { return TelemetrySession.normalizeWPrimeProp(Properties.getValue("wPrimeJoules")); } catch (e) {}
        return 20000;
    }

    // Zero-DATA arithmetic steppers replacing 8 static *_CHOICES arrays
    (:extendedCode)
    static function nextWindow(cur as Number) as Number {
        if (cur == 3) { return 1; }
        if (cur == 1) { return 10; }
        if (cur == 10) { return 30; }
        return 3;
    }

    // Exact parity with legacy [0,50,75,100,120,140..400,450,500,550,600]
    (:extendedCode)
    static function nextCp(cur as Number) as Number {
        if (cur < 50) { return 50; }
        if (cur < 75) { return 75; }
        if (cur < 100) { return 100; }
        if (cur < 400) { return ((cur / 20) + 1) * 20; }
        if (cur < 600) { return ((cur / 50) + 1) * 50; }
        return 0;
    }

    // Exact parity with legacy [1000,2500,5000,7500..25000,30000..50000]
    (:extendedCode)
    static function nextWp(cur as Number) as Number {
        if (cur < 1000) { return 1000; }
        if (cur < 2500) { return 2500; }
        if (cur < 25000) { return ((cur / 2500) + 1) * 2500; }
        if (cur < 50000) { return ((cur / 5000) + 1) * 5000; }
        return 1000;
    }

    (:extendedCode)
    static function formatTopTimeLabel(mode as Number) as String {
        return WatchUi.loadResource((mode == TelemetrySession.TOP_TIME_RIDE_ELAPSED) ? Rez.Strings.TopTimeRideElapsed : Rez.Strings.TopTimeLapRide) as String;
    }

    (:extendedCode)
    static function formatWindowLabel(win as Number) as String {
        if (win == 1)  { return WatchUi.loadResource(Rez.Strings.PowerMode1s) as String; }
        if (win == 10) { return WatchUi.loadResource(Rez.Strings.PowerMode10s) as String; }
        if (win == 30) { return WatchUi.loadResource(Rez.Strings.PowerMode30s) as String; }
        return WatchUi.loadResource(Rez.Strings.PowerMode3s) as String;
    }

    (:extendedCode)
    static function formatSpeedLeftLabel(slot as Number) as String {
        if (slot == TelemetrySession.SPEED_LEFT_MAX) { return WatchUi.loadResource(Rez.Strings.SpeedSubMax) as String; }
        if (slot == TelemetrySession.SPEED_LEFT_WORKOUT) { return WatchUi.loadResource(Rez.Strings.SpeedSubWorkout) as String; }
        return WatchUi.loadResource(Rez.Strings.SpeedSubLp) as String;
    }

    (:extendedCode)
    static function formatRightLayoutLabel(layout as Number) as String {
        if (layout == 2) { return WatchUi.loadResource(Rez.Strings.Layout2) as String; }
        if (layout == 3) { return WatchUi.loadResource(Rez.Strings.Layout3) as String; }
        return WatchUi.loadResource(Rez.Strings.Layout1) as String;
    }

    (:extendedCode)
    static function formatCountLabel(cnt as Number) as String {
        if (cnt == 1) { return WatchUi.loadResource(Rez.Strings.Count1) as String; }
        if (cnt == 2) { return WatchUi.loadResource(Rez.Strings.Count2) as String; }
        if (cnt == 3) { return WatchUi.loadResource(Rez.Strings.Count3) as String; }
        return WatchUi.loadResource(Rez.Strings.CountOff) as String;
    }

    (:extendedCode)
    static function formatMetricLabel(id as Number) as String {
        var idx = MetricSlot.normalizeMetricId(id, MetricSlot.METRIC_NP);
        return WatchUi.loadResource(METRIC_RES[idx] as ResourceId) as String;
    }

    (:extendedCode)
    static function formatSparklineLabel(mode as Number) as String {
        return WatchUi.loadResource((mode == TelemetrySession.SPARK_POWER) ? Rez.Strings.SparkPower : Rez.Strings.SparkHr) as String;
    }

    (:extendedCode)
    static function formatCpLabel(cp as Number) as String {
        return (cp <= 0) ? (WatchUi.loadResource(Rez.Strings.CpAutoLabel) as String) : (cp.format("%d") + " W");
    }
}

class VeloGlanceSettingsDelegate extends WatchUi.Menu2InputDelegate {
    private var _view as VeloGlanceView?;
    private var _menu as VeloGlanceSettingsMenu?;

    (:extendedCode)
    function initialize(view as VeloGlanceView?, menu as VeloGlanceSettingsMenu?) {
        Menu2InputDelegate.initialize();
        _view = view;
        _menu = menu;
    }

    (:extendedCode)
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :detectedFtp || id == :detectedPowerZones || id == :detectedWeight) { return; }

        var saved = false;
        if (id == :topTimeMode) {
            var nxt = 1 - TelemetrySession.resolveBoundedProp("topTimeMode", 0, 0, 1);
            saved = writeProp("topTimeMode", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatTopTimeLabel(nxt)); }
        } else if (id == :powerWindow) {
            var nxt = VeloGlanceSettingsMenu.nextWindow(TelemetrySession.resolvePowerWindowProp());
            saved = writeProp("powerWindow", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatWindowLabel(nxt)); }
        } else if (id == :speedSubLeft) {
            var nxt = (TelemetrySession.resolveBoundedProp("speedSubLeft", 0, 0, 2) + 1) % 3;
            saved = writeProp("speedSubLeft", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatSpeedLeftLabel(nxt)); }
        } else if (id == :quickMetricsOnly) {
            var en = (item instanceof WatchUi.ToggleMenuItem) ? item.isEnabled() : !VeloGlanceSettingsMenu.isQuickMetricsOnly();
            if (!writeProp("quickMetricsOnly", en)) {
                if (item instanceof WatchUi.ToggleMenuItem) { item.setEnabled(VeloGlanceSettingsMenu.isQuickMetricsOnly()); }
                item.setSubLabel(WatchUi.loadResource(Rez.Strings.SaveFailed) as String);
            } else if (item instanceof WatchUi.ToggleMenuItem) {
                item.setSubLabel({:enabled => VeloGlanceSettingsMenu.formatQuickMetricsOnLabel(VeloGlanceSettingsMenu.countFavoriteBits(VeloGlanceSettingsMenu.readFavoriteMask())),
                    :disabled => WatchUi.loadResource(Rez.Strings.QuickMetricsOff) as String});
            }
            return;
        } else if (id == :rightLayout) {
            var nxt = (TelemetrySession.resolveBoundedProp("rightLayout", 1, 1, 3) % 3) + 1;
            saved = writeProp("rightLayout", nxt);
            if (saved) {
                item.setSubLabel(VeloGlanceSettingsMenu.formatRightLayoutLabel(nxt));
                if (_menu != null) { (_menu as VeloGlanceSettingsMenu).syncTailAfter(:rightLayout, 1); }
            }
        } else if (id == :powerSubCount) {
            var nxt = (TelemetrySession.resolveBoundedProp("powerSubCount", 3, 0, 3) + 1) % 4;
            saved = writeProp("powerSubCount", nxt);
            if (saved) {
                item.setSubLabel(VeloGlanceSettingsMenu.formatCountLabel(nxt));
                if (_menu != null) { (_menu as VeloGlanceSettingsMenu).syncTailAfter(:powerSubCount, 2); }
            }
        } else if (id == :bottomSlotCount) {
            var nxt = (TelemetrySession.resolveBoundedProp("bottomSlotCount", 3, 0, 3) + 1) % 4;
            saved = writeProp("bottomSlotCount", nxt);
            if (saved) {
                item.setSubLabel(VeloGlanceSettingsMenu.formatCountLabel(nxt));
                if (_menu != null) { (_menu as VeloGlanceSettingsMenu).syncTailAfter(:bottomSlotCount, 3); }
            }
        } else if (id == :sparklineMode) {
            var nxt = 1 - TelemetrySession.resolveBoundedProp("sparklineMode", 0, 0, 1);
            saved = writeProp("sparklineMode", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatSparklineLabel(nxt)); }
        } else if (id == :criticalPower) {
            var nxt = VeloGlanceSettingsMenu.nextCp(VeloGlanceSettingsMenu.readCpNorm());
            saved = writeProp("criticalPower", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatCpLabel(nxt)); }
        } else if (id == :wPrimeJoules) {
            var nxt = VeloGlanceSettingsMenu.nextWp(VeloGlanceSettingsMenu.readWpNorm());
            saved = writeProp("wPrimeJoules", nxt);
            if (saved) { item.setSubLabel(nxt.format("%d") + " J"); }
        } else if (cycleMetricSlot(item, id)) {
            return;
        }
        if (!saved) { item.setSubLabel(WatchUi.loadResource(Rez.Strings.SaveFailed) as String); }
        if (saved) {
            if (_view != null) { (_view as VeloGlanceView).reloadSettings(); }
            WatchUi.requestUpdate();
        }
    }

    (:extendedCode)
    function onWrap(key as WatchUi.Key) as Boolean {
        return true;
    }

    (:extendedCode)
    private function cycleMetricSlot(item as WatchUi.MenuItem, id as Object?) as Boolean {
        var key = "";
        var defId = MetricSlot.METRIC_NP;
        if (id == :rightSlot1)          { key = "rightSlot1";      defId = MetricSlot.METRIC_GRADE; }
        else if (id == :rightSlot2)     { key = "rightSlot2";      defId = MetricSlot.METRIC_GEAR; }
        else if (id == :rightSlot3)     { key = "rightSlot3";      defId = MetricSlot.METRIC_WIND_SPEED; }
        else if (id == :powerSubLeft)   { key = "powerSubLeft";    defId = MetricSlot.METRIC_NP; }
        else if (id == :powerSubMid)    { key = "powerSubMid";     defId = MetricSlot.METRIC_LP; }
        else if (id == :powerSubRight)  { key = "powerSubRight";   defId = MetricSlot.METRIC_WPRIME; }
        else if (id == :bottomSlotLeft) { key = "bottomSlotLeft";  defId = MetricSlot.METRIC_DIST; }
        else if (id == :bottomSlotMid)  { key = "bottomSlotMid";   defId = MetricSlot.METRIC_ASCENT; }
        else if (id == :bottomSlotRight){ key = "bottomSlotRight"; defId = MetricSlot.METRIC_ALTITUDE; }
        else { return false; }

        var cur = TelemetrySession.resolveMetricProp(key, defId);
        var onlyFav = VeloGlanceSettingsMenu.isQuickMetricsOnly();
        var mask = onlyFav ? VeloGlanceSettingsMenu.readFavoriteMask() : 0;
        var nxt = VeloGlanceSettingsMenu.nextMetricId(cur, onlyFav, mask);
        if (writeProp(key, nxt)) {
            item.setSubLabel(VeloGlanceSettingsMenu.formatMetricLabel(nxt));
            if (_view != null) { (_view as VeloGlanceView).reloadSettings(); }
            WatchUi.requestUpdate();
        } else { item.setSubLabel(WatchUi.loadResource(Rez.Strings.SaveFailed) as String); }
        return true;
    }

    (:extendedCode)
    function onBack() as Void {
        if (_view != null) { (_view as VeloGlanceView).setSettingsActive(false); }
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    (:extendedCode)
    private function writeProp(key as String, val as Properties.ValueType) as Boolean {
        try {
            if (!MetricSlot.ensureSchema(3)) { return false; }
            Properties.setValue(key, val);
            var stored = Properties.getValue(key);
            if (stored instanceof Boolean && val instanceof Boolean) { return stored == val; }
            return stored instanceof Number && val instanceof Number && stored == val; } catch (e) { return false; }
    }
}
