package com.stepup.android

import com.stepup.android.ads.LiteMoney
import com.stepup.android.ads.PlusBuyOutcome
import com.stepup.android.ads.PlusPurchase
import com.stepup.android.ads.RewardedOutcome
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.data.remote.LiteRunRecorded
import com.stepup.android.data.remote.serverJson
import com.stepup.android.data.repo.LiteNoadsOutcome
import com.stepup.android.data.repo.LitePlusFlow
import com.stepup.android.data.repo.LitePlusOutcome
import com.stepup.android.data.repo.LiteRewardOutcome
import com.stepup.android.data.repo.LiteRewards
import com.stepup.android.domain.lite.LiteAdFinish
import com.stepup.android.domain.lite.LiteAdKind
import com.stepup.android.domain.lite.LiteAdResult
import com.stepup.android.domain.lite.LiteAdStart
import com.stepup.android.domain.lite.LiteEconomyV2
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteMoneyFormat
import com.stepup.android.domain.lite.LiteNoadsAnswer
import com.stepup.android.domain.lite.LitePlusVerified
import com.stepup.android.domain.lite.LiteRun
import com.stepup.android.ui.lite.LiteAdMode
import com.stepup.android.ui.lite.LiteAds
import com.stepup.android.ui.lite.LiteNoadsTile
import com.stepup.android.ui.lite.LiteRunMoney
import com.stepup.android.ui.lite.run.LitePoints
import com.stepup.android.ui.lite.run.LiteStaminaLive
import com.stepup.android.ui.lite.run.liteRunMoney
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** LITE 경제 2판(서버 0144) — 대답 읽기 · 광고로 받기 흐름 · 플러스 · 광고 자리. 1판 대답이면 예전 그대로 */
class LiteEconomyTest {
    private val now = 1_765_000_000_000L // 2025-12-06 근처 — 아래 시각들은 이보다 뒤

    private val v2Me = """
        {"joined":true,"points":120,"today_points":4,"today_cap":60,"shoe":{"model":"basic","level":3,"steps":25000},
         "economy":"V2",
         "stamina":{"base_sec":600,"recovered_sec":600,"used_sec":1050,"left_sec":150,"recover_sec":600,"recovers_left":4,"doubles_left":3},
         "rate":{"per_1000":1.126,"slot_points":1.8},
         "day_cap":60,
         "plus":{"active":false,"until":null,"product_id":null},
         "noads_until":null,"noads_price":50,"ad_verify":"CLIENT",
         "pending":{"run_id":"11111111-1111-1111-1111-111111111111","uncounted_sec":130,"uncounted_steps":300}}
    """.trimIndent()

    @Test fun `play-billing 대답 — 거절 몸통의 까닭을 읽고, 함수가 없거나 끊기면 못 읽음`() {
        val ok = com.stepup.android.data.remote.LiteApi.plusAnswer(
            com.stepup.android.data.remote.ServerResult.Ok("""{"ok":true,"active":true,"until":"2027-01-08T00:00:00Z"}"""), null,
        )
        assertTrue(((ok as LiteCall.Ok).value).active)
        for ((status, reason) in listOf(400 to "invalid", 403 to "account", 404 to "not_found", 409 to "token_taken", 502 to "play_unavailable", 503 to "not_configured")) {
            val raw = com.stepup.android.data.remote.HttpResponse(status, """{"ok":false,"reason":"$reason"}""")
            val result = if (status >= 500) com.stepup.android.data.remote.ServerResult.Retry("busy") else com.stepup.android.data.remote.ServerResult.Rejected("x")
            assertEquals(reason, ((com.stepup.android.data.remote.LiteApi.plusAnswer(result, raw) as LiteCall.Ok).value).reason)
        }
        // 함수가 없을 때의 404(우리 몸통이 아님) · 끊김
        val notDeployed = com.stepup.android.data.remote.HttpResponse(404, """{"code":"NOT_FOUND","message":"Requested function was not found"}""")
        assertEquals(LiteCall.Failed, com.stepup.android.data.remote.LiteApi.plusAnswer(com.stepup.android.data.remote.ServerResult.Rejected("x"), notDeployed))
        assertEquals(LiteCall.Failed, com.stepup.android.data.remote.LiteApi.plusAnswer(com.stepup.android.data.remote.ServerResult.Retry("x"), null))
        assertEquals(LiteCall.SignIn, com.stepup.android.data.remote.LiteApi.plusAnswer(com.stepup.android.data.remote.ServerResult.SignInRequired("x"), null))
    }

