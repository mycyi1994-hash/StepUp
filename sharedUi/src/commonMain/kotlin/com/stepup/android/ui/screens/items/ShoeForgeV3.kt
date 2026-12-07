package com.stepup.android.ui.screens.items

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.ForgeBar
import com.stepup.android.domain.ForgeMaterialBlock
import com.stepup.android.domain.ForgeXp
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.XpMaterial
import com.stepup.android.domain.XpPreview
import com.stepup.android.domain.XpQuote
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.ShoeGradeBadge
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.label
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts

/*
 * 경험치 강화 3판(2026-12-01 신발 탭 시안 08) — 흰 카드 안 경험치 고리(지금 + 넣을 몫) · 신발 · Lv · %, 오른쪽 위 "다음 레벨까지 N" ·
 * 넣을 신발 줄(그림 · 이름 · 등급 · Lv · +경험치 · 체크). 값은 모두 서버(forge_xp_materials · forge_xp_quote) — 견적이 오기 전에는
 * 서버가 준 재료 값만 더한다. 재료 규칙(내구도 가득 · 신은 신발 아님)은 서버 그대로이고 막힌 신발은 까닭과 함께 흐리게.
 */

/** "1,007" — 경험치 점수(1켤레값 = 1,000점) */
internal fun formatXp(points: Long): String = "${com.stepup.android.domain.formatGrouped((points).toLong())}"

/**
 * 대상 카드 — 이름 · 등급(왼쪽 위), 다음 레벨까지(오른쪽 위), 고리 안 신발 · Lv · "39.7% → 73.0%", 아래 "넣으면 최소 +N%".
 * [pickedGain] 은 고른 재료 값의 합(서버 값, 견적이 있으면 견적의 gain).
 */
@Composable
internal fun XpTargetCard(shoe: Sneaker?, bar: ForgeBar, maxLevel: Int, quote: XpQuote?, preview: XpPreview?, pickedGain: Long) {
    val c = StepUpUi.colors
    val nowText = bar.shownTenths?.let(ForgeXp::formatPct) ?: stringResource(Res.string.upg_rate_unknown)
    val (after, afterFraction) = when {
        quote != null && quote.levels > 0 ->
            (if (quote.after.maxed) stringResource(Res.string.upg_level_of, quote.after.level, maxLevel)
            else stringResource(Res.string.v13_upg_after_level, quote.after.level, ForgeXp.formatPct(quote.after.shownTenths ?: 0))) to 1f
        quote != null -> quote.after.shownTenths?.let(ForgeXp::formatPct) to quote.after.fraction
        preview != null -> (if (preview.fills) stringResource(Res.string.fxp_bar_level_up) else ForgeXp.formatPct(preview.afterTenths)) to
            (if (preview.fills) 1f else preview.afterTenths / 1000f)
        else -> null to null
    }
    val value = if (after != null) "$nowText → $after" else nowText
    val caption = when {
        quote != null && quote.levels > 0 -> null
        quote != null -> stringResource(Res.string.fxp_bar_after_min, ForgeXp.formatGain(ForgeXp.tenths(quote.gain, bar.need) ?: 0))
        preview != null -> stringResource(Res.string.fxp_bar_after_min, ForgeXp.formatGain(preview.gainTenths))
        else -> null
    }
    // 다음 레벨까지 남은 점수 — 고른 재료까지 넣은 뒤(대성공 없이). 통이 차면(레벨업) · 만렙이면 없다
    val remaining = bar.need?.let { need -> need.toLong() - bar.xp - (quote?.gain?.toLong() ?: pickedGain) }?.takeIf { it > 0 }
    val label = stringResource(Res.string.fxp_bar_title)
    Column(
        Modifier.fillMaxWidth().careCard(26.dp).padding(horizontal = 20.dp, vertical = 18.dp)
            .semantics(mergeDescendants = true) { contentDescription = "$label $value" }
            .testTag("upgrade-xp-bar"),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                if (shoe != null) {
                    Text(shoe.shoeName(), style = StepUpUi.type.rowTitle.copy(fontSize = 19.sp), color = c.label, maxLines = 2,
                        overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("care-shoe-name"))
                    Spacer(Modifier.height(6.dp))
                    ShoeGradeBadge(shoe.tier, decorative = true)
                }
            }
            if (remaining != null) {
                Column(horizontalAlignment = Alignment.End, modifier = Modifier.testTag("upgrade-xp-remaining")) {
                    Text(stringResource(Res.string.sv3c_forge_next), color = c.secondaryLabel, fontSize = 14.sp, fontFamily = StepUpFonts.sans,
                        fontWeight = FontWeight.SemiBold)
                    Text(numberText(formatXp(remaining), 20.sp, c.label))
                }
            }
        }
        Box(Modifier.fillMaxWidth().padding(top = 4.dp), contentAlignment = Alignment.Center) {
            Box(Modifier.size(236.dp), contentAlignment = Alignment.Center) {
                CareRing(
                    now = bar.fraction, after = afterFraction,
                    nowBrush = Brush.linearGradient(listOf(XpViolet, XpBlue)),
                    afterBrush = SolidColor(XpViolet.copy(alpha = if (c.dark) .38f else .26f)),
                    modifier = Modifier.size(236.dp), stroke = 16.dp,
                )
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    if (shoe != null) {
                        ShoeArtThumbnail(shoe, Modifier.size(width = 150.dp, height = 96.dp), failedTint = c.tertiaryLabel, sample = ShoeArtFull)
                    }
                    Text(numberText(stringResource(Res.string.upg_level, bar.level), 30.sp, c.label, unitScale = 1f),
                        modifier = Modifier.testTag("care-shoe-level"))
                    Text(
                        numberText(value, 16.sp, if (after != null) XpViolet else c.secondaryLabel, unitScale = .9f),
                        textAlign = TextAlign.Center, maxLines = 2, modifier = Modifier.width(170.dp).testTag("upgrade-xp-value"),
                    )
                }
            }
        }
        if (caption != null) {
            Text(caption, color = c.secondaryLabel, fontSize = 13.sp, fontFamily = StepUpFonts.sans, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp).testTag("upgrade-xp-caption"))
        }
    }
}

