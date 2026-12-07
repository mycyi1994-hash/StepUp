package com.stepup.android.ui.screens.items

import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.DirectionsRun
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.MonetizationOn
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material3.Icon
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.Role
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.em
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.LuckEffect
import com.stepup.android.domain.LuckOdds
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import androidx.compose.ui.text.intl.Locale
import com.stepup.android.ui.components.joinShown

/*
 * 행운 표(능력치 대격변, 서버 `luck_odds` 0131 — 2026-12-01 3판 시안 10-luck).
 * 위 행운 값 카드, 네 줄(출발 행운 · 줍기 · 보상 행운 · 크루 행운 — 크루 러닝에서는 확률이 아니라 늘 발동), 아래 줍는 크기 · 줍는 것 · 손상 ·
 * 그 신발 등급의 특별 효과. 숫자는 모두 서버 값(꾸준함 · 흐름 · 아깝다 게이지 전의 기본 값) — 앱은 확률을 지어내지 않는다. 못 읽으면 줄을 두지 않는다.
 * 들어오는 곳: 신발 상세의 행운 줄 · 포인트 시트의 "행운 확률 보기".
 */
@Composable
fun LuckOddsSheet(localShoeId: Long, onClose: () -> Unit) {
    var odds by remember(localShoeId) { mutableStateOf<LuckOdds?>(null) }
    var loaded by remember(localShoeId) { mutableStateOf(false) }
    LaunchedEffect(localShoeId) {
        odds = runCatching { AppServices.statV5.odds(localShoeId) }.getOrNull()
        loaded = true
    }
    RunSheet(onDismiss = onClose, modifier = Modifier.testTag("luck-odds")) {
        LuckOddsContent(odds, loaded, onClose)
    }
}

/** [LuckOddsSheet] 의 안 — 화면 검사가 창 없이 그린다 */
@Composable
internal fun ColumnScope.LuckOddsContent(odds: LuckOdds?, loaded: Boolean, onClose: () -> Unit) {
    val t = runTone()
    val c = StepUpUi.colors
    Text(
        stringResource(Res.string.v5_stat_luck), style = runTextStyle(24.sp, t.text, FontWeight.ExtraBold),
        modifier = Modifier.fillMaxWidth().padding(end = 48.dp).semantics { heading() },
    )
    Spacer(Modifier.height(16.dp))
    Column(Modifier.weight(1f, fill = false).fillMaxWidth().verticalScroll(rememberScrollState())) {
        val o = odds
        if (o == null) {
            if (loaded) Text(stringResource(Res.string.v5_odds_failed), style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                modifier = Modifier.testTag("luck-odds-failed"))
        } else {
            LuckValueCard(o.luck)
            Spacer(Modifier.height(10.dp))
            OddsRow(Icons.AutoMirrored.Outlined.DirectionsRun, LuckStart, stringResource(Res.string.sv3a_luck_start), stringResource(Res.string.sv3a_luck_start_when), o.start, "luck-odds-start")
            OddsDivider()
            OddsRow(Icons.Outlined.StarOutline, LuckFind, stringResource(Res.string.sv3a_luck_find), stringResource(Res.string.sv3a_luck_find_when, 5), o.find, "luck-odds-find")
            OddsDivider()
            OddsRow(Icons.Outlined.MonetizationOn, LuckReward, stringResource(Res.string.sv3a_luck_reward), stringResource(Res.string.sv3a_luck_reward_when), o.reward, "luck-odds-reward")
            OddsDivider()
            // 크루 러닝에서는 확률이 아니라 늘 발동한다(기획서 7.5장 — 서버도 굴리지 않는다)
            OddsRow(Icons.Outlined.Groups, LuckCrew, stringResource(Res.string.sv3a_luck_crew), stringResource(Res.string.sv3a_luck_crew_when), 1.0, "luck-odds-crew")
            // 그 밖의 값 — 줍는 크기 · 하루 줍기 · 손상 · 줍는 것 · 특별 효과(모두 서버 값). 접어 두고 "자세히 보기"로 연다
            var more by remember { mutableStateOf(false) }
            Row(
                Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
                    .feedbackClickable(role = Role.Button) { more = !more }
                    .padding(horizontal = 4.dp).testTag("luck-odds-more-toggle"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(Res.string.run_details_more), color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f))
                Icon(if (more) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown, null, tint = c.secondaryLabel,
                    modifier = Modifier.size(20.dp))
            }
            if (more) Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.fill).padding(horizontal = 16.dp, vertical = 12.dp)
                    .testTag("luck-odds-more"),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                if (o.tiers.size == 3) Line(stringResource(Res.string.v5_odds_tiers, pct(o.tiers[0]), pct(o.tiers[1]), pct(o.tiers[2])))
                Line(stringResource(Res.string.v5_odds_daily, o.findDailyCap))
                Line(stringResource(Res.string.v5_odds_damage, num(o.damageMult)))
                val loot = listOf("S" to Res.string.v5_tier_s, "M" to Res.string.v5_tier_m, "L" to Res.string.v5_tier_l).mapNotNull { (key, label) ->
                    val parts = o.loot[key].orEmpty().map { (what, p) -> lootName(what) + " " + pct(p) }
                    if (parts.isEmpty()) null else stringResource(Res.string.cj_label_value, stringResource(label), parts.joinShown())
                }
                if (loot.isNotEmpty()) {
                    Text(stringResource(Res.string.v5_odds_loot_head), style = runTextStyle(15.sp, t.text, FontWeight.Bold), modifier = Modifier.padding(top = 4.dp))
                    loot.forEach { Line(it) }
                }
                if (o.effects.isNotEmpty()) {
                    Text(stringResource(Res.string.v5_odds_effects_head), style = runTextStyle(15.sp, t.text, FontWeight.Bold), modifier = Modifier.padding(top = 4.dp))
                    o.effects.forEach { e -> effectLine(e)?.let { Line(it) } }
                }
            }
        }
    }
    Spacer(Modifier.height(16.dp))
    PrimaryButton(stringResource(Res.string.v13_items_done), onClose, arrow = false, modifier = Modifier.fillMaxWidth().testTag("luck-odds-close"))
}

