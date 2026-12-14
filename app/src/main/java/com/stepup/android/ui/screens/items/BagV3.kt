package com.stepup.android.ui.screens.items

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.BagItem
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.SneakerVisual
import com.stepup.android.ui.components.StepUpSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.experience.feedbackClickable
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/*
 * 아이템 탭 3판(2026-12-01 함께 뛰기 리디자인 2차 — docs/redesign/together-2026-12-01 의 items-01 ~ 08).
 * 화면은 모두 상태 없는 함수다 — 서버 · 저장소와 잇는 것은 BagScreen 이 한다(화면 캡처 검사가 이 함수들을 바로 그린다).
 */

/** 머리의 글자 탭 — 전체 · 러닝(출발 전에 고르는 것) · 바로(바로 쓰는 것) · 상자 */
enum class BagFilter { ALL, RUN, NOW, BOX }

/** 격자 칸 하나 — 아이템(서버 가방) 또는 상자(뽑기 기회, 서버 draw_status). [qty] 가 -1 이면 아직 모른다 */
internal sealed interface BagCard {
    val qty: Int

    data class Item(val item: BagItem, val noShoe: Boolean = false) : BagCard {
        override val qty: Int get() = item.qty
    }

    /** [canOpen] — 지금 열 수 있다(서버 현황으로). [checking] — 앞에서 연 상자의 결과를 아직 모른다(열면 확인한다) */
    data class Box(val kind: DrawKind, override val qty: Int, val canOpen: Boolean, val checking: Boolean = false) : BagCard

    fun inFilter(filter: BagFilter): Boolean = when (filter) {
        BagFilter.ALL -> true
        BagFilter.RUN -> this is Item && item.kind.runPick
        BagFilter.NOW -> this is Item && !item.kind.runPick && !item.kind.isBox
        BagFilter.BOX -> this is Box || (this is Item && item.kind.isBox)
    }
}

private val HeadNavy = Color(0xFF0E1424)
private val SegTrack = Color(0xFF1A2236)
private val SegOn = Color(0xFF3D74FA)
private val PillBlue = Color(0xFF3D74FA)
private val PillViolet = Color(0xFF7B5CFF)
private val FullGreen = Color(0xFF14B88A)
private val LowOrange = Color(0xFFF5A524)
private val SceneTop = Color(0xFF1C1450)
private val SceneBottom = Color(0xFF110B30)
private val SceneGlow = Color(0xFF7B5CFF)

private val grayscale = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

/** 짧은 효과(카드 · 태그) — "적립 ×1.5" · "에너지 절반" · "내구도 가득" · "에너지 가득". 배수 · 비율은 서버 값 */
@Composable
internal fun shortEffect(kind: ItemKind, value: Double?): String = when (kind) {
    ItemKind.RUN_BOOSTER, ItemKind.REWARD_DOUBLE ->
        stringResource(R.string.item_effect_reward, formatValue(value ?: if (kind == ItemKind.REWARD_DOUBLE) 2.0 else 1.5))
    ItemKind.ENERGY_DRINK -> {
        val pct = Math.round((value ?: .5) * 100).toInt()
        if (pct == 50) stringResource(R.string.iv3_eff_energy_half) else stringResource(R.string.iv3_eff_energy_pct, pct)
    }
    ItemKind.DURABILITY_RESET -> stringResource(R.string.iv3_eff_durability)
    ItemKind.ENERGY_RESET -> stringResource(R.string.iv3_eff_energy_full)
    ItemKind.QUEST_BOX -> stringResource(R.string.uq_box_short)
}

/** 자세히 시트의 한 문장 — 모든 아이템은 개인 러닝(혼자)에만 쓴다 */
@Composable
internal fun itemDescription(kind: ItemKind, value: Double?): String = when (kind) {
    ItemKind.RUN_BOOSTER, ItemKind.REWARD_DOUBLE ->
        stringResource(R.string.iv3_desc_reward, formatValue(value ?: if (kind == ItemKind.REWARD_DOUBLE) 2.0 else 1.5))
    ItemKind.ENERGY_DRINK -> {
        val pct = Math.round((value ?: .5) * 100).toInt()
        if (pct == 50) stringResource(R.string.iv3_desc_drink_half) else stringResource(R.string.iv3_desc_drink_pct, pct)
    }
    ItemKind.DURABILITY_RESET -> stringResource(R.string.iv3_desc_durability)
    ItemKind.ENERGY_RESET -> stringResource(R.string.iv3_desc_energy)
    ItemKind.QUEST_BOX -> stringResource(R.string.uq_box_effect)
}

