package com.stepup.android.ui.screens.pup

import android.content.Context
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.PupGive
import com.stepup.android.domain.PupQuest
import com.stepup.android.domain.PupQuestLine
import com.stepup.android.domain.PupQuests
import com.stepup.android.ui.components.StepUpSpinner
import com.stepup.android.ui.theme.NumberFont

/*
 * 도전 과제 시트(P-18, 기획서 12장): 위 글자 탭 도전 과제 · 기념품, 오른쪽 닫기.
 * 도전 과제는 단이 둘 이상인 갈래가 둘 이상이면(0141) 갈래 줄(이름 · 지금 단 진척 · 단마다 보상 그림), 아니면 한 줄씩(받을 것 → 하는 중 → 받은 것).
 * 이벤트(겨울 등)는 서버가 기간 안일 때만 내려준다 — 그때만 아래에 따로 묶는다. 기념품은 진짜 러닝 거리로 저절로 받는다.
 */
@Composable
internal fun PupQuestSheet(
    quests: PupQuests?,
    busy: Boolean,
    onClose: () -> Unit,
    onClaim: (PupQuest) -> Unit,
) {
    val p = pupPalette()
    var tab by rememberSaveable { mutableStateOf(0) }
    PupSheet(null, onClose, tag = "pup-quests") {
        Row(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.clip(RoundedCornerShape(22.dp)).background(p.fill).padding(4.dp)) {
                SegTab(stringResource(Res.string.pup_quest_t), tab == 0, "pup-quests-tab-quests") { tab = 0 }
                SegTab(stringResource(Res.string.pup_quest_mem_tab), tab == 1, "pup-quests-tab-mem") { tab = 1 }
            }
            Spacer(Modifier.weight(1f))
            Box(Modifier.size(36.dp).clip(CircleShape).background(p.fill).clickable(onClick = onClose).testTag("pup-quests-close"), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Close, stringResource(Res.string.pup_close), tint = p.sub, modifier = Modifier.size(20.dp))
            }
        }
        if (quests == null) {
            Box(Modifier.fillMaxWidth().padding(vertical = 60.dp).testTag("pup-quests-loading"), contentAlignment = Alignment.Center) { StepUpSpinner(color = p.blue) }
            return@PupSheet
        }
        Column(Modifier.heightIn(max = 560.dp).verticalScroll(rememberScrollState())) {
            if (tab == 0) {
                if (quests.tiered) quests.lines.forEach { LineRow(it, busy, onClaim) }
                else quests.ordered.forEach { QuestRow(it, busy, onClaim) }
                if (quests.events.isNotEmpty()) {
                    Text(stringResource(eventTitle(quests.events.first().code)), color = p.sub, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(top = 18.dp, bottom = 4.dp).testTag("pup-quests-event"))
                    quests.events.forEach { QuestRow(it, busy, onClaim) }
                }
            } else {
                Text(stringResource(Res.string.pup_quest_mem_s), color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(bottom = 6.dp))
                quests.mementos.forEach { MementoRow(it, busy, onClaim) }
            }
        }
    }
}

@Composable
private fun SegTab(text: String, on: Boolean, tag: String, onClick: () -> Unit) {
    val p = pupPalette()
    Box(
        Modifier.clip(RoundedCornerShape(18.dp)).background(if (on) p.sheet else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 8.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = if (on) p.text else p.sub, fontSize = 15.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium) }
}

@Composable
private fun QuestRow(q: PupQuest, busy: Boolean, onClaim: (PupQuest) -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("pup-quest-${q.code}"), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(questName(context, q), color = if (q.claimed) p.sub else p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            if (!q.claimed) {
                Spacer(Modifier.size(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PupThinBar(q.pct, Modifier.weight(1f))
                    Spacer(Modifier.width(10.dp))
                    Text(progressText(q), color = p.sub, fontSize = 12.sp, fontFamily = NumberFont)
                }
            }
        }
        Spacer(Modifier.width(14.dp))
        PupGiveChips(q.reward, dim = q.claimed)
        Spacer(Modifier.width(10.dp))
        Box(Modifier.width(56.dp), contentAlignment = Alignment.CenterEnd) {
            when {
                q.claimable -> PupClaimPill(stringResource(Res.string.pup_claim), busy, "pup-quest-claim-${q.code}") { onClaim(q) }
                q.claimed -> Text(stringResource(Res.string.pup_claimed), color = p.faint, fontSize = 13.sp)
            }
        }
    }
}

