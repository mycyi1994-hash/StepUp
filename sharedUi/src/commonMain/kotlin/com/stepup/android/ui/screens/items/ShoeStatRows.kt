package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.material3.Text
import com.stepup.ui.res.*
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.customize.BarStat
import com.stepup.android.ui.screens.customize.StatUnit
import com.stepup.android.ui.screens.customize.statBars

/*
 * 신발 능력치 줄 — 효율 · 착화감 · 내구도(2026-11-29 사용자 "내구도만 보이는 곳이 많은데 모든 스탯이 다 보여야 함").
 * 값 · 막대는 신발 상세와 같은 셈(statBars — 효율 · 착화감은 지수, 막대 끝은 그 등급에서 가장 잘 뽑힌 새 신발 · 내구도는 분).
 * 러닝 홈 카드 · 출발 전 신발 확인은 [ShoeStatRows], 신발 탭 격자 칸처럼 좁은 곳은 [ShoeStatRows] `compact`.
 * 능력치 대격변(서버 0130)을 켠 뒤면 행운 줄이 하나 더 붙고, 착화감은 "이 러닝 SUP +%"(서버 값), 손상된 신발은 내구도 자리에 "손상".
 * 꺼져 있으면(또는 서버에 0130 이 없으면) 지금 셋 그대로.
 */

val EfficiencyBarColor = Color(0xFF3D74FA)
val ComfortBarColor = Color(0xFF8B5CF6)
val LuckBarColor = Color(0xFF22C55E)
private val LowOrange = Color(0xFFFF7A1A)

@Composable
fun ShoeStatRows(
    shoe: Sneaker,
    rules: ShoeRules,
    modifier: Modifier = Modifier,
    /** 좁은 칸(격자) — 글자 작게, 내구도는 남은 분만 */
    compact: Boolean = false,
    /** 내구도 줄 오른쪽 끝(수리 칩 등) — 넓은 모양에서만 */
    durabilityTrailing: (@Composable () -> Unit)? = null,
    /** 보일 능력치 — 내구도 칸을 따로 그리는 화면(출발 전 신발 확인)은 효율 · 착화감만 */
    only: Set<BarStat> = BarStat.entries.toSet(),
    /** 5판의 행운 줄 — 내구도만 따로 그리는 곳은 끈다 */
    luck: Boolean = only.size > 1,
    /** 러닝 홈 카드(2026-12-02 시안 C1) — 내구도 줄을 "신발 수명 94%"로(분 대신 남은 비율). 출발 전 점검 등 다른 곳은 분 그대로 */
    durabilityAsLife: Boolean = false,
) {
    val c = StepUpUi.colors
    val bars = statBars(shoe, rules).filter { it.stat in only }
    val v5 = StatV5Live.state.collectAsState().value?.shoe(shoe.id)
    val urgent = repairUrgent(shoe, rules)
    Column(modifier.fillMaxWidth().testTag("shoe-stats-${shoe.id}"), verticalArrangement = Arrangement.spacedBy(if (compact) 3.dp else 10.dp)) {
        bars.forEach { bar ->
            val label = stringResource(
                when (bar.stat) {
                    BarStat.EFFICIENCY -> Res.string.my_shoes_stat_efficiency
                    BarStat.COMFORT -> Res.string.sdv_stat_comfort
                    BarStat.DURABILITY -> if (durabilityAsLife) Res.string.hc1_shoe_life else Res.string.sdv_stat_durability
                },
            )
            val isDurability = bar.stat == BarStat.DURABILITY
            val value = when {
                isDurability && v5?.damaged == true -> stringResource(Res.string.v5_damaged)
                bar.stat == BarStat.COMFORT && v5 != null -> "+" + "${com.stepup.android.domain.formatFixed((v5.comfortPct).toDouble(), 1)}" + "%"
                isDurability && durabilityWornOut(shoe) -> stringResource(Res.string.v13_shoe_worn)
                isDurability && durabilityAsLife -> "${durabilityPercent(shoe)}%"
                // 좁은 칸은 남은 분만("29분") — "29 / 29분"은 칸을 넘는다
                isDurability && compact -> durabilityEarnMinutes(shoe, rules)?.let { stringResource(Res.string.v4s_minutes, it.toString()) }
                    ?: "${durabilityPercent(shoe)}%"
                bar.unit == StatUnit.MINUTES -> stringResource(Res.string.v4s_minutes, bar.value)
                else -> bar.value
            }
            val color = when (bar.stat) {
                BarStat.EFFICIENCY -> EfficiencyBarColor
                BarStat.COMFORT -> ComfortBarColor
                BarStat.DURABILITY -> if (urgent || durabilityPercent(shoe) < 30) LowOrange else c.secondaryLabel.copy(alpha = .85f)
            }
            val valueColor = if (isDurability && (urgent || durabilityWornOut(shoe) || v5?.damaged == true)) c.live else c.label
            val tag = "shoe-stat-${bar.stat.name.lowercase()}"
            if (compact) {
                Row(Modifier.fillMaxWidth().testTag(tag), verticalAlignment = Alignment.CenterVertically) {
                    Text(label, color = c.secondaryLabel, fontSize = 10.sp, maxLines = 1, softWrap = false, modifier = Modifier.width(34.dp))
                    Box(Modifier.weight(1f)) { StatBarLine(bar.fraction, color, 3.dp) }
                    Spacer(Modifier.width(4.dp))
                    Text(value, color = valueColor, fontSize = 10.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Clip)
                }
            } else {
                Column(Modifier.fillMaxWidth().testTag(tag)) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(label, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        Text(value, color = valueColor, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.testTag("$tag-value"))
                        if (isDurability && durabilityTrailing != null) {
                            Spacer(Modifier.width(8.dp))
                            durabilityTrailing()
                        }
                    }
                    Spacer(Modifier.height(6.dp))
                    StatBarLine(bar.fraction, color, 5.dp)
                }
            }
        }
        if (v5 != null && luck) LuckRow(v5.luck, compact)
    }
}

/** 행운 줄(5판) — 0 ~ 100, 막대 끝은 100 */
@Composable
private fun LuckRow(luck: Double, compact: Boolean) {
    val c = StepUpUi.colors
    val label = stringResource(Res.string.v5_stat_luck)
    val value = "${com.stepup.android.domain.formatFixed((luck).toDouble(), 0)}"
    val fraction = (luck / 100.0).toFloat()
    if (compact) {
        Row(Modifier.fillMaxWidth().testTag("shoe-stat-luck"), verticalAlignment = Alignment.CenterVertically) {
            Text(label, color = c.secondaryLabel, fontSize = 10.sp, maxLines = 1, softWrap = false, modifier = Modifier.width(34.dp))
            Box(Modifier.weight(1f)) { StatBarLine(fraction, LuckBarColor, 3.dp) }
            Spacer(Modifier.width(4.dp))
            Text(value, color = c.label, fontSize = 10.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Clip)
        }
    } else {
        Column(Modifier.fillMaxWidth().testTag("shoe-stat-luck")) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(label, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                Text(value, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.testTag("shoe-stat-luck-value"))
            }
            Spacer(Modifier.height(6.dp))
            StatBarLine(fraction, LuckBarColor, 5.dp)
        }
    }
}

@Composable
private fun StatBarLine(fraction: Float, color: Color, height: Dp) {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxWidth().height(height).clip(CircleShape).background(c.fill)) {
        if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).height(height).clip(CircleShape).background(color))
    }
}