    @Test fun `1판 대답 — economy 칸이 없거나 V1 이면 2판 값은 없다(화면은 예전 그대로)`() {
        assertNull(LiteMe.parse("""{"joined":true,"points":300,"today_points":10,"today_cap":60}""")?.economy)
        assertNull(LiteMe.parse("""{"joined":true,"points":300,"economy":"V1","stamina":{"left_sec":100}}""")?.economy)
        // V2 라도 체력이 없으면 읽지 않는다
        assertNull(LiteMe.parse("""{"joined":true,"economy":"V2"}""")?.economy)
        assertEquals(LiteMe(joined = false), LiteMe.parse("""{"joined":false}"""))
    }

    @Test fun `2판 대답 — 체력 · 값 · 플러스 · 광고 없는 하루 · 덮지 못한 몫`() {
        val e = LiteMe.parse(v2Me)!!.economy!!
        assertEquals(150L, e.stamina.leftSec)
        assertEquals(2L, e.stamina.leftMinutes)
        assertEquals(10L, e.stamina.recoverMinutes)
        assertEquals(4, e.stamina.recoversLeft)
        assertEquals(3, e.stamina.doublesLeft)
        assertTrue(e.stamina.low)
        assertEquals(1.126, e.rate.per1000, 1e-9)
        assertEquals(1.8, e.rate.slotPoints, 1e-9)
        assertEquals(60, e.dayCap)
        assertEquals(50, e.noadsPrice)
        assertFalse(e.plus.activeAt(now))
        assertFalse(e.adsHidden(now))
        assertEquals("11111111-1111-1111-1111-111111111111", e.pending?.runId)
        assertEquals(3L, e.pending?.uncountedMinutes) // 130초 → 올려 3분
        assertTrue(e.offersRecover)
        // 배열로 와도 첫 줄
        assertEquals(e, LiteMe.parse("[$v2Me]")!!.economy)
    }

    @Test fun `체력 회복 버튼 — 회복이 남았고 거의 다 썼거나 덮지 못한 몫이 있을 때만`() {
        val e = LiteMe.parse(v2Me)!!.economy!!
        assertFalse(e.copy(stamina = e.stamina.copy(recoversLeft = 0)).offersRecover)
        assertFalse(e.copy(stamina = e.stamina.copy(leftSec = 500), pending = null).offersRecover)
        assertTrue(e.copy(stamina = e.stamina.copy(leftSec = 500)).offersRecover)
        assertTrue(e.copy(stamina = e.stamina.copy(leftSec = 0), pending = null).offersRecover)
    }

    @Test fun `광고 자리 — 플러스 · 광고 없는 하루면 없음, 2판 + 광고 SDK 면 네이티브, 그 밖은 자리표시 판에서만`() {
        val me = LiteMe.parse(v2Me)!!
        val e = me.economy!!
        val plus = me.copy(economy = e.copy(plus = e.plus.copy(active = true, untilMs = now + 60_000)))
        val noads = me.copy(economy = e.copy(noadsUntilMs = now + 60_000))
        val noadsOver = me.copy(economy = e.copy(noadsUntilMs = now - 1))
        val plusOver = me.copy(economy = e.copy(plus = e.plus.copy(active = true, untilMs = now - 1)))
        assertEquals(LiteAdMode.HIDDEN, LiteAds.mode(plus, now, placeholders = true, sdk = true))
        assertEquals(LiteAdMode.HIDDEN, LiteAds.mode(noads, now, placeholders = true, sdk = true))
        assertEquals(LiteAdMode.NATIVE, LiteAds.mode(noadsOver, now, placeholders = true, sdk = true))
        assertEquals(LiteAdMode.NATIVE, LiteAds.mode(plusOver, now, placeholders = false, sdk = true))
        assertEquals(LiteAdMode.PLACEHOLDER, LiteAds.mode(me, now, placeholders = true, sdk = false))
        assertEquals(LiteAdMode.HIDDEN, LiteAds.mode(me, now, placeholders = false, sdk = false))
        // 1판 · 아직 못 읽음 — 예전처럼 자리표시만(SDK 가 있어도 진짜 광고를 그리지 않는다)
        val v1 = LiteMe.parse("""{"joined":true,"points":1}""")
        assertEquals(LiteAdMode.PLACEHOLDER, LiteAds.mode(v1, now, placeholders = true, sdk = true))
        assertEquals(LiteAdMode.PLACEHOLDER, LiteAds.mode(null, now, placeholders = true, sdk = true))
        assertEquals(LiteAdMode.HIDDEN, LiteAds.mode(null, now, placeholders = false, sdk = true))
    }

