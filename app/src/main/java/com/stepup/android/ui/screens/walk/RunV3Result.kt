package com.stepup.android.ui.screens.walk

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.Map
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.MapTone
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.RunMapPlaceholder
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.feedbackClickable

/*
 * 러닝 결과 3판(2026-12-01 after-13 · after-14 · after-15) — 혼자 · 번개 · 크루가 같은 틀.
 * 머리(✕ · "번개러닝 결과" · ✓ 기록 저장됨 · ⋯) → 경로 지도 → (크루: "퇴근런 크루, 4명 함께 출발") → 큰 거리 + 모드 알약 →
 * 시간 · 평균 페이스 · 걸음 → (번개: 함께 달린 사람) → 보상(이름 | 값 줄, 끝에 받은 SUP) → (혼자: 신은 신발) → 주 버튼.
 * 보상 셈 · 정산 상태는 예전 그대로다(ResultReward · CrewRewardBreakdown) — 서버가 확인하기 전에는 금액을 받은 것처럼 적지 않는다.
 * 이야기 올리기(시안의 아래 카드 · 주 버튼)는 러닝을 이야기로 올리는 길이 앱에 아직 없어 두지 않았다.
 */

internal enum class RunV3ResultKind { Solo, Flash, Crew }

/** 함께 달린 사람 한 줄 — [goalKm] 가 없으면 막대 없이 거리만 */
@Immutable
internal data class RunV3Together(
    val id: String,
    val name: String,
    val me: Boolean,
    val km: Double?,
    val goalKm: Double?,
    /** 방이 아직 이어져 있어 지금 달리는 중인지 안다 — 모르면 도착만 적고 나머지는 비운다 */
    val live: Boolean,
)

@Immutable
internal data class RunV3ResultUi(
    val kind: RunV3ResultKind,
    val title: String,
    /** 크루 — "퇴근런 크루, 4명 함께 출발" */
    val crewLine: String? = null,
    /** 큰 거리 오른쪽 알약 — "번개러닝" · "만나서" · "랜선" · "혼자 러닝" */
    val pill: String? = null,
    val distance: String,
    val time: String,
    val pace: String,
    val steps: String?,
    /** 걸음으로 셈한 거리면 그 근거 */
    val basis: String? = null,
    /** 결과 알림 줄(과속 패널티 · 신발 다 씀) — 빨간 줄 */
    val alerts: List<Pair<String, String>> = emptyList(),
    /** 크루 레벨 달성 · 크루 체력이 바닥난 뒤 걸음 · 그 밖의 사실 한 줄 */
    val notes: List<Pair<String, String>> = emptyList(),
    val together: List<RunV3Together> = emptyList(),
)

