package com.stepup.android.ui.screens.items

import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.draw.clip
import org.jetbrains.compose.resources.stringResource
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.em
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.domain.Faction
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.ShoeCatalog
import com.stepup.android.ui.components.DetailPage
import com.stepup.android.ui.components.label
import com.stepup.android.ui.components.variantLabel

/**
 * 신발 도감 — 지금 뽑기에서 나오는 새 도감(0045) 70칸 전부를 보여준다(3판 2026-12-01 — 시안 13-dex).
 * (예전 52종 · 첫 신발은 도감에서 빠졌고, 가진 것은 내 신발에 그대로 있다.)
 *
 * 위 파란 카드(모은 모델 N / 전체 · 막대), 등급 칩(모은 / 전체) · 보유 · 미보유, 3열 격자 — 가진 모델은 그림 · 이름, 없는 모델은
 * 회색 그림자 + "아직 없어요". 없는 칸을 아예 비워 두면 "이 자리에 무엇이 오는가"를 알 수 없어 도감이 아니라 빈칸표가 된다.
 */
@Composable
fun SneakerDexScreen(
    onBack: () -> Unit = {},
    onOpenSneaker: (Long) -> Unit = {},
    viewModel: ItemsViewModel = viewModel(factory = ItemsViewModel.Factory),
) {
    val inventory by viewModel.inventory.collectAsStateWithLifecycle()
    SneakerDexContent(inventory, onBack, onOpenSneaker)
}

/** 도감 화면 — 가진 신발을 받아 그리기만 한다(화면 캡처 검사가 바로 넣어 찍는다) */
@Composable
internal fun SneakerDexContent(
    inventory: List<Sneaker>,
    onBack: () -> Unit = {},
    onOpenSneaker: (Long) -> Unit = {},
) {
    var rarityFilter by rememberSaveable { mutableStateOf<String?>(null) }
    // "가진 것만" / "없는 것만" — 도감에서 가장 자주 하는 질문이다.
    var ownedFilter by rememberSaveable { mutableStateOf<Boolean?>(null) }

    // 보유 신발을 슬롯별로 묶는다. 같은 슬롯을 여러 장 가졌으면 레벨이 가장
    // 높은 것을 대표로 세운다 — 도감에서 보고 싶은 것은 "내 최고의 그 신발"이다.
    val owned = remember(inventory) {
        inventory.groupBy { it.slotKey }.mapValues { (_, list) -> list.maxBy { it.level } }
    }

    val slots = remember(owned, rarityFilter, ownedFilter) {
        dexSlots().filter { slot ->
            (rarityFilter == null || slot.rarity.id == rarityFilter) &&
                (ownedFilter == null || owned.containsKey(slot.key) == ownedFilter)
        }
    }

    val ownedCount = dexSlots().count { owned.containsKey(it.key) }
    val total = dexSlots().size
    val columns = if (LocalDensity.current.fontScale > 1.5f) 2 else 3
    val c = StepUpUi.colors

    DetailPage(title = stringResource(Res.string.dex_title), onBack = onBack) {
        item { DexProgressCard(ownedCount, total) }

        // ── 거르기 — 전체 · 등급(모은 / 전체) · 보유 · 미보유 ──
        item {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.testTag("dex-filters")) {
                item {
                    DexChip(
                        stringResource(Res.string.dex_filter_all), "$ownedCount/$total",
                        selected = rarityFilter == null && ownedFilter == null, tag = "dex-filter-all",
                    ) {
                        rarityFilter = null
                        ownedFilter = null
                    }
                }
                items(DexRarities) { rarity ->
                    val inTier = dexSlots().filter { it.rarity == rarity }
                    DexChip(
                        rarity.label(), "${inTier.count { owned.containsKey(it.key) }}/${inTier.size}",
                        selected = rarityFilter == rarity.id, tag = "dex-filter-${rarity.id}",
                    ) { rarityFilter = if (rarityFilter == rarity.id) null else rarity.id }
                }
                item {
                    DexChip(stringResource(Res.string.dex_filter_owned), null, selected = ownedFilter == true, tag = "dex-filter-owned") {
                        ownedFilter = if (ownedFilter == true) null else true
                    }
                }
                item {
                    DexChip(stringResource(Res.string.dex_filter_missing), null, selected = ownedFilter == false, tag = "dex-filter-missing") {
                        ownedFilter = if (ownedFilter == false) null else false
                    }
                }
            }
        }

        if (slots.isEmpty()) {
            item {
                Text(
                    text = stringResource(Res.string.dex_empty), color = c.secondaryLabel, fontSize = 15.sp, textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().v3Card().padding(26.dp),
                )
            }
        }

        // 3칸(큰 글씨에서는 2칸). LazyVerticalGrid 를 쓰지 않는 이유는 이 화면이 이미
        // LazyColumn 안이기 때문이다 — 스크롤 컨테이너를 겹치면 높이 계산이 깨진다.
        items(slots.chunked(columns)) { row ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                row.forEach { slot ->
                    DexCell(
                        slot = slot,
                        sneaker = owned[slot.key],
                        modifier = Modifier.weight(1f),
                        onClick = { owned[slot.key]?.let { onOpenSneaker(it.id) } },
                    )
                }
                repeat(columns - row.size) { Box(Modifier.weight(1f)) }
            }
        }
    }
}

