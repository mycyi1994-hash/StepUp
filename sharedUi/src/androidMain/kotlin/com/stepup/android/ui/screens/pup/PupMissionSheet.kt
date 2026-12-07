package com.stepup.android.ui.screens.pup

import kotlinx.datetime.atStartOfDayIn
import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.minusYearsKx
import com.stepup.android.domain.plusYearsKx
import com.stepup.android.domain.minusMonthsKx
import com.stepup.android.domain.plusMonthsKx
import com.stepup.android.domain.minusWeeksKx
import com.stepup.android.domain.plusWeeksKx
import com.stepup.android.domain.minusDaysKx
import com.stepup.android.domain.plusDaysKx
import androidx.compose.foundation.background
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
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupGoTarget
import com.stepup.android.domain.PupMission
import com.stepup.android.domain.pupGoTarget
import java.text.NumberFormat

/*
 * 오늘 미션 시트(P-08, 기획서 6장 · 21장). 출석 · 쌓인 공은 방 물건과 메뉴 칸에서 받으므로 여기에는 없다.
 * 차례: 오늘 모은 것 → 어제 것 → 받을 것(받기) → 모두 받기(둘 이상) → 할 것(하러 가기) → 받은 것. 21시 뒤에는 「새 미션까지」.
 */
@Composable
internal fun PupMissionSheet(
    e: PupEconomy,
    now: Long,
    busy: Boolean,
    onClose: () -> Unit,
    onClaim: (String, String?) -> Unit,
    onClaimAll: () -> Unit,
    onGo: (PupGoTarget) -> Unit,
) {
    val p = pupPalette()
    PupSheet(stringResource(Res.string.pup_mission_t), onClose, tag = "pup-missions") {
        val serverNow = kotlin.time.Instant.fromEpochMilliseconds(now + e.clockSkewMs).toLocalDateTime(com.stepup.android.domain.KST)
        if (serverNow.hour >= 21) {
            val midnight = serverNow.date.plusDaysKx(1).atStartOfDayIn(serverNow.zone).toEpochMilliseconds()
            Text(stringResource(Res.string.pup_mission_new_in) + " " + pupClock(midnight - (now + e.clockSkewMs)),
                color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(bottom = 6.dp).testTag("pup-missions-new-in"))
        }
        Column(Modifier.heightIn(max = 560.dp).verticalScroll(rememberScrollState())) {
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(Res.string.pup_today_got), color = p.sub, fontSize = 14.sp, modifier = Modifier.weight(1f))
                Counts(e.today.foodGot, e.today.ballGot, showZero = true)
            }
            if (e.yesterday.any) {
                MissionRow(stringResource(Res.string.pup_yesterday), null, e.yesterday.food, e.yesterday.ball, "pup-mission-yesterday") {
                    SmallButton(stringResource(Res.string.pup_claim), busy, onClaimAll)
                }
            }
            val list = e.sheetMissions
            val ready = list.filter { it.claimable }
            val todo = list.filter { it.todo }
            val done = list.filter { it.claimed }
            ready.forEach { m ->
                MissionRow(missionTitle(m), null, m.food, m.ball, "pup-mission-${m.code}") { SmallButton(stringResource(Res.string.pup_claim), busy) { onClaim(m.code, m.day) } }
            }
            if (ready.size + (if (e.yesterday.any) 1 else 0) >= 2) {
                Spacer(Modifier.size(8.dp))
                PupWideButton(stringResource(Res.string.pup_claim_all), busy = busy, tag = "pup-claim-all", onClick = onClaimAll)
                Spacer(Modifier.size(8.dp))
            }
            if (todo.isNotEmpty()) HorizontalDivider(color = p.fill, modifier = Modifier.padding(vertical = 6.dp))
            val goLabel = stringResource(Res.string.pup_go)
            todo.forEach { m ->
                MissionRow(missionTitle(m), missionSub(m), m.food, m.ball, "pup-mission-${m.code}", onRow = { onGo(pupGoTarget(m.code)) }) {
                    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = p.faint,
                        modifier = Modifier.size(24.dp).semantics { contentDescription = goLabel })
                }
            }
            done.forEach { m ->
                MissionRow(missionTitle(m), null, m.food, m.ball, "pup-mission-${m.code}", dim = true) {
                    Text(stringResource(Res.string.pup_claimed), color = p.faint, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
            }
            if (ready.isEmpty() && todo.isEmpty() && !e.yesterday.any) {
                Text(stringResource(Res.string.pup_mission_done_t), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(vertical = 14.dp).testTag("pup-missions-done"))
            }
            LocalPupRoomExtras.current.missionFooter?.invoke(onClose)
        }
    }
}