internal fun boxArt(kind: DrawKind): Int = if (kind == DrawKind.PREMIUM) R.drawable.draw_box_closed_premium else R.drawable.draw_box_closed_free

@Composable
internal fun boxName(kind: DrawKind): String = stringResource(if (kind == DrawKind.PREMIUM) R.string.boxes_premium else R.string.boxes_normal)

/** 그림 뒤 은은한 빛 — 아이템마다 */
internal fun itemTint(kind: ItemKind): Color = when (kind) {
    ItemKind.RUN_BOOSTER -> Color(0xFF9BE15D)
    ItemKind.REWARD_DOUBLE -> Color(0xFFFFC24A)
    ItemKind.ENERGY_DRINK -> Color(0xFF4C8DFF)
    ItemKind.DURABILITY_RESET -> Color(0xFFFF6B6B)
    ItemKind.ENERGY_RESET -> Color(0xFF9B87FF)
    ItemKind.QUEST_BOX -> Color(0xFFFDD043)
}

// ── 탭 본문(items-01 · 08) ──────────────────────────────────────────

/**
 * 아이템 탭 본문 — 제목 "아이템", 어두운 머리 카드(가진 아이템 N개 · 밤 스댕이 · 글자 탭), 3열 카드.
 * [cards] 가 null 이면 불러오는 중(가방을 아직 모른다). [total] 이 null 이면 수를 모른다("–").
 */
@Composable
internal fun BagBodyV3(
    cards: List<BagCard>?,
    total: Int?,
    filter: BagFilter,
    onFilter: (BagFilter) -> Unit,
    onCard: (BagCard) -> Unit,
    onAction: (BagCard) -> Unit,
    onOpenShoes: () -> Unit,
    modifier: Modifier = Modifier,
    bottomRoom: Dp = 24.dp,
    loading: Boolean = false,
    /** 못 읽었을 때 머리 아래 한 줄(다시 시도 · 다시 로그인) — 없으면 null */
    problem: (@Composable () -> Unit)? = null,
    /** 머리 아래 덧붙는 줄(보상 이벤트 · 경험치 병) */
    extra: (@Composable () -> Unit)? = null,
) {
    val c = StepUpUi.colors
    LazyColumn(modifier.fillMaxSize().testTag("bag-list"), contentPadding = PaddingValues(bottom = bottomRoom)) {
        item {
            Text(
                stringResource(R.string.tab_items), style = StepUpUi.type.largeTitle.copy(fontSize = 30.sp), color = c.label,
                modifier = Modifier.padding(horizontal = StepUpUi.TitleGutter).padding(top = 6.dp).semantics { heading() }.testTag("bag-head"),
            )
            BagHeadCard(total, filter, onFilter, Modifier.padding(horizontal = StepUpUi.Gutter).padding(top = 12.dp))
            problem?.invoke()
            extra?.invoke()
        }
        when {
            cards == null && loading -> item {
                Box(Modifier.fillMaxWidth().padding(top = 80.dp), contentAlignment = Alignment.Center) { StepUpSpinner() }
            }
            cards != null -> {
                val shown = cards.filter { it.inFilter(filter) }
                val rows = shown.chunked(3)
                rows.forEachIndexed { index, row ->
                    item(key = "row-$filter-$index") {
                        Row(
                            Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = if (index == 0) 16.dp else 10.dp)
                                .height(IntrinsicSize.Min),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            row.forEach { card ->
                                BagCardView(card, Modifier.weight(1f).fillMaxHeight(), onClick = { onCard(card) },
                                    onAction = { onAction(card) }, onOpenShoes = onOpenShoes)
                            }
                            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
        }
    }
}

/** 어두운 머리 카드 — 가진 아이템 N개 · 밤 스댕이 · 전체 / 러닝 / 바로 / 상자. 두 테마 모두 남색(#0E1424) */
@Composable
internal fun BagHeadCard(total: Int?, filter: BagFilter, onFilter: (BagFilter) -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(26.dp)
    Column(
        modifier.fillMaxWidth().clip(shape).background(HeadNavy).stepUpRim(shape, RimKind.Surface, darkOnly = true)
            .padding(start = 20.dp, end = 16.dp, top = 18.dp, bottom = 16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}.testTag("bag-count")) {
                Text(stringResource(R.string.iv3_have), color = Color(0xFFA7AFBC), fontSize = 14.sp, fontWeight = FontWeight.Medium)
                Row {
                    Text(
                        total?.toString() ?: "–", color = Color.White, style = StepUpUi.type.numberStat.copy(fontSize = 46.sp),
                        modifier = Modifier.alignByBaseline(),
                    )
                    Text(
                        stringResource(R.string.iv3_unit), color = Color(0xFFA7AFBC), fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.alignByBaseline().padding(start = 6.dp),
                    )
                }
            }
            NightPup(Modifier.size(78.dp))
        }
        Spacer(Modifier.height(14.dp))
        BagSegments(filter, onFilter)
    }
}

/** 밤 스댕이 동그라미 — 러닝 홈 밤 장면(home_pup_night)의 스댕이 얼굴 쪽만 잘라 쓴다 */
@Composable
private fun NightPup(modifier: Modifier) {
    val bitmap = ImageBitmap.imageResource(R.drawable.home_pup_night)
    val painter = remember(bitmap) {
        val side = (bitmap.width * .62f).toInt().coerceAtMost(bitmap.height)
        val x = (bitmap.width * .535f - side / 2f).toInt().coerceIn(0, bitmap.width - side)
        val y = (bitmap.height * .56f - side / 2f).toInt().coerceIn(0, bitmap.height - side)
        BitmapPainter(bitmap, IntOffset(x, y), IntSize(side, side))
    }
    Image(
        painter, contentDescription = null,
        modifier = modifier.clip(CircleShape).border(2.dp, Color(0xFF2E3A5C), CircleShape),
    )
}

@Composable
private fun BagSegments(filter: BagFilter, onFilter: (BagFilter) -> Unit) {
    val labels = listOf(
        BagFilter.ALL to R.string.iv3_filter_all, BagFilter.RUN to R.string.iv3_filter_run,
        BagFilter.NOW to R.string.iv3_filter_now, BagFilter.BOX to R.string.iv3_filter_box,
    )
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(SegTrack).padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        labels.forEach { (f, label) ->
            val on = f == filter
            Box(
                Modifier.weight(1f).heightIn(min = 42.dp).clip(RoundedCornerShape(12.dp))
                    .background(if (on) SegOn else Color.Transparent)
                    .feedbackClickable(role = Role.Tab, onClick = { onFilter(f) })
                    .semantics { selected = on }.testTag("bag-filter-${f.name.lowercase()}"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    stringResource(label), color = if (on) Color.White else Color(0xFF8C96AB), fontSize = 15.sp,
                    fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold, maxLines = 1,
                )
            }
        }
    }
}

