package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * 스댕이 키우기 = 출석 이벤트(서버 0129, 2026-11-28 — 사용자 "그게 출석체크 이벤트", 고른 안은 모두 추천안).
 *
 * 하루(한국 날짜) 한 번 밥을 주면 성장 1, 그날 목표 걸음을 채웠으면 간식으로 성장 1 더. 성장이 단계 문턱([stages] — 기본
 * 1 · 3 · 7 · 12 · 18 · 24 · 30)에 닿으면 단계가 오르고 단계 보상(상자 · 아이템)을 서버가 준다. 마지막 단계면 다 키운 것 —
 * 배지([seasonsDone])가 남고 다음 날 밥을 주면 새 시즌이 처음부터. 숫자는 모두 서버 값이다 — 앱은 셈하지 않고 보이기만 한다.
 */
data class PupState(
    val on: Boolean,
    val season: Int = 1,
    val points: Int = 0,
    /** 0 = 아직 밥을 받지 않은 알, 1 ~ 마지막 */
    val stage: Int = 0,
    val stages: List<Int> = emptyList(),
    /** 다음 단계 문턱(성장) — 다 키웠으면 null */
    val nextAt: Int? = null,
    val grown: Boolean = false,
    val fedToday: Boolean = false,
    val snackToday: Boolean = false,
    val goalMet: Boolean = false,
    val snackReady: Boolean = false,
    val seasonsDone: Int = 0,
    val rewards: List<PupReward> = emptyList(),
    /** 가입 24시간 전 — 자라지만 단계 보상은 그 뒤에 */
    val accountNew: Boolean = false,
) {
    val lastStage: Int get() = stages.size

    /** 다음 단계까지 남은 성장(밥 · 간식 수) — 다 키웠거나 모르면 null */
    val toNext: Int? get() = nextAt?.let { (it - points).coerceAtLeast(0) }

    /** 지금 단계 안에서 채운 몫(0 ~ 1) — 막대 */
    val stageFraction: Float
        get() {
            val next = nextAt ?: return 1f
            val from = stages.getOrNull(stage - 1) ?: 0
            val span = next - from
            return if (span <= 0) 0f else ((points - from).toFloat() / span).coerceIn(0f, 1f)
        }

    /** 지금 누를 수 있는 것 */
    val action: PupAction
        get() = when {
            !on -> PupAction.Closed
            !fedToday -> PupAction.Meal
            snackReady -> PupAction.Snack
            grown -> PupAction.Grown
            !snackToday && !goalMet -> PupAction.WaitGoal
            else -> PupAction.DoneToday
        }

    companion object {
        val OFF = PupState(on = false)

        fun parse(body: String): PupState? = runCatching { of(Json.parseToJsonElement(body) as JsonObject) }.getOrNull()

        internal fun of(o: JsonObject): PupState {
            if (!o.bool("on")) return OFF
            val stages = (o["stages"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.orEmpty()
            return PupState(
                on = true,
                season = o.int("season") ?: 1,
                points = o.int("points") ?: 0,
                stage = o.int("stage") ?: 0,
                stages = stages,
                nextAt = o.int("next_at"),
                grown = o.bool("grown"),
                fedToday = o.bool("fed_today"),
                snackToday = o.bool("snack_today"),
                goalMet = o.bool("goal_met"),
                snackReady = o.bool("snack_ready"),
                seasonsDone = o.int("seasons_done") ?: 0,
                rewards = (o["rewards"] as? JsonArray)?.mapNotNull { PupReward.of(it) }.orEmpty(),
                accountNew = o.bool("account_new"),
            )
        }
    }
}

enum class PupAction {
    /** 꺼졌거나 서버에 없다 — "곧 열려요" */
    Closed,
    Meal,
    Snack,
    /** 오늘 밥은 줬고, 목표를 채우면 간식 */
    WaitGoal,
    /** 오늘 밥 · 간식 끝 — 내일 */
    DoneToday,
    /** 다 키웠다 — 내일 밥을 주면 새 스댕이 */
    Grown,
}

/** 단계 보상 하나 — [kind] 가 null 이면 그 단계는 보상이 없다(1단계) */
data class PupReward(val stage: Int, val at: Int, val kind: PupRewardKind?, val got: Boolean) {
    companion object {
        internal fun of(e: JsonElement): PupReward? {
            val o = e as? JsonObject ?: return null
            val stage = o.int("stage") ?: return null
            return PupReward(stage, o.int("at") ?: 0, PupRewardKind.of(o.str("reward")), o.bool("got"))
        }
    }
}

/** "ITEM:ENERGY_DRINK" · "BOX:FREE" · "BOX:GIFT" — 모르는 글이면 null */
sealed interface PupRewardKind {
    data class Item(val kind: ItemKind) : PupRewardKind
    data class Box(val gift: Boolean) : PupRewardKind

    companion object {
        fun of(text: String?): PupRewardKind? = when {
            text == null -> null
            text == "BOX:FREE" -> Box(gift = false)
            text == "BOX:GIFT" -> Box(gift = true)
            text.startsWith("ITEM:") -> ItemKind.entries.firstOrNull { it.id == text.removePrefix("ITEM:") }?.let { Item(it) }
            else -> null
        }
    }
}

/** 밥 주기의 답 — [fed] 가 null 이면 아무것도 주지 않았다([reason]: goal · done · grown) */
data class PupFeed(
    val state: PupState,
    val fed: PupFed?,
    val reason: String?,
    val stageBefore: Int?,
    val completed: Boolean,
    val newRewards: List<PupReward>,
) {
    /** 이번에 단계가 올랐다 */
    val stageUp: Boolean get() = stageBefore != null && state.stage > stageBefore

    companion object {
        fun parse(body: String): PupFeed? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            val state = PupState.of(o)
            PupFeed(
                state = state,
                fed = when (o.str("fed")) { "MEAL" -> PupFed.Meal; "SNACK" -> PupFed.Snack; else -> null },
                reason = o.str("reason"),
                stageBefore = o.int("stage_before"),
                completed = o.bool("completed"),
                newRewards = (o["new_rewards"] as? JsonArray)?.mapNotNull { e ->
                    val r = e as? JsonObject ?: return@mapNotNull null
                    val stage = r.int("stage") ?: return@mapNotNull null
                    PupReward(stage, 0, PupRewardKind.of(r.str("reward")), got = true)
                }.orEmpty(),
            )
        }.getOrNull()
    }
}

enum class PupFed { Meal, Snack }

private fun JsonObject.bool(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content == "true"
private fun JsonObject.int(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.toIntOrNull()
private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content
