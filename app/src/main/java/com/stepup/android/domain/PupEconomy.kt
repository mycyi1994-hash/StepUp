package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.OffsetDateTime

/*
 * 스댕이 키우기 새 경제(서버 0140, 기획서 5 ~ 10장 · 24.6). 미션 → 사료 · 공 → 밥 주기 · 놀아 주기 → 성장(7단계) → 졸업 선물.
 * pup_me · pup_visit … 의 답에서 economy = true 일 때만 읽는다(0129 칸은 PupState 가 그대로 읽는다).
 * 숫자 · 판정은 모두 서버 값이다 — 앱은 셈하지 않고, 화면이 무엇을 보일지만 아래 결정표로 고른다.
 */

enum class PupMood { FULL, HUNGRY }

/** 오늘 놀이 상한의 층 — 첫 시즌 첫날 · 활동한 날 · 활동 없는 날(숫자는 화면에 없다) */
enum class PupCapTier { FIRST, FULL, BASE }

/** 졸업 선물 — 시즌을 시작할 때 고른다(10장) */
enum class PupGift {
    BOX, PACK, DECO;

    companion object {
        fun of(text: String?): PupGift? = entries.firstOrNull { it.name == text }
    }
}

data class PupGauge(val fromStage: Int, val toStage: Int, val pct: Int)

data class PupMission(
    val code: String,
    val day: String?,
    val ready: Boolean,
    val visible: Boolean,
    val claimed: Boolean,
    val food: Int,
    val ball: Int,
    val progress: Int?,
    val goal: Int?,
) {
    /** 받을 수 있다 */
    val claimable: Boolean get() = ready && !claimed && visible

    /** 아직 못 했고 하러 갈 수 있다 */
    val todo: Boolean get() = visible && !claimed && !ready
}

data class PupYesterday(val food: Int, val ball: Int, val codes: List<String>) {
    val any: Boolean get() = codes.isNotEmpty() && (food > 0 || ball > 0)
}

data class PupToday(val foodGot: Int, val ballGot: Int, val leftFood: Int, val leftBall: Int, val claimable: Int)

/** 쌓이는 공(7장) — [readyNow] 지금 받을 수 있는 수(0 ~ 2), [nextAtMs] 다음 공 시각(서버 시계), 하루 다 받았으면 null */
data class PupPile(val readyNow: Int, val nextAtMs: Long?, val gotToday: Int)

data class PupStageReached(val stage: Int, val at: String)

data class PupClient(val soundLead: Int, val autoSfx: Boolean, val stageRays: Boolean, val assetsVersion: Int) {
    companion object { val DEFAULT = PupClient(1, autoSfx = false, stageRays = true, assetsVersion = 1) }
}

data class PupDeco(val head: String?, val neck: String?)

/** 졸업 선물 고르기 칸(P-05) — 서버가 [options] 를 주면 그대로, 없으면 상자 · 꾸러미 · 왕관 */
data class PupGiftOption(val gift: PupGift, val reward: String?, val lockedUntil: String?)

/** 게이지 50% 작은 장면(0143) — [ready] 면 이번 단계에서 아직 보지 않았다. 1단계 · 다 자람이면 서버가 null */
data class PupHalf(val stage: Int, val ready: Boolean)

