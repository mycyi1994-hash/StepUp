package com.stepup.android

import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.ui.screens.pup.PupLines
import com.stepup.android.ui.screens.pup.anim.PupDress
import com.stepup.android.ui.screens.pup.anim.PupMyColor
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 보충 납품(2026-12-08) — 내 색 refId · 옷 색 · 대사 언어 · 겹치는 자리 */
class PupSupplementTest {
    @Test fun myColorUsesTableThenLayerNames() {
        val table = Json.parseToJsonElement(
            """{"lv2":{"head_base":{"files":{"idle_loop.json":{"refId":"img_3"}}},"body":{"files":{"idle_loop.json":{"refId":"img_4"}}}}}""",
        ) as JsonObject
        assertEquals(mapOf("head_base" to "img_3", "body" to "img_4"), PupMyColor.refIdsOf(table, null, "lv2/idle_loop.json", 2))
        val lottie = Json.parseToJsonElement(
            """{"layers":[{"nm":"head_base","ty":2,"refId":"a"},{"nm":"body","ty":2,"refId":"b"},{"nm":"body","ty":0,"refId":"c"}]}""",
        ) as JsonObject
        assertEquals(mapOf("head_base" to "a", "body" to "b"), PupMyColor.refIdsOf(table, lottie, "lv2/persona/idle_p_brave.json", 2))
    }

    @Test fun myColorOnlyForColoredStages() {
        assertFalse(PupMyColor.colored("BLUE", 3))
        assertFalse(PupMyColor.colored("PINK", 1))
        assertTrue(PupMyColor.colored("PINK", 2))
        assertEquals("assets/pup/p14/mycolor/rig/lv3_body_pink.png", PupMyColor.rigPath(3, "body", "PINK"))
        assertEquals(listOf("assets/pup/st/p1_1.png"), PupMyColor.stillPaths(1, "PINK").toList())
    }

    @Test fun dressColorSuffix() {
        assertEquals("run_cap", PupDress.baseName("run_cap:2"))
        assertEquals(2, PupDress.colorOf("run_cap:2"))
        assertEquals(1, PupDress.colorOf("run_cap"))
    }

    @Test fun linesFileFollowsLanguage() {
        assertEquals("out/pup_lines.json", PupLines.pathFor("ko"))
        assertEquals("out/pup_lines_ja.json", PupLines.pathFor("ja"))
        assertEquals("out/pup_lines_zh.json", PupLines.pathFor("zh"))
        assertEquals("out/pup_lines_en.json", PupLines.pathFor("fr"))
        assertEquals("out/pup_lines_en.json", PupLines.pathFor(null))
    }

    @Test fun sharedSpotsAreNotPicked() {
        assertFalse("floor_l" in PupDecoCatalog.pickSpots(1))
        assertFalse("back" in PupDecoCatalog.pickSpots(3))
        assertTrue(PupDecoCatalog.pickSpots(2).isNotEmpty())
    }
}
