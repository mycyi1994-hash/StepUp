package com.stepup.android.ui.screens.walk

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.RunBackButton
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.label
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.screens.items.LevelText
import com.stepup.android.ui.screens.items.StatValueText
import com.stepup.android.ui.screens.items.TierChip
import com.stepup.android.ui.screens.items.V3Bar
import com.stepup.android.ui.screens.items.V3StatKind
import com.stepup.android.ui.screens.items.rememberShoeRules
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.screens.items.shoeStatsV3
import com.stepup.android.ui.screens.items.tierWash
import com.stepup.android.ui.screens.items.v3Card
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * 신발 바꾸기 3판(2026-12-01 — docs/redesign/shoes-2026-12-01 의 12-shoe-pick). 출발 전 신발 확인 시트 안에서 연다.
 * 2열 카드(그림 · 이름 · 등급 · Lv · 내구도 막대 · 남은 분), 신고 있는 신발은 "신는 중". 신발을 1초 꾹 누르면 그림 위 고리가 차고
 * 다 차면 진동과 함께 그 신발을 신는다(착용은 예전 그대로 — onPick → 신발 탭과 같은 착용, 서버가 바뀐 것을 확인한 뒤 점검으로).
 * 짧게 누르면 아무것도 바뀌지 않고 안내 줄이 한 번 흔들린다. 화면 읽기는 길게 누름 동작으로 고른다.
 */

/** 신발을 고르는 데 누르고 있어야 하는 시간(ms) — 2026-10-26 사용자 "1초 꾹" */
private const val HOLD_MS = 1_000

/** 누르기 시작한 진동을 이만큼 뒤에 — 그 전에 넘기기로 바뀌면 울리지 않는다 */
private const val PRESS_HAPTIC_MS = 120L

