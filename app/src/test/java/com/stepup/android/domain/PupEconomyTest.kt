package com.stepup.android.domain

import com.stepup.android.data.remote.PupBackend
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.PupSnapshot
import com.stepup.android.data.repo.PupLocalStore
import com.stepup.android.data.repo.PupRepository
import com.stepup.android.data.repo.PupTapBatch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 스댕이 새 경제(0140) 답 읽기 · 화면 결정표(기획서 25.4 · 25.7 · 18.1) */
class PupEconomyTest {

    /** pup_me 의 실제 모양(24.6) — 0129 칸 + 0140 칸 */
    private fun me(
        stage: Int = 4,
        food: Int = 7,
        ball: Int = 7,
        mood: String = "HUNGRY",
        bowl: Int = 0,
        canEat: Boolean = true,
        canPlay: Boolean = true,
        playDone: Boolean = false,
        baseCap: Boolean = false,
        night: Boolean = false,
        attend: Boolean = true,
        ready: Int = 0,
        grad: Boolean = false,
        needSeason: Boolean = false,
        seasonsDone: Int = 0,
        economy: Boolean = true,
        holdout: Boolean = false,
        claimable: Int = 0,
        yesterdayCodes: String = "",
        missions: String = MISSIONS,
    ) = """
        {"on":true,"season":2,"points":44,"stage":$stage,"stages":[1,4,8,12,17,24,30],"next_at":17,"grown":false,
         "fed_today":true,"snack_today":false,"goal_met":false,"snack_ready":false,"seasons_done":$seasonsDone,
         "rewards":[{"stage":2,"at":4,"reward":"ITEM:ENERGY_DRINK","got":true},{"stage":4,"at":12,"reward":"ITEM:DURABILITY_RESET","got":false}],
         "account_new":false,"economy":$economy,"holdout":$holdout,"server_now":"2026-12-06T10:03:00+09:00",
         "food":$food,"ball":$ball,"mood":"$mood","bowl":$bowl,"can_eat":$canEat,"can_play":$canPlay,"cap_tier":"FULL",
         "play_done_today":$playDone,"base_cap_hit":$baseCap,"gauge":{"from_stage":$stage,"to_stage":${stage + 1},"pct":44},
         "missions":$missions,
         "yesterday":{"food":1,"ball":2,"codes":[$yesterdayCodes]},
         "today":{"food_got":4,"ball_got":11,"left_food":3,"left_ball":6,"claimable":$claimable},
         "pile":{"ready_n":$ready,"next_at":"2026-12-06T11:15:00+09:00","got_today":1},
         "attend":{"claimed":$attend},"week":{"stamps":3},"night":$night,"name":"보리","gift":"BOX",
         "gift_reward_planned":"BOX:GIFT","season_started_at":"2026-11-22T08:00:00+09:00",
         "deco":{"head":"RIBBON_BLUE","neck":null},
         "client":{"sound_lead":1,"auto_sfx":true,"stage_rays":true,"assets_version":3},
         "ready_to_graduate":$grad,"need_season":$needSeason,"quests_claimable":1,
         "stages_reached":[{"stage":1,"at":"2026-11-22T08:00:00+09:00"},{"stage":4,"at":"2026-11-29T19:00:00+09:00"}],
         "account_ready_at":"2026-11-21T08:00:00+09:00"}
    """.trimIndent()

    private val device = java.time.OffsetDateTime.parse("2026-12-06T10:00:00+09:00").toInstant().toEpochMilli()

    private fun e(json: String = me()) = PupEconomy.parse(json, device)!!