/** 카드 하나 — 큰 그림 · 오른쪽 위 개수 알약 · 이름 · 짧은 효과. 바로 쓰는 것은 "쓰기", 상자는 "열기". 0 개면 흑백으로 흐리게 */
@Composable
private fun BagCardView(card: BagCard, modifier: Modifier, onClick: () -> Unit, onAction: () -> Unit, onOpenShoes: () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(22.dp)
    val unknown = card.qty < 0
    val has = card.qty > 0
    val tag = when (card) {
        is BagCard.Item -> "bag-item-${card.item.kind.id}"
        is BagCard.Box -> "bag-box-${card.kind.name.lowercase()}"
    }
    Column(
        modifier.clip(shape).background(if (c.dark) c.card else Color.White).stepUpRim(shape, RimKind.Surface)
            .feedbackClickable(enabled = !unknown && card is BagCard.Item && (has || !card.item.kind.isBox), role = Role.Button, onClick = onClick)
            .padding(start = 8.dp, end = 8.dp, top = 10.dp, bottom = 10.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.fillMaxWidth().aspectRatio(.92f), contentAlignment = Alignment.Center) {
            Image(
                painterResource(
                    when (card) {
                        is BagCard.Item -> itemArt(card.item.kind)
                        is BagCard.Box -> boxArt(card.kind)
                    },
                ),
                contentDescription = null,
                colorFilter = if (has) null else grayscale,
                modifier = Modifier.fillMaxSize(if (card is BagCard.Box) .96f else .86f).alpha(if (has) 1f else .5f),
            )
            CountPill(card.qty, Modifier.align(Alignment.TopEnd))
        }
        Spacer(Modifier.height(6.dp))
        Text(
            when (card) {
                is BagCard.Item -> itemName(card.item.kind)
                is BagCard.Box -> boxName(card.kind)
            },
            color = c.label, fontSize = 15.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
            maxLines = 2, lineHeight = 19.sp, style = StepUpUi.type.rowTitle,
        )
        if (card is BagCard.Item) {
            Text(
                if (card.noShoe) stringResource(R.string.v13_bag_no_shoe) else shortEffect(card.item.kind, card.item.value),
                color = c.secondaryLabel, fontSize = 13.sp, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 3.dp),
            )
        }
        Spacer(Modifier.weight(1f))
        when {
            card is BagCard.Item && card.noShoe -> CardButton(
                stringResource(R.string.v13_bag_pick_shoe), CardButtonStyle.Blue, enabled = true, onClick = onOpenShoes,
                tag = "bag-pick-shoe",
            )
            // 프리미엄 상자(긴급 퀘스트) — 상자처럼 "열기"
            card is BagCard.Item && card.item.kind.isBox -> CardButton(
                stringResource(R.string.iv3_open), CardButtonStyle.Violet, enabled = has, onClick = onAction,
                tag = "bag-card-open-${card.item.kind.id}",
            )
            card is BagCard.Item && !card.item.kind.runPick -> CardButton(
                stringResource(R.string.v12_bag_use), CardButtonStyle.Blue, enabled = has, onClick = onAction,
                tag = "bag-card-use-${card.item.kind.id}",
            )
            card is BagCard.Box -> CardButton(
                stringResource(R.string.iv3_open), CardButtonStyle.Violet, enabled = card.canOpen || card.checking, onClick = onAction,
                tag = "bag-box-open-${card.kind.name.lowercase()}",
            )
        }
    }
}

