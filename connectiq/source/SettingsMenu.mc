// [INPUT]: 依赖 Toybox.Application.Properties/Lang/WatchUi、PowerEngine、TelemetrySession、VeloGlanceView 与 Rez.Strings
// [OUTPUT]: 导出 VeloGlanceSettingsMenu 与 VeloGlanceSettingsDelegate，提供与手机 Connect IQ 设置 1:1 完全一致的 16 项机上三语 Menu2 界面
// [POS]: connectiq/source 的机上设置界面模块，由 VeloGlanceApp.getSettingsView 按需实例化（不常驻 DataField 堆内存）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.WatchUi;

// On-device native Menu2 settings screen kept 1:1 identical in order, titles & option labels with settings.xml.
class VeloGlanceSettingsMenu extends WatchUi.Menu2 {
    static const TOP_TIME_CHOICES = [
        TelemetrySession.TOP_TIME_LAP_RIDE,
        TelemetrySession.TOP_TIME_RIDE_ELAPSED
    ];
    static const WIN_CHOICES = [3, 1, 10, 30];
    static const SPEED_LEFT_CHOICES = [
        TelemetrySession.SPEED_LEFT_LP,
        TelemetrySession.SPEED_LEFT_MAX,
        TelemetrySession.SPEED_LEFT_WORKOUT
    ];
    static const RIGHT_SLOT_CHOICES = [
        TelemetrySession.RIGHT_SLOT_GRADE_NUM,
        TelemetrySession.RIGHT_SLOT_WEDGE,
        TelemetrySession.RIGHT_SLOT_GEAR,
        TelemetrySession.RIGHT_SLOT_WKG,
        TelemetrySession.RIGHT_SLOT_PCT_FTP,
        TelemetrySession.RIGHT_SLOT_WIND_LEVEL,
        TelemetrySession.RIGHT_SLOT_WIND_SPEED,
        TelemetrySession.RIGHT_SLOT_OFF
    ];
    static const SPARK_CHOICES = [
        TelemetrySession.SPARK_HR,
        TelemetrySession.SPARK_POWER
    ];
    static const PSUB_CHOICES = [
        TelemetrySession.PSUB_NP,
        TelemetrySession.PSUB_AP,
        TelemetrySession.PSUB_LP,
        TelemetrySession.PSUB_WKG,
        TelemetrySession.PSUB_WPRIME,
        TelemetrySession.PSUB_30S,
        TelemetrySession.PSUB_MAX,
        TelemetrySession.PSUB_LR,
        TelemetrySession.PSUB_GEAR,
        TelemetrySession.PSUB_IF,
        TelemetrySession.PSUB_TSS,
        TelemetrySession.PSUB_CAL
    ];
    static const BOT_CHOICES = [
        TelemetrySession.BOT_ASCENT,
        TelemetrySession.BOT_ALTITUDE,
        TelemetrySession.BOT_LAP_ASCENT,
        TelemetrySession.BOT_DESCENT,
        TelemetrySession.BOT_VAM,
        TelemetrySession.BOT_DEST
    ];
    static const CP_CHOICES = [0, 50, 75, 100, 120, 140, 160, 180, 200, 220, 240, 260, 280, 300, 320, 340, 360, 380, 400, 450, 500, 550, 600];
    static const WP_CHOICES = [1000, 2500, 5000, 7500, 10000, 12500, 15000, 17500, 20000, 22500, 25000, 30000, 35000, 40000, 45000, 50000];

    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.SettingsTitle) as String });

        var profileInfo = readNativeProfileStrings();
        // 1-3. Strictly read-only Garmin native FTP, custom power zones & weight
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.FtpTitle) as String,
            profileInfo[0],
            :detectedFtp,
            null
        ));
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerZonesTitle) as String,
            profileInfo[1],
            :detectedPowerZones,
            null
        ));
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.WeightTitle) as String,
            profileInfo[2],
            :detectedWeight,
            null
        ));

        // 4. Top Bar Time Mode (Lap / Ride ↔ Ride / Total)
        var topMode = TelemetrySession.resolveBoundedProp("topTimeMode", TelemetrySession.TOP_TIME_LAP_RIDE, 0, 1);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.TopTimeTitle) as String,
            formatTopTimeLabel(topMode),
            :topTimeMode,
            null
        ));

        // 5. Primary Power Window (3s / 1s / 10s / 30s)
        var win = TelemetrySession.resolvePowerWindowProp();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerModeTitle) as String,
            formatWindowLabel(win),
            :powerWindow,
            null
        ));

        // 4. Speed Sub-Row (LP/AVG / MAX/AVG / Workout Timer/Power)
        var spdLeft = TelemetrySession.resolveBoundedProp("speedSubLeft", TelemetrySession.SPEED_LEFT_LP, 0, 2);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SpeedSubLeftTitle) as String,
            formatSpeedLeftLabel(spdLeft),
            :speedSubLeft,
            null
        ));

        // 7-8. Upper-Right Dual Slots (Top / Bottom — unified 8-option pool)
        var rTop = TelemetrySession.resolveBoundedProp("rightSlotTop", TelemetrySession.RIGHT_SLOT_GRADE_NUM, 0, 7);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.RightSlotTopTitle) as String,
            formatRightSlotLabel(rTop),
            :rightSlotTop,
            null
        ));
        var rBot = TelemetrySession.resolveBoundedProp("gradeSubSlot", TelemetrySession.RIGHT_SLOT_WEDGE, 0, 7);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.RightSlotBotTitle) as String,
            formatRightSlotLabel(rBot),
            :gradeSubSlot,
            null
        ));

        // 8-10. Power Sub-Row Left / Mid / Right (unified 12-option pool)
        var pLeft = TelemetrySession.resolveBoundedProp("powerSubLeft", TelemetrySession.PSUB_NP, 0, 11);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubLeftTitle) as String,
            formatPowerSubLabel(pLeft),
            :powerSubLeft,
            null
        ));
        var pMid = TelemetrySession.resolveBoundedProp("powerSubMid", TelemetrySession.PSUB_LP, 0, 11);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubMidTitle) as String,
            formatPowerSubLabel(pMid),
            :powerSubMid,
            null
        ));
        var pRight = TelemetrySession.resolveBoundedProp("powerSubRight", TelemetrySession.PSUB_WPRIME, 0, 11);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubRightTitle) as String,
            formatPowerSubLabel(pRight),
            :powerSubRight,
            null
        ));

        // 9. Divider Sparkline (HR Sparkline / Zwift P2 Power Micro-Bars)
        var spark = TelemetrySession.resolveBoundedProp("sparklineMode", TelemetrySession.SPARK_HR, 0, 1);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SparklineTitle) as String,
            formatSparklineLabel(spark),
            :sparklineMode,
            null
        ));

        // 10-11. Bottom Bar Mid / Right (unified 6-option pool)
        var bMid = TelemetrySession.resolveBoundedProp("bottomMid", TelemetrySession.BOT_ASCENT, 0, 5);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.BottomMidTitle) as String,
            formatBottomSlotLabel(bMid),
            :bottomMid,
            null
        ));
        var bRight = TelemetrySession.resolveBoundedProp("bottomRight", TelemetrySession.BOT_ALTITUDE, 0, 5);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.BottomRightTitle) as String,
            formatBottomSlotLabel(bRight),
            :bottomRight,
            null
        ));

        // 12. Critical Power CP (0 = follow Garmin native FTP; normalized to match live session)
        var cp = readCpNorm();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CpTitle) as String,
            formatCpLabel(cp),
            :criticalPower,
            null
        ));

        // 13. W' Capacity (Joules; normalized to match live session)
        var wj = readWpNorm();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.WPrimeTitle) as String,
            wj.format("%d") + " J",
            :wPrimeJoules,
            null
        ));
    }

    static function readNativeProfileStrings() as Array<String> {
        var profile = TelemetrySession.readNativeFtpAndZones();
        var ftp = profile[0] as Number;
        var isNativeFtp = profile[1] as Boolean;
        var rawZones = profile[2] as Array<Number>?;
        var garminTag = WatchUi.loadResource(Rez.Strings.SourceGarmin) as String;
        var defTag = WatchUi.loadResource(Rez.Strings.SourceDefault) as String;
        var autoTag = WatchUi.loadResource(Rez.Strings.SourceAuto) as String;
        var unsetTag = WatchUi.loadResource(Rez.Strings.SourceUnset) as String;
        var ftpStr = TelemetrySession.formatNativeFtpStr(ftp, isNativeFtp, garminTag, defTag);

        // Static zero-allocation summary synced back to Mobile Properties for 1:1 parity
        var zRes = PowerEngine.summarizeZones(ftp, rawZones);
        var isNativeZones = zRes[0] as Boolean;
        var zoneStr = TelemetrySession.formatNativeZonesStr(zRes[1] as String, isNativeZones, garminTag, autoTag);
        var weightStr = TelemetrySession.formatNativeWeightStr(TelemetrySession.readNativeWeightKg(), garminTag, unsetTag);
        TelemetrySession.syncReadOnlyProp("detectedFtp", ftpStr);
        TelemetrySession.syncReadOnlyProp("detectedPowerZones", zoneStr);
        TelemetrySession.syncReadOnlyProp("detectedWeight", weightStr);
        return [ftpStr, zoneStr, weightStr] as Array<String>;
    }

    static function readCpNorm() as Number {
        try { return TelemetrySession.normalizeCpProp(Properties.getValue("criticalPower")); } catch (e) {}
        return 0;
    }

    static function readWpNorm() as Number {
        try { return TelemetrySession.normalizeWPrimeProp(Properties.getValue("wPrimeJoules")); } catch (e) {}
        return 20000;
    }

    static function nextInCycle(cur as Number, choices as Array<Number>) as Number {
        for (var i = 0; i < choices.size(); i += 1) {
            if (choices[i] == cur) {
                return choices[(i + 1) % choices.size()];
            }
        }
        for (var j = 0; j < choices.size(); j += 1) {
            if (choices[j] > cur) {
                return choices[j];
            }
        }
        return choices[0];
    }

    static function formatTopTimeLabel(mode as Number) as String {
        return WatchUi.loadResource(
            (mode == TelemetrySession.TOP_TIME_RIDE_ELAPSED) ? Rez.Strings.TopTimeRideElapsed : Rez.Strings.TopTimeLapRide
        ) as String;
    }

    static function formatWindowLabel(win as Number) as String {
        if (win == 1)  { return WatchUi.loadResource(Rez.Strings.PowerMode1s) as String; }
        if (win == 10) { return WatchUi.loadResource(Rez.Strings.PowerMode10s) as String; }
        if (win == 30) { return WatchUi.loadResource(Rez.Strings.PowerMode30s) as String; }
        return WatchUi.loadResource(Rez.Strings.PowerMode3s) as String;
    }

    static function formatSpeedLeftLabel(slot as Number) as String {
        if (slot == TelemetrySession.SPEED_LEFT_MAX) {
            return WatchUi.loadResource(Rez.Strings.SpeedSubMax) as String;
        }
        if (slot == TelemetrySession.SPEED_LEFT_WORKOUT) {
            return WatchUi.loadResource(Rez.Strings.SpeedSubWorkout) as String;
        }
        return WatchUi.loadResource(Rez.Strings.SpeedSubLp) as String;
    }

    static function formatRightSlotLabel(slot as Number) as String {
        if (slot == TelemetrySession.RIGHT_SLOT_GRADE_NUM) {
            return WatchUi.loadResource(Rez.Strings.RightSlotGradeNum) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_GEAR) {
            return WatchUi.loadResource(Rez.Strings.RightSlotGear) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_WKG) {
            return WatchUi.loadResource(Rez.Strings.RightSlotWkg) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_PCT_FTP) {
            return WatchUi.loadResource(Rez.Strings.RightSlotPctFtp) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_WIND_LEVEL) {
            return WatchUi.loadResource(Rez.Strings.RightSlotWindLevel) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_WIND_SPEED) {
            return WatchUi.loadResource(Rez.Strings.RightSlotWindSpeed) as String;
        }
        if (slot == TelemetrySession.RIGHT_SLOT_OFF) {
            return WatchUi.loadResource(Rez.Strings.RightSlotOff) as String;
        }
        return WatchUi.loadResource(Rez.Strings.RightSlotWedge) as String;
    }

    static function formatSparklineLabel(mode as Number) as String {
        return WatchUi.loadResource((mode == TelemetrySession.SPARK_POWER) ? Rez.Strings.SparkPower : Rez.Strings.SparkHr) as String;
    }

    static function formatPowerSubLabel(mode as Number) as String {
        if (mode == TelemetrySession.PSUB_AP)     { return WatchUi.loadResource(Rez.Strings.PSubAp) as String; }
        if (mode == TelemetrySession.PSUB_LP)     { return WatchUi.loadResource(Rez.Strings.PSubLp) as String; }
        if (mode == TelemetrySession.PSUB_WKG)    { return WatchUi.loadResource(Rez.Strings.PSubWkg) as String; }
        if (mode == TelemetrySession.PSUB_WPRIME) { return WatchUi.loadResource(Rez.Strings.PSubWPrime) as String; }
        if (mode == TelemetrySession.PSUB_30S)    { return WatchUi.loadResource(Rez.Strings.PSub30s) as String; }
        if (mode == TelemetrySession.PSUB_MAX)    { return WatchUi.loadResource(Rez.Strings.PSubMax) as String; }
        if (mode == TelemetrySession.PSUB_LR)     { return WatchUi.loadResource(Rez.Strings.PSubLr) as String; }
        if (mode == TelemetrySession.PSUB_GEAR)   { return WatchUi.loadResource(Rez.Strings.PSubGear) as String; }
        if (mode == TelemetrySession.PSUB_IF)     { return WatchUi.loadResource(Rez.Strings.PSubIf) as String; }
        if (mode == TelemetrySession.PSUB_TSS)    { return WatchUi.loadResource(Rez.Strings.PSubTss) as String; }
        if (mode == TelemetrySession.PSUB_CAL)    { return WatchUi.loadResource(Rez.Strings.PSubCal) as String; }
        return WatchUi.loadResource(Rez.Strings.PSubNp) as String;
    }

    static function formatBottomSlotLabel(mode as Number) as String {
        if (mode == TelemetrySession.BOT_ALTITUDE)   { return WatchUi.loadResource(Rez.Strings.BotAltitude) as String; }
        if (mode == TelemetrySession.BOT_LAP_ASCENT) { return WatchUi.loadResource(Rez.Strings.BotLapAscent) as String; }
        if (mode == TelemetrySession.BOT_DESCENT)    { return WatchUi.loadResource(Rez.Strings.BotDescent) as String; }
        if (mode == TelemetrySession.BOT_VAM)        { return WatchUi.loadResource(Rez.Strings.BotVam) as String; }
        if (mode == TelemetrySession.BOT_DEST)       { return WatchUi.loadResource(Rez.Strings.BotDest) as String; }
        return WatchUi.loadResource(Rez.Strings.BotAscent) as String;
    }

    static function formatCpLabel(cp as Number) as String {
        if (cp <= 0) {
            return WatchUi.loadResource(Rez.Strings.CpAutoLabel) as String;
        }
        return cp.format("%d") + " W";
    }
}