private val LuckStart = Color(0xFF2453E6)
private val LuckFind = Color(0xFF7B5CFF)
private val LuckReward = Color(0xFF16B27F)
private val LuckCrew = Color(0xFFE39B1D)

/** 이 신발의 행운 — 주황 카드 · 큰 숫자 · 오른쪽 별 */
@Composable
private fun LuckValueCard(luck: Double) {
    val shape = RoundedCornerShape(24.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape)
            .background(Brush.horizontalGradient(listOf(Color(0xFFF5B33A), Color(0xFFE39B1D))), shape)
            .padding(start = 22.dp, end = 18.dp, top = 18.dp, bottom = 18.dp).testTag("luck-odds-value"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(Res.string.sv3a_luck_card), color = Color.White.copy(alpha = .9f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(num(luck), color = Color.White, fontFamily = StepUpFonts.numbers, fontSize = 46.sp, fontWeight = FontWeight.SemiBold,
                lineHeight = 1.1.em)
        }
        Box(Modifier.size(72.dp).clip(CircleShape).background(Color.White.copy(alpha = .22f)), contentAlignment = Alignment.Center) {
            Icon(Icons.Outlined.StarOutline, null, tint = Color.White, modifier = Modifier.size(36.dp))
        }
    }
}

/** 한 줄 — 색 칸 아이콘 · 이름 · 언제 · 막대(확률 그대로) · 오른쪽 % */
@Composable
private fun OddsRow(icon: ImageVector, color: Color, title: String, sub: String, p: Double, tag: String) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(48.dp).clip(RoundedCornerShape(15.dp)).background(color), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = Color.White, modifier = Modifier.size(26.dp))
        }
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Text(sub, color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.Medium)
            Spacer(Modifier.height(8.dp))
            V3Bar(p.toFloat(), color, Modifier.padding(end = 14.dp), height = 7.dp)
        }
        Text(numberWithUnit(pctShort(p), "%", 24.sp, unitScale = .9f), color = color, modifier = Modifier.testTag("$tag-value"))
    }
}

@Composable
private fun OddsDivider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(StepUpUi.colors.separator))
}

/** 0.12 → "12" · 0.085 → "8.5" — 소수 한 자리까지, 끝의 .0 은 뺀다 */
internal fun pctShort(v: Double): String {
    val s = "${com.stepup.android.domain.formatFixed((v * 100).toDouble(), 1)}"
    return if (s.endsWith(".0")) s.dropLast(2) else s
}

@Composable
private fun Line(text: String) {
    val t = runTone()
    Text(text, style = runTextStyle(13.sp, t.label, FontWeight.Medium).copy(fontFeatureSettings = "tnum"))
}

@Composable
private fun effectLine(e: LuckEffect): String? = when (e.kind) {
    "CRIT" -> stringResource(Res.string.v5_eff_crit, pct(e.chance), num(e.size))
    "XP_RUN" -> stringResource(Res.string.v5_eff_xp_run, pct(e.chance), num(e.size))
    "BONUS_POINT" -> stringResource(Res.string.v5_eff_bonus, pct(e.chance), num(e.size))
    "AWAKEN" -> stringResource(Res.string.v5_eff_awaken, pct(e.chance), pct(e.size))
    "LIMIT" -> stringResource(Res.string.v5_eff_limit, pct(e.chance), e.count ?: 0, e.cap ?: 16)
    else -> null
}

/** "XP300" · "SHARD1" · "BOX" · 아이템 종류 */
@Composable
fun lootName(what: String): String = when {
    what.startsWith("XP") -> stringResource(Res.string.v5_loot_xp, "${com.stepup.android.domain.formatGrouped((what.removePrefix("XP").toIntOrNull() ?: 0).toLong())}")
    what == "SHARD1" -> stringResource(Res.string.v5_loot_shard1)
    what == "SHARD2" -> stringResource(Res.string.v5_loot_shard2)
    what == "BOX" -> stringResource(Res.string.v5_loot_box)
    else -> ItemKind.entries.firstOrNull { it.id == what }?.let { itemName(it) } ?: what
}

fun pct(v: Double): String = "${com.stepup.android.domain.formatFixed((v * 100).toDouble(), 1)}%"
private fun num(v: Double): String = if (v == kotlin.math.floor(v)) v.toLong().toString() else "${com.stepup.android.domain.formatFixed((v).toDouble(), 2)}"
