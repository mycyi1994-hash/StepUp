package com.stepup.android.ui.lite.run

import androidx.compose.runtime.Composable
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.composable
import androidx.navigation.navArgument

/**
 * 라이트 러닝의 길(2026-12-01 라이트 1차) — 앱 A 의 라이트 뿌리(LiteRoot)가 이 묶음을 제 길 그래프에 얹고([liteRunGraph]),
 * 메인에서 [START](러닝 시작) · [FLASH](번개러닝 카드)로 들어온다. 끝(확인)은 들어온 곳으로 돌아간다.
 *
 * 라이트 러닝이 달리는 중에 앱을 다시 열면 [START] 로 오면 된다 — 달리는 중 화면으로 바로 넘긴다.
 */
object LiteRunRoutes {
    /** 혼자 러닝 출발 — 권한 · 위치 확인 → 3 · 2 · 1(누른 순간 기록) → 달리는 중 → 끝 */
    const val START = "lite/run/start"

    /** 라이트 번개러닝 — 열린 방 목록 · 열기 → 대기실 → 달리는 중 → 끝 */
    const val FLASH = "lite/flash"

    /** 달리는 중 · 끝(혼자 · 번개 같은 화면) */
    internal const val LIVE = "lite/run/live"

    internal const val FLASH_LOBBY = "lite/flash/lobby/{postId}"

    internal fun flashLobby(postId: Long) = "lite/flash/lobby/$postId"
}

fun NavGraphBuilder.liteRunGraph(nav: NavHostController) {
    composable(LiteRunRoutes.START) {
        LiteRunStartScreen(
            onRunning = {
                nav.navigate(LiteRunRoutes.LIVE) {
                    launchSingleTop = true
                    popUpTo(LiteRunRoutes.START) { inclusive = true }
                }
            },
            onCancel = { nav.popBackStack() },
        )
    }
    composable(LiteRunRoutes.LIVE) {
        LiteRunScreen(onDone = { nav.popBackStack() })
    }
    composable(LiteRunRoutes.FLASH) {
        LiteFlashListScreen(
            onBack = { nav.popBackStack() },
            onOpenLobby = { postId -> nav.navigate(LiteRunRoutes.flashLobby(postId)) { launchSingleTop = true } },
        )
    }
    composable(
        LiteRunRoutes.FLASH_LOBBY,
        arguments = listOf(navArgument("postId") { type = NavType.LongType }),
    ) { entry ->
        LiteFlashLobbyScreen(
            postId = entry.savedStateHandle.get<Long>("postId") ?: 0L,
            onBack = { nav.popBackStack() },
            onRunStarted = {
                // 목록 · 대기실은 걷는다 — 끝(확인)에서 들어온 곳(메인)으로 바로 돌아가고, 뒤로 가기가 지난 대기실을 다시 열지 않게
                nav.navigate(LiteRunRoutes.LIVE) {
                    launchSingleTop = true
                    popUpTo(LiteRunRoutes.FLASH) { inclusive = true }
                }
            },
        )
    }
}

/** 라이트 메인의 "번개러닝 · 지금 N명이 모여 있어요" 카드(시안 02) — 눌러 [LiteRunRoutes.FLASH] 로 */
@Composable
fun LiteFlashCard(onOpen: () -> Unit) {
    LiteFlashCardHost(onOpen)
}