data class PupEconomy(
    val economy: Boolean,
    val holdout: Boolean,
    /** 서버 시각 − 받은 순간 기기 시각(ms) — 카운트다운은 이것으로 맞춘다(26장 기기 시간을 바꿈) */
    val clockSkewMs: Long,
    val season: Int,
    val points: Int,
    val stage: Int,
    val seasonsDone: Int,
    val food: Int,
    val ball: Int,
    val mood: PupMood,
    val bowl: Int,
    val canEat: Boolean,
    val canPlay: Boolean,
    val capTier: PupCapTier,
    val playDoneToday: Boolean,
    val baseCapHit: Boolean,
    val gauge: PupGauge,
    val missions: List<PupMission>,
    val yesterday: PupYesterday,
    val today: PupToday,
    val pile: PupPile,
    val attendClaimed: Boolean,
    val night: Boolean,
    val name: String?,
    val gift: PupGift?,
    val giftRewardPlanned: String?,
    val deco: PupDeco,
    val client: PupClient,
    val readyToGraduate: Boolean,
    val needSeason: Boolean,
    val questsClaimable: Int,
    val stagesReached: List<PupStageReached>,
    val accountReadyAt: String?,
    val accountNew: Boolean,
    val rewards: List<PupReward>,
    val giftOptions: List<PupGiftOption>,
    /** 고른 성격(0142 — C 갈래가 그린다). 그림 묶음을 받을 때 쓴다 */
    val persona: String? = null,
    /** 꾸미기 · 방 테마 · 성격(0141 · 0142) — 서버가 그 칸을 보내지 않으면 null */
    val look: PupLook? = null,
    /** 게이지 50% 장면(0143) — 서버가 그 칸을 보내지 않으면 null(장면 없음) */
    val half: PupHalf? = null,
) {
    /** 처음(시즌 없음) — 첫 만남부터 */
    val firstMeet: Boolean get() = needSeason && seasonsDone == 0

    /** 미션 시트에 보일 줄(출석 · 쌓인 공은 방 물건과 메뉴 칸에서 받는다 — 6장 규칙) */
    val sheetMissions: List<PupMission> get() = missions.filter { it.visible && it.code != "ATTEND" && it.code != "PILE" }

    /** 받을 것(출석 · 쌓인 공 · 어제 것 포함) */
    val claimableCount: Int
        get() = today.claimable.takeIf { it > 0 }
            ?: (sheetMissions.count { it.claimable } + (if (!attendClaimed) 1 else 0) + (if (pile.readyNow > 0) 1 else 0) +
                (if (yesterday.any) 1 else 0))

    /** 메뉴 「오늘 미션」 점 — 시트 안에서 받을 것이 있다(방에 보이는 출석 · 공은 점을 달지 않는다) */
    val missionDot: Boolean get() = sheetMissions.any { it.claimable } || yesterday.any

    fun nextBallInMs(nowMs: Long): Long? = pile.nextAtMs?.let { (it - (nowMs + clockSkewMs)).coerceAtLeast(0) }

    companion object {
        fun parse(body: String, deviceNowMs: Long = System.currentTimeMillis()): PupEconomy? =
            runCatching { of(Json.parseToJsonElement(body) as JsonObject, deviceNowMs) }.getOrNull()

        /** economy 칸이 true 가 아니면 null(0129 화면) */
        fun of(o: JsonObject, deviceNowMs: Long = System.currentTimeMillis()): PupEconomy? {
            if (!o.bool("on") || !o.bool("economy")) return null
            val serverNow = o.str("server_now")?.let(::epochMs)
            val gauge = o.obj("gauge")
            val stage = o.int("stage") ?: 0
            val pile = o.obj("pile")
            val today = o.obj("today")
            val yesterday = o.obj("yesterday")
            val client = o.obj("client")
            val deco = o.obj("deco")
            return PupEconomy(
                economy = true,
                holdout = o.bool("holdout"),
                clockSkewMs = serverNow?.let { it - deviceNowMs } ?: 0L,
                season = o.int("season") ?: 1,
                points = o.int("points") ?: 0,
                stage = stage,
                seasonsDone = o.int("seasons_done") ?: 0,
                food = o.int("food") ?: 0,
                ball = o.int("ball") ?: 0,
                mood = if (o.str("mood") == "FULL") PupMood.FULL else PupMood.HUNGRY,
                bowl = (o.int("bowl") ?: 0).coerceIn(0, 5),
                canEat = o.bool("can_eat"),
                canPlay = o.bool("can_play"),
                capTier = when (o.str("cap_tier")) { "FIRST" -> PupCapTier.FIRST; "FULL" -> PupCapTier.FULL; else -> PupCapTier.BASE },
                playDoneToday = o.bool("play_done_today"),
                baseCapHit = o.bool("base_cap_hit"),
                gauge = PupGauge(
                    gauge?.int("from_stage") ?: stage, gauge?.int("to_stage") ?: (stage + 1),
                    (gauge?.int("pct") ?: 0).coerceIn(0, 100),
                ),
                missions = o.arr("missions").mapNotNull { mission(it) },
                yesterday = PupYesterday(
                    yesterday?.int("food") ?: 0, yesterday?.int("ball") ?: 0,
                    yesterday?.arr("codes")?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull() }.orEmpty(),
                ),
                today = PupToday(
                    today?.int("food_got") ?: 0, today?.int("ball_got") ?: 0, today?.int("left_food") ?: 0,
                    today?.int("left_ball") ?: 0, today?.int("claimable") ?: 0,
                ),
                pile = PupPile(
                    (pile?.int("ready_n") ?: 0).coerceIn(0, 2), pile?.str("next_at")?.let(::epochMs), pile?.int("got_today") ?: 0,
                ),
                attendClaimed = o.obj("attend")?.bool("claimed") ?: true,
                night = o.bool("night"),
                name = o.str("name")?.takeIf { it.isNotBlank() },
                gift = PupGift.of(o.str("gift")),
                giftRewardPlanned = o.str("gift_reward_planned"),
                deco = PupDeco(deco?.str("head"), deco?.str("neck")),
                client = client?.let {
                    PupClient(
                        it.int("sound_lead") ?: 1, it.bool("auto_sfx"), it["stage_rays"]?.let { _ -> it.bool("stage_rays") } ?: true,
                        it.int("assets_version") ?: 1,
                    )
                } ?: PupClient.DEFAULT,
                readyToGraduate = o.bool("ready_to_graduate"),
                needSeason = o.bool("need_season"),
                questsClaimable = o.int("quests_claimable") ?: 0,
                stagesReached = o.arr("stages_reached").mapNotNull { e ->
                    val r = e as? JsonObject ?: return@mapNotNull null
                    PupStageReached(r.int("stage") ?: return@mapNotNull null, r.str("at") ?: return@mapNotNull null)
                },
                accountReadyAt = o.str("account_ready_at"),
                accountNew = o.bool("account_new"),
                rewards = o.arr("rewards").mapNotNull { PupReward.of(it) },
                persona = o.str("persona"),
                look = if (o.containsKey("wear") || o.containsKey("room_slots") || o.containsKey("room_theme")) PupLook.of(o) else null,
                giftOptions = o.arr("gift_options").mapNotNull { e ->
                    val r = e as? JsonObject ?: return@mapNotNull null
                    // 0143 은 gift, 예전 시안 묶음은 code
                    PupGiftOption(PupGift.of(r.str("gift") ?: r.str("code")) ?: return@mapNotNull null, r.str("reward"), r.str("locked_until"))
                },
                half = o.obj("half")?.let { h -> h.int("stage")?.let { PupHalf(it, h.bool("ready")) } },
            )
        }

        private fun mission(e: JsonElement): PupMission? {
            val o = e as? JsonObject ?: return null
            return PupMission(
                code = o.str("code") ?: return null,
                day = o.str("day"),
                ready = o.bool("ready"),
                visible = o["visible"]?.let { o.bool("visible") } ?: true,
                claimed = o.bool("claimed"),
                food = o.int("food") ?: 0,
                ball = o.int("ball") ?: 0,
                progress = o.int("progress"),
                goal = o.int("goal"),
            )
        }

        internal fun epochMs(text: String): Long? = runCatching { OffsetDateTime.parse(text).toInstant().toEpochMilli() }
            .recoverCatching { java.time.Instant.parse(text).toEpochMilli() }
            .recoverCatching { OffsetDateTime.parse(text.replace(' ', 'T').let { if (Regex("[+-]\\d\\d$").containsMatchIn(it)) "$it:00" else it }).toInstant().toEpochMilli() }
            .getOrNull()
    }
}

