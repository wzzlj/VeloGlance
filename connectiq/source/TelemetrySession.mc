// [INPUT]: 依赖 Toybox.Activity/AntPlus/Application.Properties/Application.Storage/Lang/Math/System/Time/UserProfile 与八大领域引擎
// [OUTPUT]: 导出 TelemetrySession 类，编排全量骑行指标、课程自动计圈、功体比、%FTP、三区 9 槽统一 22 项指标池（右上 1/2/3 栏、功率副行/底栏 0..3 栏）与无损升级迁移
// [POS]: 遥测领域唯一编排层，解耦 VeloGlanceView 与算法/传感器/存储细节，零 Graphics/WatchUi 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Activity;
import Toybox.AntPlus;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;

// TelemetrySession: Pure telemetry orchestrator owning the 7 engines, HR zones, settings binding,
// lazy ANT+ dual-sided L/R balance polling, spike-filtered ride average speed fallback, and Storage checkpointing.
class TelemetrySession {
    // Top Time Bar options (0=Lap / Ride, 1=Ride / Elapsed)
    public static const TOP_TIME_LAP_RIDE = 0;
    public static const TOP_TIME_RIDE_ELAPSED = 1;

    // Speed Sub-Row options (0=LP/AVG, 1=MAX/AVG, 2=Workout Timer/Power)
    public static const SPEED_LEFT_LP = 0; public static const SPEED_LEFT_MAX = 1; public static const SPEED_LEFT_WORKOUT = 2;

    // Divider Sparkline options (0=HR Sparkline, 1=Zwift P2 Power Micro-Bars)
    public static const SPARK_HR = 0;
    public static const SPARK_POWER = 1;
    private const CHECKPOINT_KEY = "vg_ckpt_v2";
    private const LEGACY_CKPT_KEY = "vg_ckpt_v1";
    private const CHECKPOINT_VER = 2;
    private const CHECKPOINT_INTERVAL_MS = 30000;
    public var settingsActive as Boolean = false;
    private const LAP_FLASH_THROTTLE_MS = 5000;
    private const ANT_RETRY_INTERVAL_MS = 30000;
    private const SETTINGS_SCHEMA_VER = 3;
    private const MAX_VALID_SPEED_MPS = 42.0;
    private const MAX_VALID_HR = 240;
    private const MAX_VALID_CADENCE = 240;
    private const MAX_VALID_POWER = 2500;
    private const MAX_VALID_CALORIES = 50000;
    private const MAX_VALID_DIST_M = 10000000.0;
    public var powerEngine as PowerEngine;
    public var wPrimeEngine as WPrimeEngine;
    public var lapEngine as LapEngine;
    public var gradeEngine as GradeEngine;
    public var powerBalanceEngine as PowerBalanceEngine;
    public var environmentEngine as EnvironmentEngine;
    public var trendEngine as TrendEngine;
    public var workoutTracker as WorkoutTracker;
    private var _bikePower as AntPlus.BikePower? = null;

    // Typed telemetry readouts consumed by VeloGlanceView / renderers
    public var speedKmh as Float? = null; public var avgSpeedKmh as Float? = null;
    public var lapAvgSpeedKmh as Float? = null; public var maxSpeedKmh as Float? = null;
    public var topTimeMode as Number = TOP_TIME_LAP_RIDE;
    public var speedSubLeft as Number = SPEED_LEFT_LP;
    public var rightLayout as Number = MetricSlot.RIGHT_LAYOUT_1;
    public var rightSlot1 as Number = MetricSlot.METRIC_GRADE; public var rightSlot2 as Number = MetricSlot.METRIC_GEAR;
    public var rightSlot3 as Number = MetricSlot.METRIC_WIND_SPEED;
    public var powerVal as Number? = null; public var power30s as Number? = null;
    public var powerZone as Number = 0; public var zoneSec as Array<Number> = [0, 0, 0, 0, 0, 0];
    public var powerWinLabel as String = "3s";
    public var powerSubCount as Number = 3; public var powerSubLeft as Number = MetricSlot.METRIC_NP;
    public var powerSubMid as Number = MetricSlot.METRIC_LP; public var powerSubRight as Number = MetricSlot.METRIC_WPRIME;
    public var sparklineMode as Number = SPARK_HR;
    public var bottomSlotCount as Number = 3; public var bottomSlotLeft as Number = MetricSlot.METRIC_DIST;
    public var bottomSlotMid as Number = MetricSlot.METRIC_ASCENT; public var bottomSlotRight as Number = MetricSlot.METRIC_ALTITUDE;
    public var npVal as Number? = null; public var npStale as Boolean = false;
    public var avgPowerVal as Number? = null; public var lapAvgPower as Number? = null;
    public var wkgVal as Float? = null; public var pctFtpVal as Number? = null;
    public var wPrimeEnabled as Boolean = false; public var wPrimePct as Number? = null; public var wPrimeLowAlert as Boolean = false;
    public var lrLeftPct as Number? = null; public var lrRightPct as Number? = null;
    public var frontGearIdx as Number? = null; public var frontGearMax as Number? = null;
    public var rearGearIdx as Number? = null; public var rearGearMax as Number? = null;
    public var intensityFactor as Float? = null; public var tssVal as Number? = null;
    public var maxPowerVal as Number? = null; public var caloriesVal as Number? = null;
    public var lapAscentM as Number? = null;
    public var vamMph as Number? = null; public var destDistKm as Float? = null;
    public var weatherTempC as Float? = null; public var windArrowDeg as Number? = null;
    public var windSpeedMps as Float? = null;
    public var windIsCalm as Boolean = false; public var windType as Number = EnvironmentEngine.WIND_CROSS;
    public var windIsRelative as Boolean = false;
    private var _maxPowerHighWater as Number = 0; private var _maxSpeedHighWaterMps as Float = 0.0;
    public var avgHrVal as Number? = null;
    public var hrVal as Number? = null; public var hrZone as Number = 0; public var cadenceVal as Number? = null;
    public var gradeVal as Float? = null; public var distanceKm as Float? = null;
    public var ascentM as Number? = null; public var altitudeM as Number? = null;
    public var timerSec as Number = 0; public var elapsedSec as Number = 0; public var lapTimeSec as Number = 0;
    public var isLap1 as Boolean = true; public var isRecording as Boolean = false;