@Composable
internal fun ShoePickV3(
    shoes: List<Sneaker>,
    current: Long?,
    wearing: Boolean,
    failed: Boolean,
    onPick: (Long) -> Unit,
    onBack: () -> Unit,
) {
    val c = StepUpUi.colors
    var nudge by remember { mutableIntStateOf(0) }
    val shake = remember { Animatable(0f) }
    LaunchedEffect(nudge) {
        if (nudge > 0) for (x in listOf(6f, -5f, 3f, 0f)) shake.animateTo(x, tween(55))
    }
    Row(Modifier.fillMaxWidth().padding(end = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        RunBackButton(onBack, tag = "run-shoe-pick-back", tint = c.label)
        Spacer(Modifier.width(4.dp))
        Text(
            stringResource(Res.string.sv3a_pick_title), color = c.label, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold,
            modifier = Modifier.semantics { heading() }.testTag("run-shoe-pick-title"),
        )
    }
    Text(
        stringResource(if (failed) Res.string.run_shoe_pick_failed else Res.string.sv3a_pick_hint),
        color = if (failed) c.live else c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.Medium,
        modifier = Modifier.fillMaxWidth().padding(start = 4.dp, top = 4.dp, bottom = 12.dp)
            .graphicsLayer { translationX = shake.value * density }
            .semantics { liveRegion = LiveRegionMode.Polite }.testTag("run-shoe-pick-hint"),
    )
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        shoes.chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                pair.forEach { shoe ->
                    PickCard(
                        shoe, worn = shoe.id == current, enabled = !wearing, modifier = Modifier.weight(1f),
                        onPick = { onPick(shoe.id) }, onTap = { nudge++ },
                    )
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

/** 카드 하나 — 1초 꾹 누르면 그림 위 고리가 차고 그 신발을 신는다 */
@Composable
private fun PickCard(shoe: Sneaker, worn: Boolean, enabled: Boolean, modifier: Modifier, onPick: () -> Unit, onTap: () -> Unit) {
    val c = StepUpUi.colors
    val view = LocalView.current
    val reduced = LocalMotion.current.reduced
    val progress = remember { Animatable(0f) }
    val pick by rememberUpdatedState(onPick)
    val tap by rememberUpdatedState(onTap)
    val scope = rememberCoroutineScope()
    val rules = rememberShoeRules()
    val durability = shoeStatsV3(shoe, rules).firstOrNull { it.kind == V3StatKind.DURABILITY }
    val name = shoe.shoeName()
    val holdLabel = stringResource(Res.string.sv3a_pick_hint)
    val wearingText = stringResource(Res.string.run_shoe_pick_wearing)
    val tierName = shoe.tier.label()
    val ring = c.primary
    LaunchedEffect(enabled) { if (!enabled) progress.snapTo(0f) }
    val shape = RoundedCornerShape(24.dp)
    val holding = progress.value > 0f
    Column(
        modifier
            .graphicsLayer {
                val k = if (reduced) 1f else 1f - 0.03f * progress.value
                scaleX = k
                scaleY = k
            }
            .v3Card(shape)
            .then(if (holding) Modifier.border(2.dp, ring, shape) else Modifier)
            .semantics(mergeDescendants = true) {
                role = Role.Button
                selected = worn
                contentDescription = joinShown(name, tierName, "Lv.${shoe.level}")
                if (worn) stateDescription = wearingText
                onClick(label = holdLabel) { tap(); true }
                if (enabled) onLongClick(label = name) { pick(); true }
            }
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                detectTapGestures(onPress = {
                    var done = false
                    val job = scope.launch {
                        // 누른 순간이 아니라 잠깐 뒤에 — 목록을 넘기려고 짚은 손가락마다 진동하지 않게(넘기기 시작하면 이 일은 취소된다)
                        launch {
                            delay(PRESS_HAPTIC_MS)
                            view.performHapticFeedback(android.view.HapticFeedbackConstants.VIRTUAL_KEY)
                        }
                        progress.animateTo(1f, tween(HOLD_MS, easing = LinearEasing))
                        done = true
                        view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
                        pick()
                    }
                    // 손을 뗐을 때만 true — 넘기기 · 다른 손가락으로 취소되면 false(그때는 "꾹 누르세요" 안내를 흔들지 않는다)
                    val released = tryAwaitRelease()
                    if (!done) {
                        job.cancel()
                        scope.launch { progress.animateTo(0f, tween(180)) }
                        if (released) tap()
                    } else {
                        scope.launch { progress.animateTo(0f, tween(250)) }
                    }
                })
            }
            .padding(12.dp)
            .testTag("run-shoe-pick-${shoe.id}"),
    ) {
        Box(
            Modifier.fillMaxWidth().aspectRatio(1.62f).clip(RoundedCornerShape(18.dp)).background(tierWash(shoe.tier))
                .drawWithContent {
                    drawContent()
                    val p = progress.value
                    if (p > 0f) {
                        // 가운데 고리 — 누르는 동안 시계 방향으로 찬다
                        val r = size.minDimension * .28f
                        val stroke = 6.dp.toPx()
                        val tl = Offset(center.x - r, center.y - r)
                        drawCircle(Color.White.copy(alpha = .55f), radius = r + stroke, center = center)
                        drawArc(ring.copy(alpha = .18f), -90f, 360f, false, topLeft = tl, size = Size(r * 2, r * 2), style = Stroke(stroke))
                        drawArc(ring, -90f, 360f * p, false, topLeft = tl, size = Size(r * 2, r * 2), style = Stroke(stroke, cap = StrokeCap.Round))
                    }
                },
        ) {
            ShoeArtThumbnail(shoe, Modifier.fillMaxSize().padding(8.dp), failedTint = c.tertiaryLabel)
            if (worn) {
                Text(
                    wearingText, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                    modifier = Modifier.align(Alignment.TopEnd).padding(8.dp).clip(RoundedCornerShape(50)).background(c.primary)
                        .padding(horizontal = 10.dp, vertical = 4.dp).testTag("run-shoe-pick-wearing"),
                )
            }
        }
        Spacer(Modifier.height(12.dp))
        Text(name, color = c.label, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 4.dp))
        Spacer(Modifier.height(6.dp))
        Row(Modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            TierChip(shoe.tier, small = true)
            Spacer(Modifier.width(8.dp))
            LevelText(shoe.level, c.secondaryLabel, 15.sp)
        }
        if (durability != null) {
            Spacer(Modifier.height(12.dp))
            Row(Modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { V3Bar(durability.fraction, durability.color, height = 6.dp) }
                Spacer(Modifier.width(10.dp))
                StatValueText(durability.value, 15.sp, if (durability.hot) c.live else c.secondaryLabel)
            }
        }
    }
}
