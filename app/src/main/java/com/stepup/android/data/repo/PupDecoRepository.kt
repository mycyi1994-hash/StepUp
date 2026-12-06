package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.PupDecoBackend
import com.stepup.android.domain.PupDecoItem
import com.stepup.android.domain.PupPropUses
import com.stepup.android.domain.PupReply
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.UUID

/**
 * 스댕이 꾸미기 · 방 테마 · 성격(0141 · 0142). 목록([items])은 pup_deco_list, 쓰기는 [pup] 의 차례(같은 자물쇠)로 보내고
 * 답의 지금 값으로 방 화면이 바뀐다. 서버에 함수가 없으면 [missing] — 꾸미기 칸 · 메뉴를 숨긴다.
 * 기기에만 두는 것: 성격 · 첫 테마를 "나중에" 고른 날, 소품을 처음 놓은 시각(24시간 동안 더 자주 쓴다), 소품 쓴 횟수(나갈 때 보낸다).
 */
class PupDecoRepository(
    private val backend: PupDecoBackend?,
    private val pup: () -> PupRepository,
    private val local: PupDecoLocal = PupDecoLocal.Memory(),
) {
    private val _items = MutableStateFlow<List<PupDecoItem>?>(null)
    val items: StateFlow<List<PupDecoItem>?> = _items.asStateFlow()

    private val _missing = MutableStateFlow(false)
    val missing: StateFlow<Boolean> = _missing.asStateFlow()

    /** 교환대 요청 번호 — 답을 잃고 다시 보내면 같은 번호(한 번만 바꾼다) */
    private val exchangeReq = HashMap<String, String>()

    val uses = PupPropUses()

    suspend fun refreshList(): PupCall<List<PupDecoItem>> {
        val api = backend ?: return PupCall.Missing
        val r = api.list()
        when (r) {
            is PupCall.Ok -> _items.value = r.value
            PupCall.Missing -> { _missing.value = true; _items.value = null }
            else -> Unit
        }
        return r
    }

    private suspend fun write(call: suspend (PupDecoBackend) -> PupCall<PupReply>): PupCall<PupReply> {
        val api = backend ?: return PupCall.Missing
        val r = pup().applyExtra { call(api) }
        if (r == PupCall.Missing) _missing.value = true
        if (r is PupCall.Ok && r.value.ok) refreshList()
        return r
    }

    suspend fun wear(slot: String, code: String?, color: Int) = write { it.wear(slot, code, color) }
    suspend fun color(color: String) = write { it.colorSet(color) }
    suspend fun roomColor(color: String) = write { it.roomColorSet(color) }
    suspend fun place(spot: String, code: String?, color: Int) = write { it.roomPlace(spot, code, color) }.also {
        if (code != null && it is PupCall.Ok && it.value.ok) local.markPlaced(code, System.currentTimeMillis())
    }
    suspend fun placeFrame(spot: String, season: Int) = write { it.roomPlaceFrame(spot, season) }

    /** 방 사진을 앨범에 넣는다(pup_photo_save) — 앨범 화면(다른 갈래)도 이것을 부르면 된다 */
    suspend fun photo() = write { it.photoSave() }
    suspend fun theme(theme: String) = write { it.themeSet(theme) }
    suspend fun themePick(theme: String) = write { it.themePick(theme) }
    suspend fun persona(persona: String) = write { it.personaSet(persona) }

    suspend fun exchange(code: String): PupCall<PupReply> {
        val req = exchangeReq.getOrPut(code) { UUID.randomUUID().toString() }
        val r = write { it.exchange(code, req) }
        if (r is PupCall.Ok) exchangeReq.remove(code)
        return r
    }

    /** 모은 소품 쓴 횟수를 보낸다(방을 나갈 때) — 못 보내면 버린다(통계일 뿐) */
    suspend fun flushUses() {
        val day = uses.dayKey ?: return
        if (uses.isEmpty()) return
        val api = backend ?: return
        runCatching { api.propLog(day, uses.payload()) }
    }

    /** 이 소품을 놓은 지 24시간 안이다(30.6 placed_24h) */
    fun freshlyPlaced(code: String, nowMs: Long): Boolean = local.placedAt(code)?.let { nowMs - it < 24 * 3_600_000L } ?: false

    var personaLaterDay: String?
        get() = local.get("persona_later")
        set(v) = local.put("persona_later", v)

    var themeLaterDay: String?
        get() = local.get("theme_later")
        set(v) = local.put("theme_later", v)

    fun forgetAccount() {
        _items.value = null
        exchangeReq.clear()
        local.clear()
        uses.clear()
    }

    fun setForTest(items: List<PupDecoItem>?) { _items.value = items }
}

interface PupDecoLocal {
    fun get(key: String): String?
    fun put(key: String, value: String?)
    fun placedAt(code: String): Long? = get("placed_$code")?.toLongOrNull()
    fun markPlaced(code: String, at: Long) = put("placed_$code", at.toString())
    fun clear()

    class Memory : PupDecoLocal {
        private val m = HashMap<String, String>()
        override fun get(key: String) = m[key]
        override fun put(key: String, value: String?) { if (value == null) m.remove(key) else m[key] = value }
        override fun clear() = m.clear()
    }

    /** 스댕이 작은 파일과 따로(pup_deco_local) — 로그아웃 때 비운다 */
    class Prefs(context: android.content.Context) : PupDecoLocal {
        private val p = context.applicationContext.getSharedPreferences("pup_deco_local", android.content.Context.MODE_PRIVATE)
        override fun get(key: String): String? = p.getString(key, null)
        override fun put(key: String, value: String?) =
            if (value == null) p.edit().remove(key).apply() else p.edit().putString(key, value).apply()
        override fun clear() = p.edit().clear().apply()
    }
}
