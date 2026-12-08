package com.stepup.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PupLookTest {
    private val me = """
        {"on":true,"economy":true,"stage":3,"name":"보리","color":"PINK",
         "wear":{"head":{"code":"CROWN","c":1},"face":null,"neck":{"code":"SCARF","c":2}},
         "room_color":"TH_MINT",
         "room_slots":{"floor_l":{"code":"RUG","c":1},"floor_r":null,"back":null,"shelf_1":{"frame":2},"bowl_mat":{"code":"PAW_MAT","c":3}},
         "photos":{"season":1,"stages":[2,3]},"room_theme":"RT_RIVER","persona":"SHY","last_persona":"CALM","fav_prop":"RUG",
         "theme_pick_ready":true,"cal":{"days":3,"fed":[0,2]},"mem":{"MEM_1K":2500}}
    """.trimIndent()

    @Test fun `pup_me 의 꾸미기 칸을 읽는다`() {
        val e = PupEconomy.parse(me)
        assertNotNull(e)
        val l = e!!.look!!
        assertEquals("PINK", l.color)
        assertEquals(PupWorn("SCARF", 2), l.wear["neck"])
        assertNull(l.wear["face"])
        assertEquals("TH_MINT", l.roomColor)
        assertEquals(PupPlaced("GRAD_FRAME", 1, 2), l.roomSlots["shelf_1"])
        assertTrue(l.roomSlots.containsKey("floor_r"))
        assertEquals(setOf("floor_l", "shelf_1", "bowl_mat"), l.placed.keys)
        assertEquals("floor_l", l.spotOf("RUG"))
        assertEquals(listOf(2, 3), l.photoStages)
        assertEquals("RT_RIVER", l.roomTheme)
        assertEquals("SHY", l.persona)
        assertTrue(l.themePickReady)
        assertEquals(3, l.calDays)
        assertEquals(listOf(0, 2), l.calFed)
        assertEquals(2500, l.mem["MEM_1K"])
        assertEquals(listOf("crown", "scarf:2"), l.dress)
    }

    @Test fun `꾸미기 칸이 없는 예전 답은 look 이 없다`() {
        val e = PupEconomy.parse("""{"on":true,"economy":true,"stage":2}""")!!
        assertNull(e.look)
    }

    @Test fun `deco_list 한 줄과 얻는 곳`() {
        val list = PupDecoItem.parseList(
            """{"on":true,"economy":true,"items":[
              {"code":"RUN_BANDANA","slot":"NECK","place_kind":null,"colors":["BLUE","YELLOW","PURPLE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"Q_RUN10","n":30},"progress":12},
              {"code":"DISC","slot":"ROOM","place_kind":"small","colors":["BLUE","YELLOW","PINK"],"owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":60},"price":60},
              {"code":"MEM_5K","slot":"SHELF","place_kind":"medal","colors":["BASE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"MEM_5K"}},
              {"code":"RT_RIVER","slot":"THEME","owned":true,"placed":false,"phase":"1b","from":{"code":"PICK3"}}]}""",
        )!!
        assertEquals(4, list.size)
        assertTrue(list[0].wear)
        assertEquals(PupSource.QUEST, list[0].source4)
        assertEquals(30, list[0].fromN)
        assertTrue(list[1].shop)
        assertNull(list[1].source4)
        assertEquals(PupSource.RUN, list[2].source4)
        assertTrue(list[3].theme)
        assertFalse(list[3].prop)
        assertEquals(PupDecoCatalog.Group.MEMENTO, PupDecoCatalog.groupOf(list[2]))
        assertEquals(PupDecoCatalog.Group.FLOOR, PupDecoCatalog.groupOf(list[1]))
    }

    @Test fun `자리 받는 종류는 서버 표와 같다`() {
        assertTrue(PupDecoCatalog.accepts(1, "floor_l", "DOGHOUSE", "big"))
        assertFalse(PupDecoCatalog.accepts(1, "floor_r", "DOGHOUSE", "big"))
        assertFalse(PupDecoCatalog.accepts(5, "floor_r", "DOGHOUSE", "big"))
        assertFalse(PupDecoCatalog.accepts(3, "floor_l", "RUG", "big"))
        assertTrue(PupDecoCatalog.accepts(3, "shelf_1", "TTPLUSH", "small"))
        assertFalse(PupDecoCatalog.accepts(3, "shelf_1", "ROPE", "small"))
        assertTrue(PupDecoCatalog.accepts(3, "bowl_mat", "PAW_MAT", "mat"))
        assertFalse(PupDecoCatalog.accepts(2, "bowl_mat", "PAW_MAT", "mat"))
        assertEquals(listOf("wall_1", "wall_2"), PupDecoCatalog.spotsFor(1, "CAL", "dual"))
    }

    @Test fun `행동 흐름은 단계에 맞고 _lr 은 소품 쪽으로`() {
        val acts = PupPropActions.parse(
            """{"items":[{"code":"ROPE","group":"장난","line_prefix":"pup_line_rope_","flows":[
               {"mode":"SIDE","stages":[2,7],"steps":[{"clip":"sniff_lr","n":1},{"clip":"tug","n":2}]},
               {"mode":"SWAP","stages":[3,7],"steps":[{"clip":"bring","n":1}]}]}]}""",
        )
        val rope = acts["ROPE"]!!
        assertNull(rope.flow(1, 0))
        assertEquals(listOf("sniff_l", "tug", "tug"), rope.flow(2, 0)!!.resolved(propLeft = true))
        assertEquals(listOf("bring"), rope.flow(3, 1)!!.resolved(propLeft = false))
    }

    @Test fun `자율 행동은 무게만큼 고르고 같은 소품을 잇지 않는다`() {
        val picker = PupAutoPicker()
        val w = mapOf("RUG" to 3.0, "ROPE" to 1.0)
        val picks = (1..8).map { picker.next(w)!! }
        picks.zipWithNext().forEach { (a, b) -> assertNotEquals(a, b) }
        assertEquals("RUG", picks.first())
        // 하나뿐이면 그것만
        assertEquals("RUG", PupAutoPicker().next(mapOf("RUG" to 1.0)))
        // 성격 · 좋아하는 소품 · 쓸 수 없는 단계
        assertEquals(1.2 * 2.0, PupAutoPicker.weight("움직임", "BRAVE", favorite = false, usable = true), 1e-9)
        assertEquals(.8 * 2.0 * 1.5, PupAutoPicker.weight("숨기", "SHY", favorite = true, usable = true), 1e-9)
        assertEquals(.5 * .3, PupAutoPicker.weight("기록", null, favorite = false, usable = false), 1e-9)
    }

    @Test fun `소품 쓴 횟수는 하루치를 모은다`() {
        val u = PupPropUses()
        u.add("2026-12-06", "TENT", self = false)
        u.add("2026-12-06", "TENT", self = true)
        u.add("2026-12-06", "TENT", self = true)
        assertEquals("""{"TENT":{"tap":1,"self":2}}""", u.payload().toString())
        u.add("2026-12-07", "ROPE", self = false)
        assertEquals("2026-12-07", u.dayKey)
        assertEquals("""{"ROPE":{"tap":1,"self":0}}""", u.payload().toString())
    }

    @Test fun `쓰기 답의 got 과 saved`() {
        val r = PupReply.parse("""{"ok":true,"got":{"code":"RT_RIVER","kind":"THEME","prop":"TENT","placed":{"spot":"floor_r"}},"saved":{"season":1,"stage":3}}""")!!
        assertEquals(PupGot("RT_RIVER", "THEME", "floor_r", "TENT"), r.got)
        assertEquals(1 to 3, r.saved)
    }
}