    @Test fun `러닝 대답 — 2판 칸을 읽고, 1판 대답은 0 · false 그대로`() {
        val v1 = serverJson.decodeFromString(
            LiteRunRecorded.serializer(),
            """{"ok":true,"run_id":"r1","points":12,"today_points":12,"today_cap":60,"level":1,"level_up":false,"verdict":"OK"}""",
        )
        assertFalse(v1.economyV2)
        assertEquals(0L, v1.uncountedSec)
        assertFalse(v1.canRecover || v1.canDouble)
        val v2 = serverJson.decodeFromString(
            LiteRunRecorded.serializer(),
            """{"ok":true,"run_id":"r2","points":3,"today_points":5,"today_cap":60,"level":2,"verdict":"OK",
                "counted_sec":480,"uncounted_sec":130,"uncounted_steps":300,"walk_points":3.4,
                "can_recover":true,"can_double":true,"double_bonus":2,"stamina_left_sec":0}""",
        )
        assertTrue(v2.economyV2)
        assertEquals(480L, v2.countedSec)
        assertEquals(130L, v2.uncountedSec)
        assertEquals(300L, v2.uncountedSteps)
        assertEquals(3.4, v2.walkPoints, 1e-9)
        assertTrue(v2.canRecover && v2.canDouble)
        assertEquals(2, v2.doubleBonus)
        assertEquals(0L, v2.staminaLeftSec)
    }

    @Test fun `다시 읽은 러닝으로 결과 고치기 — 포인트 · 버튼이 서버 값으로, 오늘 포인트는 더해진 만큼`() {
        val answer = LiteRunRecorded(
            runId = "r2", points = 3, todayPoints = 5, verdict = "OK",
            countedSec = 480, uncountedSec = 130, uncountedSteps = 300, canRecover = true, canDouble = true, doubleBonus = 2,
        )
        val run = LiteRun.parseOne(
            """{"id":"r2","started_at":"2026-12-08T01:00:00Z","ended_at":"2026-12-08T01:10:10Z","active_sec":610,"steps":1900,
                "distance_m":1500,"points":6,"verdict":"OK","counted_sec":610,"uncounted_sec":0,"walk_exact":4.1,
                "recover_points":1,"double_points":2,"doubled":true,"can_recover":false,"can_double":false,"double_bonus":0}""",
        )!!
        assertEquals(4.1, run.walkPoints, 1e-9)
        assertTrue(run.doubled)
        assertEquals(1, run.recoverPoints)
        val fixed = answer.settledBy(run)
        assertEquals(6, fixed.points)
        assertEquals(8, fixed.todayPoints)
        assertEquals(0L, fixed.uncountedSec)
        assertEquals(0L, fixed.uncountedSteps)
        assertFalse(fixed.canRecover || fixed.canDouble)
        // 1판 러닝 줄 — 2판 칸은 0 · false
        val old = LiteRun.parseOne("""{"id":"r1","started_at":"2026-12-08T01:00:00Z","points":5}""")!!
        assertEquals(0L, old.countedSec)
        assertFalse(old.canDouble)
    }

