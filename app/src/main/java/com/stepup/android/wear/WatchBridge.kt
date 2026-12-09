package com.stepup.android.wear

import android.content.Context
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.PutDataRequest
import com.google.android.gms.wearable.Wearable
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.RunNotificationText
import com.stepup.android.service.RunGroup
import com.stepup.android.service.RunSaveStatus
import com.stepup.android.service.WalkSessionService
import com.stepup.android.service.WalkSessionState
import com.stepup.watchlink.WatchLink
import com.stepup.watchlink.WatchRun
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

/**
 * 갤럭시 워치(Wear OS) 앱에 지금 러닝을 알린다(2026-12-09 사용자 "갤럭시 워치 앱").
 *
 * 러닝 상태 · 오늘 걸음을 데이터 항목 하나([WatchLink.RUN_PATH])에 적는다 — 워치가 없으면 이 폰 안에만 남고 아무 데도 가지 않는다.
 * 거리 · 페이스는 잠금화면 알림과 같은 값([RunNotificationText]). 멈춤 · 다시 달리기 · 끝남은 바로, 달리는 중 숫자는 [EVERY_MS] 마다.
 * 이 폰에 구글 Play 서비스의 워치 연결이 없으면 한 번 실패한 뒤 멈춘다.
 */
object WatchBridge {
    /** 달리는 중 숫자를 다시 적는 간격 — 워치는 그 사이 시간을 스스로 흘린다 */
    private const val EVERY_MS = 5_000L

    @Volatile private var started = false

    fun start(context: Context) {
        if (started) return
        started = true
        val app = context.applicationContext
        val client = runCatching { Wearable.getDataClient(app) }.getOrNull() ?: return
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        scope.launch {
            var lastKey: String? = null
            var lastAt = 0L
            combine(WalkSessionService.state, ServiceLocator.stepRepository.todaySteps) { s, today -> snapshot(s, today) }
                .distinctUntilChanged()
                .collect { run ->
                    val key = "${run.active}|${run.paused}|${run.saving}|${run.group}"
                    val now = System.currentTimeMillis()
                    val turn = key != lastKey
                    // 숫자만 바뀌었으면 너무 자주 적지 않는다 — 걸음 하나마다 블루투스로 보내지 않게
                    if (!turn && now - lastAt < EVERY_MS) return@collect
                    val failure = runCatching {
                        val req = PutDataRequest.create(WatchLink.RUN_PATH).setData(run.copy(at = now).encode())
                        if (turn) req.setUrgent()
                        Tasks.await(client.putDataItem(req), 10, java.util.concurrent.TimeUnit.SECONDS)
                    }.exceptionOrNull()
                    if (failure != null && noWearApi(failure)) {
                        // 이 폰의 구글 Play 서비스에 워치 연결 기능이 없다 — 더 하지 않는다
                        scope.coroutineContext[kotlinx.coroutines.Job]?.cancel()
                        return@collect
                    }
                    if (failure != null) return@collect
                    lastKey = key
                    lastAt = now
                }
        }
        // 숫자가 그대로여도(멈춤 등) 가끔 다시 적어 워치가 "폰 소식 없음"으로 보지 않게 한다
        scope.launch {
            while (true) {
                delay(60_000L)
                if (WalkSessionService.state.value.isActive) {
                    runCatching {
                        val s = snapshot(WalkSessionService.state.value, ServiceLocator.stepRepository.todaySteps.value)
                        Tasks.await(
                            client.putDataItem(PutDataRequest.create(WatchLink.RUN_PATH).setData(s.copy(at = System.currentTimeMillis()).encode())),
                            10, java.util.concurrent.TimeUnit.SECONDS,
                        )
                    }
                }
            }
        }
    }

    private fun noWearApi(e: Throwable): Boolean {
        val api = (e.cause ?: e) as? com.google.android.gms.common.api.ApiException ?: return false
        return api.statusCode == com.google.android.gms.common.api.CommonStatusCodes.API_NOT_CONNECTED
    }

    internal fun snapshot(s: WalkSessionState, todaySteps: Int): WatchRun {
        if (!s.isActive) {
            return WatchRun(saving = s.saveStatus == RunSaveStatus.SAVING, todaySteps = todaySteps)
        }
        val group = s.group != RunGroup.NONE
        val km = RunNotificationText.km(s.startedAt, s.gpsKm, s.steps, group)
        return WatchRun(
            active = true,
            paused = s.isPaused,
            saving = s.saveStatus == RunSaveStatus.SAVING,
            elapsedSec = s.elapsedSec,
            km = RunNotificationText.distance(km),
            pace = RunNotificationText.pace(s.elapsedSec, km).orEmpty(),
            runSteps = s.steps,
            todaySteps = todaySteps,
            group = group,
        )
    }
}
