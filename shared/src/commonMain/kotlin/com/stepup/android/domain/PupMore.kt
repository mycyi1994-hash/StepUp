package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 스댕이 키우기 1-b · 1-b+(서버 0140 ~ 0142, 기획서 11 · 12 · 13 · 16 · 17장): 이번 주 도장 · 주간 미션 · 도전 과제 · 기념품 · 이벤트 ·
 * 앨범(졸업한 스댕이 · 배지) · 같이 달린 사람 방 구경 · 기기 알림 판단. 숫자 · 판정은 서버 값이고, 화면이 무엇을 보일지만 고른다.
 */

/** 보상 글자 한 조각(24장 5절 — "FOOD:2,BALL:5" · "DECO:SCARF" · "ROOM:RUG" · "THEME:RT_SNOW" · "BOX:GIFT" · "ITEM:…") */
sealed interface PupGive {
    data class Food(val n: Int) : PupGive
    data class Ball(val n: Int) : PupGive

    /** 꾸미기 · 방 소품 · 테마 · 방 색 — 그림은 코드로 찾는다 */
    data class Thing(val kind: String, val code: String) : PupGive
    data class Other(val raw: String) : PupGive

    companion object {
        fun parse(text: String?): List<PupGive> = text.orEmpty().split(',').mapNotNull { part ->
            val t = part.trim()
            if (t.isEmpty()) return@mapNotNull null
            val kind = t.substringBefore(':')
            val rest = t.substringAfter(':', "")
            when (kind) {
                "FOOD" -> rest.toIntOrNull()?.let(::Food)
                "BALL" -> rest.toIntOrNull()?.let(::Ball)
                "DECO", "ROOM", "THEME" -> if (rest.isNotEmpty()) Thing(kind, rest) else null
                else -> Other(t)
            }
        }

        fun food(list: List<PupGive>) = list.filterIsInstance<Food>().sumOf { it.n }
        fun ball(list: List<PupGive>) = list.filterIsInstance<Ball>().sumOf { it.n }
    }
}

/** 이번 주 미션 한 줄(서버가 pup_me week.missions 로 내려줄 때만 — 이름은 서버가 4개 언어 글로) */
data class PupWeekMission(
    val code: String,
    val names: Map<String, String>,
    val kind: String?,
    val goal: Int,
    val progress: Int,
    val food: Int,
    val ball: Int,
    val claimed: Boolean,
    val ready: Boolean,
) {
    val left: Int get() = (goal - progress).coerceAtLeast(0)
    val claimable: Boolean get() = ready && !claimed

    /** 걸음 미션(날 수를 센다) — 「하루 더 채우면 받아요」 */
    val dayKind: Boolean get() = kind?.startsWith("WALK") == true || kind == "GOAL"

    fun name(lang: String): String = names[lang] ?: names["en"] ?: names["ko"] ?: code
}