    @Test fun `결과 화면의 더 받기 — 2판 대답 · 서버가 받은 포인트 · 남은 횟수가 있을 때만`() {
        val e = LiteMe.parse(v2Me)!!.economy!!
        val answer = LiteRunRecorded(
            runId = "r2", points = 3, verdict = "OK", countedSec = 480, uncountedSec = 130,
            canRecover = true, canDouble = true, doubleBonus = 2, staminaLeftSec = 0,
        )
        val m = liteRunMoney(answer, e, LitePoints.Earned(3), now)!!
        assertTrue(m.canRecover && m.canDouble)
        assertEquals(10L, m.recoverMinutes)
        assertFalse(m.plus)
        assertNull(liteRunMoney(answer, null, LitePoints.Earned(3), now))
        assertNull(liteRunMoney(answer.copy(countedSec = 0, uncountedSec = 0, staminaLeftSec = null), e, LitePoints.Earned(3), now))
        assertNull(liteRunMoney(answer, e, LitePoints.Checking, now))
        // 남은 횟수가 없거나 2배로 더할 것이 0 이면 그 버튼은 없다
        val none = LiteRunMoney.of(480, 130, true, true, 0, e.copy(stamina = e.stamina.copy(recoversLeft = 0)), now)
        assertFalse(none.canRecover || none.canDouble)
        // 플러스면 "바로 받기"
        val plus = e.copy(plus = e.plus.copy(active = true, untilMs = now + 1_000))
        assertTrue(LiteRunMoney.of(480, 130, true, false, 0, plus, now).plus)
    }

    @Test fun `달리는 중 체력 한 줄 — 출발 직후 남은 분, 다 쓰면 한 번, 1판이면 없음`() {
        assertNull(LiteStaminaLive.of(null, 0))
        assertEquals(LiteStaminaLive.Start(5), LiteStaminaLive.of(300, 3))
        assertEquals(LiteStaminaLive.Start(1), LiteStaminaLive.of(40, 3)) // 0분이라 하지 않는다
        assertNull(LiteStaminaLive.of(300, 30))
        assertEquals(LiteStaminaLive.Out, LiteStaminaLive.of(300, 300))
        assertEquals(LiteStaminaLive.EmptyAtStart, LiteStaminaLive.of(0, 2))
        assertNull(LiteStaminaLive.of(0, 20))
    }

    @Test fun `광고 표 · 끝 · 광고 없는 하루 · 플러스 확인 대답`() {
        val applied = LiteAdStart.parse(
            """{"ok":true,"applied":true,"result":{"kind":"RECOVER","stamina_left_sec":600,"points_added":2,"run_id":"r2","recovers_left":3,"doubles_left":3,"points":122}}""",
            LiteAdKind.RECOVER,
        )
        assertEquals(LiteAdStart.Applied(LiteAdResult(LiteAdKind.RECOVER, 600, 2, "r2", 3, 3, 122)), applied)
        assertEquals(LiteAdStart.Ticket("t-1", "SSV"), LiteAdStart.parse("""{"ok":true,"applied":false,"ticket":"t-1","verify":"SSV"}""", LiteAdKind.DOUBLE))
        assertEquals(LiteAdStart.Refused("limit"), LiteAdStart.parse("""{"ok":false,"reason":"limit"}""", LiteAdKind.DOUBLE))
        assertNull(LiteAdStart.parse("not json", LiteAdKind.DOUBLE))

        val fin = LiteAdFinish.parse("""[{"ok":true,"applied":true,"result":{"points_added":2}}]""", LiteAdKind.DOUBLE)
        assertEquals(LiteAdKind.DOUBLE, (fin as LiteAdFinish.Applied).result.kind) // 종류가 없으면 부른 종류
        assertEquals(LiteAdFinish.Pending, LiteAdFinish.parse("""{"ok":true,"applied":false,"pending":true}""", LiteAdKind.DOUBLE))
        assertEquals(LiteAdFinish.Refused("expired"), LiteAdFinish.parse("""{"ok":false,"reason":"expired"}""", LiteAdKind.DOUBLE))

        assertEquals(LiteNoadsAnswer.Refused("short"), LiteNoadsAnswer.parse("""{"ok":false,"reason":"short"}"""))
        val bought = LiteNoadsAnswer.parse("""{"ok":true,"noads_until":"2026-12-08T15:00:00Z","points":70}""") as LiteNoadsAnswer.Bought
        assertEquals(70L, bought.points)
        assertTrue((bought.untilMs ?: 0) > now)

        val verified = LitePlusVerified.parse("""{"ok":true,"active":true,"until":"2027-01-08T00:00:00Z"}""")!!
        assertTrue(verified.ok && verified.active)
        assertFalse(LitePlusVerified.parse("""{"ok":false}""")!!.active)
    }

