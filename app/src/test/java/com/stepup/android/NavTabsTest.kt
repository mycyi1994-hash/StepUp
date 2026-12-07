package com.stepup.android

import com.stepup.android.ui.Routes
import com.stepup.android.ui.Screen
import com.stepup.android.ui.parentTabOf
import com.stepup.android.ui.screens.feed.isDemo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 리뉴얼에서 깨지면 안 되는 약속들.
 *
 *   * 하위 화면은 자기 부모 탭에 불을 켠다.
 */
class NavTabsTest {

    // ── 탭 ──────────────────────────────────────────────────────

    @Test
    fun `소식과 챌린지와 러닝 화면은 러닝 탭 밑이다`() {
        assertEquals(Screen.Run, parentTabOf(Screen.Run.route))
        assertEquals(Screen.Run, parentTabOf(Routes.NEWS))
        assertEquals(Screen.Run, parentTabOf(Routes.EVENTS))
        assertEquals(Screen.Run, parentTabOf(Routes.RUN))
        assertEquals(Screen.Run, parentTabOf(Routes.RUN_ROUTE))
        // "runner-market" 도 "run" 으로 시작하지만 꾸미기 밑이다
        assertEquals(Screen.Customize, parentTabOf(Routes.RUNNER_MARKET))
    }

    @Test
    fun `러너 마켓과 신발 화면은 꾸미기 탭 밑이다`() {
        assertEquals(Screen.Customize, parentTabOf(Screen.Customize.route))
        assertEquals(Screen.Customize, parentTabOf(Routes.RUNNER_MARKET))
        assertEquals(Screen.Customize, parentTabOf(Routes.ITEMS))
        assertEquals(Screen.Customize, parentTabOf(Routes.SNEAKER))
        assertEquals(Screen.Customize, parentTabOf(Routes.SNEAKER_DEX))
        assertEquals(Screen.Customize, parentTabOf(Routes.MARKET_MODEL))
    }

    @Test
    fun `크루와 글은 커뮤니티 탭 밑이다`() {
        assertEquals(Screen.Community, parentTabOf(Routes.CREW_BOARD))
        assertEquals(Screen.Community, parentTabOf(Routes.POST_COMPOSE))
        assertEquals(Screen.Run, parentTabOf(Routes.RANKING))
        assertEquals(Screen.Community, parentTabOf(Routes.MAP))
    }

    @Test
    fun `지갑과 설정은 내 정보 탭 밑이다`() {
        assertEquals(Screen.Profile, parentTabOf(Routes.WALLET))
        assertEquals(Screen.Profile, parentTabOf(Routes.SETTINGS_THEME))
        assertEquals(Screen.Profile, parentTabOf(Routes.NOTIFICATIONS))
        assertEquals(Screen.Profile, parentTabOf(Routes.ANALYTICS))
        assertEquals(Screen.Profile, parentTabOf(Routes.HISTORY_MAP))
    }

    @Test
    fun `내 러닝 기록은 내 정보 탭 밑이고 상세 · 경로는 하단 탭 없이`() {
        listOf(Routes.RECORDS, Routes.recordStats(kotlinx.datetime.YearMonth(2026, 9)), Routes.runRecord(7), Routes.runRecordMap(7))
            .forEach { assertEquals(it, Screen.Profile, parentTabOf(it)) }
        assertTrue(com.stepup.android.ui.AppChromePolicy.destination(Routes.recordStats(kotlinx.datetime.YearMonth(2026, 9)))!!.showBottomBar)
        assertFalse(com.stepup.android.ui.AppChromePolicy.destination(Routes.runRecord(7))!!.showBottomBar)
        assertFalse(com.stepup.android.ui.AppChromePolicy.destination(Routes.runRecordMap(7))!!.showBottomBar)
    }

    @Test
    fun `러닝 탭 · 시작 흐름 · 대기실에서만 위치를 미리 잡는다`() {
        val policy = com.stepup.android.ui.AppChromePolicy
        // 앱의 첫 화면(러닝 탭) · 시작 메뉴 · 3-2-1 과 러닝 중 · 크루 · 번개 대기실
        listOf(Screen.Run.route, Routes.RUN_MENU, Routes.RUN_ROUTE, Routes.RUN_NOW, Routes.lobby("c1"), Routes.flashLobby(7))
            .forEach { assertTrue(it, policy.warmsLocation(it)) }
        // 다른 탭과 그 아래 · 길을 모를 때는 GPS 를 켜 두지 않는다
        listOf(Screen.Customize.route, Routes.MYSTERY_BOX, Screen.Community.route, Screen.Profile.route, Routes.SETTINGS, null)
            .forEach { assertFalse("$it", policy.warmsLocation(it)) }
    }

    // ── 데모 ────────────────────────────────────────────────────

    @Test
    fun `데모 행은 id 로 가려진다`() {
        assertTrue(isDemo("demo-e1"))
        assertFalse(isDemo("7f3a"))
    }
}
