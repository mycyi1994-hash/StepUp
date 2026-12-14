package com.stepup.android.ui.screens.challenge

import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.repo.ChallengeStore
import com.stepup.android.domain.ChallengeKind
import com.stepup.android.domain.ChallengeMove
import com.stepup.android.domain.ChallengePreview
import com.stepup.android.domain.ChallengeWeek
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map

/** 01 · 05 — 러닝 시작의 혼자 러닝 카드 아래 챌린지 줄 */
@Composable
fun ChallengeStartLine(week: ChallengeWeek, onOpen: (String?) -> Unit) {
    val c = StepUpUi.colors
    val lead = week.claimable.firstOrNull() ?: week.inProgress.firstOrNull()
    Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(c.separator))
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).feedbackClickable(role = Role.Button) { onOpen(lead?.code) }
            .padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 12.dp).testTag("run-menu-challenge"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (lead != null) {
            ChallengeBadge(lead.kind, 40.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.ch_title), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(lead.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label,
                        maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    Text(
                        if (lead.claimable) stringResource(R.string.ch_reached) else lead.progressText(),
                        style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp, fontWeight = if (lead.claimable) FontWeight.Bold else FontWeight.Normal),
                        color = if (lead.claimable) c.accentText else c.secondaryLabel,
                    )
                }
                Spacer(Modifier.height(6.dp))
                ChallengeBar(lead.fraction)
                Row(Modifier.padding(top = 5.dp)) {
                    Text(stringResource(R.string.ch_doing_count, week.claimable.size + week.inProgress.size),
                        style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(R.string.ch_days_left, week.daysLeft()), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp),
                        color = c.tertiaryLabel)
                }
            }
        } else {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.ch_title), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
                Text(stringResource(R.string.ch_open_count, week.open.size), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold),
                    color = c.label, maxLines = 1)
                Text(stringResource(R.string.ch_until, week.endText()), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
            }
            Row {
                week.open.take(4).forEach { ChallengeBadge(it.kind, 32.dp, modifier = Modifier.padding(start = 2.dp)) }
            }
        }
        Spacer(Modifier.width(4.dp))
        Icon(Icons.Filled.ChevronRight, null, tint = c.tertiaryLabel, modifier = Modifier.size(20.dp))
    }
}

/** 08 — 달리는 중 신발 칸 아래 한 줄: 이번 러닝까지 더해 달성에 가장 가까운 챌린지(혼자 러닝일 때만) */
@Composable
fun ChallengeRunLine(km: Double?, modifier: Modifier = Modifier) {
    val week by ChallengeStore.week.collectAsState()
    val startedAt = soloRunStart() ?: return
    val move = remember(week, km?.let { (it * 100).toInt() }) {
        ChallengePreview.closest(ChallengePreview.moves(week, km ?: 0.0, startedAt))
    } ?: return
    val c = StepUpUi.colors
    val ch = move.challenge
    Row(modifier.fillMaxWidth().testTag("run-challenge-line"), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.ch_title), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(ch.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Text(ch.progressText(move.after), style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.secondaryLabel)
            }
            Spacer(Modifier.height(6.dp))
            ChallengeBar(if (ch.goal <= 0) 0f else (move.after / ch.goal).toFloat())
        }
        Spacer(Modifier.width(12.dp))
        ChallengeBadge(ch.kind, 40.dp)
    }
}

/** 09 — 러닝을 마칠 때: 저장하면 달성되는 챌린지는 위 회색 칸, 이번 러닝으로 움직인 다른 챌린지는 아래 줄 */
@Composable
fun ChallengeFinishLines(km: Double?, modifier: Modifier = Modifier) {
    val week by ChallengeStore.week.collectAsState()
    val startedAt = soloRunStart() ?: return
    val moves = remember(week, km) { ChallengePreview.moves(week, km ?: 0.0, startedAt) }
    val reach = moves.filter { it.reaches }
    val moved = moves.filter { it.moved && !it.reaches }
    if (reach.isEmpty() && moved.isEmpty()) return
    val c = StepUpUi.colors
    Column(modifier.fillMaxWidth().testTag("run-end-challenges")) {
        reach.firstOrNull()?.let { m ->
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.fillSecondary).padding(horizontal = 16.dp, vertical = 14.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(m.challenge.name(), style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp), color = c.secondaryLabel)
                        Text(stringResource(R.string.ch_save_reach), style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold),
                            color = c.label)
                    }
                    ChallengeBadge(m.challenge.kind, 40.dp)
                }
                Spacer(Modifier.height(8.dp))
                ChallengeBar(1f)
                Spacer(Modifier.height(6.dp))
                MoveText(m)
            }
        }
        (reach.drop(1) + moved).forEach { m ->
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                ChallengeBadge(m.challenge.kind, 28.dp)
                Spacer(Modifier.width(10.dp))
                Text(m.challenge.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp), color = c.label, maxLines = 1,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                MoveText(m)
            }
        }
    }
}

/** 혼자 러닝의 시작 시각 — 크루 · 번개 러닝이거나 러닝 전이면 null */
@Composable
private fun soloRunStart(): Long? {
    val flow = remember {
        com.stepup.android.service.WalkSessionService.state
            // 긴급 퀘스트 러닝(0146)은 챌린지에 들지 않는다(서버도 energy_pool QUEST 를 뺀다)
            .map {
                if (it.group == com.stepup.android.service.RunGroup.NONE && it.startedAt > 0L &&
                    !com.stepup.android.data.repo.UrgentQuestStore.isQuestRun(it.startedAt)) it.startedAt else null
            }
            .distinctUntilChanged()
    }
    val start by flow.collectAsState(initial = null)
    return start
}

/** "6.2 → 10.4 / 10 km" · "3일 → 4일째" */
@Composable
private fun MoveText(m: ChallengeMove) {
    val c = StepUpUi.colors
    val ch = m.challenge
    Row(verticalAlignment = Alignment.CenterVertically) {
        val before = when (ch.kind) {
            ChallengeKind.WEEK_KM, ChallengeKind.SINGLE_KM -> kmText(m.before)
            ChallengeKind.STREAK_DAYS -> stringResource(R.string.ch_streak_n, Math.round(m.before).toString())
            ChallengeKind.NIGHT_RUNS -> Math.round(m.before).toString()
        }
        Text("$before  →  ", style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.tertiaryLabel)
        Text(
            if (ch.kind == ChallengeKind.STREAK_DAYS) stringResource(R.string.ch_streak_n, Math.round(m.after).toString()) else ch.progressText(m.after),
            style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp, fontWeight = FontWeight.Bold), color = c.label,
        )
    }
}