@Composable
internal fun RunV3Result(
    ui: RunV3ResultUi,
    reward: ResultReward?,
    map: (@Composable BoxScope.() -> Unit)?,
    onDone: () -> Unit,
    onRecords: () -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
    /** 보상 줄(이름 | 값) — 크루의 내 신발 · 함께 달린 N명 · 크루 Lv. 정산이 끝났을 때만 */
    rows: List<CrewRewardRow> = emptyList(),
    /** 보상 아래 꼭 필요한 한 문장 */
    sentence: String? = null,
    onReason: () -> Unit = {},
    onHistory: () -> Unit = {},
    /** 공유 — [sharePrimary] 면 주 버튼(크루에 기록 공유), 아니면 ⋯ 안 */
    onShare: (() -> Unit)? = null,
    shareLabel: String = "",
    sharePrimary: Boolean = false,
    shoe: Sneaker? = null,
    shoePercent: Int? = null,
    onShoeRepair: (() -> Unit)? = null,
    /** 기록 삭제가 실패 — 기록은 그대로, 다시 시도하거나 돌아간다 */
    deleteFailed: String? = null,
    deleting: Boolean = false,
    onRetryDelete: (() -> Unit)? = null,
    onDeleteBack: () -> Unit = {},
    /** 긴급 퀘스트 러닝(0146) — 보상 · 신발 칸 대신 이 칸(완주 · 순위 · 상자) */
    quest: (@Composable () -> Unit)? = null,
) {
    val c = StepUpUi.colors
    val t = runTone()
    var more by rememberSaveable { mutableStateOf(false) }
    val accent = if (ui.kind == RunV3ResultKind.Crew) RunV3Colors.accent(RunV3Mode.CrewMeet, c.dark) else RunV3Colors.accent(RunV3Mode.Solo, c.dark)
    Column(modifier.fillMaxSize().background(c.background).statusBarsPadding().navigationBarsPadding().testTag("run-result")) {
        // 머리
        Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 6.dp, end = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            val closeLabel = stringResource(R.string.common_close)
            Box(
                Modifier.size(48.dp).clip(CircleShape).pressable(onClick = onDone).semantics { contentDescription = closeLabel }
                    .testTag("run-result-close"),
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.Rounded.Close, null, tint = c.label, modifier = Modifier.size(26.dp)) }
            Text(
                ui.title, style = StepUpUi.type.navTitle.copy(fontSize = 21.sp, fontWeight = FontWeight.ExtraBold), color = c.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(start = 4.dp).semantics { heading() }.testTag("run-result-header"),
            )
            Row(Modifier.semantics(mergeDescendants = true) {}.testTag("run-result-saved"), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.CheckCircle, null, tint = c.success, modifier = Modifier.size(22.dp))
                Spacer(Modifier.width(5.dp))
                Text(stringResource(R.string.rv3_saved), style = StepUpUi.type.smallButton.copy(fontSize = 15.sp), color = c.success, maxLines = 1)
            }
            if (deleteFailed == null) {
                val moreLabel = stringResource(R.string.run_free_more)
                Box(
                    Modifier.size(44.dp).clip(CircleShape).pressable(onClick = { more = true }).semantics { contentDescription = moreLabel }
                        .testTag("run-result-more"),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Rounded.MoreHoriz, null, tint = c.secondaryLabel, modifier = Modifier.size(24.dp)) }
            }
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            // 혼자 러닝은 아래 칸이 적다 — 지도를 더 크게 두어 화면을 채운다
            val mapHeight = (maxWidth * (if (ui.kind == RunV3ResultKind.Solo) .66f else .48f)).coerceIn(170.dp, 320.dp)
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).testTag("run-result-scroll"),
            ) {
                if (deleteFailed != null) {
                    FailureBanner(stringResource(R.string.run_delete_failed), deleteFailed, "run-delete-failed")
                    Spacer(Modifier.height(12.dp))
                }
                val shape = RoundedCornerShape(26.dp)
                Box(
                    Modifier.fillMaxWidth().height(mapHeight).clip(shape).background(c.mapBackground).stepUpRim(shape, RimKind.Surface)
                        .testTag("run-result-map-frame"),
                ) {
                    if (map != null) {
                        CompositionLocalProvider(LocalMapTone provides MapTone(t.mapFilter, t.mapShade, t.mapRoads)) {
                            Box(Modifier.fillMaxSize(), content = map)
                        }
                    } else {
                        RunMapPlaceholder(Icons.Outlined.Map, stringResource(R.string.run_result_route_none), null,
                            Modifier.testTag("run-result-no-route"))
                    }
                }
                Spacer(Modifier.height(12.dp))
                if (ui.crewLine != null) {
                    Text(ui.crewLine, style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
                        color = c.secondaryLabel, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("run-result-crew"))
                }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.Bottom) {
                        Text(
                            ui.distance, style = StepUpUi.type.numberStat.copy(fontSize = 76.sp, lineHeight = 64.sp), color = c.label,
                            maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline().testTag("run-result-distance"),
                        )
                        Spacer(Modifier.width(8.dp))
                        Text("km", style = StepUpUi.type.navTitle.copy(fontSize = 26.sp, fontWeight = FontWeight.Medium), color = c.secondaryLabel,
                            modifier = Modifier.alignByBaseline())
                    }
                    if (ui.pill != null) ResultPill(ui.pill, accent, bolt = ui.kind == RunV3ResultKind.Flash)
                }
                Spacer(Modifier.height(10.dp))
                Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
                Spacer(Modifier.height(14.dp))
                Row(Modifier.fillMaxWidth()) {
                    ResultStat(stringResource(R.string.stat_time), ui.time, "run-result-time", Modifier.weight(1f))
                    ResultStat(stringResource(R.string.run_label_pace), ui.pace, "run-result-pace", Modifier.weight(1f))
                    ResultStat(stringResource(R.string.stat_steps), ui.steps ?: "—", "run-result-steps", Modifier.weight(1f))
                }
                if (ui.basis != null) {
                    Text(ui.basis, style = StepUpUi.type.caption, color = c.secondaryLabel, modifier = Modifier.padding(top = 8.dp).testTag("run-result-basis"))
                }
                ui.alerts.forEach { (text, tag) -> AlertLine(text, tag) }
                if (ui.together.isNotEmpty()) {
                    SectionTitle(stringResource(R.string.rv3_together_ran))
                    ResultCard(Modifier.testTag("run-result-together")) {
                        ui.together.forEachIndexed { i, r ->
                            if (i > 0) Divider()
                            TogetherLine(r, accent)
                        }
                    }
                }
                if (quest != null) {
                    quest()
                } else if (reward != null) {
                    SectionTitle(stringResource(R.string.result_reward))
                    RewardCard(reward, rows, sentence, accent, onReason, onHistory)
                }
                if (shoe != null && quest == null) {
                    Spacer(Modifier.height(12.dp))
                    RunShoeCard(shoe, shoePercent, onRepair = onShoeRepair)
                }
                ui.notes.forEach { (text, tag) ->
                    Text(text, style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel,
                        modifier = Modifier.padding(top = 12.dp).testTag(tag))
                }
                Spacer(Modifier.height(16.dp))
            }
        }
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 6.dp, bottom = 8.dp)) {
            when {
                deleteFailed != null && onRetryDelete != null -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    FreeRunButton(stringResource(R.string.runflow_discard_back), onDeleteBack, Modifier.weight(.42f).testTag("run-delete-back"),
                        kind = FreeButtonKind.Secondary, enabled = !deleting)
                    FreeRunButton(stringResource(R.string.run_free_retry), onRetryDelete, Modifier.weight(.58f).testTag("run-delete-retry"),
                        busy = deleting)
                }
                sharePrimary && onShare != null -> {
                    PrimaryButton(shareLabel, onShare, Modifier.fillMaxWidth().testTag("run-result-share"), icon = Icons.AutoMirrored.Outlined.Send)
                    CrewTextAction(stringResource(R.string.finish_done), onDone,
                        Modifier.fillMaxWidth().padding(top = 2.dp).testTag("run-result-done"), center = true)
                }
                else -> PrimaryButton(stringResource(R.string.finish_done), onDone, Modifier.fillMaxWidth().testTag("run-result-done"))
            }
        }
    }
    if (more && deleteFailed == null) {
        RunSheet(onDismiss = { more = false }, modifier = Modifier.testTag("run-result-more-sheet")) {
            if (onShare != null && !sharePrimary) {
                FreeRunButton(shareLabel, {
                    more = false
                    onShare()
                }, Modifier.fillMaxWidth().testTag("run-result-share"), kind = FreeButtonKind.Secondary, icon = Icons.Outlined.IosShare)
                Spacer(Modifier.height(10.dp))
            }
            FreeRunButton(stringResource(R.string.run_open_records), {
                more = false
                onRecords()
            }, Modifier.fillMaxWidth().testTag("run-result-records"), kind = FreeButtonKind.Secondary)
            Spacer(Modifier.height(10.dp))
            FreeRunButton(stringResource(R.string.run_delete), {
                more = false
                onDelete()
            }, Modifier.fillMaxWidth().testTag("run-result-delete"), kind = FreeButtonKind.Danger)
        }
    }
}

