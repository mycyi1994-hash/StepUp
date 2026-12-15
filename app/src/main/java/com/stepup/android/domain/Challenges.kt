package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * 이번 주 챌린지(서버 0144 — 2026-12-11 시안 「챌린지 · 업적 D안」).
 * 혼자 러닝만 센다. 진행 · 달성은 서버 값이고 앱은 달리는 중 미리보기([preview])만 셈한다.
 */
enum class ChallengeKind { WEEK_KM, STREAK_DAYS, NIGHT_RUNS, SINGLE_KM;
    companion object {
        fun of(name: String?): ChallengeKind? = entries.firstOrNull { it.name == name }
    }
}

data class Challenge(
    val code: String,
    val kind: ChallengeKind,
    val goal: Double,
    val dayKm: Double = 0.0,
    val minKm: Double = 0.0,
    val nightHour: Int = 20,
    val joined: Boolean = false,
    val claimed: Boolean = false,
    /** 달성에 견주는 값 — km(거리 · 한 번) · 번(밤) · 이어진 가장 긴 날(연속) */
    val progress: Double = 0.0,
    /** 연속 — 오늘(채웠으면) 또는 어제까지 이어진 날 */
    val current: Int = 0,
    /** 연속 — 하루 기준을 채운 날 */
    val days: List<LocalDate> = emptyList(),
    val achieved: Boolean = false,
    val people: Int = 0,
) {
    val fraction: Float get() = if (goal <= 0.0) 0f else (progress / goal).toFloat().coerceIn(0f, 1f)

    /** 받을 보상이 남았다 — 참여 · 달성 · 아직 안 받음 */
    val claimable: Boolean get() = joined && achieved && !claimed

    val inProgress: Boolean get() = joined && !achieved && !claimed

    /**
     * 연속 칸(2026-12-14 수정본 — 목표 일수만큼): 지금 이어지는 날의 첫날부터(없으면 오늘부터).
     * 이미 채웠으면 처음 채운 이어진 날들. 칸이 주를 넘으면 일요일에 맞춰 앞으로 당긴다.
     */
    fun streakWindow(weekStart: LocalDate, today: LocalDate): List<LocalDate> {
        val n = goal.toInt().coerceIn(1, 7)
        val have = days.toSet()
        val sunday = weekStart.plusDays(6)
        var start: LocalDate = today
        if (achieved) {
            var run = 0
            var d = weekStart
            while (!d.isAfter(sunday)) {
                run = if (d in have) run + 1 else 0
                if (run >= n) { start = d.minusDays((n - 1).toLong()); break }
                d = d.plusDays(1)
            }
        } else {
            val end = if (today in have) today else today.minusDays(1)
            if (end in have) {
                start = end
                while (start.minusDays(1) in have && !start.minusDays(1).isBefore(weekStart)) start = start.minusDays(1)
            }
        }
        if (start.plusDays((n - 1).toLong()).isAfter(sunday)) start = sunday.minusDays((n - 1).toLong())
        if (start.isBefore(weekStart)) start = weekStart
        return (0 until n).map { start.plusDays(it.toLong()) }
    }
}

data class ChallengeRun(val id: Long, val startedAt: Long, val km: Double, val day: LocalDate)

data class ChallengeWeek(
    val on: Boolean,
    val week: LocalDate,
    val endsAt: Long,
    val today: LocalDate,
    val challenges: List<Challenge>,
    val runs: List<ChallengeRun>,
) {
    val joined: List<Challenge> get() = challenges.filter { it.joined }
    val inProgress: List<Challenge> get() = challenges.filter { it.inProgress }.sortedByDescending { it.fraction }
    val open: List<Challenge> get() = challenges.filter { !it.joined }
    val claimable: List<Challenge> get() = challenges.filter { it.claimable }

    /** 마감까지 남은 날(오늘 포함 — 일요일이면 1) */
    fun daysLeft(): Int = (java.time.temporal.ChronoUnit.DAYS.between(today, week.plusDays(7)).toInt()).coerceAtLeast(1)

    /** 이번 주 한 번에 가장 멀리 */
    val bestKm: Double get() = runs.maxOfOrNull { it.km } ?: 0.0

    companion object {
        val ZONE: ZoneId = ZoneId.of("Asia/Seoul")

        fun parse(body: String): ChallengeWeek? = runCatching {
            val o = Json.parseToJsonElement(body) as? JsonObject ?: return@runCatching null
            val on = o.bool("on") ?: false
            if (!on) return@runCatching ChallengeWeek(false, LocalDate.now(ZONE), 0L, LocalDate.now(ZONE), emptyList(), emptyList())
            ChallengeWeek(
                on = true,
                week = o.date("week") ?: return@runCatching null,
                endsAt = o.str("ends_at")?.let { instant(it) } ?: 0L,
                today = o.date("today") ?: LocalDate.now(ZONE),
                challenges = (o["challenges"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonObject)?.let(::challengeOf) },
                runs = (o["runs"] as? JsonArray).orEmpty().mapNotNull { r ->
                    val x = r as? JsonObject ?: return@mapNotNull null
                    ChallengeRun(
                        id = x.dbl("id")?.toLong() ?: return@mapNotNull null,
                        startedAt = x.str("started_at")?.let { instant(it) } ?: return@mapNotNull null,
                        km = x.dbl("km") ?: 0.0,
                        day = x.date("day") ?: return@mapNotNull null,
                    )
                },
            )
        }.getOrNull()

        internal fun challengeOf(x: JsonObject): Challenge? {
            return Challenge(
            code = x.str("code") ?: return null,
            kind = ChallengeKind.of(x.str("kind")) ?: return null,
            goal = x.dbl("goal") ?: return null,
            dayKm = x.dbl("day_km") ?: 0.0,
            minKm = x.dbl("min_km") ?: 0.0,
            nightHour = x.dbl("night_hour")?.toInt() ?: 20,
            joined = x.bool("joined") ?: false,
            claimed = x.bool("claimed") ?: false,
            progress = x.dbl("progress") ?: 0.0,
            current = x.dbl("current")?.toInt() ?: 0,
            days = (x["days"] as? JsonArray).orEmpty().mapNotNull { d ->
                (d as? JsonPrimitive)?.takeIf { it.isString }?.content?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
            },
            achieved = x.bool("achieved") ?: false,
            people = x.dbl("people")?.toInt() ?: 0,
        )
        }

        private fun instant(s: String): Long? = runCatching { java.time.OffsetDateTime.parse(s).toInstant().toEpochMilli() }.getOrNull()
            ?: runCatching { Instant.parse(s).toEpochMilli() }.getOrNull()
    }
}

