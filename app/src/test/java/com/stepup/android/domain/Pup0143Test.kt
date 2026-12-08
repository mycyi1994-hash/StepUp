package com.stepup.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 서버 0143 새 칸 읽기 — 50% 장면 · 선물 자물쇠 · 상자 날짜 · 이번 주 보상표 · 방 사진 */
class Pup0143Test {

    private val base = """"on":true,"economy":true,"season":2,"stage":3,"food":1,"ball":1"""

    @Test fun `half 칸을 읽고 없으면 null`() {
        val e = PupEconomy.parse("""{$base,"half":{"stage":3,"ready":true}}""")
        assertNotNull(e)
        assertEquals(PupHalf(3, true), e!!.half)
        assertNull(PupEconomy.parse("""{$base}""")!!.half)
        // 단계가 없으면 버린다
        assertNull(PupEconomy.parse("""{$base,"half":{"ready":true}}""")!!.half)
    }

    @Test fun `선물 고르기 - 0143 gift 칸과 예전 code 칸 · 자물쇠 날짜`() {
        val r = PupEconomy.parse(
            """{$base,"gift_options":[{"gift":"BOX","reward":"BOX:GIFT","locked_until":"2026-12-09T08:00:00+09:00"},
               {"code":"PACK","reward":"FOOD:3"},{"gift":"NOPE"}]}""",
        )!!
        assertEquals(listOf(PupGift.BOX, PupGift.PACK), r.giftOptions.map { it.gift })
        assertEquals("2026-12-09T08:00:00+09:00", r.giftOptions[0].lockedUntil)
        assertNull(r.giftOptions[1].lockedUntil)
    }

    @Test fun `box_days 거절의 날짜`() {
        val r = PupReply.parse("""{"ok":false,"reason":"box_days","box_ready_at":"2026-12-09T08:00:00+09:00"}""")!!
        assertFalse(r.ok)
        assertEquals("box_days", r.reason)
        assertEquals("2026-12-09T08:00:00+09:00", r.boxReadyAt)
        assertNull(PupReply.parse("""{"ok":false,"reason":"box_days"}""")!!.boxReadyAt)
    }

    @Test fun `이번 주 보상표 - 서버 값이 있으면 그 단과 보상`() {
        val w = PupWeek.parse(
            """{"server_now":"2026-12-02T01:00:00+00:00","week":{"monday":"2026-11-30","stamps":[true,true,true,false,false,false,false],
                "claimed":[],"claimable":[2],"prev":{"monday":"2026-11-23","claimable":[4]},
                "rewards":{"2":"FOOD:1","4":"BALL:3,FOOD:1","6":"DECO:TOY_BASKET"}}}""",
        )!!
        assertEquals(listOf(2, 4, 6), w.tiers)
        assertEquals(3, w.prevBall())
        assertEquals(1, w.prevFood())
        assertEquals(listOf("TOY_BASKET"), w.rewards[6].orEmpty().filterIsInstance<PupGive.Thing>().map { it.code })
    }

    @Test fun `이번 주 보상표가 없으면 보상은 비고 단만 기본`() {
        val w = PupWeek.parse("""{"week":{"monday":"2026-11-30","stamps":[],"claimed":[7],"claimable":[]}}""")!!
        assertTrue(w.rewards.isEmpty())
        assertEquals(listOf(3, 5, 7), w.tiers)
        assertEquals(0, w.prevBall())
    }

    @Test fun `방 사진을 읽는다`() {
        val p = PupPhotos.parse(
            """{"ok":true,"season":2,"photos":[
                {"stage":3,"at":"2026-11-25T08:00:00+09:00","state":{"name":"보리","room_color":"MINT","wear":{"head":"RIBBON_BLUE"}}},
                {"stage":1,"at":"2026-11-22T08:00:00+09:00","state":{}},
                {"stage":9,"state":{}},{"at":"x"}]}""",
        )!!
        assertTrue(p.ok)
        assertEquals(2, p.season)
        assertEquals(listOf(1, 3), p.photos.map { it.stage })
        assertEquals("보리", p.byStage[3]!!.name)
        assertNull(p.byStage[1]!!.name)
        assertNull(p.byStage[2])
    }

    @Test fun `방 사진 - 거절 · 깨진 답`() {
        val no = PupPhotos.parse("""{"ok":false,"reason":"no_season"}""")!!
        assertFalse(no.ok)
        assertEquals("no_season", no.reason)
        assertTrue(no.photos.isEmpty())
        // ok 가 없어도 photos 가 있으면 읽는다
        assertTrue(PupPhotos.parse("""{"photos":[]}""")!!.ok)
        assertNull(PupPhotos.parse("not json"))
    }
}
