// [INPUT]: 依赖 Toybox.Activity/Application.Properties/Lang/UserProfile/WatchUi、PowerEngine、TelemetrySession 与 Rez.Strings
// [OUTPUT]: 导出 VeloGlanceSettingsMenu 与 VeloGlanceSettingsDelegate，提供 Edge 本机三语 Menu2 设置页（只读展示佳明原生 FTP 与功率区，支持离线调节功率窗口、副槽、可扩展第三栏位与 W' 参数）
// [POS]: connectiq/source 的机上设置界面模块，由 VeloGlanceApp.getSettingsView 按需实例化（不常驻 DataField 堆内存）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.UserProfile;
import Toybox.WatchUi;

// On-device native Menu2 settings screen supporting button-only (540/550) & touch (840/850/1040/1050/1060) Edge devices.
// Works both from Connect IQ Store builds and sideloaded .prg builds, and works even when opened outside an active ride.
class VeloGlanceSettingsMenu extends WatchUi.Menu2 {
    static const WIN_CHOICES = [1, 3, 10, 30];
    static const GRADE_SUB_CHOICES = [
        TelemetrySession.GRADE_SUB_WEDGE,
        TelemetrySession.GRADE_SUB_GEAR_GRAPHIC,
        TelemetrySession.GRADE_SUB_GEAR_NUMERIC
    ];
    static const SLOT3_CHOICES = [
        TelemetrySession.SLOT3_WPRIME,
        TelemetrySession.SLOT3_LR_BALANCE,
        TelemetrySession.SLOT3_GEAR,
        TelemetrySession.SLOT3_IF,
        TelemetrySession.SLOT3_TSS,
        TelemetrySession.SLOT3_MAX_POWER,
        TelemetrySession.SLOT3_CALORIES
    ];
    static const CP_CHOICES = [0, 180, 200, 220, 240, 260, 280, 300, 320, 350];
    static const WP_CHOICES = [10000, 12000, 15000, 18000, 20000, 22000, 25000, 30000];

    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.SettingsTitle) as String });

        var profileInfo = readNativeProfileStrings();
        // 1-2. Strictly read-only Garmin native FTP & custom power zones display
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.FtpTitle) as String,
            profileInfo[0],
            :roFtp,
            null
        ));
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerZonesTitle) as String,
            profileInfo[1],
            :roZones,
            null
        ));

        // 3. Grade Sub-Slot (Slope Graphic / Gear Graphic / Gear Numbers)
        var gradeSub = TelemetrySession.resolveGradeSubSlotProp();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.GradeSubSlotTitle) as String,
            formatGradeSubSlotLabel(gradeSub),
            :gradeSubSlot,
            null
        ));

        // 4. Primary Power Window (1s / 3s / 10s / 30s)
        var win = readNum("powerWindow", 3);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerModeTitle) as String,
            formatWindowLabel(win),
            :powerWindow,
            null
        ));

        // 4. Power Deck Sub-Metric (LP / 30s)
        var subSlot = readNum("powerSubSlot", 0);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerSubSlotTitle) as String,
            formatSubSlotLabel(subSlot),
            :powerSubSlot,
            null
        ));

        // 5. Extensible Power Deck 3rd Slot (W' Balance / Off / L/R Balance / future metrics)
        var thirdSlot = TelemetrySession.resolveThirdSlotProp();
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.PowerThirdSlotTitle) as String,
            formatThirdSlotLabel(thirdSlot),
            :powerThirdSlot,
            null
        ));

        // 6. Critical Power CP (0 = follow Garmin native FTP)
        var cp = readNum("criticalPower", 0);
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CpTitle) as String,
            formatCpLabel(cp),
            :criticalPower,
            null
        ));

        // 7. W' Capacity (Joules)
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
        // Title already states "Garmin Power Zones (Auto)"; omit redundant "Garmin " prefix to prevent right-edge clipping on Menu2 sublabels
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
        if (win == 1) { return WatchUi.loadResource(Rez.Strings.PowerMode1s) as String; }
        if (win == 10) { return WatchUi.loadResource(Rez.Strings.PowerMode10s) as String; }
        if (win == 30) { return WatchUi.loadResource(Rez.Strings.PowerMode30s) as String; }
        return WatchUi.loadResource(Rez.Strings.PowerMode3s) as String;
    }

    static function formatSubSlotLabel(slot as Number) as String {
        return WatchUi.loadResource((slot == 1) ? Rez.Strings.PowerSubSlot30s : Rez.Strings.PowerSubSlotLp) as String;
    }

    static function formatGradeSubSlotLabel(slot as Number) as String {
        if (slot == TelemetrySession.GRADE_SUB_GEAR_GRAPHIC) {
            return WatchUi.loadResource(Rez.Strings.GradeSubSlotGearGraphic) as String;
        }
        if (slot == TelemetrySession.GRADE_SUB_GEAR_NUMERIC) {
            return WatchUi.loadResource(Rez.Strings.GradeSubSlotGearNumeric) as String;
        }
        return WatchUi.loadResource(Rez.Strings.GradeSubSlotWedge) as String;
    }

    static function formatThirdSlotLabel(slot as Number) as String {
        if (slot == TelemetrySession.SLOT3_LR_BALANCE) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotLr) as String;
        }
        if (slot == TelemetrySession.SLOT3_GEAR) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotGear) as String;
        }
        if (slot == TelemetrySession.SLOT3_IF) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotIf) as String;
        }
        if (slot == TelemetrySession.SLOT3_TSS) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotTss) as String;
        }
        if (slot == TelemetrySession.SLOT3_MAX_POWER) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotMax) as String;
        }
        if (slot == TelemetrySession.SLOT3_CALORIES) {
            return WatchUi.loadResource(Rez.Strings.PowerThirdSlotCal) as String;
        }
        return WatchUi.loadResource(Rez.Strings.PowerThirdSlotWPrime) as String;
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
        if (id == :roFtp || id == :roZones) {
            // Strictly read-only Garmin native profile display
            return;
        }
        if (id == :gradeSubSlot) {
            var cur = TelemetrySession.resolveGradeSubSlotProp();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.GRADE_SUB_CHOICES);
            writeProp("gradeSubSlot", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatGradeSubSlotLabel(nxt));
        } else if (id == :powerWindow) {
            var cur = VeloGlanceSettingsMenu.readNum("powerWindow", 3);
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.WIN_CHOICES);
            writeProp("powerWindow", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatWindowLabel(nxt));
        } else if (id == :powerSubSlot) {
            var cur = VeloGlanceSettingsMenu.readNum("powerSubSlot", 0);
            var nxt = (cur == 1) ? 0 : 1;
            writeProp("powerSubSlot", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatSubSlotLabel(nxt));
        } else if (id == :powerThirdSlot) {
            var cur = TelemetrySession.resolveThirdSlotProp();
            var nxt = VeloGlanceSettingsMenu.nextInCycle(cur, VeloGlanceSettingsMenu.SLOT3_CHOICES);
            writeProp("powerThirdSlot", nxt);
            item.setSubLabel(VeloGlanceSettingsMenu.formatThirdSlotLabel(nxt));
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
