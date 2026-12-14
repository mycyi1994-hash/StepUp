package com.stepup.android

import com.stepup.android.core.InviteLinks
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.QuestBoxOpen
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestNow
import com.stepup.android.domain.UrgentQuestPhase
import com.stepup.android.domain.UrgentQuestResult
import com.stepup.android.domain.UrgentQuestState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** 긴급 퀘스트(서버 0146) — 서버 답 읽기 · 시계 차이 · 때 · 퀘스트 러닝 창 · 테스트 판 표시 */
class UrgentQuestTest {

    private fun ms(s: String) = OffsetDateTime.parse(s).toInstant().toEpochMilli()

    private val now = """
        {"enabled":true,"notify":false,"server_now":"2026-12-14T20:00:00+09:00",
         "quest":{"id":7,"state":"OPEN","open_at":"2026-12-14T19:50:00+09:00","start_at":"2026-12-14T20:10:00+09:00",
          "deadline":"2026-12-14T21:10:00+09:00","late_until":"2026-12-14T20:20:00+09:00","km":3,"limit_min":60,
          "joined":12,"running":0,"finished":0,"runners":0,"server_now":"2026-12-14T20:00:00.250+09:00",
          "me":{"joined_at":"2026-12-14T19:55:00+09:00","km":0,"run_started_at":null,"recorded":false,"done":false,
                "rank":null,"box":false,"xp_steps":0}}}
    """.trimIndent()

    @Test fun `서버 답을 읽고 시계 차이를 고친다`() {
        // 이 폰 시계가 서버보다 5초 늦다
        val local = ms("2026-12-14T20:00:00.250+09:00") - 5_000
        val n = UrgentQuestNow.parse(now, local)!!
        assertTrue(n.enabled)
        assertFalse(n.notify)
        val q = n.quest!!
        assertEquals(7L, q.id)
        assertEquals(UrgentQuestState.OPEN, q.state)
        assertEquals(3.0, q.km, 0.0)
        assertEquals(12, q.joined)
        assertTrue(q.isJoined)
        assertEquals(5_000L, q.skewMs)
        assertEquals(ms("2026-12-14T20:10:00+09:00") - 5_000, q.startLocal)
    }

    @Test fun `꺼져 있으면 OFF · 깨진 답은 null`() {
        assertEquals(UrgentQuestNow.OFF, UrgentQuestNow.parse("""{"enabled":false}"""))
        assertNull(UrgentQuestNow.parse("not json"))
        // enabled 가 없으면 꺼진 것으로 본다
        assertEquals(UrgentQuestNow.OFF, UrgentQuestNow.parse(now.replace("\"enabled\":true,", "")))
    }

    @Test fun `모집 · 마지막 1분 · 출발 뒤 · 끝`() {
        val q = UrgentQuestNow.parse(now, ms("2026-12-14T20:00:00.250+09:00"))!!.quest!!
        assertEquals(UrgentQuestPhase.RECRUIT, q.phase(q.startLocal - 61_000))
        assertEquals(UrgentQuestPhase.LAST_MINUTE, q.phase(q.startLocal - 60_000))
        assertEquals(UrgentQuestPhase.RUNNING, q.phase(q.startLocal))
        assertEquals(UrgentQuestPhase.ENDED, q.phase(q.deadlineLocal))
        assertEquals(1f, q.recruitLeft(q.local(q.openAt)), 0.001f)
        assertEquals(0f, q.recruitLeft(q.startLocal + 1), 0.001f)
        assertTrue(q.canStartLate(q.startLocal + 1))
        assertFalse(q.canStartLate(q.lateUntilLocal))
        assertFalse(q.canStartLate(q.startLocal - 1))
    }

    @Test fun `퀘스트 러닝 창은 출발 2분 전부터 늦은 출발 끝까지`() {
        val q = UrgentQuestNow.parse(now)!!.quest!!
        assertTrue(q.covers(q.startAt - 2 * 60_000))
        assertFalse(q.covers(q.startAt - 2 * 60_000 - 1))
        assertTrue(q.covers(q.lateUntil - 1))
        assertFalse(q.covers(q.lateUntil))
        // 참여하지 않았으면 퀘스트 러닝이 아니다
        assertFalse(q.copy(me = null).covers(q.startAt))
    }

    @Test fun `출발을 놓치면 퀘스트가 더는 내 일이 아니다 — 이 폰이 퀘스트 러닝을 켰으면 끝날 때까지`() {
        val q = UrgentQuestNow.parse(now)!!.quest!!
        assertTrue(q.stillMine(q.startLocal - 1, ranHere = false))
        assertTrue(q.stillMine(q.lateUntilLocal - 1, ranHere = false))
        assertFalse("늦은 출발 창이 지났고 달리지 않았으면 풀린다", q.stillMine(q.lateUntilLocal, ranHere = false))
        assertTrue("이 폰이 퀘스트 러닝을 켰으면 마감까지", q.stillMine(q.lateUntilLocal, ranHere = true))
        assertFalse(q.stillMine(q.deadlineLocal, ranHere = true))
        assertFalse("올렸으면 끝", q.copy(me = q.me!!.copy(recorded = true)).stillMine(q.startLocal, ranHere = true))
        assertFalse("참여하지 않았으면 아니다", q.copy(me = null).stillMine(q.startLocal, ranHere = false))
    }

    @Test fun `결과 · 상자 답`() {
        assertEquals(UrgentQuestResult(false), UrgentQuestResult.parse("""{"quest":false}"""))
        val r = UrgentQuestResult.parse(
            """{"quest":true,"id":7,"km":3,"limit_min":60,"done":true,"rank":2,"total":9,"box":true,"xp_steps":4120}""",
        )!!
        assertTrue(r.done && r.box)
        assertEquals(2, r.rank)
        assertEquals(9, r.total)
        assertEquals(4120, r.xpSteps)
        val b = QuestBoxOpen.parse("""{"items":[{"kind":"REPAIR_FULL","qty":1},{"kind":"BOOSTER","qty":2}],"xp_steps":5000,"left":1,"replay":false}""")!!
        assertEquals(listOf("REPAIR_FULL" to 1, "BOOSTER" to 2), b.items)
        assertEquals(5000, b.xpSteps)
        assertEquals(1, b.left)
    }

    @Test fun `프리미엄 상자는 상자 무리`() {
        assertTrue(ItemKind.QUEST_BOX.isBox)
        assertEquals(ItemKind.QUEST_BOX, ItemKind.entries.first { it.id == "QUEST_BOX" })
    }

    @Test fun `푸시 링크 quest`() {
        assertEquals(InviteLinks.PushTarget.Quest, InviteLinks.pushTargetOf("quest"))
        assertEquals(InviteLinks.PushTarget.Quest, InviteLinks.pushTargetOf("/quest/"))
        assertNull(InviteLinks.pushTargetOf("quest/1"))
    }

    @Test fun `테스트 판은 판 이름 끝에 -test`() {
        assertEquals("1.23.2-test", ServiceLocator.reportedVersionName("1.23.2", testTools = true))
        assertEquals("1.23.2-test", ServiceLocator.reportedVersionName("1.23.2-test", testTools = true))
        assertEquals("1.23.2", ServiceLocator.reportedVersionName("1.23.2", testTools = false))
    }
}
