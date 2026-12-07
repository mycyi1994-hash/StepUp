package com.stepup.android.ui.screens.walk

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableLongState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.stepup.ui.res.*
import com.stepup.android.domain.BagItem
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.label
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.customize.BarStat
import com.stepup.android.ui.screens.customize.statBars
import com.stepup.android.ui.screens.items.ComfortBarColor
import com.stepup.android.ui.screens.items.EfficiencyBarColor
import com.stepup.android.ui.screens.items.LuckBarColor
import com.stepup.android.ui.screens.items.durabilityPercent
import com.stepup.android.ui.screens.items.durabilityText
import com.stepup.android.ui.screens.items.durabilityWornOut
import com.stepup.android.ui.screens.items.itemArt
import com.stepup.android.ui.screens.items.itemName
import com.stepup.android.ui.screens.items.repairable
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.theme.StepUpFonts
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.sin

/*
 * 혼자 러닝 출발 전 확인 · 출발 확인 창(2026-12-01 — docs/redesign/together-2026-12-01 "2차로 정한 것", solo-02 · solo-03 ~ 06).
 *
 * 시트 안: 파란 무대(빛 · 고리 · 신발 — 신발은 앱 원본 그림) · 내구도 · 효율 · 착화감 칸 · 아이템 배번 칸 · "이 신발로 출발".
 * 무대 바탕은 은은하게 움직인다(빛줄기 · 고리 숨쉬기 · 신발 둥둥) — 모션 줄이기 · 앱이 뒤 · 위에 창이 있으면 멈춘다.
 * "이 신발로 출발"은 가운데 흰 창(출발할까요?)을 띄우고, 거기서 "출발"을 눌러야 기록을 켠다.
 * 값(내구도 · 효율 · 착화감 · 아이템 고르기 규칙)은 예전 시트 그대로다 — 모습만 바꿨다.
 */

private val StageLight = Color(0xFF5C8CFF)
private val StageMid = Color(0xFF2453E6)
private val StageDeep = Color(0xFF1A3BB0)
private val StageLip = Color(0xFF16318F)
private val DurabilityGreen = Color(0xFF16B27F)
private val DurabilityLow = Color(0xFFFF7A1A)
private val ConfirmEdge = Color(0xFF0E1424)
private val ConfirmEdgeDark = Color(0xFF3A4A6B)
private val PickedCheck = Color(0xFF17B07B)

/** 빛줄기 한 번의 길이 · 되풀이 간격, 고리 숨쉬기 · 신발 둥둥 한 바퀴(ms) */
private const val SWEEP_MS = 1_400L
private const val SWEEP_EVERY_MS = 4_600L
private const val BREATH_MS = 3_200L
private const val FLOAT_MS = 2_800L

/**
 * 무대의 시계(ms) — [running] 인 동안만 흐르고, 멈췄다 다시 흐르면 그 자리부터 잇는다(움직임이 튀지 않게).
 * 무한 애니메이션 프레임이라 화면 검사에서는 흐르지 않는다(처음 모습 그대로 찍힌다).
 */
@Composable
private fun rememberAmbientClock(running: Boolean): MutableLongState {
    val clock = remember { mutableLongStateOf(0L) }
    LaunchedEffect(running) {
        if (!running) return@LaunchedEffect
        var last = withInfiniteAnimationFrameNanos { it }
        while (true) {
            val now = withInfiniteAnimationFrameNanos { it }
            clock.longValue += ((now - last) / 1_000_000L).coerceIn(0L, 100L)
            last = now
        }
    }
    return clock
}

private fun wave(t: Long, period: Long): Float = sin(2.0 * PI * (t % period) / period).toFloat()

/**
 * 파란 무대 — 이름 · 등급 레벨 · "신발 바꾸기" · 신발 그림(크게) · 고리 · 바닥 그림자. 아래 가장자리는 짙은 파랑으로 살짝 솟아 보인다.
 * [onChange] 가 있으면 신발 바꾸기 알약과 신발 그림이 신발 고르기를 연다.
 */
