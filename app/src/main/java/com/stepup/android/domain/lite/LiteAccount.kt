package com.stepup.android.domain.lite

import com.stepup.android.domain.DailyRewards
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.TrackPoint
import com.stepup.android.domain.haversineMeters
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
 * LITE 계정(서버 lite_join · lite_me · lite_runs · lite_run — 1차 약속 LITE-CONTRACT). 숫자는 모두 서버 값이다 —
 * 포인트 · 하루 최대 · 레벨은 앱이 셈하지 않고 받은 대로 보인다.
 */

/** 라이트 신발 — 능력치 없이 레벨만(Lv1 ~ [maxLevel]). 신은 신발만 자란다. 지금은 가입 때 주는 기본 신발 하나뿐 */
data class LiteShoe(
    val id: String,
    val model: String,
    val level: Int,
    val maxLevel: Int,
    /** 이 레벨에서 쌓은 걸음 */
    val stepsInLevel: Long,
    /** 한 레벨에 드는 걸음 */
    val stepsPerLevel: Long,
    /** 이 신발 레벨의 하루 최대 포인트 */
    val cap: Int,
) {
    /** 끝 레벨이다 — 더 자라지 않는다 */
    val maxed: Boolean get() = maxLevel in 1..level

    /** 다음 레벨까지 남은 걸음 — 끝 레벨이면 0 */
    val toNext: Long get() = if (maxed) 0 else (stepsPerLevel - stepsInLevel).coerceAtLeast(0)

    /** 이 레벨 막대(0..1) — 끝 레벨이면 가득 */
    val progress: Float
        get() = when {
            maxed -> 1f
            stepsPerLevel <= 0 -> 0f
            else -> (stepsInLevel.toFloat() / stepsPerLevel).coerceIn(0f, 1f)
        }

    companion object {
        /** 가입 때 주는 기본 신발 */
        const val BASIC = "BASIC"

        internal fun of(o: JsonObject): LiteShoe? {
            val id = o.str("id") ?: return null
            return LiteShoe(
                id = id,
                model = o.str("model") ?: BASIC,
                level = o.int("level") ?: 1,
                maxLevel = o.int("max_level") ?: 20,
                stepsInLevel = o.long("steps_in_level") ?: 0,
                stepsPerLevel = o.long("steps_per_level") ?: 0,
                cap = o.int("cap") ?: 0,
            )
        }
    }
}

/** 내 라이트 계정 — [joined] 가 false 면 아직 라이트 계정이 없다(나머지는 0 · null) */
data class LiteMe(
    val joined: Boolean,
    val points: Long = 0,
    val totalMeters: Double = 0.0,
    val runs: Int = 0,
    val todayPoints: Int = 0,
    val todayCap: Int = 0,
    val shoe: LiteShoe? = null,
    /** 경제 2판(서버 0144) — 체력 · 광고로 받기 · 플러스. 서버가 2판이 아니면 null(예전 그대로) */
    val economy: LiteEconomyV2? = null,
) {
    val totalKm: Double get() = totalMeters / 1000.0

    companion object {
        /** lite_me · lite_join 의 대답(json 하나 — 배열로 오면 첫 줄). 읽지 못하면 null */
        fun parse(body: String): LiteMe? = runCatching {
            val o = firstObject(Json.parseToJsonElement(body)) ?: return null
            of(o)
        }.getOrNull()

        internal fun of(o: JsonObject): LiteMe {
            if (o.bool("joined") == false) return LiteMe(joined = false)
            return LiteMe(
                joined = o.bool("joined") ?: true,
                points = o.long("points") ?: 0,
                totalMeters = o.dbl("total_m") ?: 0.0,
                runs = o.int("runs") ?: 0,
                todayPoints = o.int("today_points") ?: 0,
                todayCap = o.int("today_cap") ?: 0,
                shoe = (o["shoe"] as? JsonObject)?.let { LiteShoe.of(it) },
                economy = LiteEconomyV2.of(o),
            )
        }
    }
}

