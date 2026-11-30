package com.stepup.android.core

import com.stepup.android.data.remote.AccessStatusRow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * 접속 코드 문(서버 0079) — 앱이 지금 막혀 있는가를 한곳에서 안다(안드로이드 · iOS 같은 코드).
 * 기기에 남기기 · 되살리기는 앱이 한다([persist] · [restore] — 안드로이드 설정 파일 stepup_access, AndroidGlue.kt).
 */
object AccessGate {
    private val _state = MutableStateFlow<AccessStatusRow?>(null)

    /** 마지막으로 안 상태 — null 이면 아직 모른다 */
    val state: StateFlow<AccessStatusRow?> = _state.asStateFlow()

    private val _checked = MutableStateFlow(false)

    /** 지금 계정의 상태를 서버에서 받았는가 — 로그인 직후 첫 답을 기다리는 동안은 false(코드 창 대신 불러오는 중을 보인다) */
    val checked: StateFlow<Boolean> = _checked.asStateFlow()

    private val _failed = MutableStateFlow(false)

    /** 로그인한 채로 마지막에 물었을 때 답을 못 받았는가 — 코드 창의 "다시 확인" */
    val failed: StateFlow<Boolean> = _failed.asStateFlow()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    private var lastServerAsk = 0L

    /** 받은 문 상태를 기기에 남긴다(상태 · 계정의 답인가) — 앱이 정한다 */
    var persist: (AccessStatusRow, Boolean) -> Unit = { _, _ -> }

    /** 막혀 있다가 열렸을 때 — 막혀 있는 동안 403 으로 못 한 로그인 뒤 일(푸시 주소 · 잔고 · 신발 · 남은 러닝 올리기)을 다시 한다. 앱이 정한다 */
    var afterGranted: () -> Unit = {}

    /** 앱이 켜질 때 기기에 남은 값 — 마지막으로 안 상태를 먼저 보인다 */
    fun restore(row: AccessStatusRow, checked: Boolean) {
        _state.value = row
        _checked.value = checked
    }

    /** iOS 뿌리처럼 바로 받은 값을 넣는다 */
    fun set(row: AccessStatusRow?) {
        if (row != null) _state.value = row
    }

    /** 다시 묻는다 — 로그인했으면 내 상태, 아니면 문만. 못 받으면 아는 값을 그대로 둔다 */
    suspend fun refresh(): AccessStatusRow? {
        val api = AppServices.accessApi
        if (!api.isConfigured) {
            // 서버 없는 빌드 — 기다릴 답이 없다
            _checked.value = true
            return _state.value
        }
        var signedIn = false
        val fresh = try {
            signedIn = AppServices.sessionHolder.isSignedIn()
            if (signedIn) {
                (api.status() as? com.stepup.android.data.remote.ServerResult.Ok)?.value
            } else {
                (api.mode() as? com.stepup.android.data.remote.ServerResult.Ok)?.value?.let { AccessStatusRow(mode = it, granted = it == "OPEN") }
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            null
        }
        // 묻는 사이에 로그인했으면 로그인 전 답(문만)은 버린다 — 로그인 뒤 답을 기다리게 둔다
        if (!signedIn && runCatching { AppServices.sessionHolder.isSignedIn() }.getOrDefault(false)) return _state.value
        if (signedIn) _failed.value = fresh == null
        if (fresh != null) {
            val before = _state.value
            _state.value = fresh
            // 로그인 안 한 답(문만)은 계정의 답이 아니다 — 로그인하면 다시 기다린다
            _checked.value = signedIn
            persist(fresh, signedIn)
            if (signedIn && before?.blocked == true && !fresh.blocked) runCatching { afterGranted() }
        }
        return _state.value
    }

    /**
     * 서버가 요청을 403 access_required 로 막았다 — 권한을 다시 묻는다(코드를 넣은 뒤 사본이 늦었을 수 있다).
     * 30초에 한 번만, 기다리지 않고.
     */
    fun onServerBlocked() {
        val now = com.stepup.android.domain.epochMillis()
        if (now - lastServerAsk < SERVER_ASK_GAP_MS) return
        lastServerAsk = now
        scope.launch { runCatching { refresh() } }
    }

    private const val SERVER_ASK_GAP_MS = 30_000L

    /** 로그아웃 · 다른 계정 — 앞 계정의 권한을 들고 있지 않게 */
    fun forget() {
        _state.value = _state.value?.let { AccessStatusRow(mode = it.mode, granted = it.mode == "OPEN") }
        _checked.value = false
        _failed.value = false
    }
}

/** 막혀 있는가 — 문이 닫혔고 권한이 없다 */
val AccessStatusRow.blocked: Boolean get() = mode != "OPEN" && !granted