private enum class CardButtonStyle { Blue, Violet }

@Composable
private fun CardButton(text: String, style: CardButtonStyle, enabled: Boolean, onClick: () -> Unit, tag: String) {
    val c = StepUpUi.colors
    val (bg, fg) = when {
        !enabled -> c.fillSecondary to c.onDisabled
        style == CardButtonStyle.Blue -> c.primary to Color.White
        c.dark -> Color(0xFF2A2352) to Color(0xFFC3B5FF)
        else -> Color(0xFFEFEAFF) to Color(0xFF6B4FE0)
    }
    Box(
        Modifier.padding(top = 10.dp).fillMaxWidth().heightIn(min = 42.dp).clip(CircleShape).background(bg)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = fg, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1)
    }
}

/** 개수 알약 — 있으면 파랑 → 보라 바탕에 흰 테두리, 0 이면 회색. 모르면 "–" */
@Composable
private fun CountPill(qty: Int, modifier: Modifier) {
    val c = StepUpUi.colors
    val has = qty > 0
    val shape = CircleShape
    val base = modifier.clip(shape).then(
        if (has) Modifier.background(Brush.horizontalGradient(listOf(PillBlue, PillViolet)))
        else Modifier.background(if (c.dark) Color(0xFF2A3246) else Color(0xFFE3E6EC)),
    ).border(if (has) 1.5.dp else 0.dp, if (has) Color.White else Color.Transparent, shape)
    Box(base.padding(horizontal = 9.dp, vertical = 3.dp)) {
        Text(
            if (qty < 0) "–" else stringResource(R.string.v13_bag_n, qty),
            color = if (has) Color.White else c.secondaryLabel, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        )
    }
}

// ── 자세히 시트(items-02 · 03) ──────────────────────────────────────

