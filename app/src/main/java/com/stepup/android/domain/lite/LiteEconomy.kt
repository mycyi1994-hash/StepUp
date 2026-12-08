package com.stepup.android.domain.lite

import com.stepup.android.domain.DailyRewards
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull

/*
 * LITE 경제 2판(서버 0144 — docs/lite-economy-v2-contract-2026-12.md). 포인트는 걸어서만, 광고(플러스면 광고 없이)는 체력 회복 · 2배권만.
 * 숫자는 모두 서버 값이다 — 앱은 셈하지 않고 받은 값을 그린다. 서버가 2판이 아니면(economy 가 없거나 "V1") [LiteEconomyV2] 는 null 이고
 * 화면은 예전 그대로(하루 최대 · 광고 자리표시)다.
 */

/** 오늘(한국 날짜) 체력 — 초 */
data class LiteStamina(
    val baseSec: Long,
    val recoveredSec: Long,
    val usedSec: Long,
    val leftSec: Long,
    /** 광고 한 편(플러스는 광고 없이)에 회복하는 체력 */
    val recoverSec: Long,
    val recoversLeft: Int,
    val doublesLeft: Int,
) {
    /** 남은 분 — 버림(남지 않은 시간을 남았다고 하지 않는다) */
    val leftMinutes: Long get() = leftSec.coerceAtLeast(0) / 60

    val recoverMinutes: Long get() = (recoverSec.coerceAtLeast(0) / 60).coerceAtLeast(1)

    /** 오늘 받은 체력 전체(기본 + 회복) */
    val totalSec: Long get() = (baseSec + recoveredSec).coerceAtLeast(0)

    /** 남은 막대(0..1) */
    val leftShare: Float get() = if (totalSec <= 0) 0f else (leftSec.toFloat() / totalSec).coerceIn(0f, 1f)

    /** 거의 다 썼다 — 홈 체력 카드가 회복을 권한다 */
    val low: Boolean get() = leftSec < LOW_SEC

    companion object {
        /** 이 아래면 "거의 다 씀"(3분) */
        const val LOW_SEC = 180L
    }
}

/** 지금 신은 신발 레벨의 값 — 체력이 덮은 1,000보마다 P · 10분 몫 P */
data class LiteRate(val per1000: Double, val slotPoints: Double)

/** 플러스 구독 — 서버(lite_plus)가 확인한 것만 */
data class LitePlus(val active: Boolean, val untilMs: Long?, val productId: String?) {
    fun activeAt(nowMs: Long): Boolean = active && (untilMs == null || untilMs > nowMs)
}

/** 오늘 러닝 가운데 체력이 모자라 아직 포인트가 되지 않은 몫(가장 최근 것) */
data class LitePending(val runId: String, val uncountedSec: Long, val uncountedSteps: Long) {
    val uncountedMinutes: Long get() = (uncountedSec.coerceAtLeast(0) + 59) / 60
}

/** lite_me 의 2판 칸 */
data class LiteEconomyV2(
    val stamina: LiteStamina,
    val rate: LiteRate,
    val dayCap: Int,
    val plus: LitePlus,
    val noadsUntilMs: Long?,
    val noadsPrice: Int,
    /** "CLIENT" | "SSV" */
    val adVerify: String,
    val pending: LitePending?,
) {
    /** 광고를 그리지 않는다 — 플러스 구독 중이거나 · 광고 없는 하루를 샀다 */
    fun adsHidden(nowMs: Long): Boolean = plus.activeAt(nowMs) || noadsAt(nowMs)

    /** 광고 없는 하루가 켜져 있다 */
    fun noadsAt(nowMs: Long): Boolean = (noadsUntilMs ?: 0L) > nowMs

    /** 홈 체력 카드의 회복 버튼 — 회복이 남았고, 거의 다 썼거나 덮지 못한 러닝이 있다 */
    val offersRecover: Boolean get() = stamina.recoversLeft > 0 && (stamina.low || pending != null)

    companion object {
        const val V2 = "V2"
        const val V1 = "V1"

        /** lite_me 한 덩어리에서 — 2판이 아니면 null */
        internal fun of(o: JsonObject): LiteEconomyV2? {
            // 2판이면 economy 칸이 있다(1판 대답에는 칸 자체가 없다 — 0135 와 바이트까지 같다)
            if (!o.containsKey("economy") || o["economy"] is JsonNull || o.s("economy") == V1) return null
            val st = o["stamina"] as? JsonObject ?: return null
            val base = st.l("base_sec") ?: 0
            val recovered = st.l("recovered_sec") ?: 0
            val used = st.l("used_sec") ?: 0
            val stamina = LiteStamina(
                baseSec = base,
                recoveredSec = recovered,
                usedSec = used,
                leftSec = st.l("left_sec") ?: (base + recovered - used).coerceAtLeast(0),
                recoverSec = st.l("recover_sec") ?: 600,
                recoversLeft = st.l("recovers_left")?.toInt() ?: 0,
                doublesLeft = st.l("doubles_left")?.toInt() ?: 0,
            )
            val r = o["rate"] as? JsonObject
            val plus = o["plus"] as? JsonObject
            val pending = (o["pending"] as? JsonObject)?.let { p ->
                val id = p.s("run_id") ?: return@let null
                LitePending(id, p.l("uncounted_sec") ?: 0, p.l("uncounted_steps") ?: 0).takeIf { it.uncountedSec > 0 }
            }
            return LiteEconomyV2(
                stamina = stamina,
                rate = LiteRate(r?.d("per_1000") ?: 0.0, r?.d("slot_points") ?: 0.0),
                dayCap = o.l("day_cap")?.toInt() ?: o.l("today_cap")?.toInt() ?: 0,
                plus = LitePlus(
                    active = plus?.b("active") ?: false,
                    untilMs = plus?.s("until")?.let(DailyRewards::serverMillis),
                    productId = plus?.s("product_id"),
                ),
                noadsUntilMs = o.s("noads_until")?.let(DailyRewards::serverMillis),
                noadsPrice = o.l("noads_price")?.toInt() ?: 0,
                adVerify = o.s("ad_verify") ?: "CLIENT",
                pending = pending,
            )
        }
    }
}