@Composable
private fun LineRow(line: PupQuestLine, busy: Boolean, onClaim: (PupQuest) -> Unit) {
    val p = pupPalette()
    val cur = line.current
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("pup-quest-line-${line.kind}"), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(kindName(line.kind)), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                if (!line.allClaimed && line.kind != "DAYS") Text(progressText(cur), color = p.sub, fontSize = 12.sp, fontFamily = NumberFont)
            }
            if (!line.allClaimed && line.kind != "DAYS") {
                Spacer(Modifier.size(6.dp))
                PupThinBar(cur.pct, Modifier.fillMaxWidth())
            }
        }
        Spacer(Modifier.width(14.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            line.tiers.takeLast(3).forEach { t ->
                val tile = @Composable {
                    val thing = t.reward.filterIsInstance<PupGive.Thing>().firstOrNull()
                    if (thing != null) PupThingTile(thing.code, 40.dp, dim = t.claimed)
                    else Box(Modifier.size(40.dp).clip(RoundedCornerShape(11.dp)).background(p.fill), contentAlignment = Alignment.Center) {
                        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            if (PupGive.food(t.reward) > 0) PupIconArt(PupIcon.FOOD, 16.dp, dim = t.claimed)
                            if (PupGive.ball(t.reward) > 0) PupIconArt(PupIcon.BALL, 16.dp, dim = t.claimed)
                        }
                    }
                }
                Box(
                    Modifier.clip(RoundedCornerShape(11.dp)).then(if (t.claimable && !busy) Modifier.clickable { onClaim(t) } else Modifier)
                        .then(if (t.claimable) Modifier.background(p.blue.copy(alpha = .14f)) else Modifier)
                        .testTag("pup-quest-tier-${t.code}"),
                ) {
                    tile()
                    if (t.claimable) Box(Modifier.align(Alignment.TopEnd).padding(2.dp).size(8.dp).clip(CircleShape).background(p.blue))
                }
            }
        }
    }
}

@Composable
private fun MementoRow(q: PupQuest, busy: Boolean, onClaim: (PupQuest) -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val got = q.claimed
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag("pup-memento-${q.code}"), verticalAlignment = Alignment.CenterVertically) {
        Text(pupItemName(context, q.code) ?: q.code, color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        PupThingTile(q.code, 40.dp, dim = !got && !q.claimable)
        Spacer(Modifier.width(10.dp))
        Box(Modifier.width(56.dp), contentAlignment = Alignment.CenterEnd) {
            when {
                q.claimable -> PupClaimPill(stringResource(Res.string.pup_claim), busy, "pup-memento-claim-${q.code}") { onClaim(q) }
                got -> Text(stringResource(Res.string.pup_claimed), color = p.faint, fontSize = 13.sp)
            }
        }
    }
}

private fun progressText(q: PupQuest): String {
    val shown = q.progress.coerceAtMost(q.goal)
    return if (q.kind == "KM") "$shown/${q.goal}km" else "$shown / ${q.goal}"
}

internal fun kindName(kind: String): Int = when (kind) {
    "RUN" -> Res.string.pup_quest_run
    "WALK", "WALK6K" -> Res.string.pup_quest_walk
    "TOGETHER" -> Res.string.pup_quest_together
    "REPAIR" -> Res.string.pup_quest_repair
    "DAYS" -> Res.string.pup_quest_attend
    "WEEKFULL" -> Res.string.pup_quest_week
    "GRAD" -> Res.string.pup_quest_grad
    "KM" -> Res.string.pup_quest_km
    "PLAY" -> Res.string.pup_quest_play
    else -> Res.string.pup_quest_t
}

private fun eventTitle(code: String): Int = when {
    code.startsWith("EV_SPRING") -> Res.string.pup_ev_spring_t
    code.startsWith("EV_RAIN") -> Res.string.pup_ev_rain_t
    else -> Res.string.pup_quest_event_t
}

/** 도전 과제 · 이벤트 이름 — Q_RUN3 → pup_q_run3, EV_WINTER → pup_ev_winter. 모르는 코드는 갈래 이름 */
internal fun questName(context: Context, q: PupQuest): String {
    val key = when {
        q.code.startsWith("Q_") -> "pup_q_" + q.code.removePrefix("Q_").lowercase()
        q.code.startsWith("EV_") -> "pup_ev_" + q.code.removePrefix("EV_").lowercase()
        else -> null
    }
    return key?.let { pupNamed(context, "", it) } ?: pupItemName(context, q.code) ?: com.stepup.android.ui.components.stringNow(kindName(q.kind ?: ""))
}