    @Test fun `실제 pup_me 답을 읽는다`() {
        val v = e()
        assertEquals(4, v.stage)
        assertEquals(7, v.food)
        assertEquals(PupMood.HUNGRY, v.mood)
        assertEquals(44, v.gauge.pct)
        assertEquals(PupGift.BOX, v.gift)
        assertEquals("보리", v.name)
        assertEquals(180_000L, v.clockSkewMs)
        assertEquals(5, v.missions.size)
        assertEquals(2, v.stagesReached.size)
        assertEquals(2, v.rewards.size)
        assertEquals(3, v.client.assetsVersion)
        // 출석 · 쌓인 공은 시트에 없다
        assertTrue(v.sheetMissions.none { it.code == "ATTEND" || it.code == "PILE" })
        // 서버 시각으로 센 다음 공(서버 10:03 → 11:15) — 기기가 3분 늦어도 72분
        assertEquals(72 * 60_000L, v.nextBallInMs(device))
    }

    @Test fun `economy 가 꺼졌으면 새 화면을 쓰지 않는다`() {
        assertNull(PupEconomy.parse(me(economy = false), device))
        assertNull(PupEconomy.parse("""{"on":false}""", device))
        assertNull(PupEconomy.parse("not json", device))
    }

    @Test fun `배고프고 사료가 있으면 밥 주기가 파랑`() {
        val b = PupButtons.of(e(me(mood = "HUNGRY", food = 3)))
        assertEquals(PupPill.Kind.EAT, b.eat!!.kind)
        assertTrue(b.eat!!.blue)
        assertFalse(b.play.blue)
    }

    @Test fun `배부르면 놀아 주기가 파랑 · 그릇이 가득이면 밥 주기는 꺼짐`() {
        val b = PupButtons.of(e(me(mood = "FULL", bowl = 5, canEat = false)))
        assertEquals(PupPill.Kind.EAT_FULL, b.eat!!.kind)
        assertFalse(b.eat!!.enabled)
        assertEquals(PupPill.Kind.PLAY, b.play.kind)
        assertTrue(b.play.blue)
    }

    @Test fun `사료 공이 0 이면 회색 켜짐`() {
        val b = PupButtons.of(e(me(food = 0, ball = 0)))
        assertEquals(PupPill.Kind.EAT_NONE, b.eat!!.kind)
        assertTrue(b.eat!!.enabled)
        assertFalse(b.eat!!.blue)
        assertEquals(PupPill.Kind.PLAY_NONE, b.play.kind)
        assertTrue(b.play.enabled)
        assertFalse(b.play.blue)
    }

    @Test fun `활동 없는 날 상한이면 러닝하고 오기가 파랑`() {
        val b = PupButtons.of(e(me(baseCap = true, mood = "FULL")))
        assertEquals(PupPill.Kind.GO_RUN, b.play.kind)
        assertTrue(b.play.blue)
    }

    @Test fun `오늘 다 놀았으면 내일 또 놀기(꺼짐)`() {
        val b = PupButtons.of(e(me(playDone = true, mood = "FULL")))
        assertEquals(PupPill.Kind.PLAY_CAP, b.play.kind)
        assertFalse(b.play.enabled)
    }

    @Test fun `밤에는 둘 다 회색 켜짐`() {
        val b = PupButtons.of(e(me(night = true)))
        assertFalse(b.eat!!.blue)
        assertFalse(b.play.blue)
        assertTrue(b.eat!!.enabled)
        assertTrue(b.play.enabled)
    }

    @Test fun `끊겼거나 처리 중이면 둘 다 끔`() {
        listOf(PupButtons.of(e(), offline = true), PupButtons.of(e(), busy = true)).forEach { b ->
            assertFalse(b.eat!!.enabled)
            assertFalse(b.play.enabled)
            assertFalse(b.eat!!.blue || b.play.blue)
        }
    }

    @Test fun `7단계면 선물 받기 하나`() {
        val b = PupButtons.of(e(me(stage = 7, grad = true)))
        assertNull(b.eat)
        assertEquals(PupPill.Kind.GRADUATE, b.play.kind)
        assertTrue(b.play.blue)
    }