/** 넣을 신발 한 줄 — 그림 · 이름 · 등급 · Lv, 오른쪽 +경험치(서버 값) · 체크. 못 넣는 신발은 흐리게 + 까닭 */
@Composable
internal fun XpMaterialRowV3(
    material: XpMaterial,
    selected: Boolean,
    full: Boolean,
    precious: Boolean,
    blockText: String?,
    max: Int,
    onClick: () -> Unit,
) {
    val c = StepUpUi.colors
    val shoe = material.shoe
    val usable = material.usable
    val gain = "+" + formatXp(material.value.toLong())
    val stateText = when {
        blockText != null -> blockText
        selected -> stringResource(Res.string.upg_pick_selected)
        full -> stringResource(Res.string.fxp_row_full, max)
        else -> stringResource(Res.string.upg_pick_not_selected)
    }
    val description = stringResource(Res.string.fxp_row_cd, shoe.shoeName(), shoe.tier.label(), shoe.level, if (usable) gain else stateText)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 84.dp)
            .careCard(22.dp, selected = if (selected) XpViolet else null)
            .feedbackClickable(enabled = (usable && !full) || selected, role = Role.Checkbox, onClick = onClick)
            .semantics(mergeDescendants = true) { this.selected = selected; stateDescription = stateText; contentDescription = description }
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .testTag("xp-row-${shoe.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ShoeThumbBox(shoe, Modifier.width(92.dp).height(64.dp).alpha(if (usable || selected) 1f else .45f))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f).alpha(if (usable || selected) 1f else .55f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(shoe.shoeName(), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, maxLines = 1,
                overflow = TextOverflow.Ellipsis)
            Row(verticalAlignment = Alignment.CenterVertically) {
                ShoeGradeBadge(shoe.tier, decorative = true)
                Spacer(Modifier.width(8.dp))
                Text(numberText(stringResource(Res.string.upg_level, shoe.level), 16.sp, c.secondaryLabel, unitScale = 1f, weight = FontWeight.SemiBold))
            }
            if (blockText == null && precious) {
                Text(stringResource(Res.string.fxp_precious_tag), color = XpViolet, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    fontFamily = StepUpFonts.sans, maxLines = 1, modifier = Modifier.testTag("xp-precious-${shoe.id}"))
            }
        }
        Spacer(Modifier.width(8.dp))
        if (blockText != null) {
            Text(blockText, color = c.secondaryLabel, fontSize = 13.sp, fontFamily = StepUpFonts.sans, fontWeight = FontWeight.SemiBold,
                maxLines = 2, textAlign = TextAlign.End, modifier = Modifier.width(84.dp).testTag("xp-block-${shoe.id}"))
        } else {
            Text(numberText(gain, 19.sp, XpViolet), maxLines = 1, softWrap = false, modifier = Modifier.testTag("xp-gain-${shoe.id}"))
            Spacer(Modifier.width(12.dp))
            CheckDot(selected, XpViolet)
        }
    }
}

/** 막힌 신발의 까닭(서버 · 앱) — 없으면 null */
internal fun XpMaterial.blockOrNull(): ForgeMaterialBlock? = if (usable) null else (block ?: ForgeMaterialBlock.NO_VALUE)