class VeloGlanceSettingsDelegate extends WatchUi.Menu2InputDelegate {
    private var _view as VeloGlanceView?;

    function initialize(view as VeloGlanceView?) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :detectedFtp || id == :detectedPowerZones || id == :detectedWeight) {
            return;
        }
        var saved = false;
        if (id == :topTimeMode) {
            var cur = TelemetrySession.resolveBoundedProp("topTimeMode", 0, 0, 1);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.TOP_TIME_CHOICES);
            saved = writeProp("topTimeMode", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatTopTimeLabel(nxt)); }
        } else if (id == :powerWindow) {
            var cur = TelemetrySession.resolvePowerWindowProp();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.WIN_CHOICES);
            saved = writeProp("powerWindow", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatWindowLabel(nxt)); }
        } else if (id == :speedSubLeft) {
            var cur = TelemetrySession.resolveBoundedProp("speedSubLeft", 0, 0, 2);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.SPEED_LEFT_CHOICES);
            saved = writeProp("speedSubLeft", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatSpeedLeftLabel(nxt)); }
        } else if (id == :rightSlotTop) {
            saved = cycleRightSlot(item, "rightSlotTop", TelemetrySession.RIGHT_SLOT_GRADE_NUM);
        } else if (id == :gradeSubSlot) {
            saved = cycleRightSlot(item, "gradeSubSlot", TelemetrySession.RIGHT_SLOT_WEDGE);
        } else if (id == :powerSubLeft) {
            saved = cyclePowerSub(item, "powerSubLeft", TelemetrySession.PSUB_NP);
        } else if (id == :powerSubMid) {
            saved = cyclePowerSub(item, "powerSubMid", TelemetrySession.PSUB_LP);
        } else if (id == :powerSubRight) {
            saved = cyclePowerSub(item, "powerSubRight", TelemetrySession.PSUB_WPRIME);
        } else if (id == :sparklineMode) {
            var cur = TelemetrySession.resolveBoundedProp("sparklineMode", 0, 0, 1);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.SPARK_CHOICES);
            saved = writeProp("sparklineMode", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatSparklineLabel(nxt)); }
        } else if (id == :bottomMid) {
            saved = cycleBottomSlot(item, "bottomMid", TelemetrySession.BOT_ASCENT);
        } else if (id == :bottomRight) {
            saved = cycleBottomSlot(item, "bottomRight", TelemetrySession.BOT_ALTITUDE);
        } else if (id == :criticalPower) {
            var cur = VeloGlanceSettingsMenu.readCpNorm();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.CP_CHOICES);
            saved = writeProp("criticalPower", nxt);
            if (saved) { item.setSubLabel(VeloGlanceSettingsMenu.formatCpLabel(nxt)); }
        } else if (id == :wPrimeJoules) {
            var cur = VeloGlanceSettingsMenu.readWpNorm();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.WP_CHOICES);
            saved = writeProp("wPrimeJoules", nxt);
            if (saved) { item.setSubLabel(nxt.format("%d") + " J"); }
        }
        if (saved && _view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
    }

    private function cycleRightSlot(item as WatchUi.MenuItem, key as String, defVal as Number) as Boolean {
        var cur = TelemetrySession.resolveBoundedProp(key, defVal, 0, 7);
        var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.RIGHT_SLOT_CHOICES);
        if (writeProp(key, nxt)) {
            item.setSubLabel(VeloGlanceSettingsMenu.formatRightSlotLabel(nxt));
            return true;
        }
        return false;
    }

    private function cyclePowerSub(item as WatchUi.MenuItem, key as String, defVal as Number) as Boolean {
        var cur = TelemetrySession.resolveBoundedProp(key, defVal, 0, 11);
        var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.PSUB_CHOICES);
        if (writeProp(key, nxt)) {
            item.setSubLabel(VeloGlanceSettingsMenu.formatPowerSubLabel(nxt));
            return true;
        }
        return false;
    }

    private function cycleBottomSlot(item as WatchUi.MenuItem, key as String, defVal as Number) as Boolean {
        var cur = TelemetrySession.resolveBoundedProp(key, defVal, 0, 5);
        var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.BOT_CHOICES);
        if (writeProp(key, nxt)) {
            item.setSubLabel(VeloGlanceSettingsMenu.formatBottomSlotLabel(nxt));
            return true;
        }
        return false;
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    private function writeProp(key as String, val as Properties.ValueType) as Boolean {
        try {
            Properties.setValue(key, val);
            return true;
        } catch (e) {
            return false;
        }
    }
}
