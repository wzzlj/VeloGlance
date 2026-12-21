// [INPUT]: 依赖 Toybox.Lang 的数值类型与 Toybox.Math 的平方根运算
// [OUTPUT]: 导出 GradeEngine 类，提供 25m 距离抽稀滑动窗口坡度估算、30s 滑动 VAM 爬升率与气压跳变防护
// [POS]: 实时坡度算法引擎，被 TelemetrySession 持有与驱动，无 UI 或 Storage 依赖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Math;

// GradeEngine: Distance-thinned 25m window grade estimator.
// Resilient to brief 1s sensor nulls, tiny GPS distance jitter, and <=10s Auto Pause snap-backs,
// while resetting cleanly on stops (>5s low speed or Auto Pause), long gaps, or barometer calibration jumps.
class GradeEngine {
    // 14 distance-thinned samples (>=2m step) span >=26m > 25m window; nearest qualifying sample never falls past slot 14
    private const BUF_SIZE = 14;
    private const MIN_SAMPLE_STEP_M = 2.0;
    private const WINDOW_M = 25.0;        // Faster 25m window (~35-40% snappier climb response, closer to Edge 540 native)
    private const MIN_SPEED_MPS = 0.8;    // ~2.9 km/h (keeps steep 12-18% slow climbs active while filtering stops)
    private const MAX_STEP_DIST_M = 150.0;
    private const MAX_STEP_ALT_M = 12.0;  // Reject barometer calibration / FIT seek jumps
    private const MAX_GAP_MS = 5000;      // Reset after >5s gap or prolonged low-speed stop to avoid barometer drift
    private const MAX_VALID_GRADE = 25.0;
    private const VAM_BUF_SIZE = 32;
    private const VAM_MIN_DT_MS = 5000;
    private const VAM_MAX_DT_MS = 35000;
    private const MAX_VALID_VAM = 6000;

    private var _distBuf as Array<Float> = new Array<Float>[BUF_SIZE];
    private var _altBuf as Array<Float> = new Array<Float>[BUF_SIZE];
    private var _idx as Number = 0;
    private var _cnt as Number = 0;
    private var _vamAltBuf as Array<Float> = new Array<Float>[VAM_BUF_SIZE];
    private var _vamTsBuf as Array<Number> = new Array<Number>[VAM_BUF_SIZE];
    private var _vamIdx as Number = 0;
    private var _vamCnt as Number = 0;
    private var _lastVamSec as Number = -1;
    private var _lastSampledDist as Float? = null;
    private var _lastDist as Float? = null;
    private var _lastAlt as Float? = null;
    private var _lastTimerMs as Number = -1;
    private var _smoothedGrade as Float? = null;

    public var gradePercent as Float? = null;
    public var vamMph as Number? = null; // 30s sliding vertical ascent speed in m/h

    function reset() as Void {
        _idx = 0;
        _cnt = 0;
        _vamIdx = 0;
        _vamCnt = 0;
        _lastVamSec = -1;
        _lastSampledDist = null;
        _lastDist = null;
        _lastAlt = null;
        _lastTimerMs = -1;
        _smoothedGrade = null;
        gradePercent = null;
        vamMph = null;
    }