    @Test fun `상태 문장 결정표`() {
        assertEquals(PupStatusLine.OFFLINE, PupStatusLine.of(e(), offline = true))
        assertEquals(PupStatusLine.GROWN, PupStatusLine.of(e(me(grad = true))))
        assertEquals(PupStatusLine.NIGHT, PupStatusLine.of(e(me(night = true))))
        assertEquals(PupStatusLine.WALKED, PupStatusLine.of(e(), walked = true))
        assertEquals(PupStatusLine.BASE, PupStatusLine.of(e(me(baseCap = true))))
        assertEquals(PupStatusLine.CAP, PupStatusLine.of(e(me(playDone = true))))
        assertEquals(PupStatusLine.EMPTY, PupStatusLine.of(e(me(food = 0, ball = 0))))
        assertEquals(PupStatusLine.FULL, PupStatusLine.of(e(me(mood = "FULL"))))
        assertEquals(PupStatusLine.HUNGRY, PupStatusLine.of(e(me(mood = "HUNGRY"))))
    }

    @Test fun `사료 공 다 쓰고 미션도 다 하면 내일 또`() {
        val done = """[{"code":"WALK2K","ready":true,"visible":true,"claimed":true,"food":1,"ball":0}]"""
        val json = me(food = 0, ball = 0, missions = done).replace("\"left_food\":3,\"left_ball\":6", "\"left_food\":0,\"left_ball\":0")
        assertEquals(PupStatusLine.TOMORROW, PupStatusLine.of(e(json)))
    }

    @Test fun `쌓인 공 칸`() {
        assertEquals(PupPileCell.Ready(2), PupPileCell.of(e(me(ready = 2)), device))
        assertTrue(PupPileCell.of(e(me(ready = 0)), device) is PupPileCell.Wait)
        val noNext = me(ready = 0).replace("\"next_at\":\"2026-12-06T11:15:00+09:00\"", "\"next_at\":null")
        assertEquals(PupPileCell.Done, PupPileCell.of(e(noNext), device))
    }

    @Test fun `배너 우선순위 · 다 놀았으면 놀 공 있음을 건너뛴다`() {
        assertEquals(PupBannerState.GRADUATE, PupBannerState.of(e(me(grad = true))))
        assertEquals(PupBannerState.NEW_SEASON, PupBannerState.of(e(me(needSeason = true, seasonsDone = 1))))
        assertEquals(PupBannerState.FIRST, PupBannerState.of(e(me(needSeason = true))))
        assertEquals(PupBannerState.CLAIM, PupBannerState.of(e(me(claimable = 2))))
        assertEquals(PupBannerState.HUNGRY, PupBannerState.of(e(me(attend = true, missions = "[]", mood = "HUNGRY"))))
        assertEquals(PupBannerState.BALL, PupBannerState.of(e(me(missions = "[]", mood = "FULL"))))
        assertEquals(PupBannerState.PLAYED, PupBannerState.of(e(me(missions = "[]", mood = "FULL", playDone = true))))
        assertEquals(PupBannerState.BASE_CAP, PupBannerState.of(e(me(missions = "[]", mood = "FULL", baseCap = true))))
    }

    @Test fun `받을 수 · 미션 점`() {
        val v = e(me(attend = false, ready = 1, yesterdayCodes = "\"WALK6K\""))
        // 시트 받을 것 1(WALK6K) + 출석 + 쌓인 공 + 어제
        assertEquals(4, v.claimableCount)
        assertTrue(v.missionDot)
        assertEquals(3, e(me(claimable = 3)).claimableCount)
    }

    @Test fun `하러 가기 갈 곳`() {
        assertEquals(PupGoTarget.RUN, pupGoTarget("RUN2"))
        assertEquals(PupGoTarget.RUN, pupGoTarget("RUN_STEPS"))
        assertEquals(PupGoTarget.TOGETHER, pupGoTarget("TOGETHER"))
        assertEquals(PupGoTarget.SHOES, pupGoTarget("REPAIR_W"))
        assertEquals(PupGoTarget.HOME_STEPS, pupGoTarget("GOAL"))
        assertEquals(PupGoTarget.HOME_STEPS, pupGoTarget("WALK10K"))
    }