/** 이번 주 도장(11장 · pup_me week) */
data class PupWeek(
    val monday: String?,
    val stamps: List<Boolean>,
    val claimed: Set<Int>,
    val claimable: Set<Int>,
    val prevMonday: String?,
    val prevClaimable: List<Int>,
    /** 도장 수 → 보상(서버가 rewards 를 주지 않으면 11장 기본표) */
    val rewards: Map<Int, List<PupGive>>,
    val missions: List<PupWeekMission>,
    /** 오늘이 이번 주 몇째 날(0 = 월) — 모르면 null */
    val todayIndex: Int?,
) {
    val count: Int get() = stamps.count { it }
    val tiers: List<Int> get() = rewards.keys.sorted()
    val full: Boolean get() = stamps.size == 7 && stamps.all { it }
    val prevLeft: Boolean get() = prevMonday != null && prevClaimable.isNotEmpty()

    /** 메뉴 · 미션 시트 입구 점 — 받을 것이 있다 */
    val dot: Boolean get() = claimable.isNotEmpty() || prevLeft || missions.any { it.claimable }

    fun state(n: Int): TierState = when {
        n in claimed -> TierState.CLAIMED
        n in claimable -> TierState.READY
        else -> TierState.LEFT
    }

    fun leftFor(n: Int): Int = (n - count).coerceAtLeast(0)

    fun prevFood(): Int = prevClaimable.sumOf { PupGive.food(rewards[it].orEmpty()) }
    fun prevBall(): Int = prevClaimable.sumOf { PupGive.ball(rewards[it].orEmpty()) }

    enum class TierState { LEFT, READY, CLAIMED }

    companion object {
        /** 11장 기본 — 도장 3개 사료 2, 5개 공 5, 7개 사료 3 공 5 */
        val DEFAULT_REWARDS: Map<Int, List<PupGive>> = mapOf(
            3 to PupGive.parse("FOOD:2"), 5 to PupGive.parse("BALL:5"), 7 to PupGive.parse("FOOD:3,BALL:5"),
        )

        /** pup_me(또는 쓰기 답)의 week 칸 — 없으면 null */
        fun of(root: JsonObject): PupWeek? {
            val w = root["week"] as? JsonObject ?: return null
            val monday = w.s("monday")
            // 오늘(한국 날짜) — 서버 시각(server_now)이 있으면 그것으로, 없으면 이 폰 시각으로
            val seoul = java.time.ZoneId.of("Asia/Seoul")
            val today = root.s("day")?.let { runCatching { java.time.LocalDate.parse(it.take(10)) }.getOrNull() }
                ?: root.s("server_now")?.let { runCatching { java.time.OffsetDateTime.parse(it).atZoneSameInstant(seoul).toLocalDate() }.getOrNull() }
                ?: java.time.LocalDate.now(seoul)
            val todayIndex = runCatching {
                java.time.temporal.ChronoUnit.DAYS.between(java.time.LocalDate.parse(monday!!.take(10)), today).toInt()
            }.getOrNull()?.takeIf { it in 0..6 }
            val prev = w["prev"] as? JsonObject
            val rewards = (w["rewards"] as? JsonObject)?.entries?.mapNotNull { (k, v) ->
                val n = k.toIntOrNull() ?: return@mapNotNull null
                n to PupGive.parse((v as? JsonPrimitive)?.takeIf { it.isString }?.content)
            }?.toMap()?.takeIf { it.isNotEmpty() } ?: DEFAULT_REWARDS
            return PupWeek(
                monday = monday,
                stamps = w.a("stamps").map { (it as? JsonPrimitive)?.content == "true" }.let { s -> (s + List(7) { false }).take(7) },
                claimed = w.a("claimed").mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.toSet(),
                claimable = w.a("claimable").mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.toSet(),
                prevMonday = prev?.s("monday"),
                prevClaimable = prev?.a("claimable")?.mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.orEmpty(),
                rewards = rewards,
                missions = w.a("missions").mapNotNull { weekMission(it) },
                todayIndex = todayIndex,
            )
        }

        fun parse(body: String): PupWeek? = runCatching { of(Json.parseToJsonElement(body) as JsonObject) }.getOrNull()

        private fun weekMission(e: JsonElement): PupWeekMission? {
            val o = e as? JsonObject ?: return null
            val code = o.s("code") ?: return null
            val names = listOf("ko", "en", "ja", "zh").mapNotNull { l -> o.s("name_$l")?.let { l to it } }.toMap()
            val gives = PupGive.parse(o.s("reward"))
            return PupWeekMission(
                code = code, names = names, kind = o.s("kind"), goal = o.i("goal") ?: 1, progress = o.i("progress") ?: 0,
                food = o.i("food") ?: PupGive.food(gives), ball = o.i("ball") ?: PupGive.ball(gives),
                claimed = o.b("claimed"), ready = o.b("ready") || o.b("claimable"),
            )
        }
    }
}