    function update(altitudeM as Float?, distanceM as Float?, speedMps as Float?, timerMs as Number?, isRecording as Boolean) as Void {
        if (!isRecording) {
            // Break window completely on pause / Auto Pause so barometer drift during stop never pollutes resuming grade
            reset();
            return;
        }
        // Single-tick sensor null/NaN glitch: preserve buffer for <=5s, expire cleanly once outage exceeds MAX_GAP_MS
        if (altitudeM == null || distanceM == null || speedMps == null) {
            if (timerMs != null && _lastTimerMs >= 0 && ((timerMs as Number) - _lastTimerMs) > MAX_GAP_MS) {
                reset();
            }
            return;
        }
        var alt = altitudeM as Float;
        var dist = distanceM as Float;
        var spd = speedMps as Float;
        if (alt != alt || dist != dist || spd != spd ||
            alt < -500.0 || alt > 10000.0 || dist < 0.0 || dist > 10000000.0 || spd < 0.0 || spd > 42.0) {
            if (timerMs != null && _lastTimerMs >= 0 && ((timerMs as Number) - _lastTimerMs) > MAX_GAP_MS) {
                reset();
            }
            return;
        }

        // Low-speed crawl / hill-top stop without Auto Pause: clear displayed grade and do NOT advance _lastTimerMs,
        // so stops longer than MAX_GAP_MS (5s) automatically expire the stale buffer and block barometer drift.
        if (spd < MIN_SPEED_MPS) {
            _smoothedGrade = null;
            gradePercent = null;
            vamMph = null;
            return;
        }

        // Detect real time rollback (>10s) or long gap (>5s); ignore minor <=10s snap-backs / duplicate ticks
        if (timerMs != null && _lastTimerMs >= 0) {
            var dt = timerMs - _lastTimerMs;
            if (dt < -10000 || dt > MAX_GAP_MS) {
                reset();
            } else if (dt <= 0) {
                return;
            }
        }

        // Detect real distance rollback (<-10m), FIT seek (>150m), or barometer calibration jump (>12m);
        // ignore tiny GPS/wheel-sensor negative jitter (-0.1m..-10m) without wiping 25m history
        if (_lastDist != null && _lastAlt != null) {
            var dStep = dist - (_lastDist as Float);
            var aStep = (alt - (_lastAlt as Float)).abs();
            if (dStep < -10.0 || dStep > MAX_STEP_DIST_M || aStep > MAX_STEP_ALT_M) {
                reset();
            } else if (dStep < 0.0) {
                if (timerMs != null) {
                    _lastTimerMs = timerMs;
                }
                return;
            }
        }

        // Anchor timestamps & positions AFTER all reset checks so baro-jump ticks never leave a 1-tick blind spot
        if (timerMs != null) {
            _lastTimerMs = timerMs;
            updateVam(alt, timerMs as Number);
        }
        _lastDist = dist;
        _lastAlt = alt;

        // Distance-thinned buffer insertion: only append when moved >= 2.0 m so slow climbs keep >= 80m history
        if (_lastSampledDist == null || (dist - (_lastSampledDist as Float)) >= MIN_SAMPLE_STEP_M) {
            _distBuf[_idx] = dist;
            _altBuf[_idx] = alt;
            _idx = (_idx + 1) % BUF_SIZE;
            if (_cnt < BUF_SIZE) {
                _cnt += 1;
            }
            _lastSampledDist = dist;
        }

        // Find the NEAREST sample that is at least WINDOW_M behind current distance
        var bestDist = 999999.0;
        var bestAlt = 0.0;
        var found = false;
        for (var i = 0; i < _cnt; i += 1) {
            var dDelta = dist - _distBuf[i];
            if (dDelta >= WINDOW_M && dDelta < bestDist) {
                bestDist = dDelta;
                bestAlt = _altBuf[i];
                found = true;
            }
        }

        if (found) {
            var rise = alt - bestAlt;
            var runSq = (bestDist * bestDist) - (rise * rise);
            var run = (runSq > 1.0) ? Math.sqrt(runSq).toFloat() : bestDist;
            var raw = (rise / run) * 100.0;

            // Reject physically impossible spikes and clear stale smoothed state
            if (raw.abs() > MAX_VALID_GRADE) {
                _smoothedGrade = null;
                gradePercent = null;
                return;
            }

            if (_smoothedGrade == null) {
                _smoothedGrade = raw;
            } else {
                _smoothedGrade = ((_smoothedGrade as Float) * 0.55) + (raw * 0.45);
            }
            gradePercent = _smoothedGrade;
        } else {
            gradePercent = null;
        }
    }

    // 30-second sliding VAM (Vertical Ascent Meters/hour): anchors nearest to 30,000ms once warmed up (>=25s)
    private function updateVam(alt as Float, tMs as Number) as Void {
        var curSec = tMs / 1000;
        if (curSec != _lastVamSec) {
            _lastVamSec = curSec;
            _vamAltBuf[_vamIdx] = alt;
            _vamTsBuf[_vamIdx] = tMs;
            _vamIdx = (_vamIdx + 1) % VAM_BUF_SIZE;
            if (_vamCnt < VAM_BUF_SIZE) { _vamCnt += 1; }
        }
        var bestDt = 0;
        var bestAlt = 0.0;
        var bestErr = 999999;
        var warmDt = 0;
        var warmAlt = 0.0;
        for (var i = 0; i < _vamCnt; i += 1) {
            var dt = tMs - _vamTsBuf[i];
            if (dt >= 25000 && dt <= VAM_MAX_DT_MS) {
                var err = (dt - 30000).abs();
                if (err < bestErr) {
                    bestErr = err;
                    bestDt = dt;
                    bestAlt = _vamAltBuf[i];
                }
            } else if (dt >= VAM_MIN_DT_MS && dt < 25000 && dt > warmDt) {
                warmDt = dt;
                warmAlt = _vamAltBuf[i];
            }
        }
        var chosenDt = (bestDt > 0) ? bestDt : warmDt;
        var chosenAlt = (bestDt > 0) ? bestAlt : warmAlt;
        if (chosenDt >= VAM_MIN_DT_MS) {
            var dAlt = alt - chosenAlt;
            if (dAlt <= 0.0) {
                vamMph = 0;
            } else {
                var v = Math.round((dAlt.toDouble() * 3600000.0d) / chosenDt.toDouble()).toNumber();
                vamMph = (v <= MAX_VALID_VAM) ? v : null;
            }
        } else {
            vamMph = null;
        }
    }
}
