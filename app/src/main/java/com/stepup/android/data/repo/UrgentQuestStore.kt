package com.stepup.android.data.repo

import android.content.Context
import android.content.SharedPreferences
import com.stepup.android.data.remote.ChallengeResult
import com.stepup.android.data.remote.UrgentQuestApi
import com.stepup.android.domain.QuestBoxOpen
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestNow
import com.stepup.android.domain.UrgentQuestResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 긴급 퀘스트(서버 0146) — 번개러닝 칸의 카드 · 자동 출발 · 달리는 중 카드 · 결과 · 상자가 같은 값을 본다.
 * 번개러닝 칸이 보이는 동안 · 참여한 퀘스트의 출발 무렵 · 동기화 때 [refresh]. [api] 가 없으면(앱 시작 전 · 화면 검사) 아무것도 하지 않는다.
 * 서버가 이 사람에게 열지 않았거나(꺼짐 · 시험 계정 아님 · 예전 앱) 함수가 없으면 [state] 의 enabled 가 false — 카드를 그리지 않는다.
 *
 * 참여한 퀘스트의 출발 창은 폰에도 적어 둔다([questOf]) — 퀘스트가 서버 목록에서 내려간 뒤(출발 + 제한 + 30분)에도
 * 그 창에 시작한 러닝을 퀘스트 러닝으로 알아보게(결과 화면 · 기록). 퀘스트 러닝인지는 결국 서버가 정한다.
 */
object UrgentQuestStore {
    @Volatile
    var api: UrgentQuestApi? = null

    @Volatile
    private var prefs: SharedPreferences? = null

    @Volatile
    private var appContext: Context? = null

    /** 계정이 바뀔 때마다 하나 오른다 — 앞 계정의 늦게 온 답을 버린다 */
    @Volatile
    private var generation = 0

    private val _state = MutableStateFlow<UrgentQuestNow?>(null)
    val state: StateFlow<UrgentQuestNow?> = _state.asStateFlow()

    @Volatile
    private var missing = false
    private val lock = Mutex()

