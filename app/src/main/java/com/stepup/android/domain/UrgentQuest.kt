package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import java.time.Instant
import java.time.OffsetDateTime

/**
 * 긴급 퀘스트(서버 0146 — docs/urgent-quest-2026-12-14.md).
 * 하루 한 번 19 ~ 22시 사이에 열리고, 모집이 끝나는 분 00초에 참여한 사람이 함께 출발한다.
 * 출발에서 한 시간 안에 3km 를 넘으면 완주 — 프리미엄 상자. 체력 · 신발 · SUP 는 쓰지도 주지도 않는다.
 * 시각 · 인원 · 순위 · 완주는 모두 서버 값이다. 앱은 서버 시계와 이 폰 시계의 차이만 고쳐 남은 시간을 센다.
 */
enum class UrgentQuestState { OPEN, RUNNING, ENDED;
    companion object {
        fun of(s: String?): UrgentQuestState = entries.firstOrNull { it.name == s } ?: ENDED
    }
}

data class UrgentQuestMe(
    val km: Double = 0.0,
    /** 서버가 받은 이 퀘스트 러닝의 시작 시각(이 폰 시계로 보낸 값) — 올리기 전이면 null */
    val runStartedAt: Long? = null,
    val recorded: Boolean = false,
    val done: Boolean = false,
    val rank: Int? = null,
    val box: Boolean = false,
    val xpSteps: Int = 0,
)

data class UrgentQuest(
    val id: Long,
    val state: UrgentQuestState,
    /** 서버 시각(epoch ms) — 이 폰 시계로 바꿀 때는 [local] */
    val openAt: Long,
    val startAt: Long,
    val deadline: Long,
    val lateUntil: Long,
    val km: Double,
    val limitMin: Int,
    val joined: Int,
    val running: Int,
    val finished: Int,
    val runners: Int,
    /** 서버 시계 − 이 폰 시계(받은 때) */
    val skewMs: Long = 0L,
    val me: UrgentQuestMe? = null,
) {
    val isJoined: Boolean get() = me != null

    /** 서버 시각을 이 폰 시계로 */
    fun local(serverMs: Long): Long = serverMs - skewMs

    val startLocal: Long get() = local(startAt)
    val deadlineLocal: Long get() = local(deadline)
    val lateUntilLocal: Long get() = local(lateUntil)

    /** 이 폰 시계 [nowMs] 로 본 지금 — 서버가 준 상태보다 시계를 믿는다(화면이 1초마다 다시 그린다) */
    fun phase(nowMs: Long): UrgentQuestPhase = when {
        nowMs < startLocal -> if (startLocal - nowMs <= LAST_MINUTE_MS) UrgentQuestPhase.LAST_MINUTE else UrgentQuestPhase.RECRUIT
        nowMs < deadlineLocal -> UrgentQuestPhase.RUNNING
        else -> UrgentQuestPhase.ENDED
    }

    /** 모집 막대 — 연 때부터 출발까지 남은 몫(1 → 0) */
    fun recruitLeft(nowMs: Long): Float {
        val total = (startAt - openAt).coerceAtLeast(1L)
        return ((startLocal - nowMs).toFloat() / total).coerceIn(0f, 1f)
    }

    /** 참여했지만 아직 이 퀘스트 러닝을 올리지 않았고 늦게 출발해도 되는 때 */
    fun canStartLate(nowMs: Long): Boolean =
        isJoined && me?.recorded != true && nowMs >= startLocal && nowMs < lateUntilLocal

    /**
     * 참여한 이 퀘스트가 아직 내 일인가 — 출발 전 · 늦은 출발 창 안 · 이 폰이 퀘스트 러닝을 켰음(올리기 전, [ranHere]).
     * 출발을 놓친 사람은 아니다(서버 economy.urgent_quest_busy 와 같은 뜻 — 함께 뛰기를 막는 것도 이것으로).
     */
    fun stillMine(nowMs: Long, ranHere: Boolean): Boolean {
        val m = me ?: return false
        if (m.recorded || nowMs >= deadlineLocal) return false
        return nowMs < lateUntilLocal || ranHere
    }

    /**
     * 이 시각에 시작한 러닝이 퀘스트 러닝인가 — 서버(economy.urgent_quest_run_of)와 같은 창: 출발 2분 전 ~ 늦은 출발 끝.
     * 러닝 시작 시각은 이 폰 시계로 서버에 간다 — 서버도 그 값을 서버 시각과 견준다(그래서 여기서도 고치지 않는다).
     */
    fun covers(runStartedAt: Long): Boolean =
        isJoined && runStartedAt >= startAt - START_EARLY_MS && runStartedAt < lateUntil

    companion object {
        const val LAST_MINUTE_MS = 60_000L
        const val START_EARLY_MS = 2 * 60_000L

        fun parse(o: JsonObject, localNow: Long = System.currentTimeMillis()): UrgentQuest? {
            val server = o.time("server_now")
            return UrgentQuest(
                id = o.dbl("id")?.toLong() ?: return null,
                state = UrgentQuestState.of(o.str("state")),
                openAt = o.time("open_at") ?: return null,
                startAt = o.time("start_at") ?: return null,
                deadline = o.time("deadline") ?: return null,
                lateUntil = o.time("late_until") ?: return null,
                km = o.dbl("km") ?: 3.0,
                limitMin = o.dbl("limit_min")?.toInt() ?: 60,
                joined = o.dbl("joined")?.toInt() ?: 0,
                running = o.dbl("running")?.toInt() ?: 0,
                finished = o.dbl("finished")?.toInt() ?: 0,
                runners = o.dbl("runners")?.toInt() ?: 0,
                skewMs = if (server != null) server - localNow else 0L,
                me = (o["me"] as? JsonObject)?.let { m ->
                    UrgentQuestMe(
                        km = m.dbl("km") ?: 0.0,
                        runStartedAt = m.time("run_started_at"),
                        recorded = m.bool("recorded") ?: false,
                        done = m.bool("done") ?: false,
                        rank = m.dbl("rank")?.toInt(),
                        box = m.bool("box") ?: false,
                        xpSteps = m.dbl("xp_steps")?.toInt() ?: 0,
                    )
                },
            )
        }

        fun parseCard(body: String): UrgentQuest? = runCatching {
            (Json.parseToJsonElement(body) as? JsonObject)?.let { parse(it) }
        }.getOrNull()
    }
}

