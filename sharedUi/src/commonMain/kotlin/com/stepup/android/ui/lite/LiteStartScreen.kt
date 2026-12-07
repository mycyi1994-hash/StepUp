package com.stepup.android.ui.lite

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.ui.components.Wordmark
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.login.LoginPhase
import com.stepup.android.ui.theme.BrandLogoRole

/**
 * 라이트 시작(시안 01) — 가운데 로고 · 스댕이 동그라미, 아래 "Google로 시작하기"와 작은 "PRO 계정으로 들어가기 ›".
 * 로그인은 PRO 로그인 화면(LoginScreen)과 같은 길이다 — 이 화면은 그림만 다르다(접속 코드 문도 같다).
 * [noticeTitle] · [noticeBody] 는 로그인 결과 안내(연결 · 실패 · 계정 없음 · 다시 로그인) — 없으면 비운다.
 */
@Composable
fun LiteStartContent(
    phase: LoginPhase,
    noticeTitle: String?,
    noticeBody: String?,
    onSignIn: () -> Unit,
    onPro: () -> Unit,
    below: @Composable () -> Unit = {},
) {
    val c = Lite.colors
    BoxWithConstraints(Modifier.fillMaxSize().background(c.bg).testTag("lite-start")) {
        val pup = if (maxHeight < 640.dp) 180.dp else 240.dp
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight)
                .windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.weight(1f).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                Wordmark(BrandLogoRole.Header)
                Spacer(Modifier.height(34.dp))
                // 스댕이 둘레 12 의 옅은 파란 고리(시안 box-shadow 0 0 0 12px #E8EFFF)
                Box(Modifier.size(pup + 24.dp).clip(CircleShape).background(c.blueSoft), contentAlignment = Alignment.Center) {
                    LitePup(Modifier.size(pup))
                }
            }
            if (phase == LoginPhase.Verifying || noticeTitle != null) {
                Column(
                    Modifier.fillMaxWidth().padding(bottom = 14.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
                        .testTag("lite-start-notice"),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    if (phase == LoginPhase.Verifying) {
                        Text(stringResource(Res.string.onb_login_verifying), style = liteText(15.sp, c.label, FontWeight.SemiBold), textAlign = TextAlign.Center)
                    } else {
                        Text(noticeTitle.orEmpty(), style = liteText(17.sp, c.text, FontWeight.Bold), textAlign = TextAlign.Center)
                        if (noticeBody != null) Text(noticeBody, style = liteText(14.sp, c.label, FontWeight.SemiBold, 1.45f), textAlign = TextAlign.Center)
                    }
                }
            }
            GoogleStartButton(phase, onSignIn)
            below()
            Row(
                Modifier.padding(top = 10.dp, bottom = 16.dp).heightIn(min = 48.dp).clip(CircleShape)
                    .feedbackClickable(role = Role.Button, onClick = onPro).padding(horizontal = 12.dp).testTag("lite-start-pro"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(Res.string.lsh_start_pro), style = liteText(14.sp, c.label, FontWeight.SemiBold))
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = c.label, modifier = Modifier.size(18.dp))
            }
        }
    }
}

/**
 * Google 버튼(시안 — 흰 알약 · 옅은 테 · 공식 G · 굵은 글). 계정 선택 창이 떠 있는 동안은 누를 수 없고, 서버가 확인하는 동안은 도는 표시.
 * G 그림은 공식 그림 그대로(google_g).
 */
@Composable
private fun GoogleStartButton(phase: LoginPhase, onClick: () -> Unit) {
    val verifying = phase == LoginPhase.Verifying
    val shape = CircleShape
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(shape).background(Color.White, shape)
            .border(1.dp, Color(0xFFD3D6DE), shape)
            .feedbackClickable(enabled = phase == LoginPhase.Idle, role = Role.Button, onClick = onClick)
            .padding(horizontal = 18.dp).testTag("lite-start-google"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (verifying) {
            CircularProgressIndicator(Modifier.size(20.dp), color = Color(0xFF2453E6), strokeWidth = 2.5.dp)
        } else {
            Image(painterResource(Res.drawable.google_g), contentDescription = null, modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.width(10.dp))
        Text(
            stringResource(if (verifying) Res.string.login_google_progress else Res.string.lsh_start_google),
            style = liteText(17.sp, Color(0xFF0E1424), FontWeight.Bold),
        )
    }
}
