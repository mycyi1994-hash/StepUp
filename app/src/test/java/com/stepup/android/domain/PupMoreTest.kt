package com.stepup.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 스댕이 1-b · 1-b+ 답 읽기(이번 주 도장 · 도전 과제 · 앨범 · 같이 달린 사람) · 기기 알림 판단 */
class PupMoreTest {

    private val meWeek = """
        {"on":true,"economy":true,"server_now":"2026-12-02T01:00:00+00:00",
         "week":{"monday":"2026-11-30","stamps":[true,false,true,true,false,false,false],"claimed":[],"claimable":[3],
                 "prev":{"monday":"2026-11-23","claimable":[5]}}}
    """.trimIndent()

    @Test fun `보상 글을 나눈다`() {
        val g = PupGive.parse("FOOD:2,BALL:5,DECO:SCARF,THEME:RT_SNOW,BOX:GIFT")
        assertEquals(2, PupGive.food(g))
        assertEquals(5, PupGive.ball(g))
        assertEquals(listOf("SCARF", "RT_SNOW"), g.filterIsInstance<PupGive.Thing>().map { it.code })
        assertEquals(1, g.filterIsInstance<PupGive.Other>().size)
        assertTrue(PupGive.parse(null).isEmpty())
    }

    @Test fun `이번 주 도장을 읽는다 - 보상표가 없으면 기본표`() {
        val w = PupWeek.parse(meWeek)!!
        assertEquals(3, w.count)
        assertEquals(listOf(3, 5, 7), w.tiers)
        assertEquals(PupWeek.TierState.READY, w.state(3))
        assertEquals(PupWeek.TierState.LEFT, w.state(5))
        assertEquals(2, w.leftFor(5))
        assertTrue(w.prevLeft)
        assertEquals(0, w.prevBall()) // 보상표가 없으면 숫자 없음(서버 값만)
        assertTrue(w.dot)
        assertFalse(w.full)
        // 서버 시각 01:00 UTC = 한국 수요일
        assertEquals(2, w.todayIndex)
    }

    @Test fun `week 칸이 없으면 null`() {
        assertNull(PupWeek.parse("""{"on":true}"""))
        assertNull(PupWeek.parse("not json"))
    }

    @Test fun `받기 답의 거절과 week`() {
        val r = PupMoreReply.parse("""{"ok":false,"reason":"not_ready"}""")!!
        assertFalse(r.ok)
        assertEquals("not_ready", r.reason)
        val ok = PupMoreReply.parse("""{"ok":true,"claimed":{"code":"Q_RUN3","reward":"DECO:SCARF","placed":null}}""")!!
        assertTrue(ok.ok)
        assertEquals("Q_RUN3", ok.claimed!!.code)
        assertFalse(ok.placed)
    }

    @Test fun `도전 과제는 받을 것 하는 중 받은 것 차례 - 단이 있으면 갈래`() {
        val q = PupQuests.parse(
            """{"quests":[
                {"code":"Q_DAYS7","kind":"DAYS","goal":7,"progress":7,"reward":"ROOM:RUG","claimed":true,"claimable":false},
                {"code":"Q_RUN3","kind":"RUN","goal":3,"progress":3,"reward":"DECO:SCARF","claimed":false,"claimable":true},
                {"code":"Q_PLAY100","kind":"PLAY","goal":100,"progress":79,"reward":"BALL:10","claimed":false,"claimable":false},
                {"code":"Q_RUN10","kind":"RUN","goal":10,"progress":3,"reward":"DECO:RUN_CAP","claimed":false,"claimable":false}],
              "mementos":[{"code":"MEM_1K","m":1000,"claimed":true,"claimable":false}],
              "events":[{"code":"EV_WINTER","kind":"TOGETHER","goal":3,"progress":1,"reward":"DECO:SANTA_HAT","from":"2026-12-01","to":"2027-02-28"}]}""",
        )!!
        assertEquals(listOf("Q_RUN3", "Q_PLAY100", "Q_RUN10", "Q_DAYS7"), q.ordered.map { it.code })
        // 단이 둘 이상인 갈래가 하나뿐(0140 첫 판의 출석처럼)이면 한 줄씩 그린다
        assertFalse(q.tiered)
        val run = q.lines.first { it.kind == "RUN" }
        assertEquals("Q_RUN3", run.current.code)
        assertEquals(1, q.claimable)
        assertEquals(1, q.events.size)
        assertEquals(1000, q.mementos.single().firstM)
    }

    @Test fun `앨범 - 졸업한 스댕이 최근 먼저 · 함께한 날 · 배지`() {
        val a = PupAlbumBook.parse(
            """{"seasons":[
                {"season":1,"name":"호두","started_at":"2026-07-06T09:00:00+09:00","graduated_at":"2026-08-04T09:00:00+09:00","plays":120,"pet_days":20,
                 "stages":[{"stage":2,"at":"2026-07-08"},{"stage":1,"at":"2026-07-06"}]},
                {"season":2,"name":"머루","started_at":"2026-08-11","graduated_at":"2026-09-16","plays":3,"pet_days":1,"stages":[]},
                {"season":3,"name":"라떼","started_at":"2026-09-27","graduated_at":null,"stages":[]}],
              "badges":[],"seasons_done":2}""",
        )!!
        assertEquals(listOf(2, 1), a.graduated.map { it.season })
        assertEquals(30, a.graduated.last().days)
        assertEquals(listOf(1, 2), a.graduated.last().stages.map { it.stage })
        assertTrue(a.badgeOn(1))
        assertFalse(a.badgeOn(3))
    }

    @Test fun `같이 달린 사람 - 꺼졌으면 off · 방 슬롯`() {
        assertTrue(PupFriendList.parse("""{"ok":false,"reason":"off"}""")!!.off)
        val l = PupFriendList.parse(
            """{"ok":true,"friends":[{"user_id":"u1","name":"지수","pup_name":"콩이","stage":9,"persona":"BRAVE","fav_prop":"DOGHOUSE",
               "room_slots":{"bed":{"code":"DOGHOUSE"},"rug":"RUG","empty":null},"visited_today":true}]}""",
        )!!
        val f = l.friends.single()
        assertEquals(7, f.stage)
        assertEquals(mapOf("bed" to "DOGHOUSE", "rug" to "RUG"), f.slots)
        assertTrue(f.visitedToday)
        assertEquals("not_friend", PupFriendRoom.parse("""{"ok":false,"reason":"not_friend"}""")!!.reason)
        assertNotNull(PupFriendRoom.parse("""{"ok":true,"room":{"user_id":"u1","stage":3}}""")!!.room)
    }

    @Test fun `알림 - 조용한 시간 · 다음 시각 · 경제 값이 없으면 보내지 않는다`() {
        assertTrue(PupReminder.quietHour(21))
        assertTrue(PupReminder.quietHour(7))
        assertFalse(PupReminder.quietHour(12))
        assertEquals(PupReminder.PILE to 30, PupReminder.next(12, 0))
        assertEquals(PupReminder.EVENING to 60, PupReminder.next(18, 30))
        assertEquals(PupReminder.PILE to (24 * 60 - 20 * 60 + 12 * 60 + 30), PupReminder.next(20, 0))
        assertNull(PupReminder.due(null, 12, 40, emptySet()))
    }
}