    // ── 광고로 받기 흐름(가짜 서버 · 가짜 광고) ──

    private val result = LiteAdResult(LiteAdKind.RECOVER, 600, 0, null, 3, 3, 120)

    private class Fake(
        var start: LiteCall<LiteAdStart> = LiteCall.Ok(LiteAdStart.Ticket("t", "CLIENT")),
        var finishes: MutableList<LiteCall<LiteAdFinish>> = mutableListOf(),
        var ad: RewardedOutcome = RewardedOutcome.Earned,
        var uid: String? = "user-1",
    ) {
        var adsShown = 0
        var finishAsked = 0
        var paused = 0
        val applied = mutableListOf<LiteAdResult>()

        fun rewards() = LiteRewards(
            start = { _, _ -> start },
            finish = { _, _ -> finishAsked++; finishes.removeFirstOrNull() ?: LiteCall.Ok(LiteAdFinish.Pending) },
            showAd = { _, _ -> adsShown++; ad },
            userId = { uid },
            afterApplied = { applied += it },
            pause = { paused++ },
        )
    }

    @Test fun `플러스 — 광고 없이 바로 받는다`() = runBlocking {
        val f = Fake(start = LiteCall.Ok(LiteAdStart.Applied(result)))
        assertEquals(LiteRewardOutcome.Done(result), f.rewards().claim(LiteAdKind.RECOVER))
        assertEquals(0, f.adsShown)
        assertEquals(listOf(result), f.applied)
    }

    @Test fun `광고를 끝까지 보면 서버가 채운 뒤에만 받았다고 한다`() = runBlocking {
        val f = Fake(finishes = mutableListOf(LiteCall.Ok(LiteAdFinish.Pending), LiteCall.Failed, LiteCall.Ok(LiteAdFinish.Applied(result))))
        assertEquals(LiteRewardOutcome.Done(result), f.rewards().claim(LiteAdKind.RECOVER))
        assertEquals(1, f.adsShown)
        assertEquals(3, f.finishAsked)
        assertEquals(2, f.paused)
        assertEquals(1, f.applied.size)
    }

    @Test fun `서버 확인이 오지 않으면 다섯 번 더 묻고 확인 중으로 끝난다`() = runBlocking {
        val f = Fake()
        assertEquals(LiteRewardOutcome.Pending, f.rewards().claim(LiteAdKind.DOUBLE, "r2"))
        assertEquals(LiteRewards.POLLS + 1, f.finishAsked)
        assertEquals(LiteRewards.POLLS, f.paused)
        assertTrue(f.applied.isEmpty())
    }

    @Test fun `광고를 닫음 · 못 불러옴 · 광고 없는 판 — 서버에 끝을 묻지 않는다`() = runBlocking {
        for ((ad, want) in listOf(
            RewardedOutcome.Dismissed to LiteRewardOutcome.ClosedEarly,
            RewardedOutcome.Failed(3) to LiteRewardOutcome.NoFill,
            RewardedOutcome.Unavailable to LiteRewardOutcome.Unavailable,
        )) {
            val f = Fake(ad = ad)
            assertEquals(want, f.rewards().claim(LiteAdKind.RECOVER))
            assertEquals(0, f.finishAsked)
        }
    }