/** 자세히 시트 안 — 큰 그림 · 개수 · 이름 · 효과 태그 · 설명 한 문장 · 줄들, 바로 쓰는 것은 아래 주 버튼 하나 */
@Composable
internal fun ColumnScope.BagDetailContent(
    kind: ItemKind,
    qty: Int,
    value: Double?,
    rows: List<Pair<String, String>>,
    /** 바로 쓰는 것의 주 버튼 — 러닝 아이템이면 null(출발 전 확인에서 고른다) */
    action: (@Composable () -> Unit)?,
) {
    val c = StepUpUi.colors
    val tint = itemTint(kind)
    val shape = RoundedCornerShape(24.dp)
    Box(
        Modifier.fillMaxWidth().height(210.dp).clip(shape)
            .background(if (c.dark) Color(0xFF172236) else Color(0xFFF3F5FC))
            .background(Brush.radialGradient(listOf(tint.copy(alpha = if (c.dark) .28f else .22f), Color.Transparent))),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            painterResource(itemArt(kind)), null, colorFilter = if (qty > 0) null else grayscale,
            modifier = Modifier.size(168.dp).alpha(if (qty > 0) 1f else .75f),
        )
        Text(
            stringResource(R.string.v13_bag_n, qty.coerceAtLeast(0)),
            color = if (c.dark) Color(0xFF0E1424) else Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.align(Alignment.TopEnd).padding(16.dp).clip(CircleShape)
                .background(if (c.dark) Color(0xFFF6F7FA) else Color(0xFF10192C)).padding(horizontal = 12.dp, vertical = 5.dp)
                .testTag("bag-sheet-have"),
        )
    }
    Text(
        itemName(kind), style = StepUpUi.type.largeTitle.copy(fontSize = 25.sp), color = c.label,
        modifier = Modifier.fillMaxWidth().padding(top = 18.dp).semantics { heading() },
    )
    Box(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Text(
            shortEffect(kind, value), color = c.accentText, fontSize = 14.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(CircleShape).background(c.accentText.copy(alpha = .12f)).padding(horizontal = 12.dp, vertical = 5.dp),
        )
    }
    Text(
        itemDescription(kind, value), style = StepUpUi.type.body.copy(fontSize = 15.5.sp), color = c.label,
        modifier = Modifier.fillMaxWidth().padding(top = 14.dp).clip(RoundedCornerShape(16.dp)).background(c.fillSecondary)
            .padding(horizontal = 16.dp, vertical = 15.dp).testTag("bag-sheet-desc"),
    )
    if (rows.isNotEmpty()) {
        val box = RoundedCornerShape(18.dp)
        Column(
            Modifier.fillMaxWidth().padding(top = 12.dp).clip(box).border(1.dp, c.separator, box).padding(horizontal = 16.dp),
        ) {
            rows.forEachIndexed { i, (label, v) ->
                if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 52.dp).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(label, style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp), color = c.secondaryLabel, modifier = Modifier.weight(1f))
                    Text(v, style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
    if (action != null) {
        Spacer(Modifier.height(18.dp))
        action()
    }
}

// ── 쓰기 시트(items-04) ─────────────────────────────────────────────

/**
 * 바로 쓰는 아이템 쓰기 — 제목 "내구도 초기화권 쓰기", 신은 신발(또는 오늘 에너지) 칸과 막대, "22% → 100%", 닫기 · 쓰기.
 * [from] · [to] 는 서버 값을 그대로 보인 글(모르면 null — 그 줄이 없다), [fraction] 은 막대의 지금 몫(0 ~ 1).
 */
@Composable
internal fun ColumnScope.BagUseContent(
    kind: ItemKind,
    shoe: Sneaker?,
    shoeName: String?,
    label: String,
    valueText: String?,
    fraction: Float?,
    from: String?,
    to: String?,
    message: String?,
    using: Boolean,
    canUse: Boolean,
    onClose: () -> Unit,
    onUse: () -> Unit,
) {
    val c = StepUpUi.colors
    Text(
        stringResource(R.string.iv3_use_title, itemName(kind)), style = StepUpUi.type.largeTitle.copy(fontSize = 24.sp), color = c.label,
        modifier = Modifier.fillMaxWidth().semantics { heading() },
    )
    Row(
        Modifier.fillMaxWidth().padding(top = 16.dp).clip(RoundedCornerShape(20.dp)).background(c.fillSecondary).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(104.dp).height(76.dp), contentAlignment = Alignment.Center) {
            if (shoe != null) {
                ShoeArtThumbnail(shoe, Modifier.fillMaxSize(), failedTint = c.tertiaryLabel, sample = ShoeArtFull)
            } else {
                Image(painterResource(itemArt(kind)), null, Modifier.size(72.dp))
            }
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            if (shoeName != null) {
                Text(shoeName, color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(stringResource(R.string.iv3_worn), color = c.secondaryLabel, fontSize = 13.sp)
                Spacer(Modifier.height(10.dp))
            }
            Row(verticalAlignment = Alignment.Bottom) {
                Text(label, color = c.secondaryLabel, fontSize = 14.sp, modifier = Modifier.weight(1f))
                if (valueText != null) Text(valueText, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            }
            if (fraction != null) {
                Spacer(Modifier.height(8.dp))
                RefillBar(fraction, Modifier.fillMaxWidth().height(12.dp))
            }
        }
    }
    if (from != null && to != null) {
        Row(
            Modifier.fillMaxWidth().padding(top = 20.dp).semantics(mergeDescendants = true) {}.testTag("bag-sheet-change"),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(from, style = StepUpUi.type.numberStat.copy(fontSize = 40.sp), color = c.tertiaryLabel)
            Icon(
                Icons.AutoMirrored.Rounded.ArrowForward, null, tint = c.secondaryLabel,
                modifier = Modifier.padding(horizontal = 18.dp).size(24.dp),
            )
            Text(to, style = StepUpUi.type.numberStat.copy(fontSize = 40.sp), color = if (c.dark) Color(0xFF34D399) else FullGreen)
        }
    }
    if (message != null) {
        Text(
            message, style = StepUpUi.type.rowSubtitle, color = c.label, textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 12.dp).testTag("bag-sheet-message"),
        )
    }
    Row(Modifier.fillMaxWidth().padding(top = 22.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        SecondaryButton(stringResource(R.string.dv2_close), onClose, Modifier.weight(.38f), enabled = !using)
        PrimaryButton(
            stringResource(R.string.v12_bag_use), onUse, Modifier.weight(.62f).testTag("bag-use"), arrow = false,
            state = when {
                using -> ButtonState.Loading
                !canUse -> ButtonState.Disabled
                else -> ButtonState.Idle
            },
        )
    }
}

/** 채울 막대 — 지금 몫은 색(낮으면 주황, 아니면 초록), 남은 자리는 옅은 초록 점선(쓰면 채워질 곳) */
@Composable
private fun RefillBar(fraction: Float, modifier: Modifier) {
    val c = StepUpUi.colors
    val f = fraction.coerceIn(0f, 1f)
    val fill = if (f < .3f) LowOrange else FullGreen
    val dash = (if (c.dark) Color(0xFF34D399) else FullGreen).copy(alpha = .28f)
    Canvas(modifier) {
        val r = CornerRadius(size.height / 2, size.height / 2)
        val start = size.width * f
        val step = 7.dp.toPx()
        val w = 4.dp.toPx()
        var x = start + 3.dp.toPx()
        while (x < size.width - 1f) {
            drawRoundRect(dash, Offset(x, 0f), Size(minOf(w, size.width - x), size.height), CornerRadius(1.5f, 1.5f))
            x += step
        }
        if (f > 0f) drawRoundRect(fill, Offset.Zero, Size(start.coerceAtLeast(size.height), size.height), r)
    }
}

// ── 다 찼어요(items-05) ─────────────────────────────────────────────

/** 쓴 뒤 — 신발(또는 아이템) 그림 · "내구도가 가득 찼어요" · 큰 숫자 · 신발 이름, 아래 "확인" */
@Composable
internal fun BagUsedScreen(
    headline: String,
    big: String?,
    sub: String?,
    shoe: Sneaker?,
    kind: ItemKind,
    onOk: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    val green = if (c.dark) Color(0xFF34D399) else FullGreen
    Box(
        modifier.fillMaxSize().background(c.background)
            .background(Brush.radialGradient(listOf(green.copy(alpha = if (c.dark) .16f else .10f), Color.Transparent)))
            .testTag("bag-used"),
    ) {
        Confetti(Modifier.fillMaxSize())
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(horizontal = StepUpUi.Gutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.weight(.8f))
            Box(Modifier.fillMaxWidth(.66f).aspectRatio(1.6f), contentAlignment = Alignment.Center) {
                if (shoe != null) ShoeArtThumbnail(shoe, Modifier.fillMaxSize(), failedTint = c.tertiaryLabel, sample = ShoeArtFull)
                else Image(painterResource(itemArt(kind)), null, Modifier.fillMaxSize(.9f))
            }
            Spacer(Modifier.height(28.dp))
            Text(headline, style = StepUpUi.type.largeTitle.copy(fontSize = 27.sp), color = c.label, textAlign = TextAlign.Center)
            if (big != null) {
                Text(big, style = StepUpUi.type.numberLarge, color = green, modifier = Modifier.padding(top = 10.dp))
            }
            if (sub != null) {
                Text(sub, color = c.secondaryLabel, fontSize = 17.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp))
            }
            Spacer(Modifier.weight(1.2f))
            PrimaryButton(
                stringResource(R.string.dv2_ok), onOk, Modifier.fillMaxWidth().padding(bottom = 12.dp).testTag("bag-used-ok"), arrow = false,
            )
        }
    }
}