@Composable
internal fun SoloShoeStage(shoe: Sneaker, animate: Boolean, onChange: (() -> Unit)?, modifier: Modifier = Modifier) {
    val clock = rememberAmbientClock(animate)
    val shape = RoundedCornerShape(24.dp)
    Box(modifier.fillMaxWidth().height(256.dp).clip(shape).background(StageLip).testTag("run-shoe-check-stage")) {
        Box(
            Modifier.fillMaxSize().padding(bottom = 5.dp).clip(shape)
                .drawBehind {
                    val w = size.width
                    val h = size.height
                    val t = clock.longValue
                    drawRect(
                        Brush.radialGradient(
                            0f to StageLight, 0.5f to StageMid, 1f to StageDeep,
                            center = Offset(w * 0.42f, h * 0.46f), radius = max(w, h) * 0.85f,
                        ),
                    )
                    // 빛줄기 — 4.6초마다 한 번 왼쪽 아래에서 오른쪽 위로 비스듬히 지나간다
                    val k = (t % SWEEP_EVERY_MS).toFloat() / SWEEP_MS
                    if (k in 0f..1f && t > 0L) {
                        val p = FreeRunStartMotion.ExitEnter.transform(k)
                        val x = -0.6f * w + 2.2f * w * p
                        val band = w * 0.32f
                        rotate(22f, pivot = center) {
                            drawRect(
                                Brush.horizontalGradient(
                                    0f to Color.Transparent, 0.5f to Color.White.copy(alpha = 0.18f), 1f to Color.Transparent,
                                    startX = x - band / 2f, endX = x + band / 2f,
                                ),
                                topLeft = Offset(-w, -h), size = Size(w * 3f, h * 3f),
                            )
                        }
                    }
                    // 신발 아래 고리 — 숨쉬듯 조금 커졌다 작아진다
                    val breath = wave(t, BREATH_MS)
                    val ringC = Offset(w / 2f, h * 0.80f)
                    val rx = w * 0.37f * (1f + 0.025f * breath)
                    val ry = h * 0.075f * (1f + 0.025f * breath)
                    drawOval(
                        Color.White.copy(alpha = 0.07f + 0.03f * breath),
                        topLeft = Offset(ringC.x - rx, ringC.y - ry), size = Size(rx * 2f, ry * 2f),
                    )
                    drawOval(
                        Color.White.copy(alpha = 0.42f + 0.12f * breath),
                        topLeft = Offset(ringC.x - rx, ringC.y - ry), size = Size(rx * 2f, ry * 2f),
                        style = Stroke(1.5.dp.toPx()),
                    )
                    // 바닥 그림자 — 신발이 떠오르면 조금 작아진다
                    val lift = (wave(t, FLOAT_MS) + 1f) / 2f
                    val sr = h * 0.05f
                    val sc = Offset(w / 2f, h * 0.80f)
                    scale((w * 0.28f * (1f - 0.08f * lift)) / sr, 1f, pivot = sc) {
                        drawCircle(
                            Brush.radialGradient(listOf(Color(0x66071A5C), Color.Transparent), center = sc, radius = sr),
                            radius = sr, center = sc,
                        )
                    }
                },
        ) {
            Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 16.dp, top = 16.dp), verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f).padding(top = 8.dp, end = 8.dp)) {
                    Text(
                        shoe.shoeName(), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, maxLines = 2,
                        overflow = TextOverflow.Ellipsis, lineHeight = 1.25.em, modifier = Modifier.testTag("run-shoe-check-name"),
                    )
                    Text(
                        stringResource(Res.string.run_free_check_grade_level, shoe.tier.label(), shoe.level),
                        color = Color.White.copy(alpha = 0.82f), fontSize = 13.sp, modifier = Modifier.testTag("run-shoe-check-grade"),
                    )
                }
                if (onChange != null) {
                    Text(
                        stringResource(Res.string.solo_change_shoe), color = StageMid, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        modifier = Modifier.heightIn(min = 36.dp).clip(RoundedCornerShape(18.dp)).background(Color.White)
                            .feedbackClickable(onClick = onChange).padding(horizontal = 16.dp, vertical = 8.dp)
                            .testTag("run-shoe-check-change"),
                    )
                }
            }
            ShoeArtThumbnail(
                shoe,
                Modifier.align(Alignment.BottomCenter).padding(bottom = 24.dp).fillMaxWidth(0.80f).height(150.dp)
                    .graphicsLayer { translationY = -3.dp.toPx() * wave(clock.longValue, FLOAT_MS) }
                    .then(if (onChange != null) Modifier.clip(RoundedCornerShape(16.dp)).feedbackClickable(onClick = onChange) else Modifier)
                    .testTag("run-shoe-check-card"),
                failedTint = Color.White.copy(alpha = 0.6f), sample = ShoeArtFull,
            )
        }
    }
}

