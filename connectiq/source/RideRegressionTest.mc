// [INPUT]: Activity.Info, session, power, workout and trend engines
// [OUTPUT]: Regression tests for ride timing and gaps
// [POS]: connectiq/source test-only replay fixtures
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;
import Toybox.Test;
import Toybox.Application.Storage;
import Toybox.Activity;
import Toybox.Time;

module RideRegressionTest {
    (:test) function testRestoreIsolation(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        var a = [2,123,60000,60000,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,true,987,45000] as Array<Object?>;
        Storage.setValue("vg_ckpt_v2",a as Storage.ValueType);
        if (s.tryRestoreCheckpoint(123,60000,60000) || s.workoutTracker.isActive ||
            s.workoutTracker.updateWithSnapshot(false,0,61000,90000)) { return false; }
        s.saveCheckpoint(123,60000,60000);
        var b = Storage.getValue("vg_ckpt_v2") as Array<Object?>;
        b[2] = -1000;
        Storage.setValue("vg_ckpt_v2",b as Storage.ValueType);
        var ok = !s.tryRestoreCheckpoint(123,60000,60000);
        s.resetActivityState();
        return ok;
    }

    (:test) function testStaleEF(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        s.avgHrVal = 125;
        s.powerEngine.normalizedPowerExact = 200.0d;
        s.powerEngine.npStale = true;
        return s.efficiencyText().equals("--");
    }

    (:test) function testTrendGaps(logger as Test.Logger) as Boolean {
        var t = new TrendEngine();
        for (var i=0;i<36;i+=1) { t.recordHrSample(130,2,i*1000+(i%2)*10); }
        if (t.hrHistCnt != 36) { return false; }
        t.reset(); t.recordHrSample(80,1,0); t.recordHrSample(170,5,10000);
        t.recordPowerSample(100,1,1,true); t.recordPowerSample(300,4,10,true);
        return t.hrHistCnt == 11 && t.hrHist[9] == 0 && t.pwrHistCnt == 10 && t.pwrHist[8] == -1;
    }
    (:test) function testFilteredAverage(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        var a = new Activity.Info();
        a.timerState = Activity.TIMER_STATE_ON; a.currentSpeed = 10.0;
        for (var i=1; i<=61; i+=1) {
            a.timerTime=i*1000; a.elapsedDistance=(i==61 ? 1610.0 : i*10.0); s.compute(a);
        }
        return s.avgSpeedKmh == 36.0;
    }
    (:test) function testRideWindows(logger as Test.Logger) as Boolean {
        var w = new WPrimeEngine(250,20000);
        w.update(250,10000,10000,true,false); w.update(0,10000,12000,false,true);
        w.update(1250,10000,12000,true,false);
        if (w.percent != 95 || w.exportState()[0] != 20000.0) { return false; }
        w.update(1250,11000,13000,true,false);
        if (w.percent != 95) { return false; }
        var p = new PowerEngine(250,3);
        for (var i=1; i<=30; i+=1) { p.update(240,i*1000,true); }
        p.update(null,31000,true);
        if (p.power30s != null) { return false; }
        p.update(500,31000,true);
        return p.getPower10s() == 500 && p.power30s == 500;
    }
    (:test) function testEventTiming(logger as Test.Logger) as Boolean {
        var w = new WorkoutTracker();
        w.pollSnapshot(true,1,1000,1000);
        if (w.pollSnapshot(false,0,5000,5000) || w.pollSnapshot(true,1,7000,7000)) { return false; }
        if (!w.pollSnapshot(true,2,10000,10000) || w.onTimerLap(10100) || w.onWorkoutStepComplete(12000)) { return false; }
        var l = new LapEngine();
        l.setEventAnchor(100.0,50); l.markLapPending(10000);
        l.update(12000,120.0,10.0,null,200,null,52,true);
        return l.lapDistanceKm == 0.02 && l.lapAscentM == 2;
    }
    (:test) function testWakeHistory(logger as Test.Logger) as Boolean {
        var s = new TelemetrySession();
        var a = new Activity.Info();
        a.startTime = new Time.Moment(123); a.timerState = Activity.TIMER_STATE_ON; a.currentPower = 200;
        for (var i=1; i<=60; i+=1) { a.timerTime=i*1000; s.compute(a); }
        a.timerTime=0; a.startTime=null; s.compute(a);
        if (s.npVal != 200 || Storage.getValue("vg_ckpt_v2") == null) { return false; }
        a.startTime=new Time.Moment(123); a.timerTime=61000; s.compute(a);
        if (s.powerEngine.powerActiveSec != 61) { return false; }
        a.startTime=new Time.Moment(456); a.timerTime=1000; s.compute(a);
        return s.isRecording && s.powerEngine.powerActiveSec == 1;
    }
}
