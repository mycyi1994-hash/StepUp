package com.stepup.android.domain

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.exp

/**
 * 능력치 대격변(경제 5판, 서버 0130 — 2026-11-29, 꺼 둔 채로 올라간다).
 *
 * 서버 `my_sneakers_v5` 가 규칙([rule] — "V4" 면 지금 셈 그대로, "V5" 면 5판)과 신발마다 5판 값을 준다. 앱은 셈을 지어내지 않는다 —
 * 포인트를 나누는 시트의 미리보기만 서버가 준 B · τ 로 같은 굽이를 그린다(1 − e^(−포인트 ÷ τ)). 서버에 0130 이 없으면 [StatV5Live] 는 null.
 *
 * 5판의 뜻: 효율 = 걸음마다 SUP(부작용 없음) · 착화감 = 이 러닝 SUP +%(신발 상태가 좋을수록) · 내구도 = 신발 · 에너지가 오래 감 ·
 * 행운 = 출발 · 줍기 · 보상 행운(크루는 늘 발동). 한 능력치에 많이 넣을수록 포인트 하나의 효과가 준다(굽이).
 * 0% 로 출발한 신발은 끝난 뒤 손상될 수 있다 — 손상된 신발은 100% 수리 전까지 적립이 없고 앱은 출발을 막는다.
 */
data class StatV5State(
    val rule: String,
    val wornRate: Double = 0.13,
    val shoes: Map<Long, ShoeV5> = emptyMap(),
    val luck: LuckState? = null,
) {
    val on: Boolean get() = rule == "V5"

    /** 5판 값(폰의 신발 번호로 — 저장소가 서버 번호를 바꿔 둔다) — 5판이 꺼져 있으면 null(지금 셈의 화면 그대로) */
    fun shoe(id: Long?): ShoeV5? = if (on && id != null) shoes[id] else null

    companion object {
        fun parse(body: String): StatV5State? = runCatching { of(Json.parseToJsonElement(body) as JsonObject) }.getOrNull()

        internal fun of(o: JsonObject): StatV5State = StatV5State(
            rule = o.str("rule") ?: "V4",
            wornRate = o.num("worn_rate") ?: 0.13,
            shoes = (o["shoes"] as? JsonArray)?.mapNotNull { (it as? JsonObject)?.let(ShoeV5::of) }?.associateBy { it.id }.orEmpty(),
            luck = (o["luck_state"] as? JsonObject)?.let {
                LuckState(pity = it.int("pity") ?: 0, shards = it.int("shards") ?: 0, afterglow = it.bool("afterglow"))
            },
        )
    }
}

/** 신발 한 켤레의 5판 값 — 모두 서버 값 */
data class ShoeV5(
    val id: Long,
    /** 행운 0 ~ 100 */
    val luck: Double,
    val luckBase: Int,
    val luckMax: Double,
    val pointsLuck: Int,
    /** 착화감 — 이 러닝 SUP +%(신발 상태 50% 이상일 때) */
    val comfortPct: Double,
    val comfortBasePct: Double,
    /** 걸음당 SUP 배수(뽑은 효율 × K × 굽이) */
    val efficiencyMult: Double,
    /** 최대 내구도 배수 · 에너지 1 로 걷는 걸음 배수 */
    val durabilityMult: Double,
    val energyMult: Double,
    val damaged: Boolean,
    /** 등급의 한계(굽이 끝) · τ(포인트) — 미리보기 */
    val b: Double,
    val tauPoints: Double,
) {
    /** 포인트 [pts] 의 굽이 0 ~ 1 — 서버 economy.v5_curve 와 같은 식 */
    fun curve(pts: Int): Double = if (pts <= 0 || tauPoints <= 0.0) 0.0 else 1 - exp(-pts / tauPoints)

    /** 포인트를 [from] → [to] 로 바꾼 뒤의 값(미리보기) */
    fun efficiencyMultAt(from: Int, to: Int): Double = efficiencyMult * (1 + b * curve(to)) / (1 + b * curve(from))
    fun comfortPctAt(to: Int): Double = comfortBasePct + b * curve(to) * 100
    fun durabilityMultAt(to: Int): Double = 1 + b * curve(to)
    fun luckAt(to: Int): Double = luckBase + (luckMax - luckBase).coerceAtLeast(0.0) * curve(to)

    companion object {
        internal fun of(o: JsonObject): ShoeV5? {
            val id = o.long("id") ?: return null
            return ShoeV5(
                id = id,
                luck = o.num("luck") ?: 0.0,
                luckBase = o.int("luck_base") ?: 0,
                luckMax = o.num("luck_max") ?: 40.0,
                pointsLuck = o.int("points_luck") ?: 0,
                comfortPct = o.num("comfort_pct") ?: 0.0,
                comfortBasePct = o.num("comfort_base_pct") ?: 0.0,
                efficiencyMult = o.num("efficiency_mult") ?: 1.0,
                durabilityMult = o.num("durability_mult") ?: 1.0,
                energyMult = o.num("energy_mult") ?: 1.0,
                damaged = o.bool("damaged"),
                b = o.num("b") ?: 0.0,
                tauPoints = o.num("tau_points") ?: 0.0,
            )
        }
    }
}