/** 받은 것 하나(pup_claim · pup_claim_all 의 claimed 원소) */
data class PupClaimed(val code: String, val day: String?, val food: Int, val ball: Int, val reward: String?)

/** 같이 산책(9장) — 마지막 들른 뒤 끝난 오늘 러닝이 있다 */
data class PupWalked(val run: Boolean, val session: String?)

/** 졸업 선물 결과(pup_graduate) */
data class PupGraduated(val gift: PupGift?, val reward: String?, val got: Boolean, val substituted: Boolean)

/**
 * 쓰기 함수의 답 — 거절은 늘 {ok:false, reason} + 지금 화면 값, 같은 요청 번호를 다시 보내면 {ok:true, replay:true} + 처음 결과(24.6).
 * [view] 는 같은 답 안의 지금 값(economy 가 꺼졌으면 null), [state] 는 0129 칸.
 */
data class PupReply(
    val ok: Boolean,
    val reason: String?,
    val replay: Boolean,
    val view: PupEconomy?,
    val state: PupState?,
    val claimed: List<PupClaimed>,
    val ate: Int,
    val played: Int,
    val doubled: Int,
    val stageBefore: Int?,
    val newRewards: List<PupReward>,
    val reachedLast: Boolean,
    val walked: PupWalked?,
    val graduated: PupGraduated?,
    /** 교환대 · 첫 테마 고르기로 받은 것(0141 · 0142) */
    val got: PupGot? = null,
    /** 방 사진 저장(pup_photo_save) — 시즌 · 단계 */
    val saved: Pair<Int, Int>? = null,
    /** box_days 거절(pup_season_start) — 상급 상자를 고를 수 있는 시각 */
    val boxReadyAt: String? = null,
) {
    val stageUp: Boolean get() = stageBefore != null && view != null && view.stage > stageBefore

    companion object {
        fun parse(body: String, deviceNowMs: Long = System.currentTimeMillis()): PupReply? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            val claimed = when (val c = o["claimed"]) {
                is JsonArray -> c.mapNotNull { claimedOf(it) }
                is JsonObject -> listOfNotNull(claimedOf(c))
                else -> emptyList()
            }
            val played = o.obj("played")
            val walked = o.obj("walked_since_visit")
            val gift = o.obj("gift")?.takeIf { it.containsKey("got") || it.containsKey("reward") }
            PupReply(
                ok = o["ok"]?.let { o.bool("ok") } ?: true,
                reason = o.str("reason"),
                replay = o.bool("replay"),
                view = PupEconomy.of(o, deviceNowMs),
                state = if (o.containsKey("on")) PupState.of(o) else null,
                claimed = claimed,
                ate = o.obj("ate")?.int("n") ?: 0,
                played = played?.int("n") ?: 0,
                doubled = played?.int("doubled") ?: 0,
                stageBefore = o.int("stage_before"),
                newRewards = o.arr("new_rewards").mapNotNull { e ->
                    val r = e as? JsonObject ?: return@mapNotNull null
                    PupReward(r.int("stage") ?: return@mapNotNull null, 0, PupRewardKind.of(r.str("reward")), got = true)
                },
                reachedLast = o.bool("reached_last"),
                walked = walked?.let { PupWalked(run = it.str("kind") != "WALK", session = (it["session"] as? JsonPrimitive)?.takeIf { p -> p !is JsonNull }?.content) },
                graduated = gift?.let {
                    PupGraduated(PupGift.of(it.str("code")), it.str("reward"), it.bool("got"), it.bool("substituted"))
                },
                got = o.obj("got")?.let { g ->
                    g.str("code")?.let { PupGot(it, g.str("kind"), g.obj("placed")?.str("spot"), g.str("prop")) }
                },
                saved = o.obj("saved")?.let { sv -> sv.int("stage")?.let { (sv.int("season") ?: 1) to it } },
                boxReadyAt = o.str("box_ready_at"),
            )
        }.getOrNull()

        private fun claimedOf(e: JsonElement): PupClaimed? {
            val o = e as? JsonObject ?: return null
            return PupClaimed(o.str("code") ?: return null, o.str("day"), o.int("food") ?: 0, o.int("ball") ?: 0, o.str("reward"))
        }
    }
}

