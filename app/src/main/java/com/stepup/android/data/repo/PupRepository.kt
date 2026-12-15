package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupBackend
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.PupSnapshot
import com.stepup.android.domain.PupAlbum
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupFeed
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.UUID

/**
 * 스댕이 키우기 — 러닝 홈 입구 · 내 정보 줄 · 스댕이 화면이 같은 값을 본다.
 * 0129(출석): [state] · [refresh] · [feed]. 0140(새 경제, 기획서 25.1): [economy] — pup_me 의 같은 답에서 economy = true 일 때만.
 * 쓰기 함수는 하나씩(Mutex) 보내고, 답에 실린 지금 값으로 [economy] 를 바꾼다. 서버에 함수가 없으면 [missing] — 0129 화면.
 * 쓰다듬은 날 · 짓다 만 이름은 [local](계정별, 기기에만)에 두고 다음 pup_visit 에 실어 보낸다.
 */
class PupRepository(
    private val fetch: suspend () -> PupCall<PupState>,
    private val send: suspend () -> PupCall<PupFeed>,
    private val backend: PupBackend? = null,
    private val local: PupLocalStore = PupLocalStore.Memory(),
    private val today: () -> String = { java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul")).toString() },
) {
    private val _state = MutableStateFlow<PupState?>(null)

    /** 마지막으로 받은 0129 상태 — 아직 못 읽었으면 null */
    val state: StateFlow<PupState?> = _state.asStateFlow()

    private val _economy = MutableStateFlow<PupEconomy?>(null)

    /** 새 경제 값 — economy 가 꺼졌거나 함수가 없거나 아직 못 읽었으면 null */
    val economy: StateFlow<PupEconomy?> = _economy.asStateFlow()

    private val _missing = MutableStateFlow(false)

    /** 서버에 0129 가 없다 */
    val missing: StateFlow<Boolean> = _missing.asStateFlow()

    private val _economyMissing = MutableStateFlow(false)

    /** 서버에 0140 쓰기 함수가 없다(pup_me 에 economy 가 와도 0129 화면으로) */
    val economyMissing: StateFlow<Boolean> = _economyMissing.asStateFlow()

    private val lock = Mutex()

    suspend fun refresh(): PupCall<PupState> {
        if (_missing.value) return PupCall.Missing
        return lock.withLock {
            val api = backend
            if (api == null) {
                val result = fetch()
                when (result) {
                    is PupCall.Ok -> _state.value = result.value
                    PupCall.Missing -> _missing.value = true
                    PupCall.SignIn -> { _state.value = null; _economy.value = null }
                    PupCall.Failed -> Unit
                }
                return@withLock result
            }
            when (val r = api.snapshot()) {
                is PupCall.Ok -> { take(r.value); PupCall.Ok(r.value.state) }
                PupCall.Missing -> { _missing.value = true; PupCall.Missing }
                PupCall.SignIn -> { _state.value = null; _economy.value = null; PupCall.SignIn }
                PupCall.Failed -> PupCall.Failed
            }
        }
    }

    private fun take(s: PupSnapshot) {
        _state.value = s.state
        _economy.value = if (_economyMissing.value) null else s.economy
    }

    /** 밥(또는 간식) 주기(0129) — 같은 날 두 번 눌러도 서버가 한 번만 준다 */
    suspend fun feed(): PupCall<PupFeed> = lock.withLock {
        val result = send()
        when (result) {
            is PupCall.Ok -> _state.value = result.value.state
            PupCall.Missing -> _missing.value = true
            PupCall.SignIn, PupCall.Failed -> Unit
        }
        result
    }

    // ── 0140 ─────────────────────────────────────────────────────────

    /** 키우기 화면을 열 때 — 밀린 지급 · 같이 산책 판정, 쓰다듬은 날을 실어 보낸다(25.3) */
    suspend fun visit(): PupCall<PupReply> {
        val pet = local.pendingPetDay()
        val r = write { it.visit(pet) }
        if (r is PupCall.Ok && pet != null) local.clearPetDay(pet)
        return r
    }

    suspend fun claim(code: String, day: String? = null) = write { it.claim(code, day) }
    suspend fun claimAll() = write { it.claimAll() }
    suspend fun eat(count: Int, req: String = UUID.randomUUID().toString()) = write { it.eat(count, req) }
    suspend fun play(count: Int, req: String = UUID.randomUUID().toString()) = write { it.play(count, req) }
    suspend fun seasonStart(name: String, gift: String): PupCall<PupReply> {
        val r = write { it.seasonStart(name.trim(), gift) }
        if (r is PupCall.Ok && r.value.ok) local.setDraftName(null)
        return r
    }
    suspend fun rename(name: String) = write { it.rename(name.trim()) }
    suspend fun graduate() = write { it.graduate() }

    suspend fun album(): PupCall<PupAlbum> = backend?.album() ?: PupCall.Missing

    /** 쓰다듬은 날 — 기기에 두고 다음 pup_visit 에 실어 보낸다(앨범 「쓰다듬어 준 날」) */
    fun petted() = local.setPetDay(today())

    var draftName: String?
        get() = local.draftName()
        set(value) = local.setDraftName(value)

    private suspend fun write(call: suspend (PupBackend) -> PupCall<PupReply>): PupCall<PupReply> {
        val api = backend ?: return PupCall.Missing
        if (_economyMissing.value) return PupCall.Missing
        return lock.withLock {
            val r = call(api)
            when (r) {
                is PupCall.Ok -> {
                    r.value.state?.let { _state.value = it }
                    r.value.view?.let { _economy.value = it }
                    // 서버가 새 경제를 껐다(view 없이 on 만) — 0129 화면으로
                    if (r.value.view == null && r.value.state?.on == true && !r.value.ok && r.value.reason == "off") _economy.value = null
                }
                PupCall.Missing -> { _economyMissing.value = true; _economy.value = null }
                PupCall.SignIn -> { _state.value = null; _economy.value = null }
                PupCall.Failed -> Unit
            }
            r
        }
    }

    /**
     * 꾸미기 · 테마 · 성격 쓰기(0141 · 0142, [PupDecoRepository])도 같은 차례로 보내고 답의 지금 값으로 바꾼다.
     * 그 함수가 서버에 없어도 새 경제 화면은 닫지 않는다(꾸미기만 숨긴다).
     */
    suspend fun applyExtra(call: suspend () -> PupCall<PupReply>): PupCall<PupReply> = lock.withLock {
        val r = call()
        if (r is PupCall.Ok) {
            r.value.state?.let { _state.value = it }
            r.value.view?.let { _economy.value = it }
        }
        r
    }

    /** 계정이 바뀌면 앞 계정의 스댕이를 보이지 않는다 */
    fun forgetAccount() {
        _state.value = null
        _economy.value = null
        local.clear()
    }

    /** 검사 · 캡처용 — 값을 바로 넣는다 */
    fun setForTest(state: PupState?, economy: PupEconomy?) {
        _state.value = state
        _economy.value = economy
    }
}

/** 기기에만 두는 작은 값 — 쓰다듬은 날(보낼 것) · 짓다 만 이름(15장) */
interface PupLocalStore {
    fun pendingPetDay(): String?
    fun setPetDay(day: String)
    fun clearPetDay(day: String)
    fun draftName(): String?
    fun setDraftName(name: String?)
    fun clear()

    class Memory : PupLocalStore {
        private var pet: String? = null
        private var draft: String? = null
        override fun pendingPetDay() = pet
        override fun setPetDay(day: String) { pet = day }
        override fun clearPetDay(day: String) { if (pet == day) pet = null }
        override fun draftName() = draft
        override fun setDraftName(name: String?) { draft = name }
        override fun clear() { pet = null; draft = null }
    }

    /** 앱 설정과 따로 둔 작은 파일(strideup_prefs 를 건드리지 않는다). 로그아웃 때 비운다 */
    class Prefs(context: android.content.Context) : PupLocalStore {
        private val p = context.applicationContext.getSharedPreferences("pup_local", android.content.Context.MODE_PRIVATE)
        override fun pendingPetDay(): String? = p.getString("pet_day", null)
        override fun setPetDay(day: String) = p.edit().putString("pet_day", day).apply()
        override fun clearPetDay(day: String) { if (pendingPetDay() == day) p.edit().remove("pet_day").apply() }
        override fun draftName(): String? = p.getString("draft_name", null)
        override fun setDraftName(name: String?) =
            if (name.isNullOrBlank()) p.edit().remove("draft_name").apply() else p.edit().putString("draft_name", name).apply()
        override fun clear() = p.edit().clear().apply()
    }
}

/**
 * 연속 탭 모으기(9장 — 400ms 안 탭을 모아 p_count 로 보낸다). 로티는 탭마다 바로, 숫자는 응답 뒤.
 * [tap] 이 묶음의 첫 탭이면 true(그때 보낼 준비를 시작한다), [drain] 은 모인 수를 꺼내고 비운다.
 */
class PupTapBatch(val windowMs: Long = 400L) {
    private var count = 0
    fun tap(): Boolean { count++; return count == 1 }
    fun drain(): Int = count.also { count = 0 }
    val pending: Int get() = count
}
