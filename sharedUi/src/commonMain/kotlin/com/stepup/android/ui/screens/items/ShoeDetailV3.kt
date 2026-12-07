package com.stepup.android.ui.screens.items

import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.nextLevelPercentText
import com.stepup.android.domain.nextLevelTenths
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.RunBackButton
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtLoad
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.bleedX
import com.stepup.android.ui.components.rememberShoeArt
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpDesign

/*
 * 신발 상세 3판(2026-12-01 — docs/redesign/shoes-2026-12-01 의 02-detail).
 * 위 가득 파란 무대(머리 · 신발 · 고리) + 아래 판: 이름 · 등급 칩 · Lv · No. · 레벨 고리(다음 레벨까지 %), 능력치 넷 막대(행운은 5판만 —
 * 누르면 행운 표), 수리 · 강화 · 포인트 · 이름 네 칸. 주 버튼(이 신발 신기)은 ShoeDetailContent 의 아래 줄이 그대로 맡는다.
 * 판매 · 신발 기록은 ⋯ 관리 시트에 그대로 있다. 값 · 막기 조건은 예전 상세와 같다.
 */

/** 아래 판을 위 무대에 [by] 만큼 겹쳐 올린다(빈 자리를 남기지 않게 높이도 그만큼 줄인다) */
private fun Modifier.pullUp(by: Dp): Modifier = layout { measurable, constraints ->
    val p = measurable.measure(constraints)
    val up = by.roundToPx()
    layout(p.width, (p.height - up).coerceAtLeast(0)) { p.place(0, -up) }
}

@Composable
internal fun DetailBodyV3(
    state: ShoeDetailState.Ready,
    care: ShoeCareStatus,
    artAttempt: Int,
    onRetryArt: () -> Unit,
    onShowUpgrade: () -> Unit,
    onShowRepair: () -> Unit,
    onOpenPoints: () -> Unit,
    onBack: () -> Unit,
    onRename: () -> Unit,
    onMore: () -> Unit,
    onInfo: () -> Unit,
    onLuck: () -> Unit,
) {
    val shoe = state.shoe
    val art by rememberShoeArt(shoe, ShoeArtFull, artAttempt)
    val failed = art == ShoeArtLoad.Failed
    val c = StepUpUi.colors
    val rules = rememberShoeRules()
    val screenHeight = with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() }.dp
    val stageHeight = (screenHeight * .36f).coerceIn(236.dp, 330.dp)
    Column(Modifier.fillMaxWidth()) {
        Box(
            Modifier.bleedX(StepUpDesign.Gutter).fillMaxWidth().height(stageHeight)
                .shoeStage(lightAt = Offset(.5f, .42f), ring = Offset(.5f, .80f), ringWidth = .32f),
        ) {
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                RunBackButton(onBack, tag = "shoe-detail-back", tint = Color.White)
                Text(
                    stringResource(Res.string.sdv_title), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                if (shoe.equipped) {
                    Text(
                        stringResource(Res.string.run_shoe_pick_wearing), color = StageMid, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White)
                            .padding(horizontal = 12.dp, vertical = 5.dp).testTag("shoe-detail-wearing"),
                    )
                }
                Box(
                    Modifier.size(48.dp).clip(CircleShape).feedbackClickable(role = Role.Button, onClick = onMore).testTag("shoe-more"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Filled.MoreHoriz, stringResource(Res.string.sdv_more), tint = Color.White, modifier = Modifier.size(26.dp))
                }
            }
            // 신발 — 무대 가운데, 고리 위. 누르면 이름 바꾸기(예전 카드와 같은 길)
            val renameLabel = stringResource(Res.string.v12_rename)
            Box(
                Modifier.align(Alignment.BottomCenter).padding(bottom = stageHeight * .14f).fillMaxWidth(.78f)
                    .height(stageHeight * .58f).clip(RoundedCornerShape(20.dp))
                    .feedbackClickable(role = Role.Button, onClick = onRename)
                    .semantics { contentDescription = renameLabel }
                    .testTag("shoe-name"),
                contentAlignment = Alignment.Center,
            ) {
                ShoeArtThumbnail(
                    shoe, Modifier.fillMaxSize().then(if (art is ShoeArtLoad.Ready) Modifier.testTag("shoe-art") else Modifier),
                    failedTint = Color.Transparent, sample = ShoeArtFull,
                )
                if (failed) {
                    Box(Modifier.matchParentSize().testTag("shoe-art-failed")) {
                        ArtFailed(onRetryArt, Modifier.align(Alignment.Center))
                    }
                }
            }
        }
        Column(
            Modifier.bleedX(StepUpDesign.Gutter).pullUp(28.dp)
                .clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)).background(c.background)
                .padding(horizontal = StepUpDesign.Gutter).padding(top = 20.dp),
        ) {
            // SD18 · SD19 — 결과가 안 정해진 강화 · 수리. 아래 값은 마지막으로 확인한 값이다
            if (care.upgradePending) {
                RunNotice(
                    stringResource(Res.string.care_pending_upgrade_title), body = stringResource(Res.string.care_pending_upgrade_body),
                    action = stringResource(Res.string.care_check_result), onAction = onShowUpgrade, tag = "shoe-upgrade-pending",
                )
                Spacer(Modifier.height(12.dp))
            }
            if (care.repairPending) {
                RunNotice(
                    stringResource(Res.string.care_pending_repair_title), body = stringResource(Res.string.care_pending_repair_body),
                    action = stringResource(Res.string.care_check_result), onAction = onShowRepair, tag = "shoe-repair-pending",
                )
                Spacer(Modifier.height(12.dp))
            }
            DetailHeadV3(shoe)
            Spacer(Modifier.height(14.dp))
            DetailStatCard(shoe, rules, onInfo = onInfo, onLuck = onLuck)
            Spacer(Modifier.height(12.dp))
            DetailTiles(shoe, rules, care, onShowRepair, onShowUpgrade, onOpenPoints, onRename)
        }
    }
}