    @Test fun `이름 검사`() {
        assertEquals(PupNameCheck.EMPTY, pupNameCheck("  "))
        assertEquals(PupNameCheck.OK, pupNameCheck("보리"))
        assertEquals(PupNameCheck.OK, pupNameCheck("Bori2"))
        assertEquals(PupNameCheck.LONG, pupNameCheck("가나다라마바사아자"))
        assertEquals(PupNameCheck.CHAR, pupNameCheck("보리!"))
        assertEquals(PupNameCheck.CHAR, pupNameCheck("보리🐶"))
    }

    @Test fun `이름 조사`() {
        assertEquals("보리가 배고파 보여요", PupJosa.fix("보리가 배고파 보여요", "보리"))
        assertEquals("콩이 배고파 보여요", PupJosa.fix("콩가 배고파 보여요", "콩"))
        assertEquals("콩은 앨범에서", PupJosa.fix("콩는 앨범에서", "콩"))
        assertEquals("보리는 앨범에서", PupJosa.fix("보리은 앨범에서", "보리"))
    }

    @Test fun `받기 답 · 거절 · 다시 보냄`() {
        val ok = PupReply.parse("""{"ok":true,"claimed":{"code":"ATTEND","day":"2026-12-06","food":1,"ball":2},${me().drop(1)}""", device)!!
        assertTrue(ok.ok)
        assertEquals(1, ok.claimed.size)
        assertEquals(2, ok.claimed.single().ball)
        assertNotNull(ok.view)
        val all = PupReply.parse("""{"ok":true,"claimed":[{"code":"WALK6K","food":1,"ball":2},{"code":"RUN","food":1,"ball":2}]}""")!!
        assertEquals(2, all.claimed.sumOf { it.food })
        val no = PupReply.parse("""{"ok":false,"reason":"not_ready"}""")!!
        assertFalse(no.ok)
        assertEquals("not_ready", no.reason)
        assertTrue(PupReply.parse("""{"ok":true,"replay":true}""")!!.replay)
    }

    @Test fun `놀이 답으로 단계 오름`() {
        val r = PupReply.parse(
            """{"ok":true,"played":{"n":3,"doubled":1,"xp":6},"stage_before":3,"new_rewards":[{"stage":4,"reward":"ITEM:DURABILITY_RESET"}],
               "reached_last":false,${me(stage = 4).drop(1)}""",
            device,
        )!!
        assertEquals(3, r.played)
        assertEquals(1, r.doubled)
        assertTrue(r.stageUp)
        assertEquals(PupRewardKind.Item(ItemKind.DURABILITY_RESET), r.newRewards.single().kind)
    }

    @Test fun `방문 답 같이 산책 · 졸업 답`() {
        val w = PupReply.parse("""{"ok":true,"walked_since_visit":{"kind":"RUN","session":"s1"}}""")!!
        assertTrue(w.walked!!.run)
        // 서버(0140)는 러닝 번호를 숫자로 준다
        val n = PupReply.parse("""{"ok":true,"walked_since_visit":{"kind":"WALK","session":123}}""")!!
        assertEquals("123", n.walked!!.session)
        assertFalse(n.walked!!.run)
        val g = PupReply.parse("""{"ok":true,"gift":{"code":"DECO","reward":"DECO:CROWN","got":true,"substituted":false}}""")!!
        assertEquals(PupGift.DECO, g.graduated!!.gift)
        assertTrue(g.graduated!!.got)
    }

