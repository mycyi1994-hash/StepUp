package com.stepup.android.data.remote

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 저장된 로그인 세션을 읽고 쓰는 곳.
 *
 * 실제로는 기기 저장소([com.stepup.android.data.prefs.UserPrefs])지만,
 * 테스트에서 갈아끼울 수 있게 인터페이스로 둔다.
 */
interface AuthSessionStore {
    suspend fun load(): AuthSession?
    suspend fun save(session: AuthSession)
    suspend fun clear()
}

/**
 * 지금 누구로 로그인해 있는지를 관리한다.
 *
 * 하는 일은 하나다 — **요청할 때마다 쓸 수 있는 출입증을 내준다.**
 *
 * 로그인 수단은 구글 하나뿐이라 계정을 대신 만들어 줄 방법이 없다. 세션이
 * 없으면 사용자가 직접 로그인해야 한다.
 *
 * 갱신 실패를 네트워크 문제와 자격 만료로 갈라 두는 것이 중요하다. 지하철에서
 * 끊긴 것을 로그아웃으로 처리하면, 밖에 나왔을 때 이유도 모른 채 로그인
 * 화면을 다시 보게 된다.
 */
class SessionHolder(
    private val auth: SupabaseAuth,
    private val store: AuthSessionStore,
    private val now: () -> Long = { System.currentTimeMillis() / 1000 },
    /** 갱신 실패 뒤 쉬는 시간을 재는 시계(ms) — 폰 시계를 바꿔도 틀리지 않게 단조 시계. 검사에서 갈아끼운다 */
    private val monotonicMs: () -> Long = { System.nanoTime() / 1_000_000 },
) {

    // 여러 화면이 동시에 요청하면 갱신이 겹친다. 겹치면 한쪽의 refresh token 이
    // 무효가 되어 그 요청부터 로그아웃된다. 한 번에 하나만 들어가게 한다.
    private val mutex = Mutex()
    private data class SignIn(val userId: String, val at: Long, val seconds: Long)
    private var interactiveSignIn: SignIn? = null

    /** Background refresh and app restarts never count as a new interactive login. */
    suspend fun recentlySignedIn(userId: String): Boolean = mutex.withLock {
        val signIn = interactiveSignIn ?: return@withLock false
        signIn.userId == userId && store.load()?.user?.id == userId &&
            monotonicMs() - signIn.at in 0L until 300_000L && now() - signIn.seconds in 0L until 300L
    }

    private suspend fun persist(session: AuthSession): Boolean = try {
        store.save(session)
        true
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        // A failed secure write must not be reported as a successful login.
        false
    }

    /**
     * 네트워크 문제로 갱신하지 못한 때(단조 ms)와 그 까닭 — [REFRESH_PAUSE_MS] 동안은 다시 두드리지 않고 바로 "나중에"를
     * 돌려준다. 느린 연결에서는 갱신 한 번이 40초까지 걸리는데, 줄 서 있던 요청이 차례로 다시 갱신하면 그 곱만큼 막혔다
     * (2026-10-17 점검 "인터넷이 중간에 끊어졌을 때"). 잠금 안에서만 읽고 쓴다.
     */
    private var refreshFailure: Pair<Long, String>? = null

    /** 쓸 수 있는 출입증. 만료가 가까우면 갱신한다. */
    /**
     * @param minValiditySeconds 토큰이 적어도 이만큼은 살아 있어야 한다. 웹 지갑처럼 토큰을 넘겨
     *   한동안 쓰게 하는 곳은 넉넉히 준다(기본 2분이면 페이지에서 꺼내는 도중에 만료된다).
     */
    suspend fun accessToken(minValiditySeconds: Long = 120): TokenResult = mutex.withLock {
        val current = store.load()
            ?: return@withLock TokenResult.SignInRequired("로그인이 필요합니다")

        if (!current.needsRefresh(now(), minValiditySeconds)) {
            return@withLock TokenResult.Ok(current.accessToken, current.user?.id)
        }

        // 방금 연결 문제로 갱신하지 못했다 — 잠깐은 다시 두드리지 않는다
        refreshFailure?.let { (at, reason) ->
            if (monotonicMs() - at in 0 until REFRESH_PAUSE_MS) return@withLock TokenResult.Unavailable(reason)
        }

        when (val refreshed = auth.refresh(current.refreshToken)) {
            is AuthResult.Ok -> {
                refreshFailure = null
                // 갱신 응답에 user 가 빠져 오는 경우가 있다. 이전 값을 잃지 않게 이어 붙인다.
                val merged = refreshed.session.copy(
                    user = refreshed.session.user ?: current.user,
                )
                if (!persist(merged)) return@withLock TokenResult.Unavailable("로그인을 저장할 수 없습니다")
                TokenResult.Ok(merged.accessToken, merged.user?.id)
            }

            // 자격이 만료됐다. 다시 로그인하게 한다. 저장된 세션은 지우지
            // 않는다 — 네트워크가 잠깐 이상해 400 이 온 경우까지 지워 버리면
            // 멀쩡한 세션을 잃는다. 로그인에 성공하면 어차피 덮어써진다.
            is AuthResult.Rejected -> TokenResult.SignInRequired(refreshed.reason)

            is AuthResult.Retry -> {
                refreshFailure = monotonicMs() to refreshed.reason
                TokenResult.Unavailable(refreshed.reason)
            }
        }
    }

    /** 구글로 로그인한다. */
    suspend fun signInWithGoogle(idToken: String, nonce: String? = null): TokenResult =
        adopt { auth.signInWithGoogle(idToken, nonce) }

    /** 시험 계정(이메일 · 비밀번호)으로 로그인한다 — 테스트 · 개발 빌드의 로그인 화면에서만 부른다. */
    suspend fun signInWithPassword(email: String, password: String): TokenResult =
        adopt { auth.signInWithPassword(email, password) }

    private suspend fun adopt(signIn: suspend () -> AuthResult): TokenResult = mutex.withLock {
        when (val result = signIn()) {
            is AuthResult.Ok -> {
                val session = result.session
                refreshFailure = null
                if (!persist(session)) return@withLock TokenResult.Unavailable("로그인을 저장할 수 없습니다")
                interactiveSignIn = session.user?.id?.takeIf { it.isNotBlank() }?.let { SignIn(it, monotonicMs(), now()) }
                TokenResult.Ok(session.accessToken, session.user?.id)
            }
            is AuthResult.Rejected -> TokenResult.SignInRequired(result.reason)
            is AuthResult.Retry -> TokenResult.Unavailable(result.reason)
        }
    }

    /**
     * 서버가 [accessToken] 을 401 로 돌려보냈다. 다음 요청에서 갱신하게 만료로 표시한다.
     *
     * 폰 시계로는 아직 살아 있어도 서버가 거절했으면(시계 차이·세션 폐기) 그 판단이
     * 맞다. 표시하지 않으면 만료 시각이 지날 때까지 같은 토큰으로 401 만 받는다.
     * 그 사이 다른 요청이 이미 갱신했으면 새 토큰은 건드리지 않는다.
     */
    suspend fun markExpired(accessToken: String) {
        mutex.withLock {
            val current = store.load()
            if (current != null && current.accessToken == accessToken) {
                persist(current.copy(expiresAt = 0))
            }
        }
    }

    /** Optional observations must never refresh credentials or delay an authenticated request. */
    internal suspend fun observationToken(): String? =
        store.load()?.takeUnless { it.needsRefresh(now(), 60) }?.accessToken

    suspend fun currentUserId(): String? = store.load()?.user?.id

    /** 이 폰에 저장된 로그인의 사용자(아이디 · 이메일 · 익명 여부) — 연결된 계정 화면이 보인다. 갱신 · 네트워크 없음 */
    suspend fun currentUser(): AuthUser? = store.load()?.user

    /**
     * A local snapshot, including offline sessions; no refresh or account creation.
     * 잠금을 잡지 않는다 — 저장된 세션 하나를 읽을 뿐이다. 잠금을 기다리면 느린 연결에서 출입증 갱신(네트워크, 40초까지)이
     * 끝날 때까지 러닝 시작 · 저장 · 되살리기가 함께 멈췄다(2026-10-17 점검).
     */
    suspend fun recordingOwner(): String {
        val current = store.load() ?: return com.stepup.android.domain.RecordingOwner.GUEST
        return current.user?.id?.takeIf { it.isNotBlank() }
            ?.let(com.stepup.android.domain.RecordingOwner::account)
            ?: com.stepup.android.domain.RecordingOwner.LEGACY
    }

    /** 로그인한 적이 있는가. 첫 화면을 로그인으로 띄울지 정하는 근거다. */
    suspend fun isSignedIn(): Boolean = store.load() != null

    /** Clear durable state before any logout network I/O, serialized with refresh and adoption. */
    suspend fun signOut() = withContext(NonCancellable) {
        val session = mutex.withLock {
            refreshFailure = null
            interactiveSignIn = null
            try {
                store.load()
            } catch (_: Exception) {
                null
            } finally {
                store.clear()
            }
        }
        if (session != null) {
            // Offline logout still completes. Do not retain credentials in a retry queue.
            runCatching { withTimeoutOrNull(3_000L) { auth.logoutLocal(session) } }
        }
        Unit
    }

    companion object {
        /** 연결 문제로 갱신하지 못하면 이만큼(ms)은 다시 두드리지 않는다 */
        const val REFRESH_PAUSE_MS = 20_000L
    }
}

sealed interface TokenResult {
    data class Ok(val accessToken: String, val userId: String?) : TokenResult

    /** 지금은 안 되지만 나중에는 된다 — 네트워크·서버 문제 */
    data class Unavailable(val reason: String) : TokenResult

    /** 사용자가 직접 다시 로그인해야 한다 */
    data class SignInRequired(val reason: String) : TokenResult
}