    @Test fun `거절 · 함수 없음 · 로그인 없음`() = runBlocking {
        assertEquals(LiteRewardOutcome.Limit, Fake(start = LiteCall.Ok(LiteAdStart.Refused("limit"))).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.NotNow, Fake(start = LiteCall.Ok(LiteAdStart.Refused("already"))).rewards().claim(LiteAdKind.DOUBLE))
        assertEquals(LiteRewardOutcome.NotNow, Fake(start = LiteCall.Ok(LiteAdStart.Refused("nothing"))).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.Cap, Fake(start = LiteCall.Ok(LiteAdStart.Refused("cap"))).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.NotNow, Fake(start = LiteCall.Ok(LiteAdStart.Refused("not_today"))).rewards().claim(LiteAdKind.DOUBLE))
        assertEquals(LiteRewardOutcome.NotNow, Fake(start = LiteCall.Ok(LiteAdStart.Refused("no_run"))).rewards().claim(LiteAdKind.DOUBLE))
        assertEquals(LiteRewardOutcome.Unavailable, Fake(start = LiteCall.Ok(LiteAdStart.Refused("v1"))).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.Failed, Fake(start = LiteCall.Ok(LiteAdStart.Refused("unknown"))).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.Unavailable, Fake(start = LiteCall.Missing).rewards().claim(LiteAdKind.RECOVER))
        assertEquals(LiteRewardOutcome.Failed, Fake(start = LiteCall.Failed).rewards().claim(LiteAdKind.RECOVER))
        val noUser = Fake(uid = null)
        assertEquals(LiteRewardOutcome.Failed, noUser.rewards().claim(LiteAdKind.RECOVER))
        assertEquals(0, noUser.adsShown)
        // 본 뒤 표가 끝났다고 하면 받지 못한 것
        val expired = Fake(finishes = mutableListOf(LiteCall.Ok(LiteAdFinish.Refused("expired"))))
        assertEquals(LiteRewardOutcome.Failed, expired.rewards().claim(LiteAdKind.RECOVER))
        // 본 사이 상한을 채웠으면 상한
        val capped = Fake(finishes = mutableListOf(LiteCall.Ok(LiteAdFinish.Refused("cap"))))
        assertEquals(LiteRewardOutcome.Cap, capped.rewards().claim(LiteAdKind.DOUBLE, "r2"))
    }

    // ── 플러스 · 광고 없는 하루 ──

    private fun plusFlow(
        noads: LiteCall<LiteNoadsAnswer> = LiteCall.Ok(LiteNoadsAnswer.Bought(now + 1, 70)),
        verify: LiteCall<LitePlusVerified> = LiteCall.Ok(LitePlusVerified(true, true, now + 1_000)),
        uid: String? = "user-1",
        refreshed: MutableList<Unit> = mutableListOf(),
    ) = LitePlusFlow(
        noadsBuy = { noads },
        verify = { _, _ -> verify },
        userId = { uid },
        refresh = { refreshed += Unit },
    )

    @Test fun `광고 없는 하루 — 서버 대답대로, 산 뒤에는 다시 읽는다`() = runBlocking {
        val refreshed = mutableListOf<Unit>()
        assertEquals(LiteNoadsOutcome.Bought(now + 1), plusFlow(refreshed = refreshed).buyNoads())
        assertEquals(1, refreshed.size)
        assertEquals(LiteNoadsOutcome.Short, plusFlow(noads = LiteCall.Ok(LiteNoadsAnswer.Refused("short"))).buyNoads())
        assertEquals(LiteNoadsOutcome.Already, plusFlow(noads = LiteCall.Ok(LiteNoadsAnswer.Refused("already"))).buyNoads())
        assertEquals(LiteNoadsOutcome.Unavailable, plusFlow(noads = LiteCall.Missing).buyNoads())
        assertEquals(LiteNoadsOutcome.Failed, plusFlow(noads = LiteCall.Failed).buyNoads())
    }

