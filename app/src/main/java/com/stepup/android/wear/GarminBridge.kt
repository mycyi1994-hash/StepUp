package com.stepup.android.wear

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.garmin.android.connectiq.ConnectIQ
import com.garmin.android.connectiq.IQApp
import com.garmin.android.connectiq.IQDevice
import com.stepup.android.core.ServiceLocator
import com.stepup.android.service.WalkSessionService
import com.stepup.watchlink.WatchLink
import com.stepup.watchlink.WatchRun
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import java.util.concurrent.CopyOnWriteArrayList

/**
 * 가민 워치(Connect IQ) 앱에 지금 러닝을 알리고 워치 버튼을 받는다(2026-12-09 사용자 "가민 판도 만들어줘").
 *
 * 가민 워치는 폰의 Garmin Connect 앱을 거쳐 이어진다 — 그 앱이 없으면 아무것도 하지 않는다(설치하라고 묻지도 않는다).
 * 보내는 값은 갤럭시 워치와 같다([WatchBridge.snapshot]). 가민은 블루투스가 느려 달리는 동안 5초마다 · 멈춤 · 끝남에만 보내고,
 * 워치 앱이 켜지며 [WatchLink.HELLO] 를 보내면 그때 바로 답한다.
 */
object GarminBridge {
    private const val GARMIN_CONNECT = "com.garmin.android.apps.connectmobile"
    private const val EVERY_MS = 5_000L

    @Volatile private var started = false
    @Volatile private var iq: ConnectIQ? = null
    private val devices = CopyOnWriteArrayList<IQDevice>()
    private val app = IQApp(WatchLink.GARMIN_APP_ID)
    private val main = Handler(Looper.getMainLooper())

    fun start(context: Context) {
        if (started) return
        val c = context.applicationContext
        if (!installed(c)) return
        started = true
        main.post {
            runCatching {
                val sdk = ConnectIQ.getInstance(c, ConnectIQ.IQConnectType.WIRELESS)
                sdk.initialize(c, false, object : ConnectIQ.ConnectIQListener {
                    override fun onSdkReady() {
                        iq = sdk
                        attach(c, sdk)
                    }
                    override fun onInitializeError(status: ConnectIQ.IQSdkErrorStatus) {
                        iq = null
                    }
                    override fun onSdkShutDown() {
                        iq = null
                    }
                })
            }
        }
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        scope.launch {
            var lastKey: String? = null
            var lastAt = 0L
            combine(WalkSessionService.state, ServiceLocator.stepRepository.todaySteps) { s, today -> WatchBridge.snapshot(s, today) }
                .distinctUntilChanged()
                .collect { run ->
                    val key = "${run.active}|${run.paused}|${run.saving}|${run.group}"
                    val now = System.currentTimeMillis()
                    val turn = key != lastKey
                    // 달리지 않을 때는 바뀐 순간에만 — 걸음이 늘 때마다 가민으로 보내지 않는다
                    if (!turn && (!run.active || now - lastAt < EVERY_MS)) return@collect
                    lastKey = key
                    lastAt = now
                    send(run)
                }
        }
    }

    private fun installed(c: Context): Boolean =
        runCatching { c.packageManager.getPackageInfo(GARMIN_CONNECT, 0) }.isSuccess

    private fun attach(c: Context, sdk: ConnectIQ) {
        val known = runCatching { sdk.knownDevices }.getOrNull().orEmpty()
        devices.clear()
        devices.addAll(known)
        known.forEach { device ->
            runCatching {
                sdk.registerForAppEvents(device, app) { _, _, messages, status ->
                    if (status != ConnectIQ.IQMessageStatus.SUCCESS) return@registerForAppEvents
                    messages.orEmpty().forEach { m ->
                        when (val cmd = m as? String) {
                            null -> Unit
                            WatchLink.HELLO -> send(now())
                            else -> WatchCommands.handle(c, cmd)
                        }
                    }
                }
            }
        }
    }

    private fun now(): WatchRun =
        WatchBridge.snapshot(WalkSessionService.state.value, ServiceLocator.stepRepository.todaySteps.value)

    private fun send(run: WatchRun) {
        val sdk = iq ?: return
        if (devices.isEmpty()) return
        val payload = run.toMap()
        main.post {
            devices.forEach { device ->
                runCatching {
                    if (sdk.getDeviceStatus(device) == IQDevice.IQDeviceStatus.CONNECTED) {
                        sdk.sendMessage(device, app, payload) { _, _, _ -> }
                    }
                }
            }
        }
    }
}