@Composable
private fun MissionRow(
    title: String,
    sub: String?,
    food: Int,
    ball: Int,
    tag: String,
    dim: Boolean = false,
    onRow: (() -> Unit)? = null,
    end: @Composable () -> Unit,
) {
    val p = pupPalette()
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).then(if (onRow != null) Modifier.clickable(onClick = onRow) else Modifier)
            .padding(vertical = 10.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = if (dim) p.sub else p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            if (sub != null) Text(sub, color = p.sub, fontSize = 13.sp)
        }
        Counts(food, ball, showZero = false)
        Spacer(Modifier.width(12.dp))
        Box(Modifier.width(56.dp), contentAlignment = Alignment.CenterEnd) { end() }
    }
}

@Composable
private fun Counts(food: Int, ball: Int, showZero: Boolean) {
    val p = pupPalette()
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        if (food > 0 || showZero) Row(verticalAlignment = Alignment.CenterVertically) {
            PupIconArt(PupIcon.FOOD, 20.dp); Spacer(Modifier.width(4.dp))
            Text("$food", color = p.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }
        if (ball > 0 || showZero) Row(verticalAlignment = Alignment.CenterVertically) {
            PupIconArt(PupIcon.BALL, 20.dp); Spacer(Modifier.width(4.dp))
            Text("$ball", color = p.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun SmallButton(text: String, busy: Boolean, onClick: () -> Unit) {
    val p = pupPalette()
    Box(
        Modifier.clip(RoundedCornerShape(16.dp)).background(p.fill).clickable(enabled = !busy, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = p.text, fontSize = 14.sp, fontWeight = FontWeight.Bold) }
}

@Composable
internal fun missionTitle(m: PupMission): String = stringResource(
    when (m.code) {
        "ATTEND" -> Res.string.pup_m_attend_t
        "WALK2K" -> Res.string.pup_m_walk2k_t
        "WALK6K" -> Res.string.pup_m_walk6k_t
        "WALK10K" -> Res.string.pup_m_walk10k_t
        "RUN" -> Res.string.pup_m_run_t
        "RUN2" -> Res.string.pup_m_run2_t
        "RUN_STEPS" -> Res.string.pup_m_runsteps_t
        "GOAL" -> Res.string.pup_m_goal_t
        "TOGETHER" -> Res.string.pup_m_together_t
        "REPAIR_W" -> Res.string.pup_m_repair_t
        else -> Res.string.pup_mission_t
    },
)

@Composable
private fun missionSub(m: PupMission): String? {
    val locale = androidx.compose.ui.text.intl.Locale.current
    return when (m.code) {
        "WALK2K", "WALK6K", "WALK10K" -> stringResource(Res.string.pup_m_walk_s)
        "RUN" -> stringResource(Res.string.pup_m_run_s)
        "RUN2" -> stringResource(Res.string.pup_m_run2_s)
        "RUN_STEPS" -> stringResource(Res.string.pup_m_runsteps_s)
        "GOAL" -> m.goal?.let { stringResource(Res.string.pup_m_goal_s, NumberFormat.getIntegerInstance(locale).format(it)) }
        "TOGETHER" -> stringResource(Res.string.pup_m_together_s)
        "REPAIR_W" -> stringResource(Res.string.pup_m_repair_s)
        else -> null
    }
}