/** 칸 안 한 줄 글자 — 넘치면 글자를 줄여 다 보이게 */
@Composable
private fun FitText(
    text: String,
    size: TextUnit,
    color: Color,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    min: TextUnit = 11.sp,
    align: TextAlign = TextAlign.Start,
) {
    BasicText(
        text,
        style = TextStyle(fontFamily = StepUpFonts.sans, fontSize = size, fontWeight = weight, color = color, textAlign = align,
            letterSpacing = (-0.02).em),
        maxLines = 1, softWrap = false,
        autoSize = TextAutoSize.StepBased(minFontSize = min, maxFontSize = size, stepSize = 0.5.sp),
        modifier = modifier,
    )
}

/** 능력치 칸 하나 — 이름 · 값 · 막대 */
@Composable
private fun StatCell(
    label: String,
    value: String,
    fraction: Float,
    bar: Color,
    modifier: Modifier = Modifier,
    valueColor: Color = StepUpUi.colors.label,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(16.dp)
    Column(modifier.clip(shape).background(c.card).border(1.dp, c.separator, shape).padding(horizontal = 12.dp, vertical = 12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, color = c.secondaryLabel, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
                modifier = Modifier.weight(1f))
            trailing?.invoke()
        }
        Spacer(Modifier.height(4.dp))
        FitText(value, 20.sp, valueColor, FontWeight.ExtraBold, Modifier.fillMaxWidth())
        Spacer(Modifier.height(8.dp))
        Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(c.fill)) {
            if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).height(6.dp).clip(CircleShape).background(bar))
        }
    }
}

/**
 * 내구도 · 효율 · 착화감 칸(능력치 대격변을 켠 신발은 행운 칸 하나 더). 값은 신발 화면과 같은 셈(statBars · durabilityText).
 * 수리할 수 있으면 내구도 칸이 수리를 연다(곧 닳으면 칸 값이 빨갛다).
 */