/**
 * 라이트 러닝 한 번 — lite_runs 의 줄(경로 · 까닭 없음), lite_run 이면 [route] · [reason] 까지.
 * [verdict] 'OK' 는 포인트가 쌓인 러닝, 'VOID' 는 0P · 신발이 자라지 않은 러닝([reason] 은 사람 말 한 문장).
 */
data class LiteRun(
    val id: String,
    val startedAt: Long,
    val endedAt: Long,
    val activeSec: Long,
    val steps: Long,
    val distanceMeters: Double,
    val points: Int,
    val flash: Boolean,
    val verdict: String,
    val route: List<TrackPoint> = emptyList(),
    val reason: String? = null,
    /** 경제 2판(서버 0144) — 체력이 덮은 시간 · 덮지 못한 시간(포인트 없이 기록만). 1판이면 0 */
    val countedSec: Long = 0,
    val uncountedSec: Long = 0,
    /** 걸음으로 받은 포인트(소수) · 체력 회복으로 · 2배로 더 받은 포인트 */
    val walkPoints: Double = 0.0,
    val recoverPoints: Int = 0,
    val doublePoints: Int = 0,
    val doubled: Boolean = false,
    /** 지금 체력 회복 · 2배로 더 받을 수 있다(오늘 러닝만 — 서버가 정한다) · 2배로 더해질 포인트(어림) */
    val canRecover: Boolean = false,
    val canDouble: Boolean = false,
    val doubleBonus: Int = 0,
) {
    val void: Boolean get() = verdict.equals(VOID, ignoreCase = true)
    val km: Double get() = distanceMeters / 1000.0

    /** 평균 페이스(초 / km) — 50m 를 못 갔거나 시간이 없으면 null */
    val paceSecPerKm: Long?
        get() = if (distanceMeters < 50 || activeSec <= 0) null else Math.round(activeSec / (distanceMeters / 1000.0))

    companion object {
        const val OK = "OK"
        const val VOID = "VOID"

        /** lite_runs 의 대답 — json 배열. 읽지 못한 줄은 건너뛴다. 대답을 읽지 못하면 null */
        fun parseList(body: String): List<LiteRun>? = runCatching {
            val e = Json.parseToJsonElement(body)
            val rows = when (e) {
                is JsonArray -> e
                // 함수가 json 을 돌려주면 배열 하나가 그대로, setof 면 줄마다 — 둘 다 받는다
                is JsonObject -> JsonArray(listOf(e))
                else -> return null
            }
            rows.mapNotNull { (it as? JsonObject)?.let(::of) }
        }.getOrNull()

        /** lite_run 의 대답 — json 하나(배열로 오면 첫 줄) */
        fun parseOne(body: String): LiteRun? = runCatching {
            firstObject(Json.parseToJsonElement(body))?.let(::of)
        }.getOrNull()

        internal fun of(o: JsonObject): LiteRun? {
            val id = o.str("id") ?: return null
            val started = o.str("started_at")?.let(DailyRewards::serverMillis) ?: return null
            val ended = o.str("ended_at")?.let(DailyRewards::serverMillis) ?: started
            return LiteRun(
                id = id,
                startedAt = started,
                endedAt = ended,
                activeSec = o.long("active_sec") ?: ((ended - started) / 1000).coerceAtLeast(0),
                steps = o.long("steps") ?: 0,
                distanceMeters = o.dbl("distance_m") ?: 0.0,
                points = o.int("points") ?: 0,
                flash = o.bool("flash") ?: (o.str("flash_post_id") != null),
                verdict = o.str("verdict") ?: OK,
                route = LiteRoute.parse(o["route"]),
                reason = o.str("reason")?.trim()?.takeIf { it.isNotEmpty() },
                countedSec = o.long("counted_sec") ?: 0,
                uncountedSec = o.long("uncounted_sec") ?: 0,
                walkPoints = o.dbl("walk_points") ?: o.dbl("walk_exact") ?: 0.0,
                recoverPoints = o.int("recover_points") ?: 0,
                doublePoints = o.int("double_points") ?: 0,
                doubled = o.bool("doubled") ?: false,
                canRecover = o.bool("can_recover") ?: false,
                canDouble = o.bool("can_double") ?: false,
                doubleBonus = o.int("double_bonus") ?: 0,
            )
        }
    }
}

