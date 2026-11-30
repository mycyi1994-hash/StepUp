package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.stepup.ui.res.*
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpColors
import com.stepup.android.ui.components.StopBrush

/*
 * 러닝 홈의 스댕이 키우기 배너 · "준비 중" 팝업(2026-11-29 사용자 "스댕이 키우기 누르면 팝업창 뜨면서 준비중 · 문구도 귀엽게").
 * 그림은 사용자가 준 자료(drawable-nodpi `pup_banner_day` · `pup_banner_night` · `pup_soon_cushion`) — 앱 테마는 앱 설정이라
 * drawable-night 를 쓰지 않고 StepUpColors.dark 로 고른다. 스댕이 출석(서버 0129)은 그대로 두고, 입구는 열 때까지 이 팝업만 띄운다.
 */

private val BannerBlue = Color(0xFF2E62D9)
private val BannerNight = Color(0xFF3A3F8F)

/** 스댕이 키우기 배너 — 왼쪽 글(제목 ›, 두 줄), 오른쪽은 그림 속 스댕이. 누르면 [onClick](준비 중 팝업) */
@Composable
fun PupBanner(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val dark = StepUpColors.dark
    val shape = RoundedCornerShape(22.dp)
    val label = stringResource(Res.string.pup_banner_cd)
    Box(
        modifier.fillMaxWidth().aspectRatio(3.1f)
            .shadow(if (dark) 0.dp else 10.dp, shape, ambientColor = BannerBlue.copy(alpha = .35f), spotColor = BannerBlue.copy(alpha = .35f))
            .clip(shape)
            .background(if (dark) BannerNight else BannerBlue)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = label }
            .testTag("pup-banner"),
    ) {
        Image(
            painterResource(if (dark) Res.drawable.pup_banner_night else Res.drawable.pup_banner_day), null,
            Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alignment = Alignment.CenterEnd,
        )
        Column(
            Modifier.fillMaxHeight().fillMaxWidth(.62f).padding(start = 20.dp, end = 4.dp),
            verticalArrangement = Arrangement.Center,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(Res.string.pup_title), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                    maxLines = 1, softWrap = false,
                )
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = Color.White, modifier = Modifier.size(24.dp))
            }
            Spacer(Modifier.height(4.dp))
            Text(
                stringResource(Res.string.pup_banner_body), color = Color.White.copy(alpha = .86f), fontSize = 13.sp,
                lineHeight = 18.sp, fontWeight = FontWeight.Medium, maxLines = 2,
            )
        }
    }
}

/** "준비 중" 팝업 — 방석 위 스댕이 그림 · 준비 중 칩 · 제목 · 글 · 주 버튼 하나(기다릴게요!) */
@Composable
fun PupSoonDialog(onDismiss: () -> Unit) {
    // 잠금 화면 덮개가 덮고 있으면 창을 띄우지 않는다(LockCover)
    if (LockCover.hidesWindows()) return
    val dark = StepUpColors.dark
    val card = if (dark) Color(0xFF172236) else Color.White
    val text = if (dark) Color.White else Color(0xFF111A2E)
    val sub = if (dark) Color(0xFFB7C1D6) else Color(0xFF5A6478)
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(
            Modifier.padding(horizontal = 28.dp).widthIn(max = 380.dp).fillMaxWidth()
                .clip(RoundedCornerShape(28.dp)).background(card).testTag("pup-soon"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().aspectRatio(2.2f)) {
                Image(
                    painterResource(Res.drawable.pup_soon_cushion), null, Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop, alignment = Alignment.CenterEnd,
                )
                // 그림 아래를 카드 색으로 녹인다
                Box(
                    Modifier.fillMaxWidth().height(36.dp).align(Alignment.BottomCenter)
                        .background(StopBrush.verticalGradient(listOf(Color.Transparent, card))),
                )
            }
            Column(
                Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 6.dp, bottom = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    stringResource(Res.string.pup_soon_chip), color = Color(0xFF2E62D9), fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(Color(0xFF2E62D9).copy(alpha = if (dark) .22f else .1f))
                        .padding(horizontal = 12.dp, vertical = 5.dp).testTag("pup-soon-chip"),
                )
                Spacer(Modifier.height(12.dp))
                Text(
                    stringResource(Res.string.pup_soon_title), color = text, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold,
                    textAlign = TextAlign.Center, modifier = Modifier.testTag("pup-soon-title"),
                )
                Spacer(Modifier.height(10.dp))
                Text(
                    stringResource(Res.string.pup_soon_body), color = sub, fontSize = 15.sp, lineHeight = 22.sp,
                    textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(22.dp))
                PrimaryButton(
                    stringResource(Res.string.pup_soon_ok), onDismiss, arrow = false,
                    modifier = Modifier.fillMaxWidth().testTag("pup-soon-ok"),
                )
            }
        }
    }
}