/** 이름(크게) · 등급 칩 · Lv · No. 번호 — 오른쪽 레벨 고리 */
@Composable
private fun DetailHeadV3(shoe: Sneaker) {
    val c = StepUpUi.colors
    val name = shoe.shoeName()
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(
                name, color = c.label, fontSize = if (name.length > 12) 23.sp else 28.sp, fontWeight = FontWeight.ExtraBold,
                lineHeight = 1.2.em, maxLines = 2, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("shoe-detail-name"),
            )
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                TierChip(shoe.tier, modifier = Modifier.testTag("shoe-grade"))
                Spacer(Modifier.width(10.dp))
                LevelText(shoe.level, c.secondaryLabel, 20.sp)
            }
            Spacer(Modifier.height(6.dp))
            Text(
                formatShoeNumber(shoe.mintNumber).replace("No. ", "No."), color = c.tertiaryLabel, fontFamily = StepUpFonts.numbers,
                fontSize = 16.sp, fontWeight = FontWeight.Medium, modifier = Modifier.testTag("shoe-card-no"),
            )
        }
        Spacer(Modifier.width(12.dp))
        LevelRing(shoe)
    }
}

/** 레벨 고리 — 다음 레벨까지 채운 양(서버 강화 경험치). 모르면 고리만, 만렙이면 가득 */
@Composable
private fun LevelRing(shoe: Sneaker) {
    val c = StepUpUi.colors
    val tenths = shoe.nextLevelTenths
    val fraction = when {
        tenths != null -> tenths / 1000f
        shoe.level >= shoe.maxLevel -> 1f
        else -> 0f
    }
    val percent = shoe.nextLevelPercentText
    val track = c.fill
    Box(Modifier.size(92.dp).testTag("shoe-level-ring"), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = 8.dp.toPx()
            val inset = stroke / 2f
            val arcSize = Size(size.width - stroke, size.height - stroke)
            drawArc(track, -90f, 360f, false, topLeft = Offset(inset, inset), size = arcSize, style = Stroke(stroke))
            if (fraction > 0f) {
                drawArc(
                    Brush.sweepGradient(listOf(V3Comfort, StageLight, V3Comfort)), -90f, 360f * fraction.coerceIn(0f, 1f), false,
                    topLeft = Offset(inset, inset), size = arcSize, style = Stroke(stroke, cap = StrokeCap.Round),
                )
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text("Lv.${shoe.level}", color = c.label, fontFamily = StepUpFonts.numbers, fontSize = 22.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.testTag("shoe-cell-level-value"))
            if (percent != null) {
                Text(numberWithUnit(percent, "%", 15.sp, unitScale = .85f), color = c.secondaryLabel)
            }
        }
    }
}

/** 능력치 넷 — 이름 · 막대 · 값. 행운 줄은 행운 표를 열고, 나머지는 능력치 시트를 연다 */
@Composable
private fun DetailStatCard(shoe: Sneaker, rules: com.stepup.android.domain.ShoeRules, onInfo: () -> Unit, onLuck: () -> Unit) {
    val c = StepUpUi.colors
    val stats = shoeStatsV3(shoe, rules)
    Column(Modifier.fillMaxWidth().v3Card(RoundedCornerShape(24.dp)).padding(horizontal = 20.dp, vertical = 2.dp).testTag("shoe-stat-cells")) {
        stats.forEachIndexed { i, stat ->
            if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
            val tag = "shoe-cell-" + stat.kind.name.lowercase()
            Row(
                Modifier.fillMaxWidth().heightIn(min = 49.dp).clip(RoundedCornerShape(10.dp))
                    .feedbackClickable(role = Role.Button, onClick = if (stat.kind == V3StatKind.LUCK) onLuck else onInfo)
                    .testTag(tag),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stat.label, color = c.secondaryLabel, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
                    modifier = Modifier.width(78.dp))
                Box(Modifier.weight(1f).padding(end = 18.dp)) { V3Bar(stat.fraction, stat.color, Modifier.testTag("$tag-bar"), height = 8.dp) }
                StatValueText(stat.value, 21.sp, if (stat.hot) c.live else c.label, Modifier.testTag("$tag-value"))
            }
        }
    }
}

