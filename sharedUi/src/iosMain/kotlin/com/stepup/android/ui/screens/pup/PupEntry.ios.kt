package com.stepup.android.ui.screens.pup

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier

/*
 * iOS — 스댕이 키우기는 아직 닫혀 있다(PupFeature.OPEN = false). 입구로 들어오면 러닝 홈 배너와 같은 "준비 중" 팝업을 띄우고,
 * 닫으면 돌아간다. 움직이는 그림 · 소리(안드로이드 Lottie)는 iOS 판을 열 때 따로 만든다.
 */

@Composable
private fun PupSoonThenBack(back: () -> Unit) = PupSoonDialog(onDismiss = back)

@Composable actual fun PupHost(nav: PupNav) = PupSoonThenBack(nav.back)

@Composable actual fun PupIntroFlow(nav: PupNav) = PupSoonThenBack(nav.back)

@Composable actual fun PupAlbumMoreScreen(onBack: () -> Unit, onFriends: () -> Unit) = PupSoonThenBack(onBack)

@Composable actual fun PupFriendsScreen(onBack: () -> Unit) = PupSoonThenBack(onBack)

/** 스댕이 화면이 닫혀 있으니 알림 줄도 두지 않는다 */
@Composable actual fun PupNotifySettingRow(modifier: Modifier, enabled: Boolean) {
    LaunchedEffect(Unit) {}
}