/** 화면이 보는 때 — 모집(마지막 1분은 따로) · 출발 뒤 · 끝 */
enum class UrgentQuestPhase { RECRUIT, LAST_MINUTE, RUNNING, ENDED }

/** urgent_quest_now — 서버가 이 사람에게 퀘스트를 열었는지 · 알림 · 지금 퀘스트 */
data class UrgentQuestNow(val enabled: Boolean, val notify: Boolean, val quest: UrgentQuest?) {
    companion object {
        val OFF = UrgentQuestNow(false, true, null)

        fun parse(body: String, localNow: Long = System.currentTimeMillis()): UrgentQuestNow? = runCatching {
            val o = Json.parseToJsonElement(body) as? JsonObject ?: return@runCatching null
            if (o.bool("enabled") != true) return@runCatching OFF
            UrgentQuestNow(
                enabled = true,
                notify = o.bool("notify") ?: true,
                quest = (o["quest"] as? JsonObject)?.let { UrgentQuest.parse(it, localNow) },
            )
        }.getOrNull()
    }
}

/** urgent_quest_result — 이 러닝(시작 시각)이 퀘스트 러닝이었는지 · 완주 · 순위 · 상자 · 더한 경험치 */
data class UrgentQuestResult(
    val quest: Boolean,
    val id: Long = 0,
    val km: Double = 3.0,
    val limitMin: Int = 60,
    val done: Boolean = false,
    val rank: Int? = null,
    val total: Int = 0,
    val box: Boolean = false,
    val xpSteps: Int = 0,
) {
    companion object {
        fun parse(body: String): UrgentQuestResult? = runCatching {
            val o = Json.parseToJsonElement(body) as? JsonObject ?: return@runCatching null
            if (o.bool("quest") != true) return@runCatching UrgentQuestResult(false)
            UrgentQuestResult(
                quest = true,
                id = o.dbl("id")?.toLong() ?: 0,
                km = o.dbl("km") ?: 3.0,
                limitMin = o.dbl("limit_min")?.toInt() ?: 60,
                done = o.bool("done") ?: false,
                rank = o.dbl("rank")?.toInt(),
                total = o.dbl("total")?.toInt() ?: 0,
                box = o.bool("box") ?: false,
                xpSteps = o.dbl("xp_steps")?.toInt() ?: 0,
            )
        }.getOrNull()
    }
}

/** quest_box_open — 나온 아이템 · 러너 경험치(걸음) · 남은 상자 */
data class QuestBoxOpen(val items: List<Pair<String, Int>>, val xpSteps: Int, val left: Int, val replay: Boolean) {
    companion object {
        fun parse(body: String): QuestBoxOpen? = runCatching {
            val o = Json.parseToJsonElement(body) as? JsonObject ?: return@runCatching null
            QuestBoxOpen(
                items = (o["items"] as? JsonArray).orEmpty().mapNotNull { e ->
                    val x = e as? JsonObject ?: return@mapNotNull null
                    (x.str("kind") ?: return@mapNotNull null) to (x.dbl("qty")?.toInt() ?: 1)
                },
                xpSteps = o.dbl("xp_steps")?.toInt() ?: 0,
                left = o.dbl("left")?.toInt() ?: 0,
                replay = o.bool("replay") ?: false,
            )
        }.getOrNull()
    }
}

private fun JsonObject.prim(k: String): JsonPrimitive? = this[k] as? JsonPrimitive
private fun JsonObject.str(k: String): String? = prim(k)?.takeIf { it.isString }?.content
private fun JsonObject.bool(k: String): Boolean? = prim(k)?.booleanOrNull
private fun JsonObject.dbl(k: String): Double? = prim(k)?.let { it.doubleOrNull ?: it.content.toDoubleOrNull() }?.takeIf { it.isFinite() }
private fun JsonObject.time(k: String): Long? = str(k)?.let { s ->
    runCatching { OffsetDateTime.parse(s).toInstant().toEpochMilli() }.getOrNull()
        ?: runCatching { Instant.parse(s).toEpochMilli() }.getOrNull()
        // Postgres 의 "2026-12-14T19:22:00+09:00" 외에 "+09" 처럼 분이 빠진 꼴
        ?: runCatching { OffsetDateTime.parse("$s:00").toInstant().toEpochMilli() }.getOrNull()
}

/**
 * 서버가 함께 뛰기(번개 참가 · 열기 · 크루 대기실)를 막은 까닭이 "긴급 퀘스트에 참여 중"인가(0147 트리거의 글 —
 * `economy.urgent_quest_guard_together`. 서버 글을 바꾸면 함께)
 */
internal fun isUrgentQuestBusyReason(reason: String): Boolean = reason.contains("긴급 퀘스트에 참여 중")
