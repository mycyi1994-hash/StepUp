// StepUp 가민 워치 앱(Connect IQ) — 폰 StepUp 의 지금 러닝을 보이고 일시정지 · 다시 달리기 · 끝내기를 보낸다.
// 기록 · 보상 셈은 모두 폰이 한다. 폰과는 Garmin Connect 앱을 거쳐 메시지로 주고받는다(폰 쪽 wear/GarminBridge.kt).
// 받는 값의 칸 이름은 watchlink/WatchLink.kt 의 WatchRun.toMap() 과 같다.
import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class StepUpApp extends Application.AppBase {
    // 폰이 보낸 마지막 러닝(Dictionary) — 아직 못 받았으면 null
    var run = null;
    // 그것을 받은 때(System.getTimer, ms)
    var receivedAt = 0;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
        Communications.registerForPhoneAppMessages(method(:onPhone));
        // 켜졌다고 알린다 — 폰은 바로 지금 러닝을 답한다
        send("hello");
    }

    function onStop(state) {
    }

    function getInitialView() {
        var view = new RunView();
        return [view, new RunDelegate()];
    }

    function onPhone(msg) {
        var data = msg.data;
        if (data instanceof Dictionary) {
            run = data;
            receivedAt = System.getTimer();
            WatchUi.requestUpdate();
        }
    }

    // "pause" · "resume" · "stop" · "hello"
    function send(command) {
        Communications.transmit(command, null, new SendListener());
    }
}

class SendListener extends Communications.ConnectionListener {
    function initialize() {
        ConnectionListener.initialize();
    }

    function onComplete() {
    }

    function onError() {
    }
}

function getApp() {
    return Application.getApp() as StepUpApp;
}

// 칸 하나를 읽는다 — 없으면 기본값
function field(run, key, fallback) {
    if (run == null) {
        return fallback;
    }
    var v = run.get(key);
    return v == null ? fallback : v;
}
