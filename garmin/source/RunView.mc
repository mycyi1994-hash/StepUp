import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// 폰 소식이 이만큼 없으면(달리는 중) 끊긴 것으로 본다(ms)
const STALE_MS = 90000;
// 폰 소식이 끊겨도 시간을 이만큼까지만 스스로 흘린다(ms) — WatchRun.MAX_DRIFT_MS 와 같다
const MAX_DRIFT_MS = 60000;

const NAVY = 0x070B14;
const BLUE = 0x3D74FA;
const DIM = 0x8A93A6;

class RunView extends WatchUi.View {
    var timer = null;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        timer = new Timer.Timer();
        timer.start(method(:tick), 1000, true);
    }

    function onHide() {
        if (timer != null) {
            timer.stop();
            timer = null;
        }
    }

    function tick() {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        var app = getApp();
        var run = app.run;
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        dc.setColor(Graphics.COLOR_WHITE, NAVY);
        dc.clear();

        if (run == null) {
            message(dc, WatchUi.loadResource(Rez.Strings.Waiting));
            return;
        }
        var active = field(run, "a", false);
        var saving = field(run, "s", false);
        if (saving && !active) {
            message(dc, WatchUi.loadResource(Rez.Strings.Saving));
            return;
        }
        if (!active) {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.28, Graphics.FONT_SMALL, WatchUi.loadResource(Rez.Strings.TodaySteps), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.48, Graphics.FONT_NUMBER_MEDIUM, field(run, "ts", 0).toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.72, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.IdleHint), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var paused = field(run, "p", false);
        var group = field(run, "g", false);
        var since = System.getTimer() - app.receivedAt;
        var sec = field(run, "e", 0);
        if (!paused && !saving) {
            var drift = since < 0 ? 0 : (since > MAX_DRIFT_MS ? MAX_DRIFT_MS : since);
            sec = sec + drift / 1000;
        }

        // 위 상태 줄
        var top = "";
        var topColor = BLUE;
        if (since > STALE_MS) {
            top = WatchUi.loadResource(Rez.Strings.Lost);
            topColor = 0xFF8A80;
        } else if (saving) {
            top = WatchUi.loadResource(Rez.Strings.Saving);
        } else if (paused) {
            top = WatchUi.loadResource(Rez.Strings.Paused);
        }
        dc.setColor(topColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.2, Graphics.FONT_XTINY, top, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // 달린 시간
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.38, Graphics.FONT_NUMBER_MEDIUM, clock(sec), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // 거리 · 페이스
        var pace = field(run, "pc", "");
        if (pace.equals("")) {
            pace = "-";
        }
        dc.drawText(w * 0.3, h * 0.6, Graphics.FONT_MEDIUM, field(run, "km", "0.00"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(w * 0.7, h * 0.6, Graphics.FONT_MEDIUM, pace, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.3, h * 0.7, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.Km), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(w * 0.7, h * 0.7, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.Pace), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // 버튼 안내
        var hint = group ? WatchUi.loadResource(Rez.Strings.GroupHint) : WatchUi.loadResource(Rez.Strings.ButtonsHint);
        dc.drawText(cx, h * 0.84, Graphics.FONT_XTINY, hint, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function message(dc, text) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_SMALL, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function clock(sec) {
        var s = sec < 0 ? 0 : sec;
        if (s >= 3600) {
            return (s / 3600).toString() + ":" + ((s % 3600) / 60).format("%02d") + ":" + (s % 60).format("%02d");
        }
        return (s / 60).toString() + ":" + (s % 60).format("%02d");
    }
}
