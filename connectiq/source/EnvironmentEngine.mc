// [INPUT]: 依赖 Toybox.Lang、Toybox.Math、Toybox.Time 与 Toybox.Weather 提供气象缓存、观测时效校验、三角角度转换与数值清洗
// [OUTPUT]: 导出 EnvironmentEngine 类，提供回绕免疫 60s 天气/风向/风速缓存（2h 时效保护）、蒲福风级、无风 0 级判定及零分配电变/IF/TSS/体重/功体比/%FTP 纯函数
// [POS]: connectiq/source 的环境气象与派生指标辅助引擎，由 TelemetrySession 持有，零 Graphics/WatchUi 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.Weather;

// EnvironmentEngine: Wraparound-safe 60s Toybox.Weather cache (2h observation freshness guard) + relative
// headwind/tailwind/crosswind solver, plus zero-allocation helpers for IF, TSS, and electronic shifting gears.
class EnvironmentEngine {
    public static const WIND_HEAD = 0;
    public static const WIND_TAIL = 1;
    public static const WIND_CROSS = 2;

    private const WEATHER_POLL_MS = 60000;
    public static const WEATHER_MAX_AGE_SEC = 7200; // Expire stale BLE phone weather cache older than 2 hours

    public var tempC as Float? = null;
    public var windBearingDeg as Number? = null;
    public var windSpeedMps as Float? = null;
    public var windBeaufort as Number? = null;
    public var windIsCalm as Boolean = false;
    public var relWindDeg as Number? = null;
    public var windArrowDeg as Number? = null;
    public var windType as Number = WIND_CROSS;
    public var windIsRelative as Boolean = false;

    private var _hasPolled as Boolean = false;
    private var _lastPollMs as Number = 0;

    function reset() as Void {
        clearWeather();
        _hasPolled = false;
        relWindDeg = null;
        windArrowDeg = null;
        windType = WIND_CROSS;
        windIsRelative = false;
    }

    private function clearWeather() as Void {
        tempC = null;
        windBearingDeg = null;
        windSpeedMps = null;
        windBeaufort = null;
        windIsCalm = false;
    }

    // Polls Toybox.Weather at most once per 60s (immune to signed 32-bit getTimer() wraparound after 24.85 days).
    function update(headingRad as Float?, nowMs as Number, enabled as Boolean) as Void {
        if (!enabled) {
            return;
        }
        var dt = nowMs - _lastPollMs;
        if (!_hasPolled || dt < 0 || dt >= WEATHER_POLL_MS) {
            _hasPolled = true;
            _lastPollMs = nowMs;
            pollWeather();
        }
        refreshWindVector(headingRad);
    }

    static function isObservationFresh(obsSec as Number?, nowSec as Number) as Boolean {
        if (obsSec == null) {
            return true;
        }
        var age = nowSec - (obsSec as Number);
        return (age >= -600 && age <= WEATHER_MAX_AGE_SEC);
    }

    private function pollWeather() as Void {
        if (!(Toybox has :Weather)) {
            clearWeather();
            return;
        }
        try {
            var cond = Weather.getCurrentConditions();
            if (cond == null) {
                clearWeather();
                return;
            }
            if ((cond has :observationTime) && cond.observationTime != null) {
                var obsSec = (cond.observationTime as Time.Moment).value();
                if (!isObservationFresh(obsSec, Time.now().value())) {
                    clearWeather();
                    return;
                }
            }
            var rawT = cond.temperature;
            if (rawT != null) {
                var tf = rawT.toFloat();
                tempC = (tf == tf && tf >= -50.0 && tf <= 70.0) ? tf : null;
            } else {
                tempC = null;
            }
            var rawB = cond.windBearing;
            if (rawB != null) {
                var b = (rawB as Number) % 360;
                if (b < 0) { b += 360; }
                windBearingDeg = b;
            } else {
                windBearingDeg = null;
            }
            var rawS = (cond has :windSpeed) ? cond.windSpeed : null;
            if (rawS != null) {
                var sf = rawS.toFloat();
                windSpeedMps = (sf == sf && sf >= 0.0 && sf <= 100.0) ? sf : null;
            } else {
                windSpeedMps = null;
            }
            windBeaufort = toBeaufortScale(windSpeedMps);
            windIsCalm = (windSpeedMps != null && (windSpeedMps as Float) < 0.3);
        } catch (e) {
            // Clear stale weather cache on error so expired readings never masquerade as live
            clearWeather();
        }
    }

    function refreshWindVector(headingRad as Float?) as Void {
        if (windBearingDeg == null) {
            relWindDeg = null;
            windArrowDeg = null;
            windType = WIND_CROSS;
            windIsRelative = false;
            return;
        }
        var wb = windBearingDeg as Number;
        if (headingRad != null) {
            var hr = headingRad as Float;
            if (hr == hr && hr >= -6.3 && hr <= 6.3) {
                var rel = computeRelativeWindDeg(wb, hr);
                relWindDeg = rel;
                windType = classifyWindType(rel);
                // Arrow points in the direction wind blows TOWARD relative to screen-up riding direction
                windArrowDeg = (rel + 180) % 360;
                windIsRelative = true;
                return;
            }
        }
        // Stationary / no GPS heading: fall back to absolute wind flow direction (muted geographic compass)
        relWindDeg = null;
        windType = WIND_CROSS;
        windArrowDeg = (wb + 180) % 360;
        windIsRelative = false;
    }

    // Returns [0..359] relative angle where wind comes FROM relative to rider heading (0=headwind, 180=tailwind).
    static function computeRelativeWindDeg(windFromDeg as Number, headingRad as Float) as Number {
        var headingDeg = Math.round((headingRad.toDouble() * 180.0d) / Math.PI).toNumber();
        var rel = (windFromDeg - headingDeg) % 360;
        if (rel < 0) { rel += 360; }
        return rel;
    }