/** 지난 챌린지 한 줄 */
data class ChallengePast(
    val code: String,
    val kind: ChallengeKind,
    val goal: Double,
    val week: LocalDate,
    val progress: Double,
    val achieved: Boolean,
    val claimed: Boolean,
) {
    companion object {
        fun parse(body: String): List<ChallengePast>? = runCatching {
            val rows = Json.parseToJsonElement(body) as? JsonArray ?: return@runCatching null
            rows.mapNotNull { r ->
                val x = r as? JsonObject ?: return@mapNotNull null
                ChallengePast(
                    code = x.str("code") ?: return@mapNotNull null,
                    kind = ChallengeKind.of(x.str("kind")) ?: return@mapNotNull null,
                    goal = x.dbl("goal") ?: return@mapNotNull null,
                    week = x.date("week") ?: return@mapNotNull null,
                    progress = x.dbl("progress") ?: 0.0,
                    achieved = x.bool("achieved") ?: false,
                    claimed = x.bool("claimed") ?: false,
                )
            }
        }.getOrNull()
    }
}

/** 이번 러닝으로 챌린지가 어떻게 움직이는지(달리는 중 · 끝 — 저장 전 미리보기, 서버가 다시 센다) */
data class ChallengeMove(val challenge: Challenge, val before: Double, val after: Double) {
    val reaches: Boolean get() = !challenge.achieved && after >= challenge.goal
    val moved: Boolean get() = after > before
}

object ChallengePreview {
    /**
     * 참여했고 아직 달성 전인 챌린지가 이번 러닝([km] · [startedAt])으로 어디까지 가는지.
     * 연속은 오늘 아직 기준을 못 채웠고 이번 러닝으로 채우면 하루 더한다.
     */
    fun moves(week: ChallengeWeek?, km: Double, startedAt: Long): List<ChallengeMove> {
        if (week == null || !week.on) return emptyList()
        val start = Instant.ofEpochMilli(startedAt).atZone(ChallengeWeek.ZONE)
        val day = start.toLocalDate()
        if (day.isBefore(week.week) || !day.isBefore(week.week.plusDays(7))) return emptyList()
        val todaySoFar = week.runs.filter { it.day == day }.sumOf { it.km }
        return week.challenges.filter { it.inProgress }.map { c ->
            when (c.kind) {
                ChallengeKind.WEEK_KM -> ChallengeMove(c, c.progress, c.progress + km)
                ChallengeKind.SINGLE_KM -> ChallengeMove(c, c.progress, maxOf(c.progress, km))
                ChallengeKind.NIGHT_RUNS -> {
                    val counts = start.hour >= c.nightHour && km >= c.minKm
                    ChallengeMove(c, c.progress, c.progress + if (counts) 1 else 0)
                }
                ChallengeKind.STREAK_DAYS -> {
                    val filled = day in c.days || todaySoFar + km < c.dayKm
                    ChallengeMove(c, c.current.toDouble(), (if (filled) c.current else c.current + 1).toDouble())
                }
            }
        }
    }

    /** 달성에 가장 가까운 하나(달리는 중 한 줄) */
    fun closest(moves: List<ChallengeMove>): ChallengeMove? =
        moves.maxByOrNull { if (it.challenge.goal <= 0) 0.0 else it.after / it.challenge.goal }
}

private fun JsonObject.prim(k: String): JsonPrimitive? = this[k] as? JsonPrimitive
private fun JsonObject.str(k: String): String? = prim(k)?.takeIf { it.isString }?.content
private fun JsonObject.bool(k: String): Boolean? = prim(k)?.booleanOrNull
private fun JsonObject.dbl(k: String): Double? = prim(k)?.let { it.doubleOrNull ?: it.content.toDoubleOrNull() }?.takeIf { it.isFinite() }
private fun JsonObject.date(k: String): LocalDate? = str(k)?.let { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }
