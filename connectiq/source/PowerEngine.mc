// [INPUT]: 依赖 Toybox.Lang 的基础类型与 Toybox.Math 的四次方根/舍入运算
// [OUTPUT]: 导出 PowerEngine 类，提供 1s/3s/10s/30s 同源时间归一化功率、getPower10s/getZoneBoundsWatts、精确/取整 NP、有效功率时长、原始 1s 6 区时间累计（0W 严格冻结）与静态自定义分区格式化
// [POS]: 功率核心算法引擎，被 TelemetrySession 持有与驱动，无 UI 或 Storage 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;

// PowerEngine: Time-aware 1s/3s/10s/30s rolling power (including valid 0W), exact 1 Hz integer-second
// bucketed Normalized Power (30s rolling 4th-power mean), Garmin native custom power zones (fallback
// Coggan 7-zone 55/75/90/105/120/150%) with +/-2% FTP hysteresis, and 6-band stacked zone time.
class PowerEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_BRIEF_DROPOUT_SEC = 5;
    // Garmin default Coggan 7-zone fallback ratios when UserProfile.getPowerZones() is unavailable
    private const DEFAULT_ZONE_RATIOS = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50];

    private var _ftp as Float? = null;
    private var _windowSec as Number = 3;
    private var _zoneMaxW as Array<Float> = [137.5, 187.5, 225.0, 262.5, 300.0, 375.0];
    private var _hasCustomZones as Boolean = false;
    public var usingNativeZones as Boolean = false;
    public var zoneSummaryStr as String = "";

    // 30s NP exact 1 Hz integer-second rolling buffer (integer _sum30 -> zero float drift)
    // Shared uniformly across 1s / 3s / 10s / 30s display power & power3s trend (single time-normalized stream)
    private var _buf30 as Array<Number> = new Array<Number>[30];
    private var _idx30 as Number = 0;
    private var _cnt30 as Number = 0;
    private var _sum30 as Number = 0;
    private var _npFourthSum as Double = 0.0d;
    private var _npSampleCount as Number = 0;
    public var powerActiveSec as Number = 0;
    public var tssActiveSec as Number = 0;

    // Cumulative active seconds per Zwift 6-zone bar slot (raw 1s p > 0, no smoothing/hysteresis skew)
    public var zoneSec as Array<Number> = [0, 0, 0, 0, 0, 0];

    // Cached outputs
    public var displayPower as Number? = null;
    public var power3s as Number? = null;
    public var power3sZone as Number = 0;
    public var power30s as Number? = null;
    public var normalizedPower as Number? = null;
    public var normalizedPowerExact as Double? = null;
    public var npStale as Boolean = false;
    public var currentZone as Number = 0; // 0 = off/0W/unavailable, 1..7 = Z1..Z7
    public var windowLabel as String = "3s";

    private var _lastTimerSec as Number = -1;
    private var _wasPaused as Boolean = false;
    private var _hasLivePower as Boolean = false;
    private var _validSince as Number = 0;
    private var _nullSecCount as Number = 0;

    function initialize(ftp as Number?, windowSec as Number) {
        if (ftp != null && ftp > 0) {
            _ftp = ftp.toFloat();
        }
        rebuildFallbackBounds();
        _windowSec = resolveWindowSec(windowSec);
        windowLabel = resolveWindowLabel(_windowSec);
        resetShortWindow();
    }

    // Validates and installs Garmin native cycling power zone thresholds:
    // Garmin returns 8-element [minZ1, maxZ1, maxZ2, maxZ3, maxZ4, maxZ5, maxZ6, maxZ7] (e.g. [0,110,150,180,210,240,300,4000]).
    // Also gracefully supports 5-zone or 6-zone custom arrays where trailing open caps are >= 3500W.
    (:extendedCode)
    function setCustomPowerZones(rawZones as Array<Number>?) as Boolean {
        var parsed = parseGarminPowerZones(rawZones);
        if (parsed == null) {
            _hasCustomZones = false;
            usingNativeZones = false;
            rebuildFallbackBounds();
            refreshCurrentZone();
            return false;
        }
        var arr = parsed as Array<Float>;
        for (var i = 0; i < 6; i += 1) {
            _zoneMaxW[i] = arr[i];
        }
        _hasCustomZones = true;
        usingNativeZones = true;
        zoneSummaryStr = formatZoneSummary(arr);
        refreshCurrentZone();
        return true;
    }

    static function parseGarminPowerZones(rawZones as Array<Number>?) as Array<Float>? {
        if (rawZones == null || rawZones.size() < 6) {
            return null;
        }
        var n = rawZones.size();
        var z0 = rawZones[0];
        if (z0 < 0 || z0 >= 1000) {
            return null;
        }
        // Extract up to 6 upper thresholds (indices 1..6); open-ended top caps (>= 3500W) terminate active zone count
        var out = [99999.0, 99999.0, 99999.0, 99999.0, 99999.0, 99999.0] as Array<Float>;
        var prev = z0;
        var validCount = 0;
        var maxIdx = (n - 1 < 6) ? (n - 1) : 6;
        for (var i = 1; i <= maxIdx; i += 1) {
            var v = rawZones[i];
            if (v >= 3500) {
                break;
            }
            if (v <= prev || v <= 0 || v > 3000) {
                return null;
            }
            out[i - 1] = v.toFloat();
            prev = v;
            validCount += 1;
        }
        // Require at least 4 finite upper boundaries (i.e. >= 5 distinct power zones)
        return (validCount >= 4) ? out : null;
    }

    private static function formatZoneSummary(bounds as Array<Float>) as String {
        var s = "";
        for (var i = 0; i < 6; i += 1) {
            if (bounds[i] >= 90000.0) {
                break;
            }
            if (s.length() > 0) { s += "/"; }
            s += Math.round(bounds[i]).toNumber().format("%d");
        }
        return s + "W";
    }

    // Zero-PowerEngine-allocation helper for SettingsMenu read-only Garmin power zone summary
    static function summarizeZones(ftp as Number, rawZones as Array<Number>?) as Array<Object> {
        var parsed = parseGarminPowerZones(rawZones);
        if (parsed != null) {
            return [true, formatZoneSummary(parsed as Array<Float>)] as Array<Object>;
        }
        var f = (ftp > 0) ? ftp.toFloat() : 250.0;
        var fb = [
            Math.round(f * 0.55).toFloat(),
            Math.round(f * 0.75).toFloat(),
            Math.round(f * 0.90).toFloat(),
            Math.round(f * 1.05).toFloat(),
            Math.round(f * 1.20).toFloat(),
            Math.round(f * 1.50).toFloat()
        ] as Array<Float>;
        return [false, formatZoneSummary(fb)] as Array<Object>;
    }

    private function rebuildFallbackBounds() as Void {
        if (_hasCustomZones) {
            return;
        }
        var f = (_ftp != null && (_ftp as Float) > 0.0) ? (_ftp as Float) : 250.0;
        for (var i = 0; i < 6; i += 1) {
            _zoneMaxW[i] = Math.round(f * DEFAULT_ZONE_RATIOS[i]).toFloat();
        }
        zoneSummaryStr = formatZoneSummary(_zoneMaxW);
    }

    private function refreshCurrentZone() as Void {
        var hasZones = (_hasCustomZones || _ftp != null);
        if (displayPower != null && (displayPower as Number) > 0 && hasZones) {
            currentZone = resolveZoneRaw((displayPower as Number).toFloat());
        } else {
            currentZone = 0;
        }
        power3sZone = (power3s != null && (power3s as Number) > 0 && hasZones)
            ? resolveZoneRaw((power3s as Number).toFloat())
            : 0;
    }

    (:extendedCode)
    function setConfig(ftp as Number?, windowSec as Number) as Void {
        _ftp = (ftp != null && ftp > 0) ? ftp.toFloat() : null;
        if (!_hasCustomZones) {
            rebuildFallbackBounds();
        }
        var newWin = resolveWindowSec(windowSec);
        if (newWin != _windowSec) {
            _windowSec = newWin;
            windowLabel = resolveWindowLabel(_windowSec);
            // Only hot-recompute from _buf30 when live recording power is active (never resurrect stale power during dropout/pause)
            if (_hasLivePower && !_wasPaused && _validSince > 0 && _cnt30 > 0) {
                if (_windowSec == 1) {
                    displayPower = computeTailMean30(1);
                } else if (_windowSec == 3) {
                    var n3 = (_validSince > 0 && _validSince < 3) ? _validSince : 3;
                    displayPower = (power3s != null) ? power3s : computeTailMean30(n3);
                } else if (_windowSec == 10) {
                    var n10 = (_validSince > 0 && _validSince < 10) ? _validSince : 10;
                    displayPower = computeTailMean30(n10);
                } else {
                    var n30 = (_validSince > 0 && _validSince < 30) ? _validSince : 30;
                    displayPower = (power30s != null) ? power30s : computeTailMean30(n30);
                }
                refreshCurrentZone();
            } else if (!_hasLivePower) {
                resetShortWindow();
            }
        } else {
            refreshCurrentZone();
        }
    }

    function resetShortWindow() as Void {
        _hasLivePower = false;
        power30s = null;
        _validSince = 0;
        displayPower = null;
        power3s = null;
        power3sZone = 0;
        currentZone = 0;
    }

    function resetRolling30() as Void {
        _idx30 = 0;
        _cnt30 = 0;
        _sum30 = 0;
        power30s = null;
    }

    (:extendedCode)
    function resetAll() as Void {
        resetShortWindow();
        resetRolling30();
        _npFourthSum = 0.0d;
        _npSampleCount = 0;
        powerActiveSec = 0;
        tssActiveSec = 0;
        normalizedPower = null;
        normalizedPowerExact = null;
        npStale = false;
        _lastTimerSec = -1;
        _wasPaused = false;
        _nullSecCount = 0;
        for (var i = 0; i < 6; i += 1) {
            zoneSec[i] = 0;
        }
    }

    function exportZoneSec() as Array<Number> {
        return [zoneSec[0], zoneSec[1], zoneSec[2], zoneSec[3], zoneSec[4], zoneSec[5]] as Array<Number>;
    }

    (:extendedCode)
    function restoreZoneSec(raw as Object?) as Boolean {
        if (!(raw instanceof Array)) {
            return false;
        }
        var arr = raw as Array<Object?>;
        if (arr.size() != 6) {
            return false;
        }
        var parsed = [0, 0, 0, 0, 0, 0] as Array<Number>;
        var sum = 0;
        for (var i = 0; i < 6; i += 1) {
            var item = arr[i];
            if (!(item instanceof Number)) {
                return false;
            }
            var v = item as Number;
            if (v < 0 || v > 864000) {
                return false;
            }
            parsed[i] = v;
            sum += v;
        }
        for (var j = 0; j < 6; j += 1) {
            zoneSec[j] = parsed[j];
        }
        return (sum > 0);
    }

    function exportNpState() as Array<Object?> {
        var savedActiveSec = npStale ? tssActiveSec : powerActiveSec;
        return [_npFourthSum, _npSampleCount, normalizedPower, _lastTimerSec, savedActiveSec] as Array<Object?>;
    }

    (:extendedCode)
    function restoreNpState(fourthSum as Double?, sampleCount as Number?, npVal as Number?, lastSec as Number?, activeSec as Number?) as Boolean {
        // Allow early 15..29s checkpoint restore (sampleCount==0) to preserve powerActiveSec before first 30s NP window
        if (sampleCount != null && sampleCount == 0 && activeSec != null && (activeSec as Number) > 0 && (activeSec as Number) <= 864000) {
            powerActiveSec = activeSec as Number;
            tssActiveSec = powerActiveSec;
            _wasPaused = true;
            _hasLivePower = false;
            if (lastSec != null && lastSec >= 0) {
                _lastTimerSec = lastSec;
            }
            return true;
        }
        if (fourthSum == null || sampleCount == null || sampleCount <= 0 ||
            fourthSum != fourthSum || fourthSum < 0.0d || fourthSum > 1.0e22d) {
            return false;
        }
        var exactNp = Math.pow(fourthSum / sampleCount.toDouble(), 0.25d).toDouble();
        var recomputed = Math.round(exactNp).toNumber();
        if (recomputed < 0 || recomputed > MAX_VALID_POWER) {
            return false;
        }
        // Validate npVal if provided, always anchoring on recomputed fourthSum/sampleCount
        if (npVal != null && (npVal < 0 || npVal > MAX_VALID_POWER)) {
            return false;
        }
        _npFourthSum = fourthSum;
        _npSampleCount = sampleCount;
        powerActiveSec = (activeSec != null && (activeSec as Number) > 0 && (activeSec as Number) <= 864000)
            ? (activeSec as Number)
            : (sampleCount + 29);
        tssActiveSec = powerActiveSec;
        normalizedPowerExact = exactNp;
        normalizedPower = recomputed;
        npStale = true;
        power30s = null;
        _wasPaused = true;
        _hasLivePower = false;
        if (lastSec != null && lastSec >= 0) {
            _lastTimerSec = lastSec;
        }
        return true;
    }

    function update(currentPower as Number?, timerMs as Number?, isRecording as Boolean) as Void {
        // When paused / before start: keep live display power working so riders can verify
        // power meter wake-up before rolling out, while FREEZING (not wiping!) _buf30 and _lastTimerSec
        // so Auto Pause snap-backs (<=10s) never double-count or wipe ride NP.
        if (!isRecording || timerMs == null) {
            _wasPaused = true;
            _validSince = 0;
            _nullSecCount = 0;
            if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
                resetShortWindow();
            } else {
                updateLiveZoneDisplay(currentPower);
            }
            return;
        }

        var curSec = timerMs / 1000;

        // Handle power validity BEFORE same-second short-circuit so dropouts immediately clear live power.
        // Brief ANT+ blips (<= 5s) preserve the 30s NP rolling buffer instead of wiping 29s of ride history.
        if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
            resetShortWindow();
            if (_lastTimerSec >= 0 && (curSec == 0 || (_lastTimerSec - curSec) > 10)) {
                resetAll();
                _lastTimerSec = curSec;
                return;
            }
            if (_lastTimerSec >= 0 && curSec < _lastTimerSec) {
                // Minor <= 10s Auto Pause snap-back: do NOT wipe ride NP
                return;
            }
            if (_lastTimerSec >= 0 && curSec == _lastTimerSec) {
                // Same-second duplicate null callback: displayPower already cleared, never double-count dropout seconds
                return;
            }
            var missSec = (_lastTimerSec >= 0 && !_wasPaused) ? (curSec - _lastTimerSec) : 1;
            _nullSecCount += missSec;
            _lastTimerSec = curSec;
            _wasPaused = false;
            if (_nullSecCount > MAX_BRIEF_DROPOUT_SEC) {
                resetRolling30();
                if (normalizedPower != null) {
                    npStale = true;
                }
            }
            return;
        }

        _nullSecCount = 0;

        // Strict integer-second bucketing eliminates sub-second jitter double-counting (e.g. 1520ms + 480ms = 2s, not 3s)
        var deltaSec = 1;
        if (_lastTimerSec >= 0) {
            deltaSec = curSec - _lastTimerSec;
            if (deltaSec == 0) {
                if (_wasPaused || !_hasLivePower) {
                    updateLiveZoneDisplay(currentPower);
                }
                return;
            }
            if (deltaSec < 0) {
                if (curSec == 0 || (-deltaSec) > 10) {
                    // Real rollback / FIT seek / new activity
                    resetAll();
                    deltaSec = 1;
                } else {
                    // Minor <= 10s Auto Pause timer snap-back: preserve NP & _buf30,
                    // while still updating live displayPower & currentZone so sprint restarts never freeze.
                    updateLiveZoneDisplay(currentPower);
                    return;
                }
            } else if (_wasPaused) {
                // Clean post-pause resume: advance exactly 1 active second into frozen 30s buffer
                deltaSec = 1;
            } else if (deltaSec > MAX_BRIEF_DROPOUT_SEC) {
                resetShortWindow();
                resetRolling30();
                if (normalizedPower != null) {
                    npStale = true;
                }
                deltaSec = 1;
            }
        }
        _lastTimerSec = curSec;
        _wasPaused = false;

        var p = currentPower;
        _hasLivePower = true;
        powerActiveSec += deltaSec;

        // Exact 1 Hz integer-second 30s rolling mean -> power3s / 10s / 30s & NP (single time-normalized stream)
        var npUpdated = false;
        for (var s = 0; s < deltaSec; s += 1) {
            if (_cnt30 == 30) {
                _sum30 -= _buf30[_idx30];
            } else {
                _cnt30 += 1;
            }
            _buf30[_idx30] = p;
            _sum30 += p;
            _idx30 = (_idx30 + 1) % 30;

            if (_cnt30 == 30) {
                var avg30 = _sum30.toDouble() / 30.0d;
                var p4 = avg30 * avg30 * avg30 * avg30;
                _npFourthSum += p4;
                _npSampleCount += 1;
                npUpdated = true;
            }
        }
        if (npUpdated && _npSampleCount > 0) {
            var mean4 = _npFourthSum / _npSampleCount.toDouble();
            var exactNp = Math.pow(mean4, 0.25d).toDouble();
            normalizedPowerExact = exactNp;
            normalizedPower = Math.round(exactNp).toNumber();
            npStale = false;
        }
        // Freeze tssActiveSec while npStale=true so stale pre-restore/pre-dropout NP never inflates TSS during 0W warmup
        if (!npStale) {
            tssActiveSec = powerActiveSec;
        }

        // Uniform 3s/10s/30s display power bounded by _validSince so brief dropouts/pauses never mix stale pre-gap samples
        _validSince += deltaSec;
        if (_validSince > 30) { _validSince = 30; }
        if (_cnt30 > 0) {
            power30s = (_validSince < _cnt30)
                ? computeTailMean30(_validSince)
                : Math.round(_sum30.toFloat() / _cnt30.toFloat()).toNumber();
        }
        var n3 = (_validSince < 3) ? _validSince : 3;
        var p3 = computeTailMean30(n3);
        power3s = (p3 != null) ? p3 : p;
        var hasZones = (_hasCustomZones || _ftp != null);
        power3sZone = (power3s != null && (power3s as Number) > 0 && hasZones)
            ? resolveZoneRaw((power3s as Number).toFloat())
            : 0;

        // Stream 2: Smoothed primary display power (1s / 3s / 10s / 30s)
        if (_windowSec == 1) {
            displayPower = p;
        } else if (_windowSec == 10) {
            var n10 = (_validSince < 10) ? _validSince : 10;
            var p10 = computeTailMean30(n10);
            displayPower = (p10 != null) ? p10 : p;
        } else if (_windowSec == 30) {
            displayPower = (power30s != null) ? power30s : p;
        } else {
            displayPower = power3s;
        }

        // Stream 3: Hysteresis-smoothed live display zone color & Z-badge
        if (displayPower != null && (displayPower as Number) > 0 && hasZones) {
            currentZone = resolveZoneWithHysteresis((displayPower as Number).toFloat(), currentZone);
        } else {
            currentZone = 0;
        }

        // Stream 1: Authoritative 6-zone time distribution from raw 1s p > 0 (zero-smoothing, 0W strictly frozen, 100% Connect-aligned)
        if (p > 0 && deltaSec > 0 && hasZones) {
            var rawZ = resolveZoneRaw(p.toFloat());
            if (rawZ >= 1) {
                var zSlot = (rawZ >= 6) ? 5 : (rawZ - 1);
                zoneSec[zSlot] += deltaSec;
            }
        }
    }

    // Returns 10s rolling power without allocating a new buffer (aligns with WORKOUT_STEP_TARGET_POWER_10S)
    function getPower10s() as Number? {
        if (!_hasLivePower) {
            return null;
        }
        if (_validSince > 0 && _cnt30 > 0 && !_wasPaused) {
            var n10 = (_validSince > 0 && _validSince < 10) ? _validSince : 10;
            return computeTailMean30(n10);
        }
        return displayPower;
    }

    // Maps 1-based power zone (1..7) to [lowW, highW] using Garmin native custom zones or Coggan fallback.
    // Open upper caps (>= 3500W sentinel) emit null highW; unmapped trailing zones return false.
    function getZoneBoundsWatts(zoneIdx as Number, outBounds as Array<Number?>) as Boolean {
        if (zoneIdx < 1 || zoneIdx > 7 || outBounds.size() < 2) {
            return false;
        }
        outBounds[0] = null;
        outBounds[1] = null;
        if (zoneIdx == 1) {
            outBounds[0] = 0;
            if (_zoneMaxW[0] < 3500.0) {
                outBounds[1] = _zoneMaxW[0].toNumber();
            }
            return true;
        }
        var prevMax = _zoneMaxW[zoneIdx - 2];
        if (prevMax >= 3500.0) {
            return false;
        }
        outBounds[0] = prevMax.toNumber() + 1;
        if (zoneIdx <= 6 && _zoneMaxW[zoneIdx - 1] < 3500.0) {
            outBounds[1] = _zoneMaxW[zoneIdx - 1].toNumber();
            if ((outBounds[1] as Number) < (outBounds[0] as Number)) { return false; }
        }
        return true;
    }

    private function resolveWindowSec(windowSec as Number) as Number {
        if (windowSec == 1 || windowSec == 10 || windowSec == 30) {
            return windowSec;
        }
        return 3;
    }

    private function resolveWindowLabel(windowSec as Number) as String {
        if (windowSec == 1) { return "1s"; }
        if (windowSec == 10) { return "10s"; }
        if (windowSec == 30) { return "30s"; }
        return "3s";
    }

    private function computeTailMean30(maxSamples as Number) as Number? {
        if (_cnt30 <= 0) {
            return null;
        }
        var n = (_cnt30 < maxSamples) ? _cnt30 : maxSamples;
        var sum = 0;
        var idx = _idx30 - 1;
        for (var k = 0; k < n; k += 1) {
            if (idx < 0) {
                idx += 30;
            }
            sum += _buf30[idx];
            idx -= 1;
        }
        return Math.round(sum.toFloat() / n.toFloat()).toNumber();
    }

    private function updateLiveZoneDisplay(watts as Number) as Void {
        _hasLivePower = true;
        displayPower = watts;
        power3s = watts;
        power30s = watts;
        if (watts > 0 && (_hasCustomZones || _ftp != null)) {
            currentZone = resolveZoneWithHysteresis(watts.toFloat(), currentZone);
            power3sZone = resolveZoneRaw(watts.toFloat());
        } else {
            currentZone = 0;
            power3sZone = 0;
        }
    }

    private function resolveZoneRaw(watts as Float) as Number {
        if ((!_hasCustomZones && (_ftp == null || (_ftp as Float) <= 0.0)) || watts <= 0.0) {
            return 0;
        }
        if (watts <= _zoneMaxW[0]) { return 1; }
        if (watts <= _zoneMaxW[1]) { return 2; }
        if (watts <= _zoneMaxW[2]) { return 3; }
        if (watts <= _zoneMaxW[3]) { return 4; }
        if (watts <= _zoneMaxW[4]) { return 5; }
        if (watts <= _zoneMaxW[5]) { return 6; }
        return 7;
    }

    function getZoneForWatts(watts as Number?) as Number {
        if (watts == null || (watts as Number) <= 0) {
            return 0;
        }
        return resolveZoneRaw((watts as Number).toFloat());
    }

    private function resolveZoneWithHysteresis(watts as Float, prevZone as Number) as Number {
        var raw = resolveZoneRaw(watts);
        if (prevZone == 0 || raw == prevZone) {
            return raw;
        }
        var baseFtp = (_ftp != null && (_ftp as Float) > 0.0) ? (_ftp as Float) : 250.0;
        var hystW = baseFtp * 0.02;
        if (hystW < 3.0) { hystW = 3.0; }
        if (raw > prevZone && prevZone >= 1 && prevZone <= 6) {
            if (watts < _zoneMaxW[prevZone - 1] + hystW) {
                return prevZone;
            }
        } else if (raw < prevZone && prevZone >= 2 && prevZone <= 7) {
            if (watts > _zoneMaxW[prevZone - 2] - hystW) {
                return prevZone;
            }
        }
        return raw;
    }
}