/** 앨범(pup_album) — 시즌 카드 · 배지(16장, 숫자 배지는 seasons_done 하나) */
data class PupAlbumSeason(
    val season: Int,
    val name: String?,
    val giftReward: String?,
    val startedAt: String?,
    val graduatedAt: String?,
    val plays: Int,
    val petDays: Int,
)

data class PupAlbum(val seasons: List<PupAlbumSeason>, val seasonsDone: Int) {
    companion object {
        fun parse(body: String): PupAlbum? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            val seasons = o.arr("seasons").mapNotNull { e ->
                val s = e as? JsonObject ?: return@mapNotNull null
                PupAlbumSeason(
                    s.int("season") ?: return@mapNotNull null, s.str("name"), s.str("gift_reward"), s.str("started_at"),
                    s.str("graduated_at"), s.int("plays") ?: 0, s.int("pet_days") ?: 0,
                )
            }
            val done = o.int("seasons_done") ?: seasons.count { it.graduatedAt != null }
            PupAlbum(seasons.sortedByDescending { it.season }, done)
        }.getOrNull()
    }
}

// ── 화면 결정표(25.4 · 5.3 · 18.1) — 숫자는 서버 값, 여기서는 무엇을 보일지만 고른다 ──

/** 아래 카드 행동 알약 하나 */
data class PupPill(val kind: Kind, val enabled: Boolean, val blue: Boolean) {
    enum class Kind {
        /** 밥 주기 · 사료 N */
        EAT,
        /** 배부름(꺼짐) */
        EAT_FULL,
        /** 사료 0 — 회색 켜짐, 누르면 오늘 미션 시트 + 토스트 */
        EAT_NONE,
        PLAY,
        /** 공 0 — 회색 켜짐 */
        PLAY_NONE,
        /** 오늘 다 놀았음 — 내일 또 놀기(꺼짐) */
        PLAY_CAP,
        /** 활동 없는 날 상한 — 러닝하고 오기(파랑) */
        GO_RUN,
        /** 7단계 — 선물 받기 하나 */
        GRADUATE,
    }
}