    @Test fun `플러스 결제 — 서버가 확인해야 켜졌다고 한다`() = runBlocking {
        val purchase = PlusPurchase(LiteMoney.PLUS_PRODUCT, "token", acknowledged = false)
        var account: String? = null
        assertEquals(
            LitePlusOutcome.Active(now + 1_000),
            plusFlow().buyPlus { id -> account = id; PlusBuyOutcome.Bought(purchase) },
        )
        assertEquals("user-1", account)
        assertEquals(LitePlusOutcome.Checking, plusFlow(verify = LiteCall.Failed).buyPlus { PlusBuyOutcome.Bought(purchase) })
        assertEquals(
            LitePlusOutcome.Checking,
            plusFlow(verify = LiteCall.Ok(LitePlusVerified(true, false, null))).buyPlus { PlusBuyOutcome.Bought(purchase) },
        )
        assertEquals(LitePlusOutcome.Active(now + 1_000), plusFlow().buyPlus { PlusBuyOutcome.AlreadyOwned(purchase) })
        // play-billing 의 거절 — 다른 계정 · 모르는 구매는 그 까닭, Play · 설정 · 로그인 문제는 다음에 다시 확인
        fun refused(reason: String) = LiteCall.Ok(LitePlusVerified(false, false, null, reason))
        for (r in listOf("account", "token_taken")) {
            assertEquals(LitePlusOutcome.OtherAccount, plusFlow(verify = refused(r)).buyPlus { PlusBuyOutcome.Bought(purchase) })
        }
        for (r in listOf("invalid", "not_found", "product")) {
            assertEquals(LitePlusOutcome.NotFound, plusFlow(verify = refused(r)).buyPlus { PlusBuyOutcome.Bought(purchase) })
        }
        for (r in listOf("play_unavailable", "not_configured", "sign_in")) {
            assertEquals(LitePlusOutcome.Checking, plusFlow(verify = refused(r)).buyPlus { PlusBuyOutcome.Bought(purchase) })
        }
        assertEquals(LitePlusOutcome.Cancelled, plusFlow().buyPlus { PlusBuyOutcome.Cancelled })
        assertEquals(LitePlusOutcome.Failed, plusFlow().buyPlus { PlusBuyOutcome.Failed(6) })
        assertEquals(LitePlusOutcome.Unavailable, plusFlow().buyPlus { PlusBuyOutcome.Unavailable })
        var asked = false
        assertEquals(LitePlusOutcome.Failed, plusFlow(uid = null).buyPlus { asked = true; PlusBuyOutcome.Cancelled })
        assertFalse(asked)
    }

    @Test fun `되살리기 — 플러스 상품만 서버에 다시 확인시킨다`() = runBlocking {
        assertNull(plusFlow().restore(emptyList()))
        assertNull(plusFlow().restore(listOf(PlusPurchase("other", "t", true))))
        assertEquals(
            LitePlusOutcome.Active(now + 1_000),
            plusFlow().restore(listOf(PlusPurchase(LiteMoney.PLUS_PRODUCT, "t", true))),
        )
    }

    @Test fun `포인트 쓰기의 광고 없는 하루 칸 — 2판 · 값이 있을 때만, 이미 꺼져 있으면 그 까닭`() {
        val e = LiteMe.parse(v2Me)!!.economy!!
        assertNull(LiteNoadsTile.of(null, now))
        assertNull(LiteNoadsTile.of(e.copy(noadsPrice = 0), now))
        assertEquals(LiteNoadsTile(50, null, false), LiteNoadsTile.of(e, now))
        assertEquals(R.string.lmo_noads_today, LiteNoadsTile.of(e.copy(noadsUntilMs = now + 1), now)?.doneText)
        assertEquals(
            R.string.lmo_noads_plus,
            LiteNoadsTile.of(e.copy(plus = e.plus.copy(active = true, untilMs = null)), now)?.doneText,
        )
    }

    @Test fun `화면 숫자 — 포인트 값은 버림 · 끝 0 없음, 분은 올림`() {
        assertEquals("1.12", LiteMoneyFormat.rate(1.126))
        assertEquals("2.2", LiteMoneyFormat.rate(2.2))
        assertEquals("1", LiteMoneyFormat.rate(1.0))
        assertEquals("0", LiteMoneyFormat.rate(-1.0))
        assertEquals("1.8", LiteMoneyFormat.slot(1.8))
        assertEquals("3.5", LiteMoneyFormat.slot(3.52))
        assertEquals("2", LiteMoneyFormat.slot(2.0))
        assertEquals(0L, LiteMoneyFormat.minutesUp(0))
        assertEquals(1L, LiteMoneyFormat.minutesUp(1))
        assertEquals(3L, LiteMoneyFormat.minutesUp(130))
    }

    @Test fun `1판 서버에서는 경제 2판 화면 값을 만들지 않는다`() {
        val e: LiteEconomyV2? = LiteMe.parse("""{"joined":true,"points":5}""")?.economy
        assertNull(e)
        assertNull(LiteNoadsTile.of(e, now))
        val answer = LiteRunRecorded(runId = "r", points = 3, verdict = "OK")
        assertNull(liteRunMoney(answer, e, LitePoints.Earned(3), now))
    }
}
