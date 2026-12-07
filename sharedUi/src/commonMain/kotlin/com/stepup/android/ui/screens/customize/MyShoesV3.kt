package com.stepup.android.ui.screens.customize

import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.ShoeTier
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.label
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.items.LevelText
import com.stepup.android.ui.screens.items.StatValueText
import com.stepup.android.ui.screens.items.TierChip
import com.stepup.android.ui.screens.items.V3Bar
import com.stepup.android.ui.screens.items.V3StatKind
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.screens.items.shoeStage
import com.stepup.android.ui.screens.items.shoeStatsV3
import com.stepup.android.ui.screens.items.tierWash
import com.stepup.android.ui.screens.items.v3Card

/*
 * 내 신발 3판(2026-12-01 — docs/redesign/shoes-2026-12-01 의 01-mine).
 * 위 파란 무대에 지금 신은 신발(이름 · 등급 · Lv · 능력치 넷 · "신는 중"), 아래 보유 신발 목록 — 줄마다 그림 · 이름 · 등급 · Lv · 능력치 넷(작은 막대).
 * 값 · 정렬 · 거르기 · 고르기 · 수리 길은 예전 그대로(MyShoesReady 가 잇는다) — 모습만 바꿨다. 테스트 이름도 예전 것을 그대로 단다.
 */

/** 무대 — 지금 신은 신발. 누르면 그 신발 상세. 고칠 내구도가 있으면 내구도 칸 옆에 작은 수리 칩 */
@Composable
internal fun MineStage(shoe: Sneaker, rules: ShoeRules, canRepair: Boolean, onOpen: () -> Unit, onRepair: () -> Unit) {
    val stats = shoeStatsV3(shoe, rules)
    val shape = RoundedCornerShape(28.dp)
    val name = shoe.shoeName()
    val wearing = stringResource(Res.string.run_shoe_pick_wearing)
    val meta = joinShown(stringResource(Res.string.my_shoes_wearing), shoe.tier.label())
    Box(
        Modifier.padding(horizontal = StepUpUi.Gutter).fillMaxWidth().heightIn(min = 196.dp).clip(shape)
            .shoeStage(lightAt = Offset(.62f, .42f), ring = Offset(.70f, .86f), ringWidth = .19f)
            .feedbackClickable(role = Role.Button, onClick = onOpen)
            .testTag("shoe-hero"),
    ) {
        // 신발 그림 — 오른쪽, 무대 아래 고리 위에 뜬다
        ShoeArtThumbnail(
            shoe,
            Modifier.align(Alignment.BottomEnd).padding(end = 6.dp, bottom = 22.dp).fillMaxWidth(.56f).height(128.dp)
                .testTag("shoe-art"),
            failedTint = Color.White.copy(alpha = .6f), sample = ShoeArtFull,
        )
        Text(
            wearing, color = com.stepup.android.ui.screens.items.StageMid,
            fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1,
            modifier = Modifier.align(Alignment.TopEnd).padding(top = 16.dp, end = 16.dp).clip(RoundedCornerShape(50))
                .background(Color.White).padding(horizontal = 14.dp, vertical = 7.dp).testTag("shoe-tab-wearing"),
        )
        Column(Modifier.padding(start = 22.dp, top = 20.dp, bottom = 18.dp).fillMaxWidth(.5f)) {
            Text(
                name, color = Color.White, fontSize = if (name.length > 10) 20.sp else 24.sp, fontWeight = FontWeight.ExtraBold,
                lineHeight = 1.2.em, maxLines = 2, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("shoe-hero-name"),
            )
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                TierChip(
                    shoe.tier, onStage = true, small = true,
                    modifier = Modifier.testTag("shoe-card-tag").clearAndSetSemantics { text = AnnotatedString(meta) },
                )
                Spacer(Modifier.width(8.dp))
                LevelText(shoe.level, Color.White, 16.sp)
            }
            Spacer(Modifier.height(10.dp))
            // 능력치 넷 — 2 × 2(행운이 없으면 셋)
            stats.chunked(2).forEach { pair ->
                Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
                    pair.forEach { stat ->
                        Column(Modifier.weight(1f).testTag("shoe-stage-${stat.kind.name.lowercase()}")) {
                            Text(stat.label, color = Color.White.copy(alpha = .78f), fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                StatValueText(stat.value, 21.sp, if (stat.hot) Color(0xFFFFC2A8) else Color.White,
                                    Modifier.then(if (stat.kind == V3StatKind.DURABILITY) Modifier.testTag("shoe-bar-durability-value") else Modifier))
                                if (stat.kind == V3StatKind.DURABILITY && canRepair) {
                                    Spacer(Modifier.width(6.dp))
                                    StageRepairChip(onRepair)
                                }
                            }
                        }
                    }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

/** 무대 위 작은 수리 칩(흰 원 · 렌치) — 신발 상세를 거치지 않고 이 화면에서 수리 시트를 연다 */
@Composable
private fun StageRepairChip(onClick: () -> Unit) {
    val label = stringResource(Res.string.care_repair)
    Box(
        Modifier.size(28.dp).clip(CircleShape).background(Color.White.copy(alpha = .22f))
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }.testTag("shoe-durability-repair"),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Outlined.Build, null, tint = Color.White, modifier = Modifier.size(15.dp))
    }
}

/** "보유 신발 12" · 오른쪽 도감 · 정렬 */
@Composable
internal fun MineListHead(count: Int, sortLabel: String, onSort: () -> Unit, onOpenDex: (() -> Unit)?) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().padding(start = StepUpUi.Gutter, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).semantics(mergeDescendants = true) {}.testTag("shoe-owned-head"), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(Res.string.my_shoes_owned), color = c.label, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.semantics { heading() })
            Spacer(Modifier.width(8.dp))
            Text("$count", color = c.accentText, fontFamily = StepUpFonts.numbers, fontSize = 20.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.testTag("vault-count"))
        }
        if (onOpenDex != null) {
            Text(
                stringResource(Res.string.dex_title), color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
                modifier = Modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(10.dp)).feedbackClickable(role = Role.Button, onClick = onOpenDex)
                    .padding(horizontal = 10.dp, vertical = 10.dp).testTag("shoe-open-dex"),
            )
        }
        Row(
            Modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(10.dp)).feedbackClickable(role = Role.Button, onClick = onSort)
                .padding(horizontal = 10.dp).testTag("vault-sort"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(sortLabel, color = c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
            Icon(Icons.Filled.KeyboardArrowDown, null, tint = c.secondaryLabel, modifier = Modifier.size(20.dp))
        }
    }
}