/**
 * 러닝 경로 — 어떤 모양으로 와도 읽는다(앱 B 가 보내는 모양을 서버가 그대로 돌려준다):
 * 글자 "위도,경도,시각;…"(RunTrack) · "위도,경도;…", 배열 [[위도,경도,시각?], …] · [{"lat","lng","t"|"at"}, …].
 * 시각이 없는 점은 0 — 구간 페이스는 시각이 있는 경로에서만 센다.
 */
object LiteRoute {
    fun parse(e: JsonElement?): List<TrackPoint> = runCatching {
        when (e) {
            null, is JsonNull -> emptyList()
            is JsonPrimitive -> if (e.isString) parseText(e.content) else emptyList()
            is JsonArray -> e.mapNotNull(::point)
            is JsonObject -> (e["points"] as? JsonArray)?.mapNotNull(::point).orEmpty()
        }
    }.getOrDefault(emptyList())

    private fun parseText(raw: String): List<TrackPoint> {
        val text = raw.trim()
        if (text.startsWith("[") || text.startsWith("{")) return parse(Json.parseToJsonElement(text))
        if (text.isEmpty()) return emptyList()
        return text.split(';').mapNotNull { chunk ->
            val parts = chunk.split(',')
            if (parts.size < 2) return@mapNotNull null
            val lat = parts[0].trim().toDoubleOrNull() ?: return@mapNotNull null
            val lng = parts[1].trim().toDoubleOrNull() ?: return@mapNotNull null
            TrackPoint(lat, lng, parts.getOrNull(2)?.trim()?.toLongOrNull() ?: 0L)
        }.filter(::valid)
    }

    private fun point(e: JsonElement): TrackPoint? {
        val p = when (e) {
            is JsonArray -> {
                val lat = (e.getOrNull(0) as? JsonPrimitive)?.doubleOrNull ?: return null
                val lng = (e.getOrNull(1) as? JsonPrimitive)?.doubleOrNull ?: return null
                TrackPoint(lat, lng, (e.getOrNull(2) as? JsonPrimitive)?.let(::timeOf) ?: 0L)
            }
            is JsonObject -> {
                val lat = e.dbl("lat") ?: return null
                val lng = e.dbl("lng") ?: e.dbl("lon") ?: return null
                TrackPoint(lat, lng, (e["t"] ?: e["at"])?.let { it as? JsonPrimitive }?.let(::timeOf) ?: 0L)
            }
            else -> return null
        }
        return p.takeIf(::valid)
    }

    /** 시각 — epoch ms 숫자 또는 timestamptz 글자 */
    private fun timeOf(p: JsonPrimitive): Long? =
        if (p.isString) DailyRewards.serverMillis(p.content) else p.longOrNull ?: p.doubleOrNull?.toLong()

    private fun valid(p: TrackPoint) = p.lat in -90.0..90.0 && p.lng in -180.0..180.0 && !(p.lat == 0.0 && p.lng == 0.0)
}

/**
 * km 구간 페이스 — 시각이 있는 경로에서 1km 를 넘을 때마다 그 1km 에 든 시간(초). 경계는 두 점 사이를 거리로 나눠 시각을 맞춘다.
 * 다 채운 km 만 센다(끝의 모자란 구간은 빼고). 시각이 없거나 경로가 짧으면 빈 목록 — 화면은 구간 칸을 두지 않는다.
 */