data class PupButtons(val eat: PupPill?, val play: PupPill) {
    companion object {
        /**
         * 25.4: 배고프고 사료가 있으면 밥 주기가 파랑, 아니면 놀아 주기가 파랑. 활동 없는 날 상한이면 러닝하고 오기가 파랑.
         * 사료 · 공이 0 이면 그 알약은 파랑이 되지 않는다(회색 켜짐). 재우기 시간에는 둘 다 회색 켜짐.
         * 인터넷이 끊겼거나 처리 중이면 둘 다 끈다. 7단계면 선물 받기 하나.
         */
        fun of(e: PupEconomy, offline: Boolean = false, busy: Boolean = false): PupButtons {
            val live = !offline && !busy
            if (e.readyToGraduate) return PupButtons(null, PupPill(PupPill.Kind.GRADUATE, live, blue = live))
            val eatKind = when {
                e.food <= 0 -> PupPill.Kind.EAT_NONE
                e.bowl >= 5 || (!e.canEat && e.food > 0) -> PupPill.Kind.EAT_FULL
                else -> PupPill.Kind.EAT
            }
            val playKind = when {
                e.baseCapHit -> PupPill.Kind.GO_RUN
                e.playDoneToday -> PupPill.Kind.PLAY_CAP
                e.ball <= 0 -> PupPill.Kind.PLAY_NONE
                else -> PupPill.Kind.PLAY
            }
            val blue = when {
                !live -> null
                playKind == PupPill.Kind.GO_RUN -> playKind
                e.night -> null
                e.mood == PupMood.HUNGRY && eatKind == PupPill.Kind.EAT -> eatKind
                playKind == PupPill.Kind.PLAY -> playKind
                else -> null
            }
            return PupButtons(
                PupPill(eatKind, live && eatKind != PupPill.Kind.EAT_FULL, blue == eatKind),
                PupPill(playKind, live && playKind != PupPill.Kind.PLAY_CAP, blue == playKind),
            )
        }
    }
}

/** 아래 카드 그릇 줄의 상태 문장(앱 목소리, 22장 pup_mood_*) */
enum class PupStatusLine {
    OFFLINE, GROWN, NIGHT, WALKED, BASE, CAP, TOMORROW, EMPTY, FULL, HUNGRY;

    companion object {
        fun of(e: PupEconomy, offline: Boolean = false, walked: Boolean = false): PupStatusLine = when {
            offline -> OFFLINE
            e.readyToGraduate -> GROWN
            e.night -> NIGHT
            walked -> WALKED
            e.baseCapHit -> BASE
            e.playDoneToday -> CAP
            e.food <= 0 && e.ball <= 0 ->
                if (e.claimableCount == 0 && e.today.leftFood <= 0 && e.today.leftBall <= 0) TOMORROW else EMPTY
            e.mood == PupMood.FULL -> FULL
            else -> HUNGRY
        }
    }
}

/** 메뉴 첫 칸(쌓인 공, P-10) */
sealed interface PupPileCell {
    data class Ready(val n: Int) : PupPileCell
    data class Wait(val leftMs: Long) : PupPileCell
    data object Done : PupPileCell

