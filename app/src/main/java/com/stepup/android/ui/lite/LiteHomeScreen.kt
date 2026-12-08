package com.stepup.android.ui.lite

import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.ui.components.Wordmark
import com.stepup.android.ui.lite.run.LiteFlashCard
import com.stepup.android.ui.theme.BrandLogoRole

/**
 * 라이트 메인(시안 02) — 로고 · 포인트 칩, 가운데 오늘 걸음 고리 안 스댕이 · "오늘 걸음 N / 목표", 러닝 시작(주 버튼 하나) ·
 * 번개러닝 카드(앱 B) · 남은 자리를 채우는 광고 칸.
 * 걸음은 PRO 와 같은 기기 걸음(StepRepository), 목표는 라이트 목표(이 폰에만 — UserPrefs.liteDailyGoal, 프로 서버 목표와 따로),
 * 포인트는 서버(lite_me) — 못 읽었으면 칩을 두지 않는다.
 */
@Composable
fun LiteHomeScreen(onStart: () -> Unit, onFlash: () -> Unit) {
    val me by rememberLiteMe()
    val steps by remember { ServiceLocator.stepRepository.todaySteps }.collectAsStateWithLifecycle()
    val goal by remember { ServiceLocator.userPrefs.liteDailyGoal }.collectAsStateWithLifecycle(initialValue = null)
    val economy = me?.economy
    val claim = rememberLiteClaim()
    LiteHomeContent(
        points = me?.points, steps = steps, goal = goal, onStart = onStart, flashCard = { LiteFlashCard(onFlash) },
        stamina = economy?.let { e ->
            { LiteStaminaCard(e, working = claim.working != null, onRecover = { claim.claim(com.stepup.android.domain.lite.LiteAdKind.RECOVER) }) }
        },
    )
}

/** 메인 — 상태 없는 그림(화면 캡처 검사가 바로 그린다). [points] 를 모르면 칩을 두지 않는다 */
@Composable
fun LiteHomeContent(
    points: Long?,
    steps: Int?,
    goal: Int?,
    onStart: () -> Unit,
    flashCard: @Composable () -> Unit,
    ads: Boolean = liteAdsShown(),
    /** 경제 2판의 오늘 체력 카드 — 1판 서버면 null(예전 그대로) */
    stamina: (@Composable () -> Unit)? = null,
) {
    val c = Lite.colors
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars).testTag("lite-home")) {
        // 고리 크기 — 시안 248, 낮은 화면 · 큰 글씨에서는 머리 · 버튼 · 카드 · 광고 띠(· 체력 카드) 자리를 먼저 남긴다
        val ring = min(248.dp, (maxHeight - 400.dp - (if (stamina != null) 132.dp else 0.dp))).coerceAtLeast(132.dp)
        LiteFillColumn {
            Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).padding(start = 4.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Wordmark(BrandLogoRole.Header, Modifier.weight(1f))
                if (points != null) {
                    val cd = stringResource(R.string.lsh_points_cd, LiteFormat.count(points))
                    LitePointChip(points, Modifier.semantics(mergeDescendants = true) { contentDescription = cd }.testTag("lite-home-points"))
                }
            }
            Box(
                (if (ads) Modifier.padding(vertical = 18.dp) else Modifier.weight(1f)).fillMaxWidth(),
                contentAlignment = Alignment.Center,
            ) {
                StepsRing(steps, goal, ring)
            }
            if (stamina != null) {
                stamina()
                Spacer(Modifier.height(10.dp))
            }
            LitePrimaryButton(
                stringResource(R.string.lsh_run_start), onStart, Modifier.testTag("lite-run-start"),
                height = 64.dp, fontSize = 19.sp,
            )
            Spacer(Modifier.height(10.dp))
            flashCard()
            if (ads) {
                Spacer(Modifier.height(10.dp))
                LiteAdSlot(Modifier.weight(1f))
            }
            Spacer(Modifier.height(10.dp))
        }
    }
}

/** 오늘 걸음 고리 — 바깥 고리(목표에 닿은 만큼) 안에 스댕이, 아래 "오늘 걸음" · 큰 숫자 / 목표 */
@Composable
private fun StepsRing(steps: Int?, goal: Int?, size: Dp) {
    val c = Lite.colors
    val progress = if (steps != null && goal != null && goal > 0) (steps.toFloat() / goal).coerceIn(0f, 1f) else 0f
    val stepsText = steps?.let { LiteFormat.count(it.toLong()) } ?: "—"
    val label = stringResource(R.string.lsh_today_steps)
    Column(
        Modifier.semantics(mergeDescendants = true) {
            contentDescription = label + " " + stepsText + (goal?.let { " / " + LiteFormat.count(it.toLong()) } ?: "")
        }.testTag("lite-home-steps"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            val track = c.ringTrack
            val arc = c.blue
            Canvas(Modifier.fillMaxSize()) {
                val stroke = this.size.width * 16f / 248f
                val inset = stroke / 2 + this.size.width * 8f / 248f
                val box = Size(this.size.width - inset * 2, this.size.height - inset * 2)
                drawArc(track, 0f, 360f, false, Offset(inset, inset), box, style = Stroke(stroke))
                if (progress > 0f) {
                    drawArc(arc, -90f, 360f * progress, false, Offset(inset, inset), box, style = Stroke(stroke, cap = StrokeCap.Round))
                }
            }
            LitePup(Modifier.size(size * 192f / 248f))
        }
        Spacer(Modifier.height(12.dp))
        Text(label, style = liteText(13.sp, c.label, FontWeight.SemiBold))
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.Center) {
            Text(stepsText, style = liteNum(36.sp, c.text), modifier = Modifier.alignByBaseline())
            if (goal != null) {
                Text(" / " + LiteFormat.count(goal.toLong()), style = liteNum(19.sp, c.muted), modifier = Modifier.alignByBaseline())
            }
        }
    }
}
