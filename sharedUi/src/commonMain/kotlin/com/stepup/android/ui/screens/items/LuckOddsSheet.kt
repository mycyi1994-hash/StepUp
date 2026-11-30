package com.stepup.android.ui.screens.items

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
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
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunDivider
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import androidx.compose.ui.text.intl.Locale

/*
 * 행운 확률 표(능력치 대격변, 서버 `luck_odds` 0131) — 세 순간(출발 · 줍기 · 보상) · 줍는 크기 · 줍는 것 · 손상 · 그 신발 등급의 특별 효과.
 * 숫자는 모두 서버 값(꾸준함 · 흐름 · 아깝다 게이지 전의 기본 값) — 앱은 확률을 지어내지 않는다. 못 읽으면 줄을 두지 않는다.
 */
@Composable
fun LuckOddsSheet(localShoeId: Long, onClose: () -> Unit) {
    val t = runTone()
    var odds by remember(localShoeId) { mutableStateOf<LuckOdds?>(null) }
    var loaded by remember(localShoeId) { mutableStateOf(false) }
    LaunchedEffect(localShoeId) {
        odds = runCatching { AppServices.statV5.odds(localShoeId) }.getOrNull()
        loaded = true
    }
    RunSheet(onDismiss = onClose, modifier = Modifier.testTag("luck-odds")) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(Res.string.v5_odds_title), style = runTextStyle(22.sp, t.text, FontWeight.ExtraBold))
            val o = odds
            if (o == null) {
                if (loaded) Text(stringResource(Res.string.v5_bottle_failed), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
            } else {
                Line(stringResource(Res.string.v5_odds_luck, num(o.luck)), bold = true)
                Line(stringResource(Res.string.v5_odds_start, pct(o.start)))
                Line(stringResource(Res.string.v5_odds_find, 5, pct(o.find)))
                Line(stringResource(Res.string.v5_odds_reward, pct(o.reward)))
                if (o.tiers.size == 3) Line(stringResource(Res.string.v5_odds_tiers, pct(o.tiers[0]), pct(o.tiers[1]), pct(o.tiers[2])))
                Line(stringResource(Res.string.v5_odds_daily, o.findDailyCap))
                Line(stringResource(Res.string.v5_odds_damage, num(o.damageMult)))
                RunDivider()
                Text(stringResource(Res.string.v5_odds_loot_head), style = runTextStyle(16.sp, t.text, FontWeight.Bold))
                listOf("S" to Res.string.v5_tier_s, "M" to Res.string.v5_tier_m, "L" to Res.string.v5_tier_l).forEach { (key, label) ->
                    val parts = o.loot[key].orEmpty().map { (what, p) -> lootName(what) + " " + pct(p) }
                    if (parts.isNotEmpty()) Line(stringResource(label) + " — " + parts.joinToString(" · "))
                }
                if (o.effects.isNotEmpty()) {
                    RunDivider()
                    Text(stringResource(Res.string.v5_odds_effects_head), style = runTextStyle(16.sp, t.text, FontWeight.Bold))
                    o.effects.forEach { e -> effectLine(e)?.let { Line(it) } }
                }
            }
            RunDivider()
            RunButton(stringResource(Res.string.care_done), onClose, modifier = Modifier.padding(top = 4.dp).testTag("luck-odds-close"))
        }
    }
}

@Composable
private fun Line(text: String, bold: Boolean = false) {
    val t = runTone()
    Text(text, style = runTextStyle(14.sp, if (bold) t.text else t.label, if (bold) FontWeight.Bold else FontWeight.Medium)
        .copy(fontFeatureSettings = "tnum"))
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
internal fun lootName(what: String): String = when {
    what.startsWith("XP") -> stringResource(Res.string.v5_loot_xp, "${com.stepup.android.domain.formatGrouped((what.removePrefix("XP").toIntOrNull() ?: 0).toLong())}")
    what == "SHARD1" -> stringResource(Res.string.v5_loot_shard1)
    what == "SHARD2" -> stringResource(Res.string.v5_loot_shard2)
    what == "BOX" -> stringResource(Res.string.v5_loot_box)
    else -> ItemKind.entries.firstOrNull { it.id == what }?.let { itemName(it) } ?: what
}

internal fun pct(v: Double): String = "${com.stepup.android.domain.formatFixed((v * 100).toDouble(), 1)}%"
private fun num(v: Double): String = if (v == kotlin.math.floor(v)) v.toLong().toString() else "${com.stepup.android.domain.formatFixed((v).toDouble(), 2)}"