    // Live Garmin native profile telemetry surfaced read-only in on-device & Connect IQ settings
    public var activeFtp as Number = 250; public var activeWeightKg as Float? = null;
    public var ftpIsNative as Boolean = false; public var powerZonesNative as Boolean = false;
    public var ftpDisplayStr as String = "250 W"; public var powerZonesDisplayStr as String = "";
    public var weightDisplayStr as String = "";
    private var _tagGarmin as String = "Garmin"; private var _tagDefault as String = "Default";
    private var _tagAuto as String = "Auto"; private var _tagUnset as String = "Unset";
    private var _sourceTagsSet as Boolean = false;
    private var _hrZones as Array<Number> = [95, 115, 134, 152, 171, 190];

    // Ride-level spike-filtered speed fallback & session lifecycle state
    private var _rideValidDistM as Double = 0.0d; private var _rideValidTimeMs as Double = 0.0d;
    private var _distanceFault as Boolean = false;
    private var _lastSpeedTimerMs as Number = -1; private var _maxSeenTimerMs as Number = -1;
    private var _lastRideDistM as Float? = null;
    private var _baselineReady as Boolean = false; private var _lapExplicitlyMarked as Boolean = false;
    private var _checkpointDirty as Boolean = false;
    private var _lastLapRestored as Boolean = false; private var _lastCheckpointMs as Number = -1;
    private var _hasLastLapFlushWall as Boolean = false; private var _lastLapFlushWallMs as Number = 0;
    private var _hasAntRetry as Boolean = false; private var _lastAntRetryMs as Number = 0;
    private var _lastStartSec as Number? = null; private var _lastTimerMs as Number = -1; private var _lastElapsedMs as Number? = null;

    function initialize() {
        powerEngine = new PowerEngine(250, 3); wPrimeEngine = new WPrimeEngine(250, 20000);
        lapEngine = new LapEngine(); gradeEngine = new GradeEngine();
        powerBalanceEngine = new PowerBalanceEngine(); environmentEngine = new EnvironmentEngine();
        trendEngine = new TrendEngine(); workoutTracker = new WorkoutTracker();
        migrateLegacySettingsOnce(); reloadSettings();
    }

    static function isValidSpeedMps(spd as Float?) as Boolean {
        if (spd == null) { return false; }
        var v = spd as Float;
        return (v == v) && (v >= 0.0) && (v <= 42.0);
    }

    static function isValidHrZones(z as Array<Number>?) as Boolean {
        if (z == null || z.size() < 6 || z[0] < 0 || z[1] <= 0 || z[5] >= 255) { return false; }
        // Strictly monotonic check allows Garmin Edge cycling minZ1==0 while blocking 0xFF (255) uninitialized MaxHR
        for (var i = 0; i < 5; i += 1) { if (z[i] >= z[i + 1]) { return false; } }
        return true;
    }