    @Test fun `앨범`() {
        val a = PupAlbum.parse(
            """{"seasons":[{"season":1,"name":"보리","gift_reward":"BOX:GIFT","started_at":"2026-11-01","graduated_at":"2026-11-30","plays":120,"pet_days":20},
               {"season":2,"name":"콩","started_at":"2026-12-01"}]}""",
        )!!
        assertEquals(1, a.seasonsDone)
        assertEquals(2, a.seasons.first().season)
    }

    @Test fun `연달아 누름은 한 요청으로 모은다`() {
        val b = PupTapBatch()
        assertTrue(b.tap())
        assertFalse(b.tap())
        assertFalse(b.tap())
        assertEquals(3, b.drain())
        assertTrue(b.tap())
    }

    /** 가짜 서버 — 0140 이 없으면 Missing 으로 0129 화면, 있으면 economy 값 */
    private class Fake(var missing: Boolean = false) : PupBackend {
        var pet: String? = "unset"
        override suspend fun snapshot(): PupCall<PupSnapshot> =
            if (missing) PupCall.Missing else PupCall.Ok(PupSnapshot.parse(Json)!!)
        override suspend fun visit(pettedOn: String?): PupCall<PupReply> { pet = pettedOn; return PupCall.Ok(PupReply.parse(Json)!!) }
        override suspend fun claim(code: String, day: String?) = PupCall.Ok(PupReply.parse("""{"ok":false,"reason":"not_ready"}""")!!)
        override suspend fun claimAll() = PupCall.Missing
        override suspend fun eat(count: Int, req: String) = PupCall.Failed
        override suspend fun play(count: Int, req: String) = PupCall.Failed
        override suspend fun seasonStart(name: String, gift: String) = PupCall.Ok(PupReply.parse("""{"ok":true}""")!!)
        override suspend fun rename(name: String) = PupCall.Failed
        override suspend fun graduate() = PupCall.Failed
        override suspend fun album() = PupCall.Missing
        companion object { var Json = "" }
    }

    @Test fun `저장소 — 새 경제 · 쓰다듬은 날 · 짓다 만 이름 · 0140 없음`() = runBlocking {
        Fake.Json = me()
        val local = PupLocalStore.Memory()
        val fake = Fake()
        val repo = PupRepository(fetch = { PupCall.Failed }, send = { PupCall.Failed }, backend = fake, local = local, today = { "2026-12-06" })
        assertTrue(repo.refresh() is PupCall.Ok)
        assertEquals(4, repo.economy.value!!.stage)
        repo.petted()
        repo.visit()
        assertEquals("2026-12-06", fake.pet)
        assertNull(local.pendingPetDay())
        repo.draftName = "콩"
        repo.seasonStart("콩", "BOX")
        assertNull(repo.draftName)
        // 쓰기 함수가 없다 → 새 경제를 끄고 0129 로
        assertEquals(PupCall.Missing, repo.claimAll())
        assertTrue(repo.economyMissing.value)
        assertNull(repo.economy.value)
    }

    @Test fun `입구 — 대조군은 늘 준비 중`() {
        val held = e(me(holdout = true))
        assertFalse(com.stepup.android.ui.screens.pup.PupFeature.shown(PupState(on = true), held))
    }

    companion object {
        private const val MISSIONS = """[
            {"code":"ATTEND","day":"2026-12-06","ready":true,"visible":true,"claimed":true,"food":1,"ball":2},
            {"code":"PILE","ready":false,"visible":true,"claimed":false,"food":0,"ball":1},
            {"code":"WALK6K","day":"2026-12-06","ready":true,"visible":true,"claimed":false,"food":1,"ball":2,"progress":6400,"goal":6000},
            {"code":"RUN2","day":"2026-12-06","ready":false,"visible":true,"claimed":false,"food":1,"ball":2},
            {"code":"GOAL","day":"2026-12-06","ready":false,"visible":true,"claimed":false,"food":2,"ball":6,"progress":3100,"goal":8000}
        ]"""
    }
}
