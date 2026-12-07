package com.stepup.android.ui.screens.pup

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/*
 * 스댕이 키우기의 입구(2026-12-07 iOS 1.23 합치기) — 키우기 방 · 처음 시작 · 앨범 · 친구 방 · 알림 줄.
 * 화면 몸(움직이는 그림 Lottie · 소리 · 진동)은 안드로이드 전용이라 sharedUi/androidMain 에 있다.
 * iOS 는 스댕이가 아직 닫혀 있어(PupFeature.OPEN = false — 스토어 판은 "준비 중" 팝업) 같은 자리를 "준비 중"으로 채운다.
 */

/** 스댕이 화면에서 나갈 곳 — 앱 셸(MainScaffold)이 채운다 */
data class PupNav(
    val back: () -> Unit,
    val intro: () -> Unit,
    val introDone: () -> Unit,
    val album: () -> Unit,
    val run: () -> Unit,
    val together: () -> Unit,
    val homeSteps: () -> Unit,
    val shoes: () -> Unit,
)

const val PUP_FRIENDS_ROUTE = "pup/friends"

@Composable expect fun PupHost(nav: PupNav)

/** 처음 시작 길(Routes.PUP_INTRO) — 키우기 방에서 새 시즌으로 올 때 */
@Composable expect fun PupIntroFlow(nav: PupNav)

@Composable expect fun PupAlbumMoreScreen(onBack: () -> Unit, onFriends: () -> Unit)

@Composable expect fun PupFriendsScreen(onBack: () -> Unit)

/** 설정 › 알림의 「스댕이 키우기 알림」 줄(P-29) — 스댕이 화면이 열린 사람에게만 */
@Composable expect fun PupNotifySettingRow(modifier: Modifier = Modifier, enabled: Boolean = true)
