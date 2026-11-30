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
    /** 경험치 병 — 만렙 신발이 주운 경험치(내 다른 신발에 붓는다, 0131) */
    val bottleXp: Long = 0,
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
            bottleXp = o.long("bottle_xp") ?: 0,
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
    /** 0131 — 레벨에 들어선 때의 행운(② · ③ · ④ 는 이 값으로) · 표 밖 포인트 · 달린 걸음 하나의 경험치 · 잠재 각성 수 · 한계 돌파 */
    val luckEntry: Double = luck,
    val pointsBonus: Int = 0,
    val xpPerStep: Double = 0.0,
    val awakenings: Int = 0,
    val limitCount: Int = 0,
    val limitCap: Int = 16,
    val limitXp: Long = 0,
    /** 피니시만 — 한계 돌파 통 하나(만렙 바로 아래 통) */
    val limitNeed: Long? = null,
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
                luckEntry = o.num("luck_entry") ?: (o.num("luck") ?: 0.0),
                pointsBonus = o.int("points_bonus") ?: 0,
                xpPerStep = o.num("xp_per_step") ?: 0.0,
                awakenings = o.int("awakenings") ?: 0,
                limitCount = o.int("limit_count") ?: 0,
                limitCap = o.int("limit_cap") ?: 16,
                limitXp = o.long("limit_xp") ?: 0,
                limitNeed = o.long("limit_need"),
            )
        }
    }
}

data class LuckState(val pity: Int, val shards: Int, val afterglow: Boolean)

/** 행운 확률 표(서버 `luck_odds` — 꾸준함 · 흐름 · 게이지 전의 기본 값) */
data class LuckOdds(
    val luck: Double,
    val start: Double,
    val find: Double,
    val reward: Double,
    /** 줍기 소 · 중 · 대 비율 */
    val tiers: List<Double>,
    /** 소 · 중 · 대마다 줍는 것과 비율 — "XP300" · "SHARD1" · "BOX" · 아이템 종류 */
    val loot: Map<String, List<Pair<String, Double>>>,
    val damageMult: Double,
    val findDailyCap: Int,
    val effects: List<LuckEffect>,
) {
    companion object {
        fun parse(body: String): LuckOdds? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            LuckOdds(
                luck = o.num("luck") ?: 0.0,
                start = o.num("start") ?: 0.0,
                find = o.num("find") ?: 0.0,
                reward = o.num("reward") ?: 0.0,
                tiers = (o["tiers"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toDoubleOrNull() }.orEmpty(),
                loot = (o["loot"] as? JsonObject)?.mapValues { (_, v) ->
                    (v as? JsonObject)?.entries?.mapNotNull { (k, p) -> (p as? JsonPrimitive)?.content?.toDoubleOrNull()?.let { k to it } }.orEmpty()
                }.orEmpty(),
                damageMult = o.num("damage_mult") ?: 1.0,
                findDailyCap = o.int("find_daily_cap") ?: 0,
                effects = (o["effects"] as? JsonArray)?.mapNotNull { e ->
                    val x = e as? JsonObject ?: return@mapNotNull null
                    LuckEffect(x.str("kind") ?: return@mapNotNull null, x.num("chance") ?: 0.0, x.num("size") ?: 0.0, x.int("count"), x.int("cap"))
                }.orEmpty(),
            )
        }.getOrNull()
    }
}

/** 에픽 이상 효과 하나(13장) — CRIT · XP_RUN · BONUS_POINT · AWAKEN · LIMIT */
data class LuckEffect(val kind: String, val chance: Double, val size: Double, val count: Int? = null, val cap: Int? = null)

/** 크루 대기실 행운 미리보기(서버 `crew_luck_preview`) — 지금 준비한 사람의 행운 합으로(올린 뒤 함께 달린 사람으로 다시 센다) */
data class CrewLuckPreview(val people: Int, val luckSum: Double, val buffPct: Double, val flatMax: Double) {
    companion object {
        fun parse(body: String): CrewLuckPreview? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            if (!o.bool("on")) return@runCatching null
            CrewLuckPreview(o.int("people") ?: 0, o.num("luck_sum") ?: 0.0, o.num("buff_pct") ?: 0.0, o.num("flat_max") ?: 0.0)
        }.getOrNull()
    }
}

/** 경험치 병 붓기의 답 */
data class BottlePour(val ok: Boolean, val code: String?, val poured: Long, val left: Long, val levels: Int) {
    companion object {
        fun parse(body: String): BottlePour? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            BottlePour(o.bool("ok"), o.str("code"), o.long("poured") ?: 0, o.long("left") ?: 0, o.int("levels") ?: 0)
        }.getOrNull()
    }
}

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
    /** 0131 성장 — 신발에 든 경험치(달리기 + 줍기 − 병) · ① 배수 · 오른 레벨 · 병으로 간 경험치 · 한계 돌파 포인트 */
    val xp: Long = 0,
    val xpMult: Int = 1,
    val levels: Int = 0,
    val bottle: Long = 0,
    val limitPoints: Int = 0,
) {
    val isEmpty: Boolean get() = extra == 0.0 && finds.isEmpty() && boxes == 0 && !damaged && !damagedShoe && startBuff == null &&
        xp == 0L && bottle == 0L && limitPoints == 0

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
                xp = o.long("xp") ?: 0,
                xpMult = o.int("xp_mult") ?: 1,
                levels = o.int("levels") ?: 0,
                bottle = o.long("bottle") ?: 0,
                limitPoints = o.int("limit_points") ?: 0,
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