data class LuckState(val pity: Int, val shards: Int, val afterglow: Boolean)

/** 러닝 하나의 5판 결과(서버 `run_luck`) — 서버가 기록한 뒤의 값만 */
data class RunLuckResult(
    /** 착화감 · 행운으로 더한 SUP(손상된 신발이면 음수 — 빼낸 적립) */
    val extra: Double,
    val comfort: Double,
    val rewardSup: Double,
    val crewSup: Double,
    val finds: List<String>,
    val boxes: Int,
    val startBuff: String?,
    /** 이 러닝 뒤 신발이 손상됐다(0% 로 출발) */
    val damaged: Boolean,
    /** 손상된 신발로 달려 적립이 없었다 */
    val damagedShoe: Boolean,
) {
    val isEmpty: Boolean get() = extra == 0.0 && finds.isEmpty() && boxes == 0 && !damaged && !damagedShoe && startBuff == null

    companion object {
        fun parse(body: String): RunLuckResult? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            RunLuckResult(
                extra = o.num("extra") ?: 0.0,
                comfort = o.num("comfort") ?: 0.0,
                rewardSup = (o.num("reward_pct_sup") ?: 0.0) + (o.num("reward_flat_sup") ?: 0.0) + (o.num("start_luck_sup") ?: 0.0),
                crewSup = (o.num("crew_buff_sup") ?: 0.0) + (o.num("crew_flat_sup") ?: 0.0),
                finds = (o["finds"] as? JsonArray)?.mapNotNull { (it as? JsonObject)?.str("loot") }.orEmpty(),
                boxes = o.int("boxes") ?: 0,
                startBuff = o.str("start_buff"),
                damaged = o.bool("damaged"),
                damagedShoe = o.bool("damaged_shoe"),
            )
        }.getOrNull()
    }
}

/**
 * 마지막으로 받은 5판 상태 — 신발 줄 · 상세 · 출발 전 확인이 함께 본다(ServiceLocator 가 없어도 읽히게 따로 둔다).
 * 서버에 0130 이 없거나 아직 못 읽었으면 null(지금 셈의 화면 그대로).
 */
object StatV5Live {
    private val _state = MutableStateFlow<StatV5State?>(null)
    val state: StateFlow<StatV5State?> = _state.asStateFlow()

    fun set(value: StatV5State?) {
        _state.value = value
    }
}

private fun JsonObject.prim(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }
private fun JsonObject.bool(k: String) = prim(k)?.content == "true"
private fun JsonObject.int(k: String) = prim(k)?.content?.toDoubleOrNull()?.toInt()
private fun JsonObject.long(k: String) = prim(k)?.content?.toLongOrNull()
private fun JsonObject.num(k: String) = prim(k)?.content?.toDoubleOrNull()
private fun JsonObject.str(k: String) = prim(k)?.takeIf { it.isString }?.content