/** 도전 과제 · 기념품 · 이벤트 한 줄(pup_quests) */
data class PupQuest(
    val code: String,
    val kind: String?,
    val goal: Int,
    val progress: Int,
    val reward: List<PupGive>,
    val claimed: Boolean,
    val claimable: Boolean,
    /** 기념품: 처음 넘은 러닝 거리(m) */
    val firstM: Int? = null,
    val from: String? = null,
    val to: String? = null,
) {
    val pct: Float get() = if (goal <= 0) 1f else (progress.toFloat() / goal).coerceIn(0f, 1f)
}

/** 도전 과제 갈래(14.14 P-18 갈래 줄) — 같은 kind 를 goal 차례로 */
data class PupQuestLine(val kind: String, val tiers: List<PupQuest>) {
    /** 지금 보일 단(받을 것 → 아직 → 모두 받음이면 마지막) */
    val current: PupQuest get() = tiers.firstOrNull { it.claimable } ?: tiers.firstOrNull { !it.claimed } ?: tiers.last()
    val allClaimed: Boolean get() = tiers.all { it.claimed }
}

data class PupQuests(val quests: List<PupQuest>, val mementos: List<PupQuest>, val events: List<PupQuest>) {
    val claimable: Int get() = (quests + mementos + events).count { it.claimable }

    /** 목록 차례(P-18 목록): 받을 것 → 하는 중(진척 큰 순) → 받은 것 */
    val ordered: List<PupQuest>
        get() = quests.filter { it.claimable } + quests.filter { !it.claimable && !it.claimed }.sortedByDescending { it.pct } +
            quests.filter { it.claimed }

    /** 갈래(같은 kind) 묶음 — 단이 둘 이상인 갈래가 둘 이상이면(0141 단계 과제) 갈래 줄로 그린다 */
    val lines: List<PupQuestLine>
        get() = quests.groupBy { it.kind ?: it.code }.map { (k, v) -> PupQuestLine(k, v.sortedBy { it.goal }) }

    val tiered: Boolean get() = lines.count { it.tiers.size > 1 } >= 2

    companion object {
        fun parse(body: String): PupQuests? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            if (!o.containsKey("quests") && !o.containsKey("mementos")) return@runCatching null
            PupQuests(o.a("quests").mapNotNull(::quest), o.a("mementos").mapNotNull(::quest), o.a("events").mapNotNull(::quest))
        }.getOrNull()

        private fun quest(e: JsonElement): PupQuest? {
            val o = e as? JsonObject ?: return null
            return PupQuest(
                code = o.s("code") ?: return null, kind = o.s("kind"), goal = o.i("goal") ?: 1, progress = o.i("progress") ?: 0,
                reward = PupGive.parse(o.s("reward")), claimed = o.b("claimed"), claimable = o.b("claimable"),
                firstM = o.i("m"), from = o.s("from"), to = o.s("to"),
            )
        }
    }
}

/** 받기 답(pup_week_claim · pup_quest_claim · pup_claim) — 거절이면 [reason] */
data class PupMoreReply(val ok: Boolean, val reason: String?, val claimed: PupClaimed?, val placed: Boolean, val week: PupWeek?) {
    companion object {
        fun parse(body: String): PupMoreReply? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            val c = o["claimed"] as? JsonObject
            PupMoreReply(
                ok = o["ok"]?.let { o.b("ok") } ?: true,
                reason = o.s("reason"),
                claimed = c?.let { PupClaimed(it.s("code") ?: "", it.s("day"), it.i("food") ?: 0, it.i("ball") ?: 0, it.s("reward")) },
                placed = c?.get("placed")?.let { it !is JsonNull } ?: false,
                week = PupWeek.of(o),
            )
        }.getOrNull()
    }
}

// ── 앨범(16장) ──

data class PupAlbumStage(val stage: Int, val at: String)