object LiteSplits {
    fun of(route: List<TrackPoint>, maxSplits: Int = 42): List<Long> {
        val timed = route.filter { it.at > 0 }
        if (timed.size < 2 || timed.size * 2 < route.size) return emptyList()
        val out = ArrayList<Long>()
        var walked = 0.0
        var lastMarkAt = timed.first().at.toDouble()
        for (i in 1 until timed.size) {
            val a = timed[i - 1]
            val b = timed[i]
            if (b.at < a.at) return emptyList()
            val d = haversineMeters(GeoPoint(a.lat, a.lng), GeoPoint(b.lat, b.lng))
            if (d <= 0.0) continue
            val to = walked + d
            while (to >= (out.size + 1) * 1000.0 && out.size < maxSplits) {
                val mark = (out.size + 1) * 1000.0
                val at = a.at + (b.at - a.at) * ((mark - walked) / d)
                out += Math.round((at - lastMarkAt) / 1000.0)
                lastMarkAt = at
            }
            walked = to
        }
        return out
    }
}

/** 한 달 — 그 달에 달린 날(쌓인 러닝만), 거리 합 · 횟수 */
data class LiteMonth(val days: Set<Int>, val meters: Double, val runs: Int) {
    companion object {
        /** [runs] 가운데 [year]년 [month]월([zone] 날짜)에 시작한 러닝 — 포인트가 쌓이지 않은 러닝(VOID)은 세지 않는다 */
        fun of(runs: List<LiteRun>, year: Int, month: Int, zone: java.time.ZoneId): LiteMonth {
            val inMonth = runs.filter { !it.void }.filter { run ->
                val d = java.time.Instant.ofEpochMilli(run.startedAt).atZone(zone).toLocalDate()
                d.year == year && d.monthValue == month
            }
            val days = inMonth.map { java.time.Instant.ofEpochMilli(it.startedAt).atZone(zone).dayOfMonth }.toSet()
            return LiteMonth(days, inMonth.sumOf { it.distanceMeters }, inMonth.size)
        }
    }
}

/** 화면 숫자 모양 — 시간 32:14 · 1:02:05, 페이스 6′12″, 천 단위 쉼표, km 소수 */
object LiteFormat {
    fun duration(totalSec: Long): String {
        val s = totalSec.coerceAtLeast(0)
        val h = s / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return if (h > 0) "%d:%02d:%02d".format(java.util.Locale.ROOT, h, m, sec) else "%d:%02d".format(java.util.Locale.ROOT, m, sec)
    }

    fun pace(secPerKm: Long): String = "%d′%02d″".format(java.util.Locale.ROOT, secPerKm / 60, secPerKm % 60)

    fun count(n: Long): String = "%,d".format(java.util.Locale.ROOT, n)

    /** 소수 둘째 자리까지 버림(올려 보이지 않는다) */
    fun km2(km: Double): String = "%.2f".format(java.util.Locale.ROOT, Math.floor(km.coerceAtLeast(0.0) * 100) / 100)

    /** 소수 첫째 자리까지 버림 */
    fun km1(km: Double): String = "%.1f".format(java.util.Locale.ROOT, Math.floor(km.coerceAtLeast(0.0) * 10) / 10)
}

private fun firstObject(e: JsonElement): JsonObject? = when (e) {
    is JsonObject -> e
    is JsonArray -> e.firstOrNull() as? JsonObject
    else -> null
}

private fun JsonObject.prim(k: String): JsonPrimitive? = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }
private fun JsonObject.str(k: String): String? = prim(k)?.contentOrNull
private fun JsonObject.long(k: String): Long? = prim(k)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() ?: it.contentOrNull?.toDoubleOrNull()?.toLong() }
private fun JsonObject.int(k: String): Int? = long(k)?.toInt()
private fun JsonObject.dbl(k: String): Double? = prim(k)?.let { it.doubleOrNull ?: it.contentOrNull?.toDoubleOrNull() }
private fun JsonObject.bool(k: String): Boolean? = prim(k)?.booleanOrNull