@Composable
internal fun SoloStatCells(shoe: Sneaker, rules: ShoeRules, urgent: Boolean, onRepair: (() -> Unit)?) {
    val c = StepUpUi.colors
    val bars = statBars(shoe, rules).associateBy { it.stat }
    val v5 = StatV5Live.state.collectAsState().value?.shoe(shoe.id)
    val durabilityLabel = stringResource(Res.string.sdv_stat_durability)
    val points = durabilityPercent(shoe)
    val repair = onRepair?.takeIf { repairable(shoe) }
    val repairLabel = stringResource(Res.string.care_repair)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val durability = when {
            v5?.damaged == true -> stringResource(Res.string.v5_damaged)
            durabilityWornOut(shoe) -> stringResource(Res.string.v13_shoe_worn)
            else -> durabilityText(shoe, rules).replace(" / ", "/")
        }
        val hot = urgent || v5?.damaged == true
        StatCell(
            durabilityLabel, durability, bars[BarStat.DURABILITY]?.fraction ?: (points / 100f),
            if (hot || points < 30) DurabilityLow else DurabilityGreen,
            Modifier.weight(1f)
                .then(if (repair != null) Modifier.clip(RoundedCornerShape(16.dp)).feedbackClickable(onClick = repair) else Modifier)
                .semantics(mergeDescendants = true) {
                    contentDescription = if (repair != null) "$durabilityLabel $points%, $repairLabel" else "$durabilityLabel $points%"
                    progressBarRangeInfo = ProgressBarRangeInfo(points / 100f, 0f..1f)
                }
                .testTag("run-shoe-check-durability"),
            valueColor = if (hot) c.live else c.label,
            trailing = if (repair != null) ({
                Icon(Icons.Outlined.Build, null, tint = if (hot) c.live else c.tertiaryLabel,
                    modifier = Modifier.size(14.dp).testTag("run-shoe-check-repair"))
            }) else null,
        )
        bars[BarStat.EFFICIENCY]?.let { bar ->
            StatCell(stringResource(Res.string.my_shoes_stat_efficiency), bar.value, bar.fraction, EfficiencyBarColor,
                Modifier.weight(1f).testTag("run-shoe-check-efficiency"))
        }
        bars[BarStat.COMFORT]?.let { bar ->
            val value = if (v5 != null) "+" + "${com.stepup.android.domain.formatFixed((v5.comfortPct).toDouble(), 1)}" + "%" else bar.value
            StatCell(stringResource(Res.string.sdv_stat_comfort), value, bar.fraction, ComfortBarColor,
                Modifier.weight(1f).testTag("run-shoe-check-comfort"))
        }
        if (v5 != null) {
            StatCell(stringResource(Res.string.v5_stat_luck), "${com.stepup.android.domain.formatFixed((v5.luck).toDouble(), 0)}",
                (v5.luck / 100.0).toFloat(), LuckBarColor, Modifier.weight(1f).testTag("run-shoe-check-luck"))
        }
    }
}

/**
 * 아이템 배번 칸 셋 — 위 두 모서리에 점, 아래가 살짝 솟은 칸. 고른 칸은 파랗게 채운다. 가진 개수가 0 이거나
 * 이미 켜진 배수(보상 이벤트 · 24시간 부스터)보다 크지 않은 배수 아이템은 흐리게 · 누를 수 없다(예전 규칙 그대로).
 */
@Composable
internal fun SoloItemTiles(
    items: List<BagItem>,
    picked: Set<ItemKind>,
    onPick: (ItemKind) -> Unit,
    enabled: Boolean,
    coveredRewardMult: Double,
) {
    val c = StepUpUi.colors
    fun covered(item: BagItem): Boolean =
        item.kind.group == "REWARD" && coveredRewardMult > 1.0 && (item.value ?: 1.0) <= coveredRewardMult
    val shown = items.take(3)
    Column(Modifier.fillMaxWidth().testTag("run-items")) {
        Text(stringResource(Res.string.v13_check_items), color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.semantics { heading() })
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            shown.forEach { item ->
                val blocked = covered(item) || item.qty <= 0
                val on = item.kind in picked && !blocked
                ItemBibTile(item, on, enabled && !blocked, Modifier.weight(1f).alpha(if (blocked) 0.42f else 1f)) { onPick(item.kind) }
            }
        }
        if (shown.any(::covered)) {
            Text(
                stringResource(Res.string.run_items_covered, com.stepup.android.ui.screens.items.formatValue(coveredRewardMult)),
                color = c.secondaryLabel, fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp).testTag("run-items-covered"),
            )
        }
    }
}

