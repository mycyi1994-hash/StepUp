package com.stepup.android.wear

import android.content.Intent
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService
import com.stepup.android.service.RunGroup
import com.stepup.android.service.WalkSessionService
import com.stepup.watchlink.WatchLink

/**
 * 워치에서 누른 일시정지 · 다시 달리기 · 정지를 폰 러닝에 전한다.
 *
 * 달리는 중일 때만 — 러닝 서비스가 전경에 떠 있으니 뒤에서도 서비스에 명령을 보낼 수 있다. 시작은 워치에서 하지 않는다
 * (출발 전 신발 점검을 거쳐야 하고, 안드로이드가 뒤에서 위치 러닝을 켜는 것을 막는다). 크루 · 번개 러닝은 워치에서 끝내지 않는다
 * (폰이 끝내기 전에 확인을 묻는 러닝이다). 같은 앱 · 같은 서명의 워치에서만 온다(구글 Play 서비스가 가른다).
 */
class WatchCommandService : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        val s = WalkSessionService.state.value
        if (!s.isActive) return
        val action = when (event.path) {
            WatchLink.CMD_PAUSE -> WalkSessionService.ACTION_PAUSE.takeIf { !s.isPaused }
            WatchLink.CMD_RESUME -> WalkSessionService.ACTION_RESUME.takeIf { s.isPaused }
            WatchLink.CMD_STOP -> WalkSessionService.ACTION_STOP.takeIf { s.group == RunGroup.NONE }
            else -> null
        } ?: return
        runCatching { startService(Intent(this, WalkSessionService::class.java).setAction(action)) }
    }
}