/** 둘레의 작은 점들(시안 items-05) */
@Composable
private fun Confetti(modifier: Modifier) {
    val dots = listOf(
        Triple(.29f, .16f, Color(0xFF7B5CFF)), Triple(.72f, .14f, Color(0xFFFFD166)), Triple(.83f, .20f, Color(0xFF3D74FA)),
        Triple(.19f, .22f, FullGreen), Triple(.14f, .41f, Color(0xFFFFD166)), Triple(.87f, .40f, FullGreen),
    )
    Canvas(modifier) {
        val r = 6.dp.toPx()
        dots.forEach { (x, y, color) -> drawCircle(color, r, Offset(size.width * x, size.height * y)) }
    }
}

// ── 상자 열기(items-06 · 07) ────────────────────────────────────────

/** 상자 장면의 한 때 */
internal sealed interface BoxPhase {
    /** 눌러서 열기 */
    data object Ready : BoxPhase

    /** 서버가 결과를 확인하는 중 */
    data object Opening : BoxPhase

    /** 결과를 아직 모른다 — [busy] 면 확인하는 중, 아니면 "결과 다시 확인" */
    data class Checking(val busy: Boolean, val unknown: Boolean) : BoxPhase

    /** 열지 못했다(기회는 그대로) */
    data class Stopped(val reason: String) : BoxPhase