@Composable
private fun ItemBibTile(item: BagItem, on: Boolean, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(16.dp)
    val lip = if (on) StageDeep else if (c.dark) Color(0xFF070C17) else Color(0xFFD5DAE4)
    val face = if (on) StageMid else c.card
    val ink = if (on) Color.White else c.label
    val dot = if (on) Color.White.copy(alpha = 0.55f) else if (c.dark) Color(0xFF2A3550) else Color(0xFFC6CCD8)
    Box(
        modifier.clip(shape).background(lip)
            .feedbackClickable(enabled = enabled, role = Role.Checkbox, onClick = onClick)
            .semantics { selected = on }
            .testTag("run-item-${item.kind.id}"),
    ) {
        Column(
            Modifier.fillMaxWidth().padding(bottom = 4.dp).clip(shape).background(face)
                .then(if (on) Modifier else Modifier.border(1.dp, c.separator, shape))
                .padding(horizontal = 8.dp, vertical = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Image(painterResource(itemArt(item.kind)), contentDescription = null, modifier = Modifier.size(52.dp))
            Spacer(Modifier.height(8.dp))
            FitText(itemName(item.kind), 14.sp, ink, FontWeight.Bold, Modifier.fillMaxWidth(), align = TextAlign.Center)
            Text(stringResource(Res.string.solo_item_count, item.qty), color = if (on) Color.White.copy(alpha = 0.85f) else c.secondaryLabel,
                fontSize = 12.sp, maxLines = 1)
        }
        Box(Modifier.align(Alignment.TopStart).padding(8.dp).size(5.dp).clip(CircleShape).background(dot))
        Box(Modifier.align(Alignment.TopEnd).padding(8.dp).size(5.dp).clip(CircleShape).background(dot))
    }
}

// ── 출발 확인 창(solo-03 ~ 06) ─────────────────────────────────────────

/**
 * "이 신발로 출발"을 누르면 뜨는 가운데 창 — 신발 · "출발할까요?" · 적용 중인 아이템(그림 · 이름만) · 출발 · 취소.
 * 아이템이 없으면 그 칸이 없다. 출발을 눌러야 기록을 켠다 — 취소 · 바깥 · 뒤로는 시트로 돌아간다.
 */
@Composable
internal fun SoloStartConfirm(shoe: Sneaker?, items: List<ItemKind>, onGo: () -> Unit, onCancel: () -> Unit) {
    if (LockCover.hidesWindows()) return
    Dialog(onDismissRequest = onCancel, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        SoloStartConfirmContent(shoe, items, onGo, onCancel)
    }
}

@Composable
internal fun SoloStartConfirmContent(
    shoe: Sneaker?,
    items: List<ItemKind>,
    onGo: () -> Unit,
    onCancel: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(28.dp)
    Box(modifier.fillMaxWidth().padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 440.dp).fillMaxWidth().clip(shape).background(if (c.dark) c.card else Color.White)
                .border(2.dp, if (c.dark) ConfirmEdgeDark else ConfirmEdge, shape)
                // 가로 화면 · 큰 글씨 — 창이 화면보다 길면 안에서 넘겨 "출발"까지 닿는다
                .verticalScroll(rememberScrollState())
                .padding(24.dp).testTag("run-start-confirm"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (shoe != null) {
                ConfirmShoe(shoe)
                Spacer(Modifier.height(16.dp))
            }
            Text(
                stringResource(Res.string.solo_confirm_title), color = c.label, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold,
                textAlign = TextAlign.Center, letterSpacing = (-0.03).em,
                modifier = Modifier.fillMaxWidth().semantics { heading() }.testTag("run-start-confirm-title"),
            )
            if (items.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                Text(
                    stringResource(Res.string.solo_confirm_items), color = c.secondaryLabel, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp),
                )
                Spacer(Modifier.height(8.dp))
                if (items.size == 1) {
                    ConfirmItemWide(items.first())
                } else {
                    Row(Modifier.fillMaxWidth().testTag("run-start-confirm-items"), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        items.take(3).forEach { ConfirmItemTile(it, small = items.size >= 3, modifier = Modifier.weight(1f)) }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
            PrimaryButton(
                stringResource(Res.string.solo_confirm_go), onGo, arrow = false,
                modifier = Modifier.fillMaxWidth().testTag("run-start-confirm-go"),
            )
            Spacer(Modifier.height(8.dp))
            Text(
                stringResource(Res.string.common_cancel), color = c.secondaryLabel, fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                    .feedbackClickable(cue = FeedbackCue.Back, onClick = onCancel).padding(vertical = 12.dp)
                    .testTag("run-start-confirm-cancel"),
            )
        }
    }
}

/** 창 위 신발 — 옅은 고리 위 */
@Composable
private fun ConfirmShoe(shoe: Sneaker) {
    val c = StepUpUi.colors
    val ring = if (c.dark) Color(0xFF3B5BA8) else Color(0xFFC7D5F7)
    Box(
        Modifier.fillMaxWidth().height(152.dp).drawBehind {
            val w = size.width
            val h = size.height
            val cen = Offset(w / 2f, h * 0.84f)
            val rx = w * 0.42f
            val ry = h * 0.11f
            scale(rx / ry, 1f, pivot = cen) {
                drawCircle(Brush.radialGradient(listOf(ring.copy(alpha = 0.55f), Color.Transparent), center = cen, radius = ry),
                    radius = ry, center = cen)
            }
            drawOval(ring, topLeft = Offset(cen.x - rx, cen.y - ry), size = Size(rx * 2f, ry * 2f), style = Stroke(1.5.dp.toPx()))
        }.testTag("run-start-confirm-shoe"),
    ) {
        ShoeArtThumbnail(
            shoe, Modifier.align(Alignment.TopCenter).fillMaxWidth(0.78f).height(128.dp),
            failedTint = c.tertiaryLabel, sample = ShoeArtFull,
        )
    }
}

@Composable
private fun PickedBadge(modifier: Modifier) {
    Box(modifier.size(24.dp).clip(CircleShape).background(PickedCheck), contentAlignment = Alignment.Center) {
        Icon(Icons.Filled.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
    }
}

private fun Modifier.confirmTile(dark: Boolean, fill: Color): Modifier =
    this.clip(RoundedCornerShape(20.dp)).background(if (dark) fill else Color(0xFFF1F3F7))

/** 아이템 하나 — 가로 한 칸(그림 크게 · 이름 크게) */
@Composable
private fun ConfirmItemWide(kind: ItemKind) {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxWidth().confirmTile(c.dark, c.fill).testTag("run-start-confirm-item-${kind.id}")) {
        Row(Modifier.fillMaxWidth().heightIn(min = 96.dp).padding(horizontal = 24.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Image(painterResource(itemArt(kind)), contentDescription = null, modifier = Modifier.size(72.dp))
            Spacer(Modifier.width(16.dp))
            FitText(itemName(kind), 20.sp, c.label, FontWeight.ExtraBold, Modifier.weight(1f), min = 14.sp)
        }
        PickedBadge(Modifier.align(Alignment.TopEnd).padding(12.dp))
    }
}

/** 아이템 둘 · 셋 — 나란히(그림 · 이름) */
@Composable
private fun ConfirmItemTile(kind: ItemKind, small: Boolean, modifier: Modifier) {
    val c = StepUpUi.colors
    val art: Dp = if (small) 56.dp else 72.dp
    Box(modifier.confirmTile(c.dark, c.fill).testTag("run-start-confirm-item-${kind.id}")) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(8.dp))
            Image(painterResource(itemArt(kind)), contentDescription = null, modifier = Modifier.size(art))
            Spacer(Modifier.height(12.dp))
            FitText(itemName(kind), if (small) 17.sp else 18.sp, c.label, FontWeight.ExtraBold, Modifier.fillMaxWidth(),
                align = TextAlign.Center)
        }
        PickedBadge(Modifier.align(Alignment.TopEnd).padding(8.dp))
    }
}