    fun attach(context: Context) {
        appContext = context.applicationContext
        prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    /** 화면 검사 · 기기 검사가 값을 넣는다 */
    fun set(value: UrgentQuestNow?) {
        _state.value = value
        value?.quest?.let(::remember)
        value?.takeIf { it.enabled }?.quest?.let(::keepAlarm)
    }

    /**
     * 출발 알람을 서버 값에 맞춘다 — 참여했고 출발 전이면 다시 맞추고(재부팅 · 다른 기기에서 참여), 모집 중인데 참여하지 않았으면 거둔다
     * (다른 기기에서 취소). 참여할 때 한 번만 맞추면 재부팅하면 알람이 사라졌다
     */
    private fun keepAlarm(q: UrgentQuest) {
        val ctx = appContext ?: return
        if (System.currentTimeMillis() >= q.startLocal) return
        runCatching {
            if (q.isJoined) com.stepup.android.service.UrgentQuestAlert.schedule(ctx, q)
            else com.stepup.android.service.UrgentQuestAlert.cancel(ctx)
        }
    }

    /** 지금 퀘스트 — 서버가 열지 않았으면 null */
    val quest: UrgentQuest? get() = _state.value?.takeIf { it.enabled }?.quest

    suspend fun refresh(): UrgentQuestNow? {
        val a = api ?: return _state.value
        if (missing) return null
        val gen = generation
        return lock.withLock {
            val r = a.now()
            // 기다리는 사이 로그아웃했다 — 앞 계정의 퀘스트를 되살리지 않는다
            if (gen != generation) return@withLock null
            when (r) {
                is ChallengeResult.Ok -> set(r.value)
                ChallengeResult.Missing -> { missing = true; _state.value = null }
                else -> Unit
            }
            _state.value
        }
    }

    suspend fun join(join: Boolean): ChallengeResult<UrgentQuest> = card { a, q -> a.join(q.id, join) }.also { r ->
        // 취소했으면 적어 둔 창도 지운다 — 그 시각에 혼자 달린 러닝을 퀘스트로 보이지 않게
        if (r is ChallengeResult.Ok && !r.value.isJoined) forget(r.value.id)
    }

    /** 달리는 중 — 거리를 알리고 순위를 받는다(보기만. 완주는 러닝을 올릴 때 서버가 본다) */
    suspend fun ping(km: Double): ChallengeResult<UrgentQuest> = card { a, q -> a.ping(q.id, km) }

    suspend fun setNotify(on: Boolean): Boolean {
        val a = api ?: return false
        val ok = a.notify(on) is ChallengeResult.Ok
        if (ok) _state.value = _state.value?.copy(notify = on)
        return ok
    }

    suspend fun result(startedAt: Long): UrgentQuestResult? = (api?.result(startedAt) as? ChallengeResult.Ok)?.value

    suspend fun openBox(request: String): ChallengeResult<QuestBoxOpen> = api?.openBox(request) ?: ChallengeResult.Failed

    /**
     * 이 시각에 시작한 러닝이 퀘스트 러닝인가(서버와 같은 창 — [UrgentQuest.covers]).
     * 지금 퀘스트가 없으면 폰에 적어 둔 마지막 참여 창으로 본다.
     */
    fun isQuestRun(startedAt: Long): Boolean = questOf(startedAt) != null

    /** [startedAt] 를 덮는 참여한 퀘스트 — 지금 값 또는 적어 둔 창(id · km · 제한 시간 · 출발 시각만) */
    fun questOf(startedAt: Long): UrgentQuest? {
        if (startedAt <= 0L) return null
        quest?.takeIf { it.covers(startedAt) }?.let { return it }
        val p = prefs ?: return null
        val id = p.getLong(K_ID, 0L).takeIf { it > 0 } ?: return null
        val saved = UrgentQuest(
            id = id, state = com.stepup.android.domain.UrgentQuestState.ENDED,
            openAt = p.getLong(K_START, 0L), startAt = p.getLong(K_START, 0L),
            deadline = p.getLong(K_DEADLINE, 0L), lateUntil = p.getLong(K_LATE, 0L),
            km = p.getFloat(K_KM, 3f).toDouble(), limitMin = p.getInt(K_LIMIT, 60),
            joined = 0, running = 0, finished = 0, runners = 0,
            me = com.stepup.android.domain.UrgentQuestMe(),
        )
        return saved.takeIf { it.covers(startedAt) }
    }

    /**
     * 로그아웃 전 — 이 계정이 참여한 퀘스트가 아직 출발 전이면 참여를 취소한다(2026-12-14 사용자: 로그아웃한 계정이 참여 인원에 남았다).
     * 로그인이 남아 있을 때 부른다. 끊겼으면 그대로 넘어간다(서버에는 참여가 남는다).
     */
    suspend fun leaveBeforeSignOut() {
        val a = api ?: return
        val q = quest ?: refresh()?.takeIf { it.enabled }?.quest ?: return
        if (!q.isJoined || System.currentTimeMillis() >= q.startLocal) return
        if (a.join(q.id, false) is ChallengeResult.Ok) forget(q.id)
    }

    fun forgetAccount() {
        generation++
        missing = false
        _state.value = null
        prefs?.edit()?.clear()?.apply()
        // 앞 계정이 맞춘 출발 알람도 거둔다(다음 계정에게 울리지 않게)
        appContext?.let { ctx -> runCatching { com.stepup.android.service.UrgentQuestAlert.cancel(ctx) } }
    }

    /**
     * 이 퀘스트의 러닝을 이 폰에서 켰다 — 앱이 다시 떠도 · 러닝을 멈춘 뒤 서버 답(recorded)이 오기 전에도 두 번째로 켜지 않게(점검).
     * 계정이 바뀌면 [forgetAccount] 가 지운다
     */
    fun markRan(questId: Long) {
        prefs?.edit()?.putLong(K_RAN, questId)?.apply()
    }

    fun ranLocally(questId: Long): Boolean = questId > 0 && prefs?.getLong(K_RAN, 0L) == questId

    private suspend fun card(call: suspend (UrgentQuestApi, UrgentQuest) -> ChallengeResult<UrgentQuest>): ChallengeResult<UrgentQuest> {
        val a = api ?: return ChallengeResult.Failed
        val q = quest ?: return ChallengeResult.Failed
        val gen = generation
        return lock.withLock {
            val r = call(a, q)
            if (r is ChallengeResult.Ok && gen == generation) {
                _state.value = _state.value?.copy(quest = r.value)
                remember(r.value)
            }
            r
        }
    }

    private fun remember(q: UrgentQuest) {
        if (!q.isJoined) return
        prefs?.edit()
            ?.putLong(K_ID, q.id)?.putLong(K_START, q.startAt)?.putLong(K_DEADLINE, q.deadline)?.putLong(K_LATE, q.lateUntil)
            ?.putFloat(K_KM, q.km.toFloat())?.putInt(K_LIMIT, q.limitMin)?.apply()
    }

    private fun forget(id: Long) {
        val p = prefs ?: return
        if (p.getLong(K_ID, 0L) == id) p.edit().remove(K_ID).remove(K_START).remove(K_DEADLINE).remove(K_LATE).remove(K_KM).remove(K_LIMIT).apply()
    }

    private const val PREFS = "stepup_urgent_quest"
    private const val K_ID = "id"
    private const val K_START = "start_at"
    private const val K_DEADLINE = "deadline"
    private const val K_LATE = "late_until"
    private const val K_KM = "km"
    private const val K_LIMIT = "limit_min"
    private const val K_RAN = "ran_quest"
}