    /** 받은 신발 — [canMore] 면 "하나 더 열기" */
    data class Result(val shoe: Sneaker, val name: String, val canMore: Boolean) : BoxPhase
}

/** 상자 장면 — 짙은 보라 바탕에 빛줄기, 가운데 상자(또는 받은 신발 카드), 아래 안내 · 버튼 */
@Composable
internal fun BoxOpenScene(
    kind: DrawKind,
    left: Int,
    phase: BoxPhase,
    onOpen: () -> Unit,
    onCheck: () -> Unit,
    onMore: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val motion = LocalMotion.current
    val spin = if (motion.decorative) {
        rememberInfiniteTransition(label = "boxRays").animateFloat(
            0f, 360f, infiniteRepeatable(tween(60_000, easing = LinearEasing)), label = "boxRaysTurn",
        ).value
    } else 0f
    val bob = if (motion.decorative && phase == BoxPhase.Ready) {
        rememberInfiniteTransition(label = "boxBob").animateFloat(
            -6f, 6f, infiniteRepeatable(tween(1_600), RepeatMode.Reverse), label = "boxBobY",
        ).value
    } else 0f
    val shake = if (motion.decorative && (phase == BoxPhase.Opening || (phase as? BoxPhase.Checking)?.busy == true)) {
        rememberInfiniteTransition(label = "boxShake").animateFloat(
            -3f, 3f, infiniteRepeatable(tween(90), RepeatMode.Reverse), label = "boxShakeR",
        ).value
    } else 0f
    Box(
        modifier.fillMaxSize().background(Brush.verticalGradient(listOf(SceneTop, SceneBottom))).testTag("bag-box-scene"),
    ) {
        Rays(spin, Modifier.fillMaxSize())
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(horizontal = StepUpUi.Gutter),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.weight(1f))
            when (phase) {
                is BoxPhase.Result -> ResultCard(phase, Modifier.fillMaxWidth(.66f).widthIn(max = 320.dp))
                else -> {
                    val tappable = phase == BoxPhase.Ready
                    Box(
                        Modifier.fillMaxWidth(.78f).widthIn(max = 380.dp).aspectRatio(943f / 501f)
                            .graphicsLayer { translationY = bob * density; rotationZ = shake }
                            .feedbackClickable(enabled = tappable, role = Role.Button, onClick = onOpen)
                            .testTag("bag-box-tap"),
                    ) {
                        Image(painterResource(boxArt(kind)), null, Modifier.fillMaxSize())
                    }
                    Spacer(Modifier.height(36.dp))
                    SceneText(phase)
                }
            }
            Spacer(Modifier.weight(1f))
            when (phase) {
                BoxPhase.Ready -> Text(
                    stringResource(R.string.iv3_box_of, boxName(kind), left.coerceAtLeast(1)),
                    color = Color.White.copy(alpha = .72f), fontSize = 16.sp, fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(bottom = 28.dp),
                )
                BoxPhase.Opening -> Spacer(Modifier.height(56.dp))
                is BoxPhase.Checking -> SceneButtons(
                    left = stringResource(R.string.dv2_close) to onClose,
                    right = (stringResource(R.string.dv2_check_again) to onCheck).takeIf { !phase.busy },
                )
                is BoxPhase.Stopped -> SceneButtons(left = stringResource(R.string.dv2_close) to onClose, right = null)
                is BoxPhase.Result -> SceneButtons(
                    left = stringResource(R.string.dv2_close) to onClose,
                    right = (stringResource(R.string.iv3_open_more) to onMore).takeIf { phase.canMore },
                )
            }
        }
    }
}