    // Matches Garmin UserProfile.getHeartRateZones() [minZ1, maxZ1, maxZ2, maxZ3, maxZ4, maxZ5] inclusive upper bounds
    static function resolveHrZoneFrom(hr as Number?, zones as Array<Number>) as Number {
        if (hr == null || (hr as Number) <= 0 || zones.size() < 6) { return 0; }
        var h = hr as Number;
        if (h <= zones[1]) { return 1; }
        if (h <= zones[2]) { return 2; }
        if (h <= zones[3]) { return 3; }
        if (h <= zones[4]) { return 4; }
        return 5;
    }
    (:extendedCode)
    function loadHrZones() as Void {
        if (UserProfile has :getHeartRateZones) {
            try {
                var sport = (UserProfile has :getCurrentSport) ? UserProfile.getCurrentSport() : UserProfile.HR_ZONE_SPORT_BIKING;
                var z = UserProfile.getHeartRateZones(sport);
                if (!isValidHrZones(z)) { z = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC); }
                if (isValidHrZones(z)) { _hrZones = z as Array<Number>; }
            } catch (e) {}
        }
    }

    function resolveHrZone(hr as Number?) as Number { return resolveHrZoneFrom(hr, _hrZones); }

    static function coerceNumberProp(raw as Object?, fallback as Number) as Number {
        if (raw instanceof Number) { return raw; }
        if (raw instanceof Long) { return raw.toNumber(); }
        if (raw instanceof Float) { return (raw == raw) ? Math.round(raw).toNumber() : fallback; }
        if (raw instanceof Double) { return (raw == raw) ? Math.round(raw).toNumber() : fallback; }
        if (raw instanceof String) {
            var parsed = raw.toNumber();
            if (parsed != null) { return parsed; }
        }
        return fallback;
    }

    static function sanitizeAscentM(rawAsc as Numeric?) as Number? {
        if (rawAsc == null) { return null; }
        var a = rawAsc.toFloat();
        if (a != a || a < 0.0 || a > 100000.0) { return null; }
        return Math.round(a).toNumber();
    }

    static function sanitizeAltitudeM(rawAlt as Float?) as Number? {
        if (rawAlt == null) { return null; }
        var a = rawAlt as Float;
        if (a != a || a < -500.0 || a > 10000.0) { return null; }
        return Math.round(a).toNumber();
    }

    // Reads Garmin native cycling FTP & custom power zones directly from UserProfile (CIQ 5.2.2+ / Edge 40/50/60).
    // Falls back gracefully to 250W / Coggan 7-zone on older firmware or unconfigured devices, and mirrors read-only
    // strings to Application.Properties so riders see their exact active FTP & zones in Connect IQ & on-device settings.
    static function formatNativeFtpStr(ftp as Number, isNative as Boolean, garminTag as String, defTag as String) as String {
        return ftp.format("%d") + " W (" + (isNative ? garminTag : defTag) + ")";
    }

    static function formatNativeZonesStr(summary as String, isNative as Boolean, garminTag as String, autoTag as String) as String {
        return (isNative ? garminTag : autoTag) + " " + summary;
    }

    static function formatNativeWeightStr(weightKg as Float?, garminTag as String, unsetTag as String) as String {
        if (weightKg == null) { return "-- (" + unsetTag + ")"; }
        return (weightKg as Float).format("%.1f") + " kg (" + garminTag + ")";
    }

    function setWeightUnsetTag(unsetTag as String) as Void {
        _tagUnset = unsetTag;
    }

    function setSourceTags(garminTag as String, defTag as String, autoTag as String) as Void {
        _tagGarmin = garminTag; _tagDefault = defTag; _tagAuto = autoTag;
        _sourceTagsSet = true;
        loadNativePowerProfile();
    }
    (:extendedCode)
    static function readNativeWeightKg() as Float? {
        if (!(UserProfile has :getProfile)) { return null; }
        try {
            var prof = UserProfile.getProfile();
            if (prof != null && (prof has :weight)) {
                return EnvironmentEngine.sanitizeWeightGrams(prof.weight);
            }
        } catch (e) {}
        return null;
    }
    (:extendedCode)
    static function readNativeFtpAndZones() as Array<Object?> {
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
        var rawZones = null as Array<Number>?;
        if (UserProfile has :getPowerZones) {
            try { rawZones = UserProfile.getPowerZones(Activity.SPORT_CYCLING); } catch (e) { rawZones = null; }
        }
        return [ftp, isNativeFtp, rawZones] as Array<Object?>;
    }
    (:extendedCode)
    function loadNativePowerProfile() as Void {
        var profile = readNativeFtpAndZones();
        activeFtp = profile[0] as Number;
        ftpIsNative = profile[1] as Boolean;
        activeWeightKg = readNativeWeightKg();
        powerEngine.setConfig(activeFtp, resolvePowerWindowProp());
        powerZonesNative = powerEngine.setCustomPowerZones(profile[2] as Array<Number>?);

        ftpDisplayStr = formatNativeFtpStr(activeFtp, ftpIsNative, _tagGarmin, _tagDefault);
        powerZonesDisplayStr = formatNativeZonesStr(powerEngine.zoneSummaryStr, powerZonesNative, _tagGarmin, _tagAuto);
        weightDisplayStr = formatNativeWeightStr(activeWeightKg, _tagGarmin, _tagUnset);
        if (_sourceTagsSet) {
            syncReadOnlyProp("detectedFtp", ftpDisplayStr);
            syncReadOnlyProp("detectedPowerZones", powerZonesDisplayStr);
            syncReadOnlyProp("detectedWeight", weightDisplayStr);
        }
    }
    (:extendedCode)
    static function syncReadOnlyProp(key as String, val as String) as Void {
        try {
            var cur = Properties.getValue(key);
            if (!(cur instanceof String) || !(cur as String).equals(val)) {
                Properties.setValue(key, val);
            }
        } catch (e) {}
    }
    (:extendedCode)
    static function resolvePowerWindowProp() as Number {
        var w = 3;
        try { w = coerceNumberProp(Properties.getValue("powerWindow"), 3); } catch (e) {}
        return (w == 1 || w == 10 || w == 30) ? w : 3;
    }
    (:extendedCode)
    static function resolveBoundedProp(key as String, fallback as Number, minVal as Number, maxVal as Number) as Number {
        var v = fallback;
        try { v = coerceNumberProp(Properties.getValue(key), fallback); } catch (e) {}
        return (v >= minVal && v <= maxVal) ? v : fallback;
    }
    (:extendedCode)
    static function resolveMetricProp(key as String, fallback as Number) as Number {
        var v = fallback;
        try { v = coerceNumberProp(Properties.getValue(key), fallback); } catch (e) {}
        if (v == 20) {
            try { Properties.setValue(key, MetricSlot.METRIC_WIND_SPEED); } catch (e) {}
        }
        return MetricSlot.normalizeMetricId(v, fallback);
    }

    // Active-slot-only sensor demand gate: hidden slots (due to layout/count reduction) never wake ANT+ or Weather
    function usesMetric(metricId as Number) as Boolean {
        if (rightSlot1 == metricId || (rightLayout >= 2 && rightSlot2 == metricId) || (rightLayout >= 3 && rightSlot3 == metricId)) { return true; }
        if ((powerSubCount >= 1 && powerSubLeft == metricId) || (powerSubCount >= 2 && powerSubMid == metricId) || (powerSubCount >= 3 && powerSubRight == metricId)) { return true; }
        if ((bottomSlotCount >= 1 && bottomSlotLeft == metricId) || (bottomSlotCount >= 2 && bottomSlotMid == metricId) || (bottomSlotCount >= 3 && bottomSlotRight == metricId)) { return true; }
        return false;
    }

    // One-time lossless migrations for Store upgrades (v2.5.0 powerSubSlot -> v2.8.3 unified 9-slot schema)
    (:extendedCode)
    function migrateLegacySettingsOnce() as Void {
        MetricSlot.ensureSchema(SETTINGS_SCHEMA_VER);
    }
    static function normalizeCpProp(raw as Object?) as Number {
        var cp = coerceNumberProp(raw, 0);
        return (cp >= 50 && cp <= 600) ? cp : 0;
    }

    static function normalizeWPrimeProp(raw as Object?) as Number {
        var wp = coerceNumberProp(raw, 20000);
        if (wp < 1000) { return 20000; }
        return (wp > 50000) ? 50000 : wp;
    }
    (:extendedCode)
    function reloadSettings() as Void {
        loadNativePowerProfile();
        var cp = 0;
        var wPrime = 20000;
        try { cp = normalizeCpProp(Properties.getValue("criticalPower")); } catch (e) {}
        try { wPrime = normalizeWPrimeProp(Properties.getValue("wPrimeJoules")); } catch (e) {}

        topTimeMode = resolveBoundedProp("topTimeMode", TOP_TIME_LAP_RIDE, TOP_TIME_LAP_RIDE, TOP_TIME_RIDE_ELAPSED);
        speedSubLeft = resolveBoundedProp("speedSubLeft", SPEED_LEFT_LP, SPEED_LEFT_LP, SPEED_LEFT_WORKOUT);
        rightLayout = resolveBoundedProp("rightLayout", MetricSlot.RIGHT_LAYOUT_1, MetricSlot.RIGHT_LAYOUT_1, MetricSlot.RIGHT_LAYOUT_3);
        rightSlot1 = resolveMetricProp("rightSlot1", MetricSlot.METRIC_GRADE);
        rightSlot2 = resolveMetricProp("rightSlot2", MetricSlot.METRIC_GEAR);
        rightSlot3 = resolveMetricProp("rightSlot3", MetricSlot.METRIC_WIND_SPEED);
        powerSubCount = resolveBoundedProp("powerSubCount", 3, 0, 3);
        powerSubLeft = resolveMetricProp("powerSubLeft", MetricSlot.METRIC_NP);
        powerSubMid = resolveMetricProp("powerSubMid", MetricSlot.METRIC_LP);
        powerSubRight = resolveMetricProp("powerSubRight", MetricSlot.METRIC_WPRIME);
        sparklineMode = resolveBoundedProp("sparklineMode", SPARK_HR, SPARK_HR, SPARK_POWER);
        bottomSlotCount = resolveBoundedProp("bottomSlotCount", 3, 0, 3);
        bottomSlotLeft = resolveMetricProp("bottomSlotLeft", MetricSlot.METRIC_DIST);
        bottomSlotMid = resolveMetricProp("bottomSlotMid", MetricSlot.METRIC_ASCENT);
        bottomSlotRight = resolveMetricProp("bottomSlotRight", MetricSlot.METRIC_ALTITUDE);

        // Decouple physiological W'bal lifecycle from display slot selection: keep tracking in background
        // (~10 float ops/sec, 0 allocs) so hiding or moving slots mid-ride never wipes W' reserve back to 100%.
        wPrimeEngine.setConfig((cp >= 50) ? cp : activeFtp, wPrime);

        // Lazy ANT+ BikePower lifecycle: allocate ONLY when any active slot uses L/R Balance
        if (usesMetric(MetricSlot.METRIC_LR)) {
            ensureBikePower(System.getTimer());
        } else {
            _bikePower = null;
            _hasAntRetry = false;
            powerBalanceEngine.reset();
        }

        loadHrZones();
        syncEngineOutputs();
    }

    private function ensureBikePower(nowMs as Number) as Void {
        if (_bikePower != null) { return; }
        if (_hasAntRetry) {
            var dt = nowMs - _lastAntRetryMs;
            if (dt >= 0 && dt < ANT_RETRY_INTERVAL_MS) { return; }
        }
        if (Toybox has :AntPlus) {
            try { _bikePower = new AntPlus.BikePower(null); _hasAntRetry = false; }
            catch (e) { _bikePower = null; _hasAntRetry = true; _lastAntRetryMs = nowMs; }
        }
    }

    private function pollPowerBalance(rawPower as Number?, nowMs as Number) as Void {
        if (!usesMetric(MetricSlot.METRIC_LR)) { return; }
        ensureBikePower(nowMs);
        if (_bikePower != null && rawPower != null && (rawPower as Number) > 0) {
            try {
                var st = (_bikePower as AntPlus.BikePower).getDeviceState();
                if (st != null && st.state == AntPlus.DEVICE_STATE_TRACKING) {
                    var bal = (_bikePower as AntPlus.BikePower).getPedalPowerBalance();
                    if (bal != null) { powerBalanceEngine.recordSample(bal.pedalPowerPercent, bal.rightPedalIndicator, nowMs); }
                }
            } catch (e) {}
        }
        powerBalanceEngine.update(nowMs);
    }

    function clearCheckpoint() as Void {
        _checkpointDirty = false; _lastCheckpointMs = -1;
        _hasLastLapFlushWall = false;
        try { Storage.deleteValue(CHECKPOINT_KEY); Storage.deleteValue(LEGACY_CKPT_KEY); } catch (e) {}
    }

    // Compact 27-element positional Array payload (~320 B vs 1,456 B Dictionary) cuts Flash serialization peak
    (:extendedCode)
    function saveCheckpoint(startSec as Number, timerMs as Number, elapsedMs as Number?) as Void {
        var np = powerEngine.exportNpState();
        var wp = wPrimeEngine.exportState();
        var lp = lapEngine.exportState();
        var wpElapsed = asNum(wp[2]);
        var savedElapsed = (elapsedMs != null && (elapsedMs as Number) >= 0)
            ? elapsedMs
            : ((wpElapsed != null && (wpElapsed as Number) >= 0) ? wpElapsed : null);
        var payload = [
            CHECKPOINT_VER, startSec, timerMs, savedElapsed,
            np[0], np[1], np[2], np[3], np[4],
            powerEngine.exportZoneSec(),
            wp[0], wp[1], wp[3], wp[4],
            lp[0], lp[1], lp[2], lp[3], lp[4], lp[5], lp[6], lp[7], lp[8], lp[9],
            workoutTracker.isActive, workoutTracker.stepHash, workoutTracker.exportStepStartMs()
        ];
        // Advance _lastCheckpointMs unconditionally so failed flash writes back off by CHECKPOINT_INTERVAL_MS
        _lastCheckpointMs = timerMs;
        try {
            Storage.setValue(CHECKPOINT_KEY, payload as Storage.ValueType);
            _checkpointDirty = false;
            Storage.deleteValue(LEGACY_CKPT_KEY);
        } catch (e) {}
    }
    (:extendedCode)
    function tryRestoreCheckpoint(startSec as Number, timerMs as Number, elapsedMs as Number?) as Boolean {
        _lastLapRestored = false;
        try {
            var raw = Storage.getValue(CHECKPOINT_KEY);
            if (!(raw instanceof Array) || (raw as Array).size() < 27) { return false; }
            var a = raw as Array<Object?>;
            if (asNum(a[0]) != CHECKPOINT_VER) { return false; }
            var savedStart = asNum(a[1]);
            var savedTimer = asNum(a[2]);
            if (savedStart == null || savedTimer == null || savedTimer < 0 || timerMs < 0 ||
                (savedStart as Number) != startSec || ((savedTimer as Number) - timerMs) > 10000) {
                return false;
            }
            var npOk = powerEngine.restoreNpState(asDbl(a[4]), asNum(a[5]), asNum(a[6]), asNum(a[7]), asNum(a[8]));
            var ztOk = powerEngine.restoreZoneSec(a[9]);
            var wpOk = wPrimeEngine.restoreState(asFlt(a[10]), asNum(a[11]), asFlt(a[12]), asBool(a[13]));
            if (wpOk) {
                var savedElapsed = asNum(a[3]);
                if (savedElapsed != null && (savedElapsed as Number) >= 0 && elapsedMs != null && (elapsedMs as Number) >= 0) {
                    var dTimer = timerMs - (savedTimer as Number);
                    if (dTimer < 0) { dTimer = 0; }
                    var offlinePauseMs = ((elapsedMs as Number) - (savedElapsed as Number)) - dTimer;
                    if (offlinePauseMs > 0) { wPrimeEngine.applyOfflineRecovery(offlinePauseMs); }
                }
            }
            var lapOk = false;
            if (!_lapExplicitlyMarked) {
                lapOk = lapEngine.restoreState(
                    asNum(a[14]), asFlt(a[15]), asNum(a[16]), asDbl(a[17]), asDbl(a[18]),
                    asBool(a[19]), asNum(a[20]), asDbl(a[21]), asDbl(a[22]), asBool(a[23])
                );
            }
            _lastLapRestored = lapOk;
            if (!npOk && !ztOk && !wpOk && !lapOk) { return false; }
            var anchor = asNum(a[26]);
            if (asBool(a[24]) != null && asNum(a[25]) != null && (anchor == null || (anchor >= 0 && anchor <= savedTimer))) {
                workoutTracker.restoreState(asBool(a[24]), asNum(a[25]), anchor);
            }
            _lastCheckpointMs = savedTimer as Number;
            syncEngineOutputs();
            return true;
        } catch (e) {
            return false;
        }
    }

    // Flush active session checkpoint using timestamps actually processed by models (never outrun model integration)
    (:extendedCode)
    function flushCheckpoint() as Void {
        if (!_baselineReady) { return; }
        var info = Activity.getActivityInfo();
        if (info != null) {
            if (info.timerTime != null && (info.timerTime as Number) == 0) { return; }
            var infoStart = (info.startTime != null) ? (info.startTime as Time.Moment).value() : null;
            if (infoStart != null && _lastStartSec != null && infoStart != (_lastStartSec as Number)) { return; }
        }
        if (_lastStartSec != null && _lastTimerMs > 0) { saveCheckpoint(_lastStartSec as Number, _lastTimerMs, _lastElapsedMs); }
    }
    (:extendedCode)
    function resetActivityState() as Void {
        powerEngine.resetAll(); wPrimeEngine.reset(); lapEngine.resetAll(); gradeEngine.reset();
        powerBalanceEngine.reset(); environmentEngine.reset(); trendEngine.reset(); workoutTracker.reset();
        clearCheckpoint();
        _rideValidDistM = 0.0d; _rideValidTimeMs = 0.0d;
        _distanceFault = false;
        _lastSpeedTimerMs = -1; _maxSeenTimerMs = -1; _lastRideDistM = null;
        _baselineReady = false; _lapExplicitlyMarked = false; _lastLapRestored = false;
        _hasLastLapFlushWall = false; _lastLapFlushWallMs = 0;
        _lastStartSec = null; _lastTimerMs = -1; _lastElapsedMs = null;
        speedKmh = null; avgSpeedKmh = null; maxSpeedKmh = null; hrVal = null; avgHrVal = null; hrZone = 0; cadenceVal = null;
        distanceKm = null; ascentM = null; altitudeM = null; destDistKm = null;
        timerSec = 0; elapsedSec = 0; isRecording = false;
        frontGearIdx = null; frontGearMax = null; rearGearIdx = null; rearGearMax = null;
        intensityFactor = null; tssVal = null; avgPowerVal = null; maxPowerVal = null; caloriesVal = null;
        _maxPowerHighWater = 0; _maxSpeedHighWaterMps = 0.0;
        syncEngineOutputs();
    }
    function onTimerStart() as Void { reloadSettings(); }

    private function resolveEffectiveLapTimerMs(tMs as Number?) as Number? {
        if (tMs != null && (tMs as Number) > 0) { return tMs; }
        return (_baselineReady && _lastTimerMs > 0) ? _lastTimerMs : null;
    }
    (:extendedCode)
    function onTimerLap() as Void {
        var info = Activity.getActivityInfo();
        var tMs = resolveEffectiveLapTimerMs((info != null) ? info.timerTime : null);
        if (tMs == null || !workoutTracker.onTimerLap(System.getTimer())) { return; }
        var startSec = (info != null && info.startTime != null) ? (info.startTime as Time.Moment).value() : _lastStartSec;
        triggerLapFromInfo(tMs, startSec, info);
    }
    (:extendedCode)
    function onWorkoutStarted() as Void {
        var info = Activity.getActivityInfo();
        var tMs = resolveEffectiveLapTimerMs((info != null) ? info.timerTime : null);
        if (!workoutTracker.onWorkoutStarted(tMs, System.getTimer(), powerEngine) || tMs == null) { return; }
        var startSec = (info != null && info.startTime != null) ? (info.startTime as Time.Moment).value() : _lastStartSec;
        triggerLapFromInfo(tMs, startSec, info);
    }
    (:extendedCode)
    function onWorkoutStepComplete() as Void {
        var info = Activity.getActivityInfo();
        var tMs = resolveEffectiveLapTimerMs((info != null) ? info.timerTime : null);
        if (tMs == null || !workoutTracker.onWorkoutStepComplete(System.getTimer())) { return; }
        var startSec = (info != null && info.startTime != null) ? (info.startTime as Time.Moment).value() : _lastStartSec;
        triggerLapFromInfo(tMs, startSec, info);
    }
    function onNextMultisportLeg() as Void { onTimerLap(); }
    (:extendedCode)
    function triggerLapFromInfo(t as Number?, start as Number?, info as Activity.Info?) as Void {
        if (start != null && _lastStartSec != null && start != _lastStartSec) { return; }
        if (info != null && t != null && t == info.timerTime && info.startTime != null) {
            lapEngine.setEventAnchor(info.elapsedDistance, sanitizeAscentM(info.totalAscent));
        }
        triggerLapAt(t, start, info != null ? info.elapsedTime : _lastElapsedMs);
    }

    function triggerLapAt(tMs as Number?, startSec as Number?, elMs as Number?) as Void {
        var effMs = resolveEffectiveLapTimerMs(tMs);
        if (effMs == null) { return; }
        var effTimer = effMs as Number;
        _lapExplicitlyMarked = true;
        if (!_baselineReady && startSec != null) {
            tryRestoreCheckpoint(startSec as Number, effTimer, elMs);
            _baselineReady = true;
        }
        lapEngine.markLapPending(effTimer);
        syncEngineOutputs();
        if (settingsActive) { _checkpointDirty = true; _lastCheckpointMs = -1; }
        if (!settingsActive && _baselineReady && startSec != null) {
            _lastStartSec = startSec; _lastTimerMs = effTimer; _lastElapsedMs = elMs;
            var wallMs = System.getTimer();
            if (!_hasLastLapFlushWall || !WorkoutTracker.withinWindow(wallMs, _lastLapFlushWallMs, LAP_FLASH_THROTTLE_MS)) {
                _hasLastLapFlushWall = true; _lastLapFlushWallMs = wallMs;
                saveCheckpoint(startSec as Number, effTimer, elMs);
            }
        }
    }
    function onTimerReset() as Void { resetActivityState(); }

    function compute(info as Activity.Info) as Void {
        var timerState = info.timerState;

        var timerMs = info.timerTime;
        var elapsedMs = info.elapsedTime;
        var isPaused = (timerState == Activity.TIMER_STATE_PAUSED) ||
                       (timerState == Activity.TIMER_STATE_STOPPED && timerMs != null && (timerMs as Number) > 0);
        var startSec = (info.startTime != null) ? (info.startTime as Time.Moment).value() : null;
        var cleanDistM = sanitizeDistM(info.elapsedDistance);
        var ascNum = sanitizeAscentM(info.totalAscent);

        // Detect new activity via startTime change even if onTimerReset() did not fire
        if (_lastStartSec != null && startSec != null && (_lastStartSec as Number) != (startSec as Number)) {
            if (timerMs == null || timerMs <= 0) { return; }
            resetActivityState();
        }
        isRecording = (timerState == Activity.TIMER_STATE_ON);
        if (_maxSeenTimerMs > 0 && (timerMs == null || timerMs <= 0 || _maxSeenTimerMs - timerMs > 10000)) {
            isRecording = false;
            return;
        }

        // Ignore minor <= 10s Auto Pause timer snap-backs & pre-hydration t==0 wake frames so NP/W'/Lap are never wiped mid-ride
        if (timerMs != null) {
            var t = timerMs as Number;
            if (t > _maxSeenTimerMs) { _maxSeenTimerMs = t; }
            _lastTimerMs = t;
        }
        if (startSec != null) { _lastStartSec = startSec; }
        if (elapsedMs != null) { _lastElapsedMs = elapsedMs; }
        timerSec = (timerMs != null) ? ((timerMs as Number) / 1000) : 0;
        var rawElSec = (elapsedMs != null && (elapsedMs as Number) > 0) ? ((elapsedMs as Number) / 1000) : 0;
        elapsedSec = (rawElSec > timerSec) ? rawElSec : timerSec;

        // Only latch _baselineReady once a real activity identity (startSec != null && timerMs > 0) arrives.
        // Prevents pre-hydration firmware frames (timerMs == 0 / startSec == null) on "Resume Later" from losing checkpoints!
        if (!_baselineReady && startSec != null && timerMs != null && (timerMs as Number) > 0) {
            var t0 = timerMs as Number;
            _baselineReady = true;
            tryRestoreCheckpoint(startSec as Number, t0, elapsedMs);
            if (!_lapExplicitlyMarked && !_lastLapRestored) {
                if (t0 > 5000) { lapEngine.seedFrom(t0, cleanDistM, ascNum); }
                else { lapEngine.resetAll(); }
            }
        }

        var nowMs = System.getTimer();
        var started = (timerMs != null && (timerMs as Number) > 0);
        if (started && workoutTracker.update(timerMs, nowMs, powerEngine)) {
            triggerLapFromInfo(timerMs, startSec, info);
        } else if (!started && speedSubLeft == SPEED_LEFT_WORKOUT) {
            workoutTracker.previewStep(powerEngine);
        }
        powerEngine.update(info.currentPower, timerMs, isRecording);
        wPrimeEngine.update(info.currentPower, timerMs, elapsedMs, isRecording, isPaused);
        gradeEngine.update(info.altitude, cleanDistM, info.currentSpeed, timerMs, isRecording);
        lapEngine.update(timerMs, cleanDistM, info.currentSpeed, info.averageSpeed, info.currentPower, info.averagePower, ascNum, isRecording);
        pollPowerBalance(info.currentPower, nowMs);
        var usesWeather = usesMetric(MetricSlot.METRIC_WIND_SPEED);
        environmentEngine.update((info has :currentHeading) ? info.currentHeading : null, nowMs, usesWeather);
        var pwrTickSec = (timerMs != null) ? ((timerMs as Number) / 1000) : null;
        trendEngine.recordPowerSample(powerEngine.power3s, powerEngine.power3sZone, pwrTickSec, isRecording);

        if (!settingsActive && _baselineReady && (isRecording || _checkpointDirty) && startSec != null && timerMs != null && (timerMs as Number) >= 15000 &&
            (_lastCheckpointMs < 0 || ((timerMs as Number) - _lastCheckpointMs) >= CHECKPOINT_INTERVAL_MS)) {
            saveCheckpoint(startSec as Number, timerMs as Number, elapsedMs);
        }

        updateRideSpeed(info.currentSpeed, info.averageSpeed, cleanDistM, timerMs, isRecording);

        if (started) {
            var rawMaxSpd = (info has :maxSpeed) ? info.maxSpeed : null;
            var bestMaxSpd = _maxSpeedHighWaterMps;
            if (isValidSpeedMps(rawMaxSpd) && (rawMaxSpd as Float) > bestMaxSpd) { bestMaxSpd = rawMaxSpd as Float; }
            if (isRecording && isValidSpeedMps(info.currentSpeed) && (info.currentSpeed as Float) > bestMaxSpd) { bestMaxSpd = info.currentSpeed as Float; }
            _maxSpeedHighWaterMps = bestMaxSpd;
            maxSpeedKmh = (bestMaxSpd > 0.0) ? (bestMaxSpd * 3.6) : null;
        } else {
            maxSpeedKmh = null;
        }

        // Sensor sanity guards (NEVER divide currentCadence by 2; 0 RPM is valid coasting; <=240 blocks 0xFF=255 sentinels)
        avgHrVal = info.averageHeartRate;
        var rawHr = info.currentHeartRate;
        hrVal = (rawHr != null && (rawHr as Number) > 0 && (rawHr as Number) <= MAX_VALID_HR) ? rawHr : null;
        hrZone = resolveHrZone(hrVal);
        trendEngine.recordHrSample(hrVal, hrZone, nowMs);

        var rawCad = info.currentCadence;
        cadenceVal = (rawCad != null && (rawCad as Number) >= 0 && (rawCad as Number) <= MAX_VALID_CADENCE) ? rawCad : null;

        distanceKm = (cleanDistM != null) ? ((cleanDistM as Float) / 1000.0) : null;
        ascentM = ascNum;
        altitudeM = sanitizeAltitudeM(info.altitude);
        var cleanDestM = sanitizeDistM((info has :distanceToDestination) ? info.distanceToDestination : null);
        destDistKm = (cleanDestM != null) ? ((cleanDestM as Float) / 1000.0) : null;

        // Electronic shifting (zero heap allocation via scalar sanitizers; short-circuits when unpaired)
        var rawFIdx = (info has :frontDerailleurIndex) ? info.frontDerailleurIndex : null;
        var rawFMax = (info has :frontDerailleurMax) ? info.frontDerailleurMax : null;
        var rawRIdx = (info has :rearDerailleurIndex) ? info.rearDerailleurIndex : null;
        var rawRMax = (info has :rearDerailleurMax) ? info.rearDerailleurMax : null;
        if (rawFIdx == null && rawFMax == null && rawRIdx == null && rawRMax == null) {
            frontGearIdx = null; frontGearMax = null; rearGearIdx = null; rearGearMax = null;
        } else {
            frontGearIdx = EnvironmentEngine.sanitizeGearIdx(rawFIdx, 3);
            frontGearMax = EnvironmentEngine.sanitizeGearMax(frontGearIdx, rawFMax, 1, 3, 2);
            rearGearIdx = EnvironmentEngine.sanitizeGearIdx(rawRIdx, 13);
            rearGearMax = EnvironmentEngine.sanitizeGearMax(rearGearIdx, rawRMax, 7, 13, 12);
        }

        // Pre-start guarded Ride Average Power, Max Power & Calories (blocks stale previous-ride high-water poisoning)
        if (started && (timerMs as Number) >= 1000) {
            var rawAvgP = (info has :averagePower) ? info.averagePower : null;
            avgPowerVal = (rawAvgP != null && (rawAvgP as Number) >= 0 && (rawAvgP as Number) <= MAX_VALID_POWER)
                ? (rawAvgP as Number)
                : null;
        } else {
            avgPowerVal = null;
        }
        if (started) {
            var rawMaxP = (info has :maxPower) ? info.maxPower : null;
            var bestMaxP = _maxPowerHighWater;
            if (rawMaxP != null && (rawMaxP as Number) > 0 && (rawMaxP as Number) <= MAX_VALID_POWER) {
                if ((rawMaxP as Number) > bestMaxP) { bestMaxP = rawMaxP as Number; }
            }
            if (isRecording && info.currentPower != null && (info.currentPower as Number) > 0 && (info.currentPower as Number) <= MAX_VALID_POWER) {
                if ((info.currentPower as Number) > bestMaxP) { bestMaxP = info.currentPower as Number; }
            }
            _maxPowerHighWater = bestMaxP;
            maxPowerVal = (bestMaxP > 0) ? bestMaxP : null;

            var rawCal = (info has :calories) ? info.calories : null;
            caloriesVal = (rawCal != null && (rawCal as Number) >= 0 && (rawCal as Number) <= MAX_VALID_CALORIES)
                ? (rawCal as Number)
                : null;
        } else {
            maxPowerVal = null;
            caloriesVal = null;
        }

        syncEngineOutputs();
    }

    private function updateRideSpeed(curSpd as Float?, nativeAvg as Float?, cleanDistM as Float?, timerMs as Number?, isRecording as Boolean) as Void {
        var validCur = isValidSpeedMps(curSpd);
        speedKmh = validCur ? ((curSpd as Float) * 3.6) : null;

        if (!isRecording) {
            _lastSpeedTimerMs = -1;
            _lastRideDistM = null;
        } else if (timerMs != null && (timerMs as Number) > 0) {
            var tNow = timerMs as Number;
            if (_lastSpeedTimerMs < 0) {
                _lastSpeedTimerMs = tNow;
                _lastRideDistM = cleanDistM;
            } else if (tNow > _lastSpeedTimerMs) {
                var dtMs = tNow - _lastSpeedTimerMs;
                var prevDist = _lastRideDistM;
                _lastSpeedTimerMs = tNow;
                _lastRideDistM = cleanDistM;
                if (dtMs <= 3000) {
                    var dtSec = dtMs.toDouble() / 1000.0d;
                    var usedDist = false;
                    if (cleanDistM != null && prevDist != null) {
                        var dDist = ((cleanDistM as Float) - (prevDist as Float)).toDouble();
                        if (dDist >= 0.0d && (dDist / dtSec) <= MAX_VALID_SPEED_MPS.toDouble()) {
                            _rideValidDistM += dDist;
                            _rideValidTimeMs += dtMs.toDouble();
                            usedDist = true;
                        } else { _distanceFault = true; }
                    }
                    if (!usedDist && validCur) {
                        _rideValidDistM += (curSpd as Float).toDouble() * dtSec;
                        _rideValidTimeMs += dtMs.toDouble();
                    }
                }
            }
        }

        var usedNativeAvg = false;
        if (timerMs != null && (timerMs as Number) >= 1000 && isValidSpeedMps(nativeAvg)) {
            avgSpeedKmh = (nativeAvg as Float) * 3.6; usedNativeAvg = true;
        } else if (timerMs != null && (timerMs as Number) >= 1000 && !_distanceFault && cleanDistM != null) {
            var calcMps = ((cleanDistM as Float).toDouble() / ((timerMs as Number).toDouble() / 1000.0d)).toFloat();
            if (isValidSpeedMps(calcMps)) { avgSpeedKmh = calcMps * 3.6; usedNativeAvg = true; }
        }
        if (!usedNativeAvg) {
            avgSpeedKmh = (_rideValidTimeMs > 0.0d) ? ((_rideValidDistM / (_rideValidTimeMs / 1000.0d)) * 3.6d).toFloat() : null;
        }
    }

    // Ride EF uses unrounded NP and the device's activity average, never live HR.
    function efficiencyText() as String {
        var np = powerEngine.normalizedPowerExact;
        var hr = avgHrVal;
        if (powerEngine.npStale || np == null || hr == null || hr <= 0 || hr > MAX_VALID_HR) { return "--"; }
        return (np / hr).format("%.2f");
    }

    private function syncEngineOutputs() as Void {
        powerVal = powerEngine.displayPower; power30s = powerEngine.power30s;
        powerZone = powerEngine.currentZone; zoneSec = powerEngine.zoneSec; powerWinLabel = powerEngine.windowLabel;
        npVal = powerEngine.normalizedPower; npStale = powerEngine.npStale;
        lapAvgPower = lapEngine.lapAvgPower; lapAvgSpeedKmh = lapEngine.lapAvgSpeedKmh;
        lapAscentM = lapEngine.lapAscentM;
        lapTimeSec = lapEngine.lapTimeSec; isLap1 = lapEngine.isLap1();
        wPrimeEnabled = wPrimeEngine.isEnabled; wPrimePct = wPrimeEngine.percent; wPrimeLowAlert = wPrimeEngine.isLowReserve;
        lrLeftPct = powerBalanceEngine.leftPct; lrRightPct = powerBalanceEngine.rightPct;
        intensityFactor = EnvironmentEngine.computeIntensityFactor(powerEngine.normalizedPowerExact, activeFtp);
        tssVal = EnvironmentEngine.computeTss(powerEngine.normalizedPowerExact, activeFtp, powerEngine.tssActiveSec);
        wkgVal = EnvironmentEngine.computeWattsPerKg(powerVal, activeWeightKg);
        pctFtpVal = EnvironmentEngine.computePctFtp(powerVal, activeFtp);
        gradeVal = gradeEngine.gradePercent; vamMph = gradeEngine.vamMph;
        weatherTempC = environmentEngine.tempC; windArrowDeg = environmentEngine.windArrowDeg;
        windSpeedMps = environmentEngine.windSpeedMps;
        windIsCalm = environmentEngine.windIsCalm; windType = environmentEngine.windType;
        windIsRelative = environmentEngine.windIsRelative;
    }

    private function sanitizeDistM(distM as Float?) as Float? {
        if (distM == null) { return null; }
        var d = distM as Float;
        return (d == d && d >= 0.0 && d <= MAX_VALID_DIST_M) ? d : null;
    }

    private function asNum(v as Object?) as Number? {
        if (v instanceof Number) { return v; }
        return (v instanceof Long) ? v.toNumber() : null;
    }

    private function asFlt(v as Object?) as Float? {
        if (v instanceof Float) { return (v == v) ? v : null; }
        if (v instanceof Double) { var f = v.toFloat(); return (f == f) ? f : null; }
        return (v instanceof Number) ? v.toFloat() : null;
    }

    private function asDbl(v as Object?) as Double? {
        if (v instanceof Double) { return (v == v) ? v : null; }
        if (v instanceof Float) { var d = v.toDouble(); return (d == d) ? d : null; }
        if (v instanceof Number) { return v.toDouble(); }
        return (v instanceof Long) ? v.toDouble() : null;
    }

    private function asBool(v as Object?) as Boolean? { return (v instanceof Boolean) ? v : null; }
}