/** 모은 모델 N / 전체 — 파란 카드(빗금) · 흰 막대 */
@Composable
private fun DexProgressCard(owned: Int, total: Int) {
    val shape = RoundedCornerShape(28.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(StageMid, shape)
            .drawBehind {
                // 비스듬한 옅은 빗금
                val step = 34.dp.toPx()
                val w = 14.dp.toPx()
                var x = -size.height
                while (x < size.width) {
                    drawLine(Color.White.copy(alpha = .06f), Offset(x, size.height), Offset(x + size.height * .6f, 0f), strokeWidth = w)
                    x += step
                }
            }
            .padding(horizontal = 24.dp, vertical = 22.dp).testTag("dex-progress"),
    ) {
        Text(stringResource(Res.string.sv3a_dex_collected), color = Color.White.copy(alpha = .88f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontFamily = StepUpFonts.numbers, fontSize = 60.sp, fontWeight = FontWeight.SemiBold)) { append("$owned") }
                withStyle(SpanStyle(fontFamily = StepUpFonts.numbers, fontSize = 28.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = .75f))) {
                    append(" / $total")
                }
            },
            color = Color.White, style = TextStyle(lineHeight = 1.1.em),
        )
        Spacer(Modifier.height(14.dp))
        V3Bar(owned.toFloat() / total.coerceAtLeast(1), Color.White, height = 10.dp, track = Color.White.copy(alpha = .25f))
    }
}

/** 거르기 칩 — 고른 칩은 진한 알약(어두운 테마는 흰 알약), 나머지는 흰 알약 + 옅은 선 */
@Composable
private fun DexChip(label: String, count: String?, selected: Boolean, tag: String, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    val onBg = if (c.dark) Color.White else Color(0xFF0E1424)
    val onInk = if (c.dark) Color(0xFF0E1424) else Color.White
    Row(
        Modifier.heightIn(min = 44.dp).clip(shape).background(if (selected) onBg else c.card, shape)
            .then(if (selected) Modifier else Modifier.border(1.dp, if (c.dark) c.separator else Color(0xFFE1E5EC), shape))
            .feedbackClickable(role = Role.Tab, onClick = onClick)
            .semantics { this.selected = selected }
            .padding(horizontal = 18.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, color = if (selected) onInk else c.secondaryLabel, fontSize = 15.sp, fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold)
        if (count != null) {
            Spacer(Modifier.width(6.dp))
            Text(count, color = if (selected) onInk else c.secondaryLabel, fontFamily = StepUpFonts.numbers, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

/** 도감 한 칸 — 새 도감의 모델 하나 */
private data class DexSlot(val model: ShoeCatalog.Model) {
    val key: String get() = "M:${model.id}"
    val rarity: Rarity get() = model.rarity
}

/** 새 도감에 있는 등급 — 레어 · 에픽 · 레전더리(일반은 첫 신발뿐이라 도감에 없다) */
private val DexRarities: List<Rarity> = ShoeCatalog.models.map { it.rarity }.distinct().sortedBy { it.ordinal }

/** 70칸 전체 — 번호 차례(레어 → 에픽 → 레전더리) */
private fun dexSlots(): List<DexSlot> = ShoeCatalog.models.map(::DexSlot)

/**
 * 도감 한 칸 — 가진 모델은 그림 · 이름(누르면 그 신발), 없는 모델은 회색 그림자 + "아직 없어요".
 *
 * @param sneaker 가지고 있으면 그 신발, 없으면 null
 */
@Composable
private fun DexCell(
    slot: DexSlot,
    sneaker: Sneaker?,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val c = StepUpUi.colors
    val hasIt = sneaker != null
    // 없는 칸을 그릴 견본. 스탯은 쓰지 않으므로 기본값으로 둔다.
    val sample = remember(slot, sneaker) {
        sneaker ?: Sneaker(
            id = -1,
            // 속성 · 변형은 쓰지 않는다 — 그림 · 이름은 모델 번호로 고른다
            faction = Faction.WIND,
            rarity = slot.rarity,
            variant = 0,
            level = 1,
            mintNumber = 0,
            luck = 1.0,
            comfort = 1.0,
            durability = 100,
            equipped = false,
            acquiredAt = 0,
            modelId = slot.model.id,
        )
    }
    val shape = RoundedCornerShape(22.dp)
    val name = sample.variantLabel()
    val missing = stringResource(Res.string.sv3a_dex_missing)
    val rarityName = slot.rarity.label()
    Column(
        modifier = modifier
            .then(
                if (hasIt) Modifier.v3Card(shape)
                else Modifier.clip(shape).background(c.card.copy(alpha = if (c.dark) .5f else .6f), shape)
                    .border(1.dp, if (c.dark) c.separator else Color(0xFFE6E9F0), shape),
            )
            .then(if (hasIt) Modifier.feedbackClickable(role = Role.Button, onClick = onClick) else Modifier)
            .semantics(mergeDescendants = true) { contentDescription = joinShown(name, if (hasIt) rarityName else missing) }
            .padding(8.dp)
            .testTag("dex-cell-${slot.model.id}"),
    ) {
        Box(
            Modifier.fillMaxWidth().aspectRatio(1.4f).clip(RoundedCornerShape(16.dp))
                .background(if (hasIt) c.fill else Color.Transparent),
            contentAlignment = Alignment.Center,
        ) {
            ShoeArtThumbnail(
                sample,
                Modifier.fillMaxSize().padding(6.dp)
                    .then(if (hasIt) Modifier else Modifier.silhouette(if (c.dark) Color(0xFF3A4458) else Color(0xFFD3D6DC))),
                failedTint = c.tertiaryLabel,
            )
        }
        Spacer(Modifier.height(8.dp))
        Text(
            if (hasIt) name else missing,
            color = if (hasIt) c.label else c.tertiaryLabel, fontSize = 15.sp, fontWeight = if (hasIt) FontWeight.Bold else FontWeight.SemiBold,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp),
        )
    }
}