@Composable
private fun SceneText(phase: BoxPhase) {
    val white = Color.White
    when (phase) {
        BoxPhase.Ready -> Text(stringResource(R.string.iv3_tap_open), color = white, fontSize = 21.sp, fontWeight = FontWeight.Bold)
        BoxPhase.Opening -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
            StepUpSpinner(Modifier.size(30.dp), color = white)
            Text(
                stringResource(R.string.draw_blue_request_head), color = white, fontSize = 18.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(top = 12.dp),
            )
        }
        is BoxPhase.Checking -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
            if (phase.busy) StepUpSpinner(Modifier.size(30.dp).padding(bottom = 12.dp), color = white)
            Text(
                stringResource(if (phase.unknown) R.string.dv3_check_unknown_head else R.string.dv2_check_head),
                color = white, fontSize = 19.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
            )
            Text(
                stringResource(R.string.draw_blue_check_sub), color = white.copy(alpha = .75f), fontSize = 15.sp,
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 6.dp),
            )
        }
        is BoxPhase.Stopped -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(stringResource(R.string.dv2_stop_title), color = white, fontSize = 19.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Text(
                phase.reason, color = white.copy(alpha = .75f), fontSize = 15.sp, textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 6.dp).testTag("bag-box-stop"),
            )
        }
        is BoxPhase.Result -> Unit
    }
}

/** 받은 신발 카드 — 파란 줄무늬 카드에 신발 · 이름 · "내 보유 신발에 추가됐어요." */
@Composable
private fun ResultCard(result: BoxPhase.Result, modifier: Modifier) {
    val shape = RoundedCornerShape(30.dp)
    Box(
        modifier.aspectRatio(.76f).clip(shape)
            .background(Brush.verticalGradient(listOf(Color(0xFF3B6DF6), Color(0xFF1E4ED8))))
            .border(1.dp, Color.White.copy(alpha = .22f), shape).testTag("bag-box-result"),
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val gap = 30.dp.toPx()
            val stroke = 13.dp.toPx()
            var x = -size.height
            while (x < size.width) {
                drawLine(Color.White.copy(alpha = .07f), Offset(x, size.height), Offset(x + size.height, 0f), stroke)
                x += gap
            }
        }
        Column(Modifier.fillMaxSize().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            SneakerVisual(
                result.shoe,
                Modifier.fillMaxWidth(.95f).aspectRatio(1.35f).graphicsLayer { scaleX = 1.35f; scaleY = 1.35f },
                animate = true,
            )
            Spacer(Modifier.height(14.dp))
            Text(
                result.name, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center,
                maxLines = 2, overflow = TextOverflow.Ellipsis, lineHeight = 27.sp, modifier = Modifier.testTag("bag-box-result-name"),
            )
            Text(
                stringResource(R.string.dv2_result_added), color = Color.White.copy(alpha = .85f), fontSize = 15.sp,
                textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp),
            )
            Spacer(Modifier.weight(1f))
        }
    }
}

/** 장면 아래 버튼 — 왼쪽 유리(닫기), 오른쪽 흰 바탕(주 행동). 오른쪽이 없으면 왼쪽이 다 차지한다 */
@Composable
private fun SceneButtons(left: Pair<String, () -> Unit>, right: Pair<String, () -> Unit>?) {
    Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        ScenePill(left.first, glass = true, onClick = left.second, modifier = Modifier.weight(if (right == null) 1f else .42f), tag = "bag-box-close")
        if (right != null) ScenePill(right.first, glass = false, onClick = right.second, modifier = Modifier.weight(.58f), tag = "bag-box-more")
    }
}

@Composable
private fun ScenePill(text: String, glass: Boolean, onClick: () -> Unit, modifier: Modifier, tag: String) {
    Box(
        modifier.heightIn(min = StepUpUi.ButtonHeight).clip(CircleShape)
            .background(if (glass) Color.White.copy(alpha = .14f) else Color.White)
            .feedbackClickable(role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = if (glass) Color.White else Color(0xFF1E4ED8), fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1)
    }
}

/** 빛줄기 — 가운데에서 퍼지는 쐐기 열여덟, 가운데 보라 빛 */
@Composable
private fun Rays(turn: Float, modifier: Modifier) {
    Canvas(modifier) {
        val center = Offset(size.width / 2f, size.height * .45f)
        val reach = size.maxDimension * 1.2f
        val n = 18
        val path = Path()
        for (i in 0 until n) {
            val a0 = (i * 2 * PI / n + turn * PI / 180).toFloat()
            val a1 = a0 + (PI / n).toFloat()
            path.moveTo(center.x, center.y)
            path.lineTo(center.x + reach * cos(a0), center.y + reach * sin(a0))
            path.lineTo(center.x + reach * cos(a1), center.y + reach * sin(a1))
            path.close()
        }
        drawPath(path, Color.White.copy(alpha = .06f))
        drawCircle(
            Brush.radialGradient(listOf(SceneGlow.copy(alpha = .62f), Color.Transparent), center, size.width * .62f),
            size.width * .62f, center,
        )
    }
}
