package com.stepup.android

import android.app.Application
import com.stepup.android.core.AppLocale
import com.stepup.android.core.AppTheme
import com.stepup.android.core.ServiceLocator
import com.stepup.android.push.GoalReminderWorker
import com.stepup.android.push.PushService
import com.stepup.android.sync.SessionUploadWorker
import kotlinx.coroutines.runBlocking

class StepUpApp : Application() {

    override fun onCreate() {
        super.onCreate()
        ServiceLocator.init(this)
        // 첫 화면이 그려지기 전에 언어를 확정해야 리소스가 한 번에 맞는 언어로 읽힌다.
        // DataStore 한 건 읽기라 시작 시간에 미치는 영향은 미미하다.
        // 저장소를 못 읽더라도 언어 하나 때문에 앱이 죽으면 안 되므로 기기 설정으로 넘어간다.
        val saved = runCatching { runBlocking { ServiceLocator.userPrefs.languageNow() } }
            .getOrDefault(AppLocale.SYSTEM)
        AppLocale.bootstrap(this, saved)
        // 테마도 같은 이유로 첫 프레임 전에 확정한다. 나중에 정하면 어둡게
        // 쓰는 사람이 앱을 켤 때마다 흰 화면이 한 번 번쩍인다.
        val theme = runCatching { runBlocking { ServiceLocator.userPrefs.themeModeNow() } }
            .getOrDefault("")
        AppTheme.bootstrap(theme)
        // 접속 코드 문(0079) — 마지막으로 받은 상태로 첫 화면을 정한다(연결 없이 켜도 들어온 사람을 다시 막지 않게)
        com.stepup.android.core.AccessGate.load(this)
        // 푸시 주소를 서버에 적어 둔다. 로그인 전이면 서버가 받지 않고, 로그인하면
        // 로그인 화면이 다시 부른다. 네트워크를 쓰므로 첫 화면을 기다리게 하지 않는다.
        PushService.createChannel(this)
        // 크루 러닝이 출발했는데 앱이 뒤에 있으면 알린다 — 뒤에서는 러닝 서비스를 켤 수 없어, 눌러 앱을 열면 출발 2분 안에 켠다
        runCatching { com.stepup.android.service.CrewStartAlert.attach(this, ServiceLocator.crewRepository) }
        ServiceLocator.pushRegistrar.syncInBackground()
        // 잔고 · 신발 · 에너지는 서버가 정본이다 — 켤 때마다 한 번 맞춘다
        ServiceLocator.refreshEconomyInBackground()
        // 목표 알림 — 매일 저녁 한 번. 켜고 끄는 것은 일꾼이 알림 설정을 읽어 정한다.
        GoalReminderWorker.createChannel(this)
        runCatching { GoalReminderWorker.schedule(this) }
        // 걸음 일꾼 — 앱을 켜지 않아도 한 시간마다 하루 걸음을 채우고 올린다(구글 Play 서비스의 걸음 기록, 2026-11-26)
        runCatching { com.stepup.android.sensor.DailyStepsWorker.schedule(this) }
        // 올리지 못한 러닝이 남아 있으면 다시 올린다. 로그아웃 중이었거나 끝난 직후
        // 앱이 죽었으면, 다음 러닝을 끝낼 때까지 아무도 이 일을 예약하지 않는다.
        runCatching { SessionUploadWorker.schedule(this) }
        // 테스트 APK 스스로 업데이트 — 앱이 꺼져 있어도 1시간마다 새 빌드를 묻는다(test-apk 빌드에서만)
        com.stepup.android.core.TestUpdates.attach(this)
        // 갤럭시 워치 앱에 지금 러닝을 알린다 — 워치가 없으면 이 폰 안에만 적히고 끝난다(wear/WatchBridge)
        runCatching { com.stepup.android.wear.WatchBridge.start(this) }
        // 가민 워치도 — 폰에 Garmin Connect 앱이 있을 때만(wear/GarminBridge)
        runCatching { com.stepup.android.wear.GarminBridge.start(this) }
        // 인터넷이 다시 되면 위의 일(푸시 주소 · 잔고 맞추기 · 러닝 올리기)을 한 번 더 한다 — 앱을 다시 켤 때까지 기다리지 않게.
        // 보이는 지도는 끊긴 동안 못 받은 타일을 다시 받고, 크루 달리기 · 대기실은 기다리지 않고 방을 다시 묻는다
        com.stepup.android.core.NetworkWatch.start(this) {
            ServiceLocator.pushRegistrar.syncInBackground()
            ServiceLocator.refreshEconomyInBackground()
            runCatching { SessionUploadWorker.schedule(this) }
            com.stepup.android.ui.components.MapTiles.networkBack()
            runCatching { ServiceLocator.crewRepository.wakeParty() }
        }
    }
}
