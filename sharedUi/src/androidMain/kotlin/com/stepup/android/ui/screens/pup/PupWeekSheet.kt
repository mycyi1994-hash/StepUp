package com.stepup.android.ui.screens.pup

import com.stepup.android.domain.displayName
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.PupGive
import com.stepup.android.domain.PupWeek
import com.stepup.android.domain.PupWeekMission
import com.stepup.android.ui.components.StepUpSpinner

/*
 * 이번 주 도장 시트(P-17, 기획서 11장): 지난주 남은 보상 → 안내 한 줄 → 월 ~ 일 도장 일곱 칸 → 도장 3 · 5 · 7개 보상 → 이번 주 미션.
 * 도장은 서버가 찍는다(그날 활동 신호). 받기는 pup_week_claim(월요일, n), 주간 미션은 pup_claim(코드).
 */
@Composable
internal fun PupWeekSheet(
    week: PupWeek?,
    busy: Boolean,
    onClose: () -> Unit,
    onClaim: (monday: String, n: Int) -> Unit,
    onClaimPrev: () -> Unit,
    onMission: (PupWeekMission) -> Unit,
    onGo: (PupWeekMission) -> Unit,
) {
    val p = pupPalette()
    PupSheet(stringResource(Res.string.pup_week_t), onClose, tag = "pup-week") {
        if (week == null) {
            Box(Modifier.fillMaxWidth().padding(vertical = 60.dp).testTag("pup-week-loading"), contentAlignment = Alignment.Center) {
                StepUpSpinner(color = p.blue)
            }
            return@PupSheet
        }
        Column(Modifier.heightIn(max = 600.dp).verticalScroll(rememberScrollState())) {
            if (week.prevLeft) {
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).testTag("pup-week-prev"), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(Res.string.pup_week_prev), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    PupGiveChips(PupGive.parse(buildList {
                        if (week.prevFood() > 0) add("FOOD:${week.prevFood()}")
                        if (week.prevBall() > 0) add("BALL:${week.prevBall()}")
                    }.joinToString(",")))
                    Spacer(Modifier.width(12.dp))
                    PupClaimPill(stringResource(Res.string.pup_claim), busy, "pup-week-prev-claim", onClaimPrev)
                }
                HorizontalDivider(color = p.fill, modifier = Modifier.padding(vertical = 8.dp))
            }
            Text(stringResource(if (week.full) Res.string.pup_week_all else Res.string.pup_week_s), color = p.sub, fontSize = 13.sp,
                modifier = Modifier.padding(bottom = 12.dp))
            StampRow(week)
            HorizontalDivider(color = p.fill, modifier = Modifier.padding(vertical = 14.dp))
            week.tiers.forEach { n -> TierRow(week, n, busy, onClaim) }
            if (week.missions.isNotEmpty()) {
                HorizontalDivider(color = p.fill, modifier = Modifier.padding(vertical = 8.dp))
                Text(stringResource(Res.string.pup_week_mis_t), color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(vertical = 4.dp))
                val lang = androidx.compose.ui.text.intl.Locale.current.language
                week.missions.forEach { m -> MissionLine(m, lang, busy, onMission, onGo) }
            }
        }
    }
}

@Composable
private fun StampRow(week: PupWeek) {
    val p = pupPalette()
    val locale = androidx.compose.ui.text.intl.Locale.current
    val stampFill = if (p.dark) Color(0xFF1F2B4D) else Color(0xFFE6EDFD)
    Row(Modifier.fillMaxWidth().testTag("pup-week-stamps"), horizontalArrangement = Arrangement.SpaceBetween) {
        kotlinx.datetime.DayOfWeek.entries.forEachIndexed { i, day ->
            val on = week.stamps.getOrNull(i) == true
            val today = week.todayIndex == i
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Box(
                    Modifier.size(38.dp).clip(CircleShape).background(if (on) stampFill else p.fill)
                        .then(if (today) Modifier.border(2.dp, if (on) p.blue else p.text, CircleShape) else Modifier),
                    contentAlignment = Alignment.Center,
                ) { if (on) PupPaw(20.dp, p.blue) }
                Spacer(Modifier.size(6.dp))
                Text(day.getDisplayName(java.time.format.TextStyle.NARROW_STANDALONE, locale).let { if (locale.language == "en") day.displayName(com.stepup.android.domain.DateNameStyle.SHORT, androidx.compose.ui.text.intl.Locale.current.language) else it },
                    color = if (today) p.text else p.sub, fontSize = 13.sp, fontWeight = if (today) FontWeight.Bold else FontWeight.Normal)
            }
        }
    }
}

