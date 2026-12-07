package com.stepup.android.ui.screens.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.RunnerLevel
import com.stepup.android.domain.RunnerLevelNotice
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.joinShown

/*
 * 러너 레벨(서버 0121, docs/runner-level-contract-2026-11-21.md) — 내 정보 카드 · 설명 시트 · 레벨이 올랐다는 알림 · 이름 옆 표시.
 * 숫자는 모두 서버 `runner_me` · `runner_badges` 값이다. 서버가 러너 레벨을 주지 않으면(함수가 없음 · 꺼짐 · 아직 못 읽음) 아무것도 그리지 않는다.
 */

private val NoRunnerLevel: StateFlow<RunnerLevel?> = MutableStateFlow(null)

/** 화면이 보는 러너 레벨 — 서버가 켠 값을 받았을 때만, 아니면 null(칸을 숨기고 신발 화면은 예전 글) */
@Composable
fun rememberRunnerLevel(): RunnerLevel? {
    val flow = remember { runCatching { AppServices.runnerLevel.level }.getOrNull() ?: NoRunnerLevel }
    return flow.collectAsState().value
}

/** 하루 에너지를 러너 레벨(걸음)이 정한다 — 신발 레벨로 에너지가 바뀐다고 말하지 않는다 */
@Composable
fun rememberRunnerEnergy(): Boolean = rememberRunnerLevel() != null

private fun steps(n: Long): String = "${com.stepup.android.domain.formatGrouped((n).toLong())}"

// ── 러너 레벨 시트(2026-12-01 3판 — docs/redesign/profile-2026-12-01 02) ─────────────────

/** 다음 보상 한 줄 — 어느 레벨에서 무엇을 받나(서버 `rewards` 로만 센다) */
internal enum class RunnerRewardKind { FREE_BOX, GIFT_BOX, BADGE }

/**
 * 지금 레벨 다음에 오는 보상 — 일반 상자(레벨마다), 상급 상자(N레벨마다), 배지(서버가 준 레벨). 만렙을 넘는 것 · 서버가 주지 않는 것은 뺀다.
 * 레벨 순으로 셋까지
 */
internal fun runnerNextRewards(level: RunnerLevel): List<Pair<Int, RunnerRewardKind>> {
    if (level.isMax) return emptyList()
    val r = level.rewards
    val next = level.level + 1
    val out = mutableListOf<Pair<Int, RunnerRewardKind>>()
    if ((r.freeEveryLevel ?: 0) > 0) out += next to RunnerRewardKind.FREE_BOX
    r.giftEvery?.takeIf { it > 0 }?.let { every ->
        val at = ((level.level / every) + 1) * every
        if (at <= level.maxLevel) out += at to RunnerRewardKind.GIFT_BOX
    }
    r.badgeLevels.firstOrNull { it > level.level && it <= level.maxLevel }?.let { out += it to RunnerRewardKind.BADGE }
    return out.sortedBy { it.first }.take(3)
}

private val SheetViolet = androidx.compose.ui.graphics.Color(0xFF7B5CFF)
private val SheetVioletSoft = androidx.compose.ui.graphics.Color(0xFFF0ECFF)

/** 러너 레벨 — 보라 카드(Lv · 다음 레벨까지 걸음 · 막대), 하루 에너지 · 러너 걸음 두 칸, 다음 보상. 주 행동은 "확인" 하나 */
@Composable
internal fun RunnerLevelInfoSheet(level: RunnerLevel, onClose: () -> Unit) {
    val c = StepUpUi.colors
    com.stepup.android.ui.components.BlueSheet(
        title = stringResource(Res.string.rl_info_title), onDismiss = onClose, compactTitle = true,
        modifier = Modifier.testTag("runner-level-info"),
        actions = { RunButton(stringResource(Res.string.common_ok), onClose, Modifier.testTag("runner-level-info-ok")) },
    ) {
        RunnerLevelSheetBody(level)
    }
}

