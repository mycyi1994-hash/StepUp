package com.stepup.android.ui.screens.review

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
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
 * 리뷰 요청 팝업 — 우리 디자인 · 가운데(2026-11-29 사용자 "우리 팝업으로"). 별을 든 스댕이 · 잠깐만요 칩 · 글 · "별점 남기러 가기"(Play 스토어 리뷰 화면) ·
 * "다음에 할게요". 노란 별은 꾸밈 그림이다(누르는 곳이 아니다 · 점수를 달라고 하지 않는다). 언제 띄우는지는 domain/ReviewPrompt.
 */

enum class ReviewPlace { RESULT, HOME }

private val StarGold = Color(0xFFFFC83D)

@Composable
fun ReviewPromptDialog(place: ReviewPlace, onDismiss: () -> Unit) {
    if (LockCover.hidesWindows()) return
    val context = LocalContext.current
    val dark = StepUpColors.dark
    val card = if (dark) Color(0xFF172236) else Color.White
    val text = if (dark) Color.White else Color(0xFF111A2E)
    val sub = if (dark) Color(0xFFB7C1D6) else Color(0xFF5A6478)
    val accent = if (dark) Color(0xFF8FB0FF) else Color(0xFF2E62D9)
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(
            Modifier.padding(horizontal = 28.dp).widthIn(max = 380.dp).fillMaxWidth()
                .clip(RoundedCornerShape(28.dp)).background(card).testTag("review-prompt"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().aspectRatio(2.5f)) {
                Image(
                    painterResource(if (dark) Res.drawable.pup_banner_night else Res.drawable.pup_banner_day), null,
                    Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alignment = Alignment.CenterEnd,
                )
                Box(Modifier.fillMaxWidth().height(34.dp).align(Alignment.BottomCenter)
                    .background(StopBrush.verticalGradient(listOf(Color.Transparent, card))))
            }
            Column(
                Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 18.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    stringResource(Res.string.review_chip), color = accent, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(accent.copy(alpha = if (dark) .2f else .1f))
                        .padding(horizontal = 12.dp, vertical = 5.dp),
                )
                // 꾸밈 별(읽지 않는다)
                Text("★★★★★", color = StarGold, fontSize = 24.sp, letterSpacing = 4.sp,
                    modifier = Modifier.padding(top = 10.dp).clearAndSetSemantics { })
                Text(
                    stringResource(if (place == ReviewPlace.RESULT) Res.string.review_title_run else Res.string.review_title_home),
                    color = text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center,
                    modifier = Modifier.padding(top = 6.dp).testTag("review-title"),
                )
                Spacer(Modifier.height(8.dp))
                Text(
                    stringResource(if (place == ReviewPlace.RESULT) Res.string.review_body_run else Res.string.review_body_home),
                    color = sub, fontSize = 14.5.sp, lineHeight = 22.sp, textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(20.dp))
                PrimaryButton(
                    stringResource(Res.string.review_go), {
                        openStoreReview(context)
                        onDismiss()
                    }, arrow = false, modifier = Modifier.fillMaxWidth().testTag("review-go"),
                )
                Text(
                    stringResource(Res.string.review_later), color = sub, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(top = 8.dp).clip(RoundedCornerShape(10.dp))
                        .feedbackClickable(role = Role.Button, onClick = onDismiss)
                        .padding(horizontal = 16.dp, vertical = 10.dp).testTag("review-later"),
                )
            }
        }
    }
}

/** Play 스토어의 이 앱 화면(리뷰 쓰는 곳) — Play 스토어 앱이 없으면 웹 */
fun openStoreReview(context: Context) {
    val pkg = context.packageName
    val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
        context.startActivity(market)
    } catch (_: ActivityNotFoundException) {
        runCatching {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}

/** 오늘(기기 날짜, epoch day) */
fun reviewToday(): Long = com.stepup.android.domain.todayIn().toEpochDays().toLong()