@Composable
private fun TierRow(week: PupWeek, n: Int, busy: Boolean, onClaim: (String, Int) -> Unit) {
    val p = pupPalette()
    val state = week.state(n)
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("pup-week-tier-$n"), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(Res.string.pup_week_n, n), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            if (state == PupWeek.TierState.LEFT && week.leftFor(n) in 1 until n) {
                Text(stringResource(Res.string.pup_week_left, week.leftFor(n)), color = p.sub, fontSize = 13.sp)
            }
        }
        PupGiveChips(week.rewards[n].orEmpty(), dim = state == PupWeek.TierState.CLAIMED)
        Spacer(Modifier.width(12.dp))
        Box(Modifier.width(60.dp), contentAlignment = Alignment.CenterEnd) {
            when (state) {
                PupWeek.TierState.READY -> PupClaimPill(stringResource(Res.string.pup_claim), busy, "pup-week-claim-$n") { week.monday?.let { onClaim(it, n) } }
                PupWeek.TierState.CLAIMED -> Text(stringResource(Res.string.pup_claimed), color = p.faint, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                PupWeek.TierState.LEFT -> Unit
            }
        }
    }
}

@Composable
private fun MissionLine(m: PupWeekMission, lang: String, busy: Boolean, onMission: (PupWeekMission) -> Unit, onGo: (PupWeekMission) -> Unit) {
    val p = pupPalette()
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).then(if (!m.claimable && !m.claimed) Modifier.clickable { onGo(m) } else Modifier)
            .padding(vertical = 10.dp).testTag("pup-week-mission-${m.code}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(m.name(lang), color = if (m.claimed) p.sub else p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            if (!m.claimed && !m.claimable) {
                val sub = when {
                    m.dayKind && m.left == 1 -> stringResource(Res.string.pup_week_mis_left_day)
                    m.progress == 0 -> stringResource(Res.string.pup_week_mis_left0, m.left)
                    else -> stringResource(Res.string.pup_week_mis_left, m.left)
                }
                Text(sub, color = p.sub, fontSize = 13.sp)
            }
        }
        PupGiveChips(PupGive.parse("FOOD:${m.food},BALL:${m.ball}"), dim = m.claimed)
        Spacer(Modifier.width(12.dp))
        Box(Modifier.width(60.dp), contentAlignment = Alignment.CenterEnd) {
            when {
                m.claimable -> PupClaimPill(stringResource(Res.string.pup_claim), busy, "pup-week-mission-claim-${m.code}") { onMission(m) }
                m.claimed -> Text(stringResource(Res.string.pup_claimed), color = p.faint, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                else -> Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = p.faint, modifier = Modifier.size(24.dp))
            }
        }
    }
}

/** 오늘 미션 시트 맨 아래 입구 줄(P-08 — 「이번 주 도장 N개를 모았어요」) */
@Composable
internal fun PupWeekEntry(week: PupWeek?, onOpen: () -> Unit) {
    val p = pupPalette()
    HorizontalDivider(color = p.fill, modifier = Modifier.padding(vertical = 6.dp))
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(onClick = onOpen).padding(vertical = 12.dp).testTag("pup-week-entry"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PupPaw(22.dp, p.blue)
        Spacer(Modifier.width(10.dp))
        val text = when {
            week == null -> stringResource(Res.string.pup_week_t)
            week.full -> stringResource(Res.string.pup_week_all)
            else -> stringResource(Res.string.pup_week_progress, week.count)
        }
        Text(text, color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        if (week?.dot == true) Box(Modifier.size(8.dp).clip(CircleShape).background(p.blue))
        Spacer(Modifier.width(6.dp))
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = p.faint, modifier = Modifier.size(24.dp))
    }
}