@Composable
private fun ResultPill(text: String, accent: Color, bolt: Boolean) {
    Row(
        Modifier.clip(RoundedCornerShape(50)).background(accent).padding(horizontal = 14.dp, vertical = 7.dp).testTag("run-result-pill"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (bolt) {
            Icon(Icons.Filled.Bolt, null, tint = RunV3Colors.Bolt, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(3.dp))
        }
        Text(text, style = StepUpUi.type.smallButton.copy(fontSize = 15.sp), color = Color.White, maxLines = 1)
    }
}

@Composable
private fun ResultStat(label: String, value: String, tag: String, modifier: Modifier) {
    val c = StepUpUi.colors
    Column(modifier.semantics(mergeDescendants = true) {}) {
        Text(label, style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel, maxLines = 1)
        Text(value, style = StepUpUi.type.numberStat.copy(fontSize = 34.sp, lineHeight = 38.sp), color = c.label, maxLines = 1,
            softWrap = false, modifier = Modifier.testTag(tag))
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(text, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp, fontWeight = FontWeight.ExtraBold), color = StepUpUi.colors.label,
        modifier = Modifier.padding(top = 22.dp, bottom = 10.dp))
}

@Composable
private fun ResultCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Column(modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface).padding(horizontal = 18.dp), content = content)
}