/** 광고 · 플러스로 받는 것 */
enum class LiteAdKind(val wire: String) {
    /** 체력 회복 — 오늘 덮지 못한 러닝의 몫부터 포인트로 */
    RECOVER("RECOVER"),

    /** 러닝 하나의 걸음 포인트만큼 더(10분 몫까지) */
    DOUBLE("DOUBLE"),
}

/** 광고 · 플러스로 받은 결과(서버 lite_ad_start · lite_ad_finish 의 result) */
data class LiteAdResult(
    val kind: LiteAdKind,
    val staminaLeftSec: Long,
    val pointsAdded: Int,
    val runId: String?,
    val recoversLeft: Int,
    val doublesLeft: Int,
    /** 받은 뒤 잔액 */
    val points: Long?,
) {
    companion object {
        internal fun of(o: JsonObject, fallback: LiteAdKind): LiteAdResult = LiteAdResult(
            kind = LiteAdKind.entries.firstOrNull { it.wire == o.s("kind") } ?: fallback,
            staminaLeftSec = o.l("stamina_left_sec") ?: 0,
            pointsAdded = o.l("points_added")?.toInt() ?: 0,
            runId = o.s("run_id"),
            recoversLeft = o.l("recovers_left")?.toInt() ?: 0,
            doublesLeft = o.l("doubles_left")?.toInt() ?: 0,
            points = o.l("points"),
        )
    }
}

/** 서버가 받지 않은 까닭(lite_ad_* · lite_noads_buy 의 reason) */
object LiteAdRefusal {
    const val LIMIT = "limit"
    const val NO_RUN = "no_run"
    const val ALREADY = "already"
    const val NOT_TODAY = "not_today"
    const val NOTHING = "nothing"

    /** 오늘 포인트 안전 상한을 이미 채움 — 받아도 0 */
    const val CAP = "cap"
    const val V1 = "v1"
    const val EXPIRED = "expired"
    const val UNKNOWN = "unknown"
    const val SHORT = "short"
}

/** 플러스 확인(play-billing)의 거절 까닭 */
object LitePlusRefusal {
    const val SIGN_IN = "sign_in"
    const val INVALID = "invalid"
    const val NOT_FOUND = "not_found"
    const val PRODUCT = "product"

    /** 결제 창의 계정 id 가 부른 사람이 아니다 — 다른 StepUp 계정으로 산 구독 */
    const val ACCOUNT = "account"

    /** 이 구매가 이미 다른 사람에게 묶여 있다 */
    const val TOKEN_TAKEN = "token_taken"
    const val PLAY_UNAVAILABLE = "play_unavailable"
    const val NOT_CONFIGURED = "not_configured"
}

/** lite_ad_start 의 대답 */
sealed interface LiteAdStart {
    /** 플러스 — 광고 없이 바로 받았다 */
    data class Applied(val result: LiteAdResult) : LiteAdStart

    /** 광고를 띄운다 — [ticket] 을 AdMob 서버 확인(custom_data)에 싣는다 */
    data class Ticket(val ticket: String, val verify: String) : LiteAdStart