data class PupAlbumEntry(
    val season: Int,
    val name: String?,
    val giftReward: String?,
    val giftSubstituted: Boolean,
    val startedAt: String?,
    val graduatedAt: String?,
    val plays: Int,
    val petDays: Int,
    val stages: List<PupAlbumStage>,
    val color: String?,
    val persona: String?,
    val roomTheme: String?,
    val favProp: String?,
    val wear: JsonObject?,
) {
    val graduated: Boolean get() = graduatedAt != null

    /** 함께한 날(시작일 ~ 졸업일, 둘 다 셈) */
    val days: Int?
        get() = runCatching {
            val from = java.time.LocalDate.parse(startedAt!!.take(10))
            val to = java.time.LocalDate.parse(graduatedAt!!.take(10))
            (java.time.temporal.ChronoUnit.DAYS.between(from, to) + 1).toInt()
        }.getOrNull()

    fun reachedAt(stage: Int): String? = stages.firstOrNull { it.stage == stage }?.at
}

data class PupAlbumBadge(val season: Int, val name: String?, val at: String?)

data class PupAlbumBook(val entries: List<PupAlbumEntry>, val badges: List<PupAlbumBadge>, val seasonsDone: Int) {
    /** 졸업한 스댕이(최근이 앞) */
    val graduated: List<PupAlbumEntry> get() = entries.filter { it.graduated }.sortedByDescending { it.season }

    /** 배지 1 · 3 · 5마리(seasons_done 하나 — 16장) */
    fun badgeOn(n: Int): Boolean = seasonsDone >= n

    companion object {
        val BADGES = listOf(1, 3, 5)

        fun parse(body: String): PupAlbumBook? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            if (!o.containsKey("seasons")) return@runCatching null
            val entries = o.a("seasons").mapNotNull { e ->
                val s = e as? JsonObject ?: return@mapNotNull null
                PupAlbumEntry(
                    season = s.i("season") ?: return@mapNotNull null, name = s.s("name"), giftReward = s.s("gift_reward"),
                    giftSubstituted = s.b("gift_substituted"), startedAt = s.s("started_at"), graduatedAt = s.s("graduated_at"),
                    plays = s.i("plays") ?: 0, petDays = s.i("pet_days") ?: 0,
                    stages = s.a("stages").mapNotNull { st ->
                        val r = st as? JsonObject ?: return@mapNotNull null
                        PupAlbumStage(r.i("stage") ?: return@mapNotNull null, r.s("at") ?: return@mapNotNull null)
                    }.sortedBy { it.stage },
                    color = s.s("color"), persona = s.s("persona"), roomTheme = s.s("room_theme"), favProp = s.s("fav_prop"),
                    wear = s["wear"] as? JsonObject,
                )
            }
            val badges = o.a("badges").mapNotNull { e ->
                val b = e as? JsonObject ?: return@mapNotNull null
                PupAlbumBadge(b.i("season") ?: return@mapNotNull null, b.s("name"), b.s("at"))
            }
            PupAlbumBook(entries, badges, o.i("seasons_done") ?: entries.count { it.graduated })
        }.getOrNull()
    }
}

// ── 같이 달린 사람 방 구경(1-b+, 13장 · 30.8 · 0142) ──

data class PupFriend(
    val userId: String,
    val name: String?,
    val pupName: String?,
    val stage: Int,
    val persona: String?,
    val favProp: String?,
    val roomColor: String?,
    val roomTheme: String?,
    /** 자리 → 소품 코드(빈 자리는 빠짐) */
    val slots: Map<String, String>,
    val visitedToday: Boolean,
    val color: String? = null,
) {
    companion object {
        internal fun of(o: JsonObject): PupFriend? {
            val id = o.s("user_id") ?: return null
            return PupFriend(
            userId = id, name = o.s("name"), pupName = o.s("pup_name"), stage = (o.i("stage") ?: 1).coerceIn(1, 7),
            persona = o.s("persona"), favProp = o.s("fav_prop"), roomColor = o.s("room_color"), roomTheme = o.s("room_theme"),
            slots = (o["room_slots"] as? JsonObject)?.entries?.mapNotNull { (k, v) ->
                val code = when (v) {
                    is JsonObject -> v.s("code")
                    is JsonPrimitive -> v.takeIf { it.isString }?.content
                    else -> null
                } ?: return@mapNotNull null
                k to code
            }?.toMap().orEmpty(),
            visitedToday = o.b("visited_today"),
            color = o.s("color"),
            )
        }
    }
}