@Composable
private fun Divider() = Box(Modifier.fillMaxWidth().height(1.dp).background(StepUpUi.colors.separator))

/** 결과 알림 줄 — 옅은 빨강 면 · 경고 아이콘 · 글 */
@Composable
private fun AlertLine(text: String, tag: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().padding(top = 12.dp).clip(RoundedCornerShape(16.dp)).background(c.errorFill)
            .padding(horizontal = 16.dp, vertical = 13.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.Error, contentDescription = null, tint = c.live, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(12.dp))
        Text(text, style = StepUpUi.type.rowTitle.copy(fontSize = 14.5.sp), color = c.live)
    }
}

/** 함께 달린 사람 한 줄 — 얼굴 · 이름 · 진행 막대 + "5km 중 5.00km" · 도착 / 달리는 중 */
@Composable
private fun TogetherLine(r: RunV3Together, accent: Color) {
    val c = StepUpUi.colors
    val goal = r.goalKm
    val km = r.km
    val arrived = goal != null && km != null && km >= goal - 0.005
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).padding(vertical = 10.dp).semantics(mergeDescendants = true) {}
            .testTag("run-result-together-${r.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (r.me) RunPupFace(46.dp, accent) else RunFaceDot(r.id, 46.dp)
        Spacer(Modifier.width(14.dp))
        Text(if (r.me) stringResource(R.string.rv3_me) else r.name, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.width(68.dp))
        Column(Modifier.weight(1f)) {
            if (goal != null && goal > 0 && km != null) {
                val f = (km / goal).toFloat().coerceIn(0f, 1f)
                Box(Modifier.fillMaxWidth().height(9.dp).clip(RoundedCornerShape(5.dp)).background(c.fill)) {
                    if (f > 0f) Box(Modifier.fillMaxWidth(f).fillMaxHeight().clip(RoundedCornerShape(5.dp)).background(accent))
                }
                Spacer(Modifier.height(6.dp))
                Text(stringResource(R.string.rv3_of_goal, kmShort(goal), "%.2f".format(km)), style = StepUpUi.type.caption.copy(fontSize = 14.sp),
                    color = c.secondaryLabel, maxLines = 1)
            } else if (km != null) {
                Text(stringResource(R.string.rv3_km, "%.2f".format(km)), style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel)
            }
        }
        Spacer(Modifier.width(14.dp))
        when {
            arrived -> Text(stringResource(R.string.rv3_arrived), style = StepUpUi.type.smallButton.copy(fontSize = 15.sp), color = c.success)
            r.live && !r.me -> Text(stringResource(R.string.rv3_running), style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel)
            else -> Unit
        }
    }
}

/**
 * 보상 — 정산이 끝났으면 이름 | 값 줄(크루) 뒤에 "받은 SUP" 합. 확인 전에는 "받은 SUP"에 정산 상태만, 무효 · 받지 못함은 까닭 한 줄과
 * 자세히 보기 · 보상 내역 보기. 다시 로그인해야 하면 그 버튼. 이름표는 예전 결과의 보상 칸과 같다(run-result-settle-* · run-result-reward).
 */