/** 등급 칩 줄 — 전체 + 가진 갈래(실제 수). 고른 칩은 진한 알약(어두운 테마는 흰 알약) */
@Composable
internal fun MineChips(counts: List<TierCount>, selected: ShoeTier?, onPick: (ShoeTier?) -> Unit) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = StepUpUi.Gutter, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        counts.forEach { entry ->
            val on = entry.tier == selected
            val shape = RoundedCornerShape(50)
            val label = entry.tier?.label() ?: stringResource(Res.string.vault_filter_all)
            val onBg = if (c.dark) Color.White else Color(0xFF0E1424)
            val onInk = if (c.dark) Color(0xFF0E1424) else Color.White
            Row(
                Modifier.heightIn(min = 44.dp).clip(shape)
                    .background(if (on) onBg else c.card, shape)
                    .then(if (on) Modifier else Modifier.border(1.dp, if (c.dark) c.separator else Color(0xFFE1E5EC), shape))
                    .feedbackClickable(role = Role.Tab) { onPick(entry.tier) }
                    .semantics { this.selected = on }
                    .padding(horizontal = 18.dp).testTag("vault-filter-${entry.tier?.key ?: "all"}"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(label, color = if (on) onInk else c.secondaryLabel, fontSize = 15.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold)
                Spacer(Modifier.width(6.dp))
                Text("${entry.count}", color = if (on) onInk else c.secondaryLabel, fontFamily = StepUpFonts.numbers, fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/** 목록 한 줄 — 그림(등급 색 옅은 바탕) · 이름 · 등급 칩 · Lv · 능력치 넷(이름 · 값 · 작은 막대). 누르면 그 신발 상세 */
@Composable
internal fun MineRow(shoe: Sneaker, rules: ShoeRules, selected: Boolean, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val stats = shoeStatsV3(shoe, rules)
    val name = shoe.shoeName()
    val wearing = stringResource(Res.string.my_shoes_wearing)
    val dim = com.stepup.android.ui.screens.items.durabilityWornOut(shoe)
    val tierName = shoe.tier.label()
    Row(
        Modifier.padding(horizontal = StepUpUi.Gutter).fillMaxWidth().v3Card(RoundedCornerShape(22.dp))
            .then(if (selected) Modifier.border(2.dp, c.primary, RoundedCornerShape(22.dp)) else Modifier)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {
                this.selected = selected
                contentDescription = joinShown(name, tierName)
                if (shoe.equipped) stateDescription = wearing
            }
            .padding(14.dp).testTag("shoe-choice-${shoe.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(width = 88.dp, height = 88.dp).clip(RoundedCornerShape(18.dp)).background(tierWash(shoe.tier))) {
            ShoeArtThumbnail(shoe, Modifier.fillMaxSize().padding(6.dp).alpha(if (dim) .5f else 1f), failedTint = c.tertiaryLabel)
            if (shoe.equipped) {
                Box(
                    Modifier.align(Alignment.TopEnd).offset(x = 4.dp, y = (-4).dp).size(22.dp).clip(CircleShape).background(c.primary)
                        .border(2.dp, c.card, CircleShape).testTag("shoe-worn-badge"),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Filled.Check, null, tint = Color.White, modifier = Modifier.size(13.dp)) }
            }
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(name, color = c.label, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false))
                Spacer(Modifier.width(8.dp))
                TierChip(shoe.tier, small = true)
                Spacer(Modifier.width(8.dp))
                LevelText(shoe.level, c.secondaryLabel, 15.sp)
            }
            Spacer(Modifier.height(8.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                stats.forEach { stat ->
                    Column(Modifier.weight(1f).testTag("shoe-row-${stat.kind.name.lowercase()}-${shoe.id}")) {
                        Text(stat.label, color = c.secondaryLabel, fontSize = 12.sp, maxLines = 1, softWrap = false)
                        StatValueText(stat.value, 17.sp, if (stat.hot) c.live else c.label)
                        Spacer(Modifier.height(5.dp))
                        V3Bar(stat.fraction, stat.color, height = 4.dp)
                    }
                }
            }
        }
    }
}