/** 러너 레벨 시트 본문 — 상태 없는 그림(화면 캡처 검사가 바로 그린다) */
@Composable
internal fun RunnerLevelSheetBody(level: RunnerLevel) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp)).background(SheetViolet)
                .padding(horizontal = 22.dp, vertical = 20.dp).semantics(mergeDescendants = true) {}.testTag("runner-level-card"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                "Lv.${level.level}", style = StepUpUi.type.numberStat.copy(fontSize = 56.sp, lineHeight = 58.sp),
                color = androidx.compose.ui.graphics.Color.White, maxLines = 1,
            )
            Spacer(Modifier.width(18.dp))
            Column(Modifier.weight(1f)) {
                val toNext = level.stepsToNext
                Text(
                    if (toNext != null) stringResource(Res.string.rl_card_to_next, steps(toNext)) else stringResource(Res.string.rl_card_max),
                    style = runTextStyle(16.sp, androidx.compose.ui.graphics.Color.White, FontWeight.Bold), maxLines = 2,
                    modifier = Modifier.testTag("runner-level-next"),
                )
                Spacer(Modifier.height(10.dp))
                Box(Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(5.dp)).background(androidx.compose.ui.graphics.Color.White.copy(alpha = .3f))) {
                    Box(Modifier.fillMaxWidth(level.progress).height(10.dp).clip(RoundedCornerShape(5.dp)).background(androidx.compose.ui.graphics.Color.White))
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            level.energyMinutes?.let { minutes ->
                LevelFact(stringResource(Res.string.pv3_rl_energy), minutes.toString(), stringResource(Res.string.pv3_unit_min),
                    Modifier.weight(1f).testTag("runner-level-energy"))
            }
            LevelFact(stringResource(Res.string.pv3_rl_steps), steps(level.steps), null, Modifier.weight(1f).testTag("runner-level-steps"))
        }
        val next = runnerNextRewards(level)
        if (next.isNotEmpty()) {
            Text(
                stringResource(Res.string.pv3_rl_next), style = StepUpUi.type.section.copy(fontSize = 20.sp), color = c.label,
                modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
            )
            Column(Modifier.fillMaxWidth().testTag("runner-level-gives")) {
                next.forEachIndexed { index, (at, kind) ->
                    if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
                    RewardLine(at, kind)
                }
            }
        }
    }
}

@Composable
private fun LevelFact(label: String, value: String, unit: String?, modifier: Modifier) {
    val c = StepUpUi.colors
    Column(
        modifier.clip(RoundedCornerShape(20.dp)).background(c.fillSecondary).padding(horizontal = 18.dp, vertical = 14.dp)
            .semantics(mergeDescendants = true) {},
    ) {
        Text(label, style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.SemiBold))
        Spacer(Modifier.height(4.dp))
        com.stepup.android.ui.screens.settings.V3Number(value, unit, c.label, c.label, 28.sp, 15.sp)
    }
}

@Composable
private fun RewardLine(at: Int, kind: RunnerRewardKind) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 78.dp).padding(vertical = 8.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(58.dp).clip(androidx.compose.foundation.shape.CircleShape)
                .background(if (c.dark) SheetViolet.copy(alpha = .22f) else SheetVioletSoft),
            contentAlignment = Alignment.Center,
        ) {
            Text("Lv.$at", style = StepUpUi.type.numberStat.copy(fontSize = 18.sp, lineHeight = 20.sp), color = SheetViolet)
        }
        Spacer(Modifier.width(16.dp))
        Text(
            stringResource(
                when (kind) {
                    RunnerRewardKind.FREE_BOX -> Res.string.boxes_normal
                    RunnerRewardKind.GIFT_BOX -> Res.string.boxes_premium
                    RunnerRewardKind.BADGE -> Res.string.pv3_rl_badge
                },
            ),
            style = runTextStyle(19.sp, c.label, FontWeight.Bold), modifier = Modifier.weight(1f),
        )
        when (kind) {
            RunnerRewardKind.BADGE -> Box(
                Modifier.size(42.dp).clip(androidx.compose.foundation.shape.CircleShape)
                    .background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(androidx.compose.ui.graphics.Color(0xFFF5B640), androidx.compose.ui.graphics.Color(0xFFE08A12)))),
            )
            else -> androidx.compose.foundation.Image(
                org.jetbrains.compose.resources.painterResource(
                    if (kind == RunnerRewardKind.GIFT_BOX) Res.drawable.draw_box_closed_premium else Res.drawable.draw_box_closed_free,
                ),
                contentDescription = null, modifier = Modifier.size(width = 76.dp, height = 52.dp),
            )
        }
    }
}

// ── 레벨이 올랐어요 ─────────────────────────────────────────────────

/**
 * 러너 레벨이 올랐다 · 처음 본 러너 레벨 — 앱 셸이 탭 첫 화면에서 한 번 보인다([allowed]: 탭 첫 화면 · 첫 사용 안내 · 러닝 되살리기가
 * 없을 때). 달리는 동안에는 가리지 않는다. 닫으면 본 것으로 적는다(닫기 전에 앱이 꺼지면 다음에 다시).
 */