    data class Refused(val reason: String) : LiteAdStart

    companion object {
        fun parse(body: String, kind: LiteAdKind): LiteAdStart? = runCatching {
            val o = firstObj(Json.parseToJsonElement(body)) ?: return null
            when {
                o.b("ok") == false -> Refused(o.s("reason") ?: "")
                o.b("applied") == true -> Applied(LiteAdResult.of(o["result"] as? JsonObject ?: JsonObject(emptyMap()), kind))
                else -> o.s("ticket")?.let { Ticket(it, o.s("verify") ?: "CLIENT") }
            }
        }.getOrNull()
    }
}

/** lite_ad_finish 의 대답 */
sealed interface LiteAdFinish {
    data class Applied(val result: LiteAdResult) : LiteAdFinish

    /** 서버 확인(SSV)이 아직 오지 않았다 — 조금 뒤에 다시 묻는다 */
    data object Pending : LiteAdFinish

    data class Refused(val reason: String) : LiteAdFinish

    companion object {
        fun parse(body: String, kind: LiteAdKind): LiteAdFinish? = runCatching {
            val o = firstObj(Json.parseToJsonElement(body)) ?: return null
            when {
                o.b("ok") == false -> Refused(o.s("reason") ?: "")
                o.b("applied") == true -> Applied(LiteAdResult.of(o["result"] as? JsonObject ?: JsonObject(emptyMap()), kind))
                o.b("pending") == true -> Pending
                else -> Pending
            }
        }.getOrNull()
    }
}

/** lite_noads_buy 의 대답 */
sealed interface LiteNoadsAnswer {
    data class Bought(val untilMs: Long?, val points: Long?) : LiteNoadsAnswer
    data class Refused(val reason: String) : LiteNoadsAnswer

    companion object {
        fun parse(body: String): LiteNoadsAnswer? = runCatching {
            val o = firstObj(Json.parseToJsonElement(body)) ?: return null
            if (o.b("ok") == false) Refused(o.s("reason") ?: "")
            else Bought(o.s("noads_until")?.let(DailyRewards::serverMillis), o.l("points"))
        }.getOrNull()
    }
}

/** 엣지 함수 play-billing 의 대답 — 서버가 Play 에 확인한 플러스 */
data class LitePlusVerified(
    val ok: Boolean,
    val active: Boolean,
    val untilMs: Long?,
    /** 거절 까닭(엣지 함수의 reason — sign_in · invalid · not_found · account · product · token_taken · play_unavailable · not_configured) */
    val reason: String? = null,
) {
    companion object {
        fun parse(body: String): LitePlusVerified? = runCatching {
            val o = firstObj(Json.parseToJsonElement(body)) ?: return null
            LitePlusVerified(
                ok = o.b("ok") ?: false,
                active = o.b("active") ?: false,
                untilMs = o.s("until")?.let(DailyRewards::serverMillis),
                reason = o.s("reason"),
            )
        }.getOrNull()
    }
}

/** 화면 숫자 — 포인트 값(1.57 · 2.2 · 1), 분 */
object LiteMoneyFormat {
    /** 소수 둘째 자리까지, 끝의 0 은 뺀다 */
    fun rate(v: Double): String {
        val s = "%.2f".format(java.util.Locale.ROOT, Math.floor(v.coerceAtLeast(0.0) * 100) / 100)
        return s.trimEnd('0').trimEnd('.')
    }

    /** 소수 첫째 자리까지, 끝의 0 은 뺀다 */
    fun slot(v: Double): String {
        val s = "%.1f".format(java.util.Locale.ROOT, Math.floor(v.coerceAtLeast(0.0) * 10) / 10)
        return s.trimEnd('0').trimEnd('.')
    }

    /** 분 — 1분 아래는 올려 1(남은 몫이 있는데 0분이라 하지 않는다) */
    fun minutesUp(sec: Long): Long = if (sec <= 0) 0 else (sec + 59) / 60
}

private fun firstObj(e: JsonElement): JsonObject? = when (e) {
    is JsonObject -> e
    is JsonArray -> e.firstOrNull() as? JsonObject
    else -> null
}

private fun JsonObject.p(k: String): JsonPrimitive? = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }
private fun JsonObject.s(k: String): String? = p(k)?.contentOrNull
private fun JsonObject.l(k: String): Long? = p(k)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() ?: it.contentOrNull?.toDoubleOrNull()?.toLong() }
private fun JsonObject.d(k: String): Double? = p(k)?.let { it.doubleOrNull ?: it.contentOrNull?.toDoubleOrNull() }
private fun JsonObject.b(k: String): Boolean? = p(k)?.booleanOrNull