/** pup_friends 답 — 꺼졌으면 [off] */
data class PupFriendList(val off: Boolean, val friends: List<PupFriend>) {
    companion object {
        fun parse(body: String): PupFriendList? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            if (o["ok"]?.let { o.b("ok") } == false || o.s("reason") == "off" || o["economy"]?.let { o.b("economy") } == false) {
                return@runCatching PupFriendList(off = true, friends = emptyList())
            }
            PupFriendList(false, o.a("friends").mapNotNull { (it as? JsonObject)?.let(PupFriend::of) })
        }.getOrNull()
    }
}

/** pup_friend_room 답 — 거절이면 [reason](off · not_friend) */
data class PupFriendRoom(val reason: String?, val room: PupFriend?) {
    companion object {
        fun parse(body: String): PupFriendRoom? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            if (o["ok"]?.let { o.b("ok") } == false) return@runCatching PupFriendRoom(o.s("reason") ?: "off", null)
            val r = o["room"] as? JsonObject ?: return@runCatching PupFriendRoom("off", null)
            PupFriendRoom(null, PupFriend.of(r))
        }.getOrNull()
    }
}

// ── 기기 알림(17장 · 25.5, 기본 꺼짐) ──

/** 알림 한 가지 — 12:30 쌓인 공 · 19:30 저녁 남은 것 */
enum class PupReminder(val hour: Int, val minute: Int) {
    PILE(12, 30), EVENING(19, 30);

    companion object {
        /** 21:00 ~ 08:00(기기 시각)에는 보내지 않는다 */
        fun quietHour(hour: Int): Boolean = hour >= 21 || hour < 8

        /** 하루 2번까지 */
        const val DAY_MAX = 2

        /**
         * 지금 보낼 것 — 알림 시각 창(그 시각부터 2시간) 안이고 받을 것이 있을 때만. 경제 값이 없으면 보내지 않는다.
         * [sentToday] 오늘 이미 보낸 종류.
         */
        fun due(e: PupEconomy?, hour: Int, minute: Int, sentToday: Set<PupReminder>): PupReminder? {
            if (e == null || !e.economy || e.holdout || e.needSeason || quietHour(hour)) return null
            if (sentToday.size >= DAY_MAX) return null
            val now = hour * 60 + minute
            return entries.firstOrNull { r ->
                val at = r.hour * 60 + r.minute
                r !in sentToday && now in at until at + 120 && when (r) {
                    PILE -> e.pile.readyNow >= 2
                    EVENING -> e.today.claimable > 0 || e.sheetMissions.any { it.claimable }
                }
            }
        }

        /** 다음 알림 시각(분 단위, 지금 뒤 가장 가까운 것) */
        fun next(hour: Int, minute: Int): Pair<PupReminder, Int> {
            val now = hour * 60 + minute
            val ahead = entries.map { it to (it.hour * 60 + it.minute) }.firstOrNull { it.second > now }
            return ahead?.let { it.first to (it.second - now) } ?: (PILE to (24 * 60 - now + PILE.hour * 60 + PILE.minute))
        }
    }
}

private fun JsonObject.b(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content == "true"
private fun JsonObject.i(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.toDoubleOrNull()?.toInt()
private fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content
private fun JsonObject.a(k: String): List<JsonElement> = (this[k] as? JsonArray).orEmpty()
