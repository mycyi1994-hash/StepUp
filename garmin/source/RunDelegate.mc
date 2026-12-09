import Toybox.Lang;
import Toybox.WatchUi;

// START(선택) = 일시정지 / 다시 달리기, MENU(길게 위 버튼 · 길게 누르기) = 끝내기(묻고). 뒤로 = 앱 닫기(러닝은 폰에서 계속)
class RunDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() {
        var run = getApp().run;
        if (!field(run, "a", false)) {
            return false;
        }
        getApp().send(field(run, "p", false) ? "resume" : "pause");
        return true;
    }

    function onMenu() {
        var run = getApp().run;
        // 크루 · 번개 러닝은 폰에서 끝낸다(폰이 끝내기 전에 확인을 묻는 러닝)
        if (!field(run, "a", false) || field(run, "g", false)) {
            return false;
        }
        WatchUi.pushView(
            new WatchUi.Confirmation(WatchUi.loadResource(Rez.Strings.StopAsk)),
            new StopConfirmDelegate(),
            WatchUi.SLIDE_IMMEDIATE
        );
        return true;
    }
}

class StopConfirmDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response) {
        if (response == WatchUi.CONFIRM_YES) {
            getApp().send("stop");
        }
        return true;
    }
}