@Composable
fun RunnerLevelNoticeHost(allowed: Boolean) {
    val repo = remember { runCatching { AppServices.runnerLevel }.getOrNull() } ?: return
    val notice by repo.notice.collectAsState()
    val runningFlow = remember {
        com.stepup.android.core.AppServices.runActive()
    }
    val running by runningFlow.collectAsState(initial = true)
    val scope = rememberCoroutineScope()
    val shown = notice ?: return
    if (!allowed || running) return
    // 러너 레벨이 올랐다 — 업적 · 기록 갱신 소리(배치표 sfx_achievement), 창이 뜰 때 한 번
    val feedback = com.stepup.android.ui.experience.LocalFeedback.current
    androidx.compose.runtime.LaunchedEffect(shown) {
        if (shown is RunnerLevelNotice.LevelUp) feedback?.play(com.stepup.android.ui.experience.FeedbackCue.Achievement)
    }
    RunnerLevelNoticeSheet(shown, onClose = { scope.launch { repo.consumeNotice() } })
}

@Composable
fun RunnerLevelNoticeSheet(notice: RunnerLevelNotice, onClose: () -> Unit) {
    val t = runTone()
    RunSheet(onDismiss = onClose, modifier = Modifier.testTag("runner-level-notice")) {
        when (notice) {
            is RunnerLevelNotice.LevelUp -> {
                RunSheetText(
                    stringResource(Res.string.rl_up_title),
                    body = stringResource(Res.string.rl_up_levels, notice.from, notice.to),
                )
                val lines = buildList {
                    if (notice.energyFrom != null && notice.energyTo != null) {
                        add(stringResource(Res.string.rl_up_energy, notice.energyFrom!!, notice.energyTo!!))
                    }
                    boxesLine(notice.freeBoxes, notice.giftBoxes)?.let { add(it) }
                    notice.badge?.let { add(stringResource(Res.string.rl_up_badge, it)) }
                }
                // 왼쪽 정렬 — 제목 · Lv 줄과 같은 줄에서 시작한다. 상자 여는 방법 안내는 두지 않는다(상자 화면이 말한다)
                if (lines.isNotEmpty()) {
                    Spacer(Modifier.height(14.dp))
                    Column(Modifier.fillMaxWidth().testTag("runner-level-notice-lines"), horizontalAlignment = Alignment.Start) {
                        lines.forEach { line ->
                            Text(line, style = runTextStyle(15.sp, t.text, FontWeight.SemiBold), textAlign = TextAlign.Start,
                                modifier = Modifier.padding(vertical = 2.dp))
                        }
                    }
                }
            }
            is RunnerLevelNotice.Welcome -> {
                val body = when {
                    notice.freeBoxes > 0 && notice.giftBoxes > 0 ->
                        stringResource(Res.string.rl_welcome_both, notice.level, notice.freeBoxes, notice.giftBoxes)
                    notice.freeBoxes > 0 -> stringResource(Res.string.rl_welcome_free, notice.level, notice.freeBoxes)
                    notice.giftBoxes > 0 -> stringResource(Res.string.rl_welcome_gift, notice.level, notice.giftBoxes)
                    else -> stringResource(Res.string.rl_welcome_none, notice.level)
                }
                RunSheetText(stringResource(Res.string.rl_welcome_title), body = body, note = stringResource(Res.string.rl_welcome_note))
            }
        }
        Spacer(Modifier.height(20.dp))
        RunButton(stringResource(Res.string.common_ok), onClose, Modifier.testTag("runner-level-notice-ok"))
    }
}

/** 받은 상자 한 줄 — 받은 것이 없으면 null */
@Composable
private fun boxesLine(free: Int, gift: Int): String? = when {
    free > 0 && gift > 0 -> stringResource(Res.string.rl_up_boxes_both, free, gift)
    free > 0 -> stringResource(Res.string.rl_up_boxes_free, free)
    gift > 0 -> stringResource(Res.string.rl_up_boxes_gift, gift)
    else -> null
}

// ── 이름 옆 표시(크루 명단 · 대기실) ────────────────────────────────

/**
 * [ids] 의 배지(Lv10 · 20 · 30) — 목록마다 한 번에 묻고(받아 둔 값은 바로) 목록을 기다리게 하지 않는다. 내 러너 레벨이 꺼졌거나 서버에
 * 없으면 빈 값(표시를 두지 않는다).
 */
@Composable
fun rememberRunnerBadges(ids: List<String>): Map<String, Int> {
    val repo = remember { runCatching { AppServices.runnerLevel }.getOrNull() } ?: return emptyMap()
    val on = rememberRunnerLevel() != null
    val key = remember(ids) { ids.distinct().sorted() }
    var badges by remember { mutableStateOf(repo.cachedBadges(key)) }
    LaunchedEffect(key, on) {
        if (!on) return@LaunchedEffect
        badges = repo.cachedBadges(key)
        badges = repo.badges(key)
    }
    return if (on) badges else emptyMap()
}

/** 이름 옆 작은 글자 "러너 Lv10" — 배지가 없으면 null(색 면 · 알약 없이 글자만) */
@Composable
fun runnerNameMark(badge: Int?): String? = badge?.takeIf { it > 0 }?.let { stringResource(Res.string.rl_name_mark, it) }