/** 수리 · 강화 · 포인트 · 이름 네 칸 — 못 쓰면 흐리게. 포인트는 나눌 수가 있으면 작은 수 */
@Composable
private fun DetailTiles(
    shoe: Sneaker,
    rules: com.stepup.android.domain.ShoeRules,
    care: ShoeCareStatus,
    onRepair: () -> Unit,
    onUpgrade: () -> Unit,
    onPoints: () -> Unit,
    onRename: () -> Unit,
) {
    val c = StepUpUi.colors
    // 5판 — 행운에 나눈 포인트까지 빼야 서버의 남은 포인트와 같다
    val luckPoints = com.stepup.android.domain.StatV5Live.state.collectAsState().value?.shoe(shoe.id)?.pointsLuck ?: 0
    val entry = pointsEntryOf(shoe, luckPoints)
    val available = pointsAvailable(shoe)
    val pointsOn = !care.busy && available && (entry is PointsEntry.Free || entry == PointsEntry.Respec)
    val urgent = repairUrgent(shoe, rules)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        DetailTile(
            Icons.Outlined.Build, stringResource(Res.string.v12_repair_short), enabled = repairable(shoe) && !care.busy,
            tint = if (urgent && repairable(shoe)) V3Low else null, tag = "shoe-durability-repair", onClick = onRepair,
            modifier = Modifier.weight(1f),
        )
        DetailTile(
            Icons.Outlined.StarOutline,
            stringResource(if (care.upgradePending) Res.string.upg_action_check else Res.string.sv3a_tile_upgrade),
            enabled = !care.repairPending, tag = "shoe-upgrade-open", onClick = onUpgrade, modifier = Modifier.weight(1f),
        )
        DetailTile(
            Icons.Outlined.AddCircleOutline, stringResource(Res.string.sv3a_tile_points), enabled = pointsOn,
            badge = (entry as? PointsEntry.Free)?.free?.takeIf { pointsOn }, tag = "shoe-care-points", onClick = onPoints,
            modifier = Modifier.weight(1f),
        )
        DetailTile(
            Icons.Outlined.Edit, stringResource(Res.string.sv3a_tile_name), enabled = true, tag = "shoe-rename", onClick = onRename,
            modifier = Modifier.weight(1f),
        )
    }
    // 포인트를 나누지 못하는 까닭 — 결과 확인 중 · 판매 중 · 체인(한 줄)
    if (entry != PointsEntry.None && (entry is PointsEntry.Free || entry == PointsEntry.Respec) && !pointsOn) {
        val note = when {
            care.busy -> stringResource(Res.string.care_busy_note)
            !available -> careBlockText(if (shoe.server?.status != "OWNED") CareBlock.LISTED else CareBlock.ON_CHAIN)
            else -> null
        }
        if (note != null) {
            Text(note, color = c.secondaryLabel, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp, start = 4.dp).testTag("shoe-points-note"))
        }
    }
}

@Composable
private fun DetailTile(
    icon: ImageVector,
    label: String,
    enabled: Boolean,
    tag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tint: Color? = null,
    badge: Int? = null,
) {
    val c = StepUpUi.colors
    val ink = tint ?: c.accentText
    Column(
        modifier.heightIn(min = 84.dp).v3Card(RoundedCornerShape(20.dp))
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .alpha(if (enabled) 1f else .45f)
            .padding(vertical = 11.dp, horizontal = 4.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box {
            Box(
                Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(ink.copy(alpha = if (c.dark) .18f else .09f)),
                contentAlignment = Alignment.Center,
            ) { Icon(icon, null, tint = ink, modifier = Modifier.size(22.dp)) }
            if (badge != null) {
                Text(
                    "$badge", color = Color.White, fontFamily = StepUpFonts.numbers, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.align(Alignment.TopEnd).offset(x = 8.dp, y = (-6).dp).size(22.dp).clip(CircleShape)
                        .background(V3Low).padding(top = 2.dp),
                )
            }
        }
        Spacer(Modifier.height(7.dp))
        Text(label, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 2, textAlign = TextAlign.Center,
            lineHeight = 1.2.em)
    }
}