    companion object {
        fun of(e: PupEconomy, nowMs: Long): PupPileCell = when {
            e.pile.readyNow > 0 -> Ready(e.pile.readyNow)
            else -> e.nextBallInMs(nowMs)?.let { left -> if (left <= 0L) Ready(1) else Wait(left) } ?: Done
        }
    }
}

/**
 * 홈 배너 상태(18.1) — 우선순위 1 ~ 10. 배너 모양은 v14 그대로라(홈 화면은 건드리지 않는다) 이 값은 입구 판단 · 분석에 쓴다.
 * play_done_today 가 참이면 6순위(놀 공 있음)를 건너뛴다.
 */
enum class PupBannerState {
    GRADUATE, NEW_SEASON, FIRST, CLAIM, HUNGRY, BALL, BASE_CAP, PLAYED, NIGHT, NEXT_BALL;

    companion object {
        fun of(e: PupEconomy): PupBannerState = when {
            e.readyToGraduate -> GRADUATE
            e.needSeason && e.seasonsDone > 0 -> NEW_SEASON
            e.needSeason -> FIRST
            e.claimableCount > 0 -> CLAIM
            e.mood == PupMood.HUNGRY && e.food > 0 && e.bowl < 5 -> HUNGRY
            !e.playDoneToday && !e.baseCapHit && e.ball > 0 -> BALL
            e.baseCapHit -> BASE_CAP
            e.playDoneToday -> PLAYED
            e.night -> NIGHT
            else -> NEXT_BALL
        }
    }
}

/** 받기 「하러 가기」 갈 곳(6장) */
enum class PupGoTarget { RUN, TOGETHER, HOME_STEPS, SHOES }

fun pupGoTarget(code: String): PupGoTarget = when (code) {
    "RUN", "RUN2", "RUN_STEPS" -> PupGoTarget.RUN
    "TOGETHER" -> PupGoTarget.TOGETHER
    "REPAIR_W" -> PupGoTarget.SHOES
    else -> PupGoTarget.HOME_STEPS
}

/** 이름 검사(15장) — 1 ~ 8자, 글자 · 숫자만. 앱은 버튼을 켜고 끄는 데만 쓰고 최종 판정은 서버가 한다 */
enum class PupNameCheck { EMPTY, OK, LONG, CHAR }

fun pupNameCheck(raw: String): PupNameCheck {
    val name = raw.trim()
    if (name.isEmpty()) return PupNameCheck.EMPTY
    // 그림 문자 · 기호는 거절(\p{L}\p{N} 만)
    if (!name.codePoints().allMatch { Character.isLetterOrDigit(it) }) return PupNameCheck.CHAR
    if (name.codePointCount(0, name.length) > 8) return PupNameCheck.LONG
    return PupNameCheck.OK
}

/** 한국어 조사 고르기 — 이름 뒤 가/이 · 는/은 · 와/과 · 를/을 · 로/으로(22장 조사 처리). 다른 언어는 그대로 */
object PupJosa {
    private val PAIRS = listOf("이" to "가", "은" to "는", "과" to "와", "을" to "를", "으로" to "로")

    fun hasBatchim(word: String): Boolean {
        val c = word.trimEnd().lastOrNull() ?: return false
        if (c !in '가'..'힣') return c.isDigit() && c in "013678"
        return (c - '가') % 28 != 0
    }

    /** [text] 안 [name] 바로 뒤 조사를 받침에 맞춘다 */
    fun fix(text: String, name: String): String {
        if (name.isEmpty()) return text
        val batchim = hasBatchim(name)
        var out = text
        for ((withB, without) in PAIRS) {
            val want = if (batchim) withB else without
            val other = if (batchim) without else withB
            out = out.replace(name + other, name + want)
        }
        return out
    }
}

private fun JsonPrimitive.contentOrNull(): String? = if (this is JsonNull) null else content
private fun JsonObject.bool(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content == "true"
private fun JsonObject.int(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.toDoubleOrNull()?.toInt()
private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content
private fun JsonObject.obj(k: String) = this[k] as? JsonObject
private fun JsonObject.arr(k: String): List<JsonElement> = (this[k] as? JsonArray).orEmpty()
