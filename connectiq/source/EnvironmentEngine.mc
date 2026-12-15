// [INPUT]: 依赖 Toybox.Lang、Toybox.Math 与 Toybox.Weather 提供气象缓存、三角角度转换与数值清洗
// [OUTPUT]: 导出 EnvironmentEngine 类，提供 60s 节流天气/风向/风速读取、蒲福风级与公英制风速换算、无风 0 级判定，以及 IF/TSS/电变纯函数计算
// [POS]: connectiq/source 的环境气象与派生指标辅助引擎，由 TelemetrySession 持有，零 Graphics/WatchUi 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;
import Toybox.Weather;

// EnvironmentEngine: Throttled 60s Toybox.Weather cache + relative headwind/tailwind/crosswind solver,
// plus pure stateless helpers for IF, TSS, and electronic shifting gear sanitization.
class EnvironmentEngine {
    public static const WIND_HEAD = 0;
    public static const WIND_TAIL = 1;
    public static const WIND_CROSS = 2;

    private const WEATHER_POLL_MS = 60000;

    public var tempC as Float? = null;
    public var windBearingDeg as Number? = null;
    public var windSpeedMps as Float? = null;
    public var windBeaufort as Number? = null;
    public var windIsCalm as Boolean = false;
    public var relWindDeg as Number? = null;
    public var windArrowDeg as Number? = null;
    public var windType as Number = WIND_CROSS;
    public var windIsRelative as Boolean = false;

    private var _lastPollMs as Number = -1;

    function reset() as Void {
        relWindDeg = null;
        windArrowDeg = null;
        windType = WIND_CROSS;
        windIsRelative = false;
    }

    // Polls Toybox.Weather at most once per 60s when Weather sub-slot is active; updates relative wind arrow at 1 Hz.
    function update(headingRad as Float?, nowMs as Number, enabled as Boolean) as Void {
        if (!enabled) {
            return;
        }
        if (_lastPollMs < 0 || nowMs < _lastPollMs || (nowMs - _lastPollMs) >= WEATHER_POLL_MS) {
            _lastPollMs = nowMs;
            pollWeather();
        }
        refreshWindVector(headingRad);
    }

    private function pollWeather() as Void {
        if (!(Toybox has :Weather)) {
            return;
        }
        try {
            var cond = Weather.getCurrentConditions();
            if (cond == null) {
                tempC = null;
                windBearingDeg = null;
                windSpeedMps = null;
                windBeaufort = null;
                windIsCalm = false;
                return;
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
            // Never disrupt telemetry if Weather cache is unavailable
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
            if (hr == hr) {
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

    static function sanitizeGear(idx as Number?, maxVal as Number?, minMax as Number, capMax as Number, fallbackMax as Number) as Array<Number?> {
        var cMax = (maxVal != null && (maxVal as Number) >= minMax && (maxVal as Number) <= capMax)
            ? (maxVal as Number)
            : null;
        if (idx == null || (idx as Number) < 1 || (idx as Number) > capMax) {
            return [null, cMax] as Array<Number?>;
        }
        var cIdx = idx as Number;
        if (cMax == null) {
            cMax = (cIdx > fallbackMax) ? cIdx : fallbackMax;
        } else if (cIdx > (cMax as Number)) {
            cMax = cIdx;
        }
        return [cIdx, cMax] as Array<Number?>;
    }
}