@Composable
private fun RewardCard(
    reward: ResultReward,
    rows: List<CrewRewardRow>,
    sentence: String?,
    accent: Color,
    onReason: () -> Unit,
    onHistory: () -> Unit,
) {
    val c = StepUpUi.colors
    ResultCard(Modifier.testTag("run-result-reward-card")) {
        if (reward.settle == Settle.DONE) {
            rows.forEach { row ->
                RewardRow(row.label, row.value, tag = row.tag)
                Divider()
            }
        }
        Row(Modifier.fillMaxWidth().heightIn(min = 70.dp), verticalAlignment = Alignment.CenterVertically) {
            // "받은 SUP"는 서버가 확인한 뒤에만 — 그 전 · 무효 · 받지 못함은 그 보상 줄의 이름(예상 보상 · 보상)
            Text(if (reward.settle == Settle.DONE) stringResource(R.string.rv3_received) else reward.label, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label,
                modifier = Modifier.weight(1f).testTag("run-result-reward-label"))
            when (reward.settle) {
                Settle.DONE -> Box(Modifier.testTag("run-result-settle-done")) {
                    Text(reward.amount, style = StepUpUi.type.numberStat.copy(fontSize = 34.sp, lineHeight = 36.sp), color = accent,
                        maxLines = 1, modifier = Modifier.testTag("run-result-reward"))
                }
                Settle.PENDING -> Row(verticalAlignment = Alignment.CenterVertically) {
                    if (reward.amount.isNotBlank()) {
                        Text(reward.amount, style = StepUpUi.type.numberStat.copy(fontSize = 28.sp, lineHeight = 30.sp), color = c.secondaryLabel,
                            maxLines = 1, modifier = Modifier.testTag("run-result-reward"))
                        Spacer(Modifier.width(8.dp))
                    }
                    StatusChip(stringResource(R.string.run_checking), "run-result-settle-pending")
                }
                Settle.VOID -> StatusChip(stringResource(R.string.run_reward_void), "run-result-settle-void")
                Settle.NOT_PAID -> StatusChip(stringResource(R.string.run_reward_not_paid), "run-result-settle-rejected")
            }
        }
        val reasons = when (reward.settle) {
            Settle.PENDING -> reward.notes
            Settle.NOT_PAID -> listOf(reward.notes.firstOrNull() ?: stringResource(R.string.run_reward_not_paid_note))
            Settle.VOID -> listOf(reward.reason ?: stringResource(R.string.run_void_default))
            Settle.DONE -> listOfNotNull(sentence)
        }
        if (reasons.isNotEmpty() || reward.settle == Settle.VOID || reward.settle == Settle.NOT_PAID || reward.signIn) {
            Divider()
            Column(Modifier.fillMaxWidth().padding(vertical = 12.dp)) {
                reasons.forEach { line ->
                    Text(line, style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel,
                        modifier = Modifier.padding(vertical = 2.dp).testTag("run-result-reward-note"))
                }
                when {
                    reward.settle == Settle.VOID -> TextLink(stringResource(R.string.run_details_more), onReason, "run-result-void-reason")
                    reward.settle == Settle.NOT_PAID -> TextLink(stringResource(R.string.run_reward_history), onHistory, "run-result-history")
                    reward.settle == Settle.PENDING && reward.signIn -> {
                        Spacer(Modifier.height(8.dp))
                        com.stepup.android.ui.components.SignInAgainButton()
                    }
                }
            }
        }
    }
}

@Composable
private fun RewardRow(label: String, value: String, tag: String?) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 62.dp).then(if (tag != null) Modifier.testTag(tag) else Modifier),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = StepUpUi.type.body.copy(fontSize = 16.sp), color = c.secondaryLabel, modifier = Modifier.weight(1f),
            maxLines = 1, overflow = TextOverflow.Ellipsis)
        // 받은 몫이다 — 부호가 없으면 + 를 붙인다
        val shown = if (value.startsWith("+") || value.startsWith("-")) value else "+$value"
        Text(shown, style = StepUpUi.type.numberStat.copy(fontSize = 24.sp, lineHeight = 26.sp), color = c.label, maxLines = 1)
    }
}

@Composable
private fun StatusChip(text: String, tag: String) {
    val c = StepUpUi.colors
    Box(Modifier.clip(RoundedCornerShape(50)).background(c.fill).padding(horizontal = 12.dp, vertical = 6.dp).testTag(tag)) {
        Text(text, style = StepUpUi.type.smallButton, color = c.secondaryLabel, maxLines = 1)
    }
}

@Composable
private fun TextLink(text: String, onClick: () -> Unit, tag: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.padding(top = 6.dp).clip(RoundedCornerShape(10.dp)).feedbackClickable(onClick = onClick).heightIn(min = 40.dp)
            .padding(horizontal = 2.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, style = StepUpUi.type.smallButton, color = c.accentText)
        Icon(Icons.Filled.ChevronRight, null, tint = c.accentText, modifier = Modifier.size(18.dp))
    }
}