    static function classifyWindType(relDeg as Number) as Number {
        if (relDeg <= 45 || relDeg >= 315) { return WIND_HEAD; }
        if (relDeg >= 135 && relDeg <= 225) { return WIND_TAIL; }
        return WIND_CROSS;
    }

    // WMO Beaufort scale (0..12) from m/s windSpeed; <0.3 m/s = Calm (Level 0)
    static function toBeaufortScale(mps as Float?) as Number? {
        if (mps == null) { return null; }
        var v = mps as Float;
        if (v != v || v < 0.0) { return null; }
        if (v < 0.3)  { return 0; }
        if (v < 1.6)  { return 1; }
        if (v < 3.4)  { return 2; }
        if (v < 5.5)  { return 3; }
        if (v < 8.0)  { return 4; }
        if (v < 10.8) { return 5; }
        if (v < 13.9) { return 6; }
        if (v < 17.2) { return 7; }
        if (v < 20.8) { return 8; }
        if (v < 24.5) { return 9; }
        if (v < 28.5) { return 10; }
        if (v < 32.7) { return 11; }
        return 12;
    }

    // Converts m/s windSpeed to rounded integer km/h (Metric) or mph (Statute)
    static function toWindSpeedDisplay(mps as Float?, isStatute as Boolean) as Number? {
        if (mps == null) { return null; }
        var v = mps as Float;
        if (v != v || v < 0.0) { return null; }
        var mult = isStatute ? 2.236936 : 3.6;
        return Math.round(v * mult).toNumber();
    }

    static function computeIntensityFactor(npExact as Double?, ftp as Number) as Float? {
        if (npExact == null || ftp <= 0) { return null; }
        var np = npExact as Double;
        if (np != np || np <= 0.0d) { return null; }
        var v = (np / ftp.toDouble()).toFloat();
        return (v == v && v >= 0.0 && v <= 5.0) ? v : null;
    }

    static function computeTss(npExact as Double?, ftp as Number, timerSec as Number) as Number? {
        if (npExact == null || ftp <= 0 || timerSec <= 0) { return null; }
        var np = npExact as Double;
        if (np != np || np <= 0.0d) { return null; }
        var f = ftp.toDouble();
        var tss = (timerSec.toDouble() * np * np) / (f * f * 36.0d);
        if (tss != tss || tss < 0.0d || tss > 9999.0d) { return null; }
        return Math.round(tss).toNumber();
    }

    // Sanitizes Garmin UserProfile.weight (grams) to kg within [20, 250] kg; returns null if unset or invalid
    static function sanitizeWeightGrams(raw as Object?) as Float? {
        if (raw == null) { return null; }
        var g = 0.0;
        if (raw instanceof Number) { g = (raw as Number).toFloat(); }
        else if (raw instanceof Long) { g = (raw as Long).toFloat(); }
        else if (raw instanceof Float) { g = raw as Float; }
        else if (raw instanceof Double) { g = (raw as Double).toFloat(); }
        else { return null; }
        if (g != g || g < 20000.0 || g > 250000.0) { return null; }
        return g / 1000.0;
    }

    // Computes W/kg directly from the active primary power window value and cached profile weight (capped <= 99.9)
    static function computeWattsPerKg(powerVal as Number?, weightKg as Float?) as Float? {
        if (powerVal == null || weightKg == null) { return null; }
        var p = powerVal as Number;
        var w = weightKg as Float;
        if (p < 0 || w != w || w < 20.0 || w > 250.0) { return null; }
        var v = p.toFloat() / w;
        if (v != v || v < 0.0) { return null; }
        return (v > 99.9) ? 99.9 : v;
    }

    // Computes %FTP integer directly from active primary power window value and activeFtp (0W -> 0, capped <= 999)
    static function computePctFtp(powerVal as Number?, ftp as Number) as Number? {
        if (powerVal == null || ftp <= 0) { return null; }
        var p = powerVal as Number;
        if (p < 0) { return null; }
        if (p == 0) { return 0; }
        var pct = Math.round((p.toFloat() * 100.0) / ftp.toFloat()).toNumber();
        return (pct > 999) ? 999 : pct;
    }

    // Zero-allocation scalar gear sanitizers (avoids 2 heap Array allocations per second in 1 Hz compute)
    static function sanitizeGearIdx(idx as Number?, capMax as Number) as Number? {
        if (idx == null || (idx as Number) < 1 || (idx as Number) > capMax) {
            return null;
        }
        return idx as Number;
    }

    static function sanitizeGearMax(cIdx as Number?, maxVal as Number?, minMax as Number, capMax as Number, fallbackMax as Number) as Number? {
        var cMax = (maxVal != null && (maxVal as Number) >= minMax && (maxVal as Number) <= capMax)
            ? (maxVal as Number)
            : null;
        if (cIdx == null) {
            return cMax;
        }
        var ci = cIdx as Number;
        if (cMax == null) {
            return (ci > fallbackMax) ? ci : fallbackMax;
        }
        return (ci > (cMax as Number)) ? ci : cMax;
    }

    static function formatGearText(
        frontIdx as Number?,
        frontMax as Number?,
        rearIdx as Number?,
        rearMax as Number?,
        prefix as String
    ) as String {
        if (rearIdx == null) {
            return "--";
        }
        if (frontIdx != null && (frontMax == null || (frontMax as Number) > 1)) {
            return prefix + (frontIdx as Number).format("%d") + "-" + (rearIdx as Number).format("%d");
        }
        var rMax = (rearMax != null) ? (rearMax as Number) : 12;
        return prefix + (rearIdx as Number).format("%d") + "/" + rMax.format("%d");
    }
}
