// [INPUT]: 依赖 Toybox.Activity/Application.Properties/Lang/UserProfile/WatchUi、PowerEngine、TelemetrySession 与 Rez.Strings
// [OUTPUT]: 导出 VeloGlanceSettingsMenu 与 VeloGlanceSettingsDelegate，提供与手机 Connect IQ 设置 1:1 完全一致的 13 项机上三语 Menu2 界面
// [POS]: connectiq/source 的机上设置界面模块，由 VeloGlanceApp.getSettingsView 按需实例化（不常驻 DataField 堆内存）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.UserProfile;
import Toybox.WatchUi;

// On-device native Menu2 settings screen kept 1:1 identical in order, titles & option labels with settings.xml.
class VeloGlanceSettingsMenu extends WatchUi.Menu2 {
    static const WIN_CHOICES = [3, 1, 10, 30];
    static const SPEED_LEFT_CHOICES = [
        TelemetrySession.SPEED_LEFT_LP,
        TelemetrySession.SPEED_LEFT_MAX
    ];
    static const GRADE_SUB_CHOICES = [
        TelemetrySession.GRADE_SUB_WEDGE,
        TelemetrySession.GRADE_SUB_GEAR,
        TelemetrySession.GRADE_SUB_WIND_LEVEL,
        TelemetrySession.GRADE_SUB_WIND_SPEED
    ];
    static const SPARK_CHOICES = [
        TelemetrySession.SPARK_HR,
        TelemetrySession.SPARK_POWER
    ];
    static const PSUB_CHOICES = [
        TelemetrySession.PSUB_NP,
        TelemetrySession.PSUB_AP,
        TelemetrySession.PSUB_LP,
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
    static const CP_CHOICES = [0, 180, 200, 220, 240, 260, 280, 300, 320, 350];
    static const WP_CHOICES = [10000, 12000, 15000, 18000, 20000, 22000, 25000, 30000];

    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.SettingsTitle) as String });

        var profileInfo = readNativeProfileStrings();
        // 1-2. Strictly read-only Garmin native FTP & custom power zones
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

        // 3. Primary Power Window (3s / 1s / 10s / 30s)
        var win = TelemetrySession.resolvePowerWindowProp();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerModeTitle) as String,
            formatWindowLabel(win),
            :powerWindow,
            null
        ));

        // 4. Speed Sub-Row Left (LP / MAX)
        var spdLeft = TelemetrySession.resolveBoundedProp("speedSubLeft", TelemetrySession.SPEED_LEFT_LP, 0, 1);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SpeedSubLeftTitle) as String,
            formatSpeedLeftLabel(spdLeft),
            :speedSubLeft,
            null
        ));

        // 5. Grade Sub-Slot (Slope Graphic / Gear Graphic+2-9 / Temp+Wind Level / Temp+Wind Speed)
        var gradeSub = TelemetrySession.resolveBoundedProp("gradeSubSlot", TelemetrySession.GRADE_SUB_WEDGE, 0, 3);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.GradeSubSlotTitle) as String,
            formatGradeSubSlotLabel(gradeSub),
            :gradeSubSlot,
            null
        ));

        // 6-8. Power Sub-Row Left / Mid / Right (unified 11-option pool)
        var pLeft = TelemetrySession.resolveBoundedProp("powerSubLeft", TelemetrySession.PSUB_NP, 0, 10);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubLeftTitle) as String,
            formatPowerSubLabel(pLeft),
            :powerSubLeft,
            null
        ));
        var pMid = TelemetrySession.resolveBoundedProp("powerSubMid", TelemetrySession.PSUB_LP, 0, 10);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubMidTitle) as String,
            formatPowerSubLabel(pMid),
            :powerSubMid,
            null
        ));
        var pRight = TelemetrySession.resolveBoundedProp("powerSubRight", TelemetrySession.PSUB_WPRIME, 0, 10);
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

        // 11. Critical Power CP (0 = follow Garmin native FTP)
        var cp = readNum("criticalPower", 0);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CpTitle) as String,
            formatCpLabel(cp),
            :criticalPower,
            null
        ));

        // 12. W' Capacity (Joules)
        var wj = readNum("wPrimeJoules", 20000);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.WPrimeTitle) as String,
            wj.format("%d") + " J",
            :wPrimeJoules,
            null
        ));
    }

    static function readNativeProfileStrings() as Array<String> {
        var ftp = 250;
        var isNativeFtp = false;
        if (UserProfile has :getFunctionalThresholdPower) {
            try {
                var rawFtp = UserProfile.getFunctionalThresholdPower(Activity.SPORT_CYCLING);
                if (rawFtp != null && (rawFtp as Number) >= 50 && (rawFtp as Number) <= 600) {
                    ftp = rawFtp as Number;
                    isNativeFtp = true;
                }
            } catch (e) {}
        }
        var ftpStr = ftp.format("%d") + (isNativeFtp ? " W (Garmin)" : " W (Default)");

        var pe = new PowerEngine(ftp, 3);
        var rawZones = null as Array<Number>?;
        if (UserProfile has :getPowerZones) {
            try {
                rawZones = UserProfile.getPowerZones(Activity.SPORT_CYCLING);
            } catch (e) {
                rawZones = null;
            }
        }
        var isNativeZones = pe.setCustomPowerZones(rawZones);
        var zoneStr = isNativeZones ? pe.zoneSummaryStr : ("Auto " + pe.zoneSummaryStr);
        return [ftpStr, zoneStr] as Array<String>;
    }

    static function readNum(key as String, fallback as Number) as Number {
        try {
            return TelemetrySession.coerceNumberProp(Properties.getValue(key), fallback);
        } catch (e) {}
        return fallback;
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

    static function formatWindowLabel(win as Number) as String {
        if (win == 1)  { return WatchUi.loadResource(Rez.Strings.PowerMode1s) as String; }
        if (win == 10) { return WatchUi.loadResource(Rez.Strings.PowerMode10s) as String; }
        if (win == 30) { return WatchUi.loadResource(Rez.Strings.PowerMode30s) as String; }
        return WatchUi.loadResource(Rez.Strings.PowerMode3s) as String;
    }

    static function formatSpeedLeftLabel(slot as Number) as String {
        return WatchUi.loadResource((slot == TelemetrySession.SPEED_LEFT_MAX) ? Rez.Strings.SpeedSubMax : Rez.Strings.SpeedSubLp) as String;
    }

    static function formatGradeSubSlotLabel(slot as Number) as String {
        if (slot == TelemetrySession.GRADE_SUB_GEAR) {
            return WatchUi.loadResource(Rez.Strings.GradeSubSlotGear) as String;
        }
        if (slot == TelemetrySession.GRADE_SUB_WIND_LEVEL) {
            return WatchUi.loadResource(Rez.Strings.GradeSubSlotWindLevel) as String;
        }
        if (slot == TelemetrySession.GRADE_SUB_WIND_SPEED) {
            return WatchUi.loadResource(Rez.Strings.GradeSubSlotWindSpeed) as String;
        }
        return WatchUi.loadResource(Rez.Strings.GradeSubSlotWedge) as String;
    }

    static function formatSparklineLabel(mode as Number) as String {
        return WatchUi.loadResource((mode == TelemetrySession.SPARK_POWER) ? Rez.Strings.SparkPower : Rez.Strings.SparkHr) as String;
    }

    static function formatPowerSubLabel(mode as Number) as String {
        if (mode == TelemetrySession.PSUB_AP)     { return WatchUi.loadResource(Rez.Strings.PSubAp) as String; }
        if (mode == TelemetrySession.PSUB_LP)     { return WatchUi.loadResource(Rez.Strings.PSubLp) as String; }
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
        if (id == :detectedFtp || id == :detectedPowerZones) {
            return;
        }
        if (id == :powerWindow) {
            var cur = TelemetrySession.resolvePowerWindowProp();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.WIN_CHOICES);
            writeProp("powerWindow", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatWindowLabel(nxt));
        } else if (id == :speedSubLeft) {
            var cur = TelemetrySession.resolveBoundedProp("speedSubLeft", 0, 0, 1);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.SPEED_LEFT_CHOICES);
            writeProp("speedSubLeft", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatSpeedLeftLabel(nxt));
        } else if (id == :gradeSubSlot) {
            var cur = TelemetrySession.resolveBoundedProp("gradeSubSlot", 0, 0, 3);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.GRADE_SUB_CHOICES);
            writeProp("gradeSubSlot", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatGradeSubSlotLabel(nxt));
        } else if (id == :powerSubLeft) {
            cyclePowerSub(item, "powerSubLeft", TelemetrySession.PSUB_NP);
        } else if (id == :powerSubMid) {
            cyclePowerSub(item, "powerSubMid", TelemetrySession.PSUB_LP);
        } else if (id == :powerSubRight) {
            cyclePowerSub(item, "powerSubRight", TelemetrySession.PSUB_WPRIME);
        } else if (id == :sparklineMode) {
            var cur = TelemetrySession.resolveBoundedProp("sparklineMode", 0, 0, 1);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.SPARK_CHOICES);
            writeProp("sparklineMode", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatSparklineLabel(nxt));
        } else if (id == :bottomMid) {
            cycleBottomSlot(item, "bottomMid", TelemetrySession.BOT_ASCENT);
        } else if (id == :bottomRight) {
            cycleBottomSlot(item, "bottomRight", TelemetrySession.BOT_ALTITUDE);
        } else if (id == :criticalPower) {
            var cur = VeloGlanceSettingsMenu.readNum("criticalPower", 0);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.CP_CHOICES);
            writeProp("criticalPower", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatCpLabel(nxt));
        } else if (id == :wPrimeJoules) {
            var cur = VeloGlanceSettingsMenu.readNum("wPrimeJoules", 20000);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.WP_CHOICES);
            writeProp("wPrimeJoules", nxt);
            item.setSubLabel(nxt.format("%d") + " J");
        }
        if (_view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
    }

    private function cyclePowerSub(item as WatchUi.MenuItem, key as String, defVal as Number) as Void {
        var cur = TelemetrySession.resolveBoundedProp(key, defVal, 0, 10);
        var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.PSUB_CHOICES);
        writeProp(key, nxt);
        item.setSubLabel(VeloGlanceSettingsMenu.formatPowerSubLabel(nxt));
    }

    private function cycleBottomSlot(item as WatchUi.MenuItem, key as String, defVal as Number) as Void {
        var cur = TelemetrySession.resolveBoundedProp(key, defVal, 0, 5);
        var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.BOT_CHOICES);
        writeProp(key, nxt);
        item.setSubLabel(VeloGlanceSettingsMenu.formatBottomSlotLabel(nxt));
    }

    function onBack() as Void {
        if (_view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    private function writeProp(key as String, val as Properties.ValueType) as Void {
        try {
            Properties.setValue(key, val);
        } catch (e) {}
    }
}
