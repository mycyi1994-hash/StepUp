package com.stepup.android.data.repo

import com.stepup.android.data.remote.LiteApi
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.domain.RecordingOwner
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteRun
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * LITE 계정 사본(1차 약속 LITE-CONTRACT) — 라이트 메인의 포인트 칩 · 내 정보 · 내 신발이 같은 값을 본다.
 *
 * 라이트로 들어오면(로그인 뒤 · PRO 에서 바꾼 뒤) 계정마다 한 번 [ensureJoined](lite_join — 없으면 라이트 계정 + 기본 신발을 만든다,
 * 여러 번 불러도 하나) 뒤 [refresh](lite_me). 라이트 화면으로 돌아올 때 · 러닝을 올린 뒤 [refresh] 한다.
 * 서버에 라이트 함수가 없으면 [missing] — 화면은 라이트 숫자를 숨긴다. 다른 계정으로 바뀌면 앞 계정 값을 보이지 않는다.
 */
class LiteRepository(
    private val join: suspend () -> LiteCall<LiteMe>,
    private val fetchMe: suspend () -> LiteCall<LiteMe>,
    private val fetchRuns: suspend (limit: Int, before: Long?) -> LiteCall<List<LiteRun>>,
    private val fetchRun: suspend (id: String) -> LiteCall<LiteRun>,
    /** 지금 계정(기록 주인) — 로그인 전이면 묻지 않는다 */
    private val owner: suspend () -> String = { RecordingOwner.LEGACY },
    /** 라이트 계정만 지우기(lite_account_delete) */
    private val delete: suspend () -> LiteCall<Unit> = { LiteCall.Failed },
    /** 이 폰에 남은 이 계정의 라이트 러닝 줄을 지운다 — 지운 계정의 러닝이 새 라이트 계정으로 올라가지 않게 */
    private val forgetLocalRuns: suspend (owner: String) -> Unit = {},
) {
    private val _me = MutableStateFlow<LiteMe?>(null)

    /** 마지막으로 받은 내 라이트 계정 — 아직 못 읽었거나 · 함수가 없거나 · 로그인 전이면 null(숫자를 숨긴다) */
    val me: StateFlow<LiteMe?> = _me.asStateFlow()

    private val _missing = MutableStateFlow(false)

    /** 서버에 라이트 함수가 없다 — 앱이 켜진 동안 다시 묻지 않는다 */
    val missing: StateFlow<Boolean> = _missing.asStateFlow()

    /** [me] 가 누구의 값인가 · 이 앱이 켜진 동안 lite_join 을 마친 계정 */
    @Volatile private var meOwner: String? = null
    @Volatile private var joinedOwner: String? = null

    private val lock = Mutex()

    /** 지금 계정 — 로그인한 계정만(로그인 전이면 null) */
    private suspend fun account(): String? =
        runCatching { owner() }.getOrNull()?.takeIf { RecordingOwner.userId(it) != null }

    /** 이 계정으로 라이트에 처음 들어왔다 — lite_join 한 번(이 앱이 켜진 동안 계정마다). 받은 값을 [me] 로 */
    suspend fun ensureJoined(): LiteMe? {
        if (_missing.value) return null
        val who = account() ?: return null
        return lock.withLock {
            if (joinedOwner == who) return@withLock _me.value?.takeIf { meOwner == who }
            val result = join()
            if (account() != who) return@withLock null
            apply(who, result, joined = true)
        }
    }

    /** lite_me 를 다시 읽는다 — 받은 값(끊겼으면 이 계정의 아는 값) */
    suspend fun refresh(): LiteMe? {
        if (_missing.value) return null
        val who = account() ?: return null
        // 이 계정으로 아직 가입을 마치지 않았다 — lite_me 보다 lite_join 이 먼저(없는 계정을 0 으로 보이지 않게)
        if (joinedOwner != who) return ensureJoined()
        return lock.withLock {
            val result = fetchMe()
            if (account() != who) return@withLock null
            apply(who, result, joined = false)
        }
    }

    private fun apply(who: String, result: LiteCall<LiteMe>, joined: Boolean): LiteMe? = when (result) {
        is LiteCall.Ok -> {
            meOwner = who
            if (joined) joinedOwner = who
            _me.value = result.value
            result.value
        }
        LiteCall.Missing -> {
            _missing.value = true
            _me.value = null
            null
        }
        LiteCall.SignIn -> {
            _me.value = null
            null
        }
        LiteCall.Failed -> _me.value?.takeIf { meOwner == who }
    }

    /** 내 러닝 — 최근부터 한 장([LiteApi.PAGE]). [before] 를 주면 그 앞 장 */
    suspend fun runs(before: Long? = null, limit: Int = LiteApi.PAGE): LiteCall<List<LiteRun>> {
        if (_missing.value) return LiteCall.Missing
        if (account() == null) return LiteCall.SignIn
        return fetchRuns(limit, before).also { if (it == LiteCall.Missing) _missing.value = true }
    }

    /** 러닝 하나(경로 · 까닭까지) */
    suspend fun run(id: String): LiteCall<LiteRun> {
        if (_missing.value) return LiteCall.Missing
        if (account() == null) return LiteCall.SignIn
        return fetchRun(id).also { if (it == LiteCall.Missing) _missing.value = true }
    }

    /**
     * 라이트 계정만 지운다(라이트 설정 › 연결된 계정) — 서버가 지웠다고 답한 뒤에만 이 폰의 라이트 값 · 라이트 러닝 줄을 지운다.
     * 프로 계정 · 로그인 · 판(LITE)은 그대로 — 다음에 라이트 화면이 다시 읽을 때 lite_join 이 새 라이트 계정을 만든다.
     */
    suspend fun deleteAccount(): LiteDeletion {
        val who = account() ?: return LiteDeletion.SignIn
        return lock.withLock {
            when (delete()) {
                is LiteCall.Ok -> {
                    runCatching { forgetLocalRuns(who) }
                    forgetAccount()
                    LiteDeletion.Deleted
                }
                LiteCall.SignIn -> LiteDeletion.SignIn
                LiteCall.Missing, LiteCall.Failed -> LiteDeletion.Failed
            }
        }
    }

    /** 로그아웃 · 계정 바뀜 — 앞 계정의 라이트 값을 비운다 */
    fun forgetAccount() {
        _me.value = null
        meOwner = null
        joinedOwner = null
    }

    companion object {
        /** 앱에 하나 — 서버 · 로그인은 ServiceLocator 의 것을 쓴다(처음 부를 때 만든다) */
        val shared: LiteRepository by lazy {
            val locator = com.stepup.android.core.ServiceLocator
            val api = LiteApi(locator.server)
            LiteRepository(
                join = { api.join() },
                fetchMe = { api.me() },
                fetchRuns = { limit, before -> api.runs(limit, before) },
                fetchRun = { id -> api.run(id) },
                owner = { locator.sessionHolder.recordingOwner() },
                delete = { api.deleteAccount() },
                forgetLocalRuns = { who -> locator.database.liteRunDao().deleteFor(who) },
            )
        }
    }
}

/** 라이트 계정 지우기의 결과 */
enum class LiteDeletion {
    /** 서버가 지웠다 — 이 폰의 라이트 값도 지웠다 */
    Deleted,

    /** 지우지 못했다(끊김 · 서버에 함수 없음 · 라이트 꺼짐) — 다시 눌러도 된다(지우기는 여러 번 해도 같다) */
    Failed,

    /** 다시 로그인해야 한다 */
    SignIn,
}
