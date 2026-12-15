package com.stepup.android.ui.screens.challenge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.data.remote.ChallengeResult
import com.stepup.android.data.repo.ChallengeStore
import com.stepup.android.domain.Challenge
import com.stepup.android.domain.ChallengeKind
import com.stepup.android.domain.ChallengePast
import com.stepup.android.domain.ChallengeRun
import com.stepup.android.domain.ChallengeWeek
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.launch

/**
 * 이번 주 챌린지(2026-12-11 시안 「챌린지 · 업적 D안」 리스트형 — 서버 0144, 2026-12-14 수정본으로 설명 글을 걷어냄).
 * 카드 없이 면 한 장 · 구분선, 회색 면은 화면에 하나(보상). 숫자 · 달성은 서버 값([ChallengeStore]).
 */

/** 러닝 시작 줄에서 바로 연 챌린지 — 챌린지 화면이 들어올 때 한 번 읽고 비운다 */
object ChallengeFocus {
    @Volatile var code: String? = null

    fun take(): String? = code.also { code = null }
}

@Composable
fun ChallengesScreen(onBack: () -> Unit, onStartSolo: () -> Unit) {
    val week by ChallengeStore.week.collectAsStateWithLifecycle()
    var loading by remember { mutableStateOf(week == null) }
    var history by remember { mutableStateOf<List<ChallengePast>?>(null) }
    var open by rememberSaveable { mutableStateOf(ChallengeFocus.take()) }
    var past by rememberSaveable { mutableStateOf(false) }
    var rules by rememberSaveable { mutableStateOf(false) }
    var joined by rememberSaveable { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        ChallengeStore.refresh()
        loading = false
        history = ChallengeStore.history() ?: emptyList()
    }

    val w = week
    val current = w?.challenges?.firstOrNull { it.code == open }
    when {
        past -> {
            BackHandler { past = false }
            ChallengePastPage(history.orEmpty(), onBack = { past = false })
        }
        current != null && w != null -> {
            BackHandler { open = null; failed = false }
            ChallengeDetailPage(
                week = w, challenge = current, busy = busy, failed = failed,
                onBack = { open = null; failed = false },
                onRules = { rules = true },
                onJoin = {
                    if (!busy) {
                        busy = true; failed = false
                        scope.launch {
                            when (val r = ChallengeStore.join(current.code)) {
                                is ChallengeResult.Ok -> {
                                    val now = r.value.challenges.firstOrNull { it.code == current.code }
                                    // 참여할 때 이미 목표를 넘었으면 바로 달성 화면(시트 없이)
                                    if (now?.achieved != true) joined = current.code
                                }
                                else -> failed = true
                            }
                            busy = false
                        }
                    }
                },
                onClaim = {
                    if (!busy) {
                        busy = true; failed = false
                        scope.launch {
                            if (ChallengeStore.claim(current.code) !is ChallengeResult.Ok) failed = true
                            busy = false
                        }
                    }
                },
                onStartSolo = onStartSolo,
            )
        }
        else -> ChallengeListPage(
            week = w, loading = loading, history = history,
            onOpen = { open = it.code },
            onPast = { past = true },
            onBack = onBack,
        )
    }
    if (rules) ChallengeRulesSheet { rules = false }
    val joinedOne = w?.challenges?.firstOrNull { it.code == joined }
    if (joinedOne != null && w != null) {
        ChallengeJoinedSheet(
            challenge = joinedOne,
            onRunNow = { joined = null; onStartSolo() },
            onLater = { joined = null },
        )
    }
}

// ── 글 ───────────────────────────────────────────────────────────────

internal fun kmText(v: Double): String =
    if (kotlin.math.abs(v - Math.round(v)) < 0.005) Math.round(v).toString() else String.format(Locale.US, "%.1f", v)

private fun countText(v: Double): String = Math.round(v).toString()

@Composable
internal fun Challenge.name(): String = when (kind) {
    ChallengeKind.WEEK_KM -> stringResource(R.string.ch_name_week_km, kmText(goal))
    ChallengeKind.STREAK_DAYS -> stringResource(R.string.ch_name_streak, countText(goal))
    ChallengeKind.NIGHT_RUNS -> stringResource(R.string.ch_name_night, countText(goal))
    ChallengeKind.SINGLE_KM -> stringResource(R.string.ch_name_single, kmText(goal))
}

@Composable
internal fun challengeName(kind: ChallengeKind, goal: Double): String =
    Challenge(code = "", kind = kind, goal = goal).name()

/** "6.2 / 10 km" · "3 / 5일" · "1 / 3번" — [value] 를 바꿔 미리보기에도 쓴다 */
@Composable
internal fun Challenge.progressText(value: Double = progress): String = when (kind) {
    ChallengeKind.WEEK_KM, ChallengeKind.SINGLE_KM -> stringResource(R.string.ch_progress_km, kmText(value), kmText(goal))
    ChallengeKind.STREAK_DAYS -> stringResource(R.string.ch_progress_days, countText(value), countText(goal))
    ChallengeKind.NIGHT_RUNS -> stringResource(R.string.ch_progress_times, countText(value), countText(goal))
}

internal fun ChallengeKind.badge(): Int = when (this) {
    ChallengeKind.WEEK_KM -> R.drawable.challenge_badge_week_km
    ChallengeKind.STREAK_DAYS -> R.drawable.challenge_badge_streak
    ChallengeKind.NIGHT_RUNS -> R.drawable.challenge_badge_night
    ChallengeKind.SINGLE_KM -> R.drawable.challenge_badge_single
}

@Composable
private fun dateText(day: LocalDate): String =
    day.format(DateTimeFormatter.ofPattern(stringResource(R.string.ch_date_pattern), Locale.getDefault()))

/** 일요일 — 마감 날 */
@Composable
internal fun ChallengeWeek.endText(): String = dateText(week.plusDays(6))

/** "저녁 8:40" · "아침 7:12" — 12시간 시각에 때 한 낱말 */
@Composable
private fun timeOfDayText(millis: Long): String {
    val t = Instant.ofEpochMilli(millis).atZone(ChallengeWeek.ZONE).toLocalTime()
    val h12 = (t.hour % 12).let { if (it == 0) 12 else it }
    val clock = String.format(Locale.US, "%d:%02d", h12, t.minute)
    return stringResource(
        when (t.hour) {
            in 0..4 -> R.string.ch_tod_dawn
            in 5..11 -> R.string.ch_tod_morning
            in 12..17 -> R.string.ch_tod_day
            else -> R.string.ch_tod_evening
        },
        clock,
    )
}

private val shortDate: DateTimeFormatter = DateTimeFormatter.ofPattern("M.d")

// ── 부품 ─────────────────────────────────────────────────────────────

/** 챌린지 배지(스댕이) — 지난 주에 못 한 것은 회색 */
@Composable
internal fun ChallengeBadge(kind: ChallengeKind, size: Dp, gray: Boolean = false, modifier: Modifier = Modifier) {
    Image(
        painterResource(kind.badge()), contentDescription = null,
        modifier = modifier.size(size).then(if (gray) Modifier.alpha(0.55f) else Modifier),
        contentScale = ContentScale.Fit,
        colorFilter = if (gray) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) else null,
    )
}

@Composable
internal fun ChallengeBar(fraction: Float, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(c.fill)) {
        Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).height(4.dp).clip(RoundedCornerShape(2.dp)).background(c.primary))
    }
}

@Composable
private fun TopRow(onBack: () -> Unit, close: Boolean = false, onRules: (() -> Unit)? = null) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        // 공용 원 버튼(StepUpUi) — 뒤로 · 닫기
        if (close) {
            com.stepup.android.ui.components.CircleIconButton(
                Icons.Rounded.Close, stringResource(R.string.common_close), onBack,
                Modifier.testTag("blue-back"), cue = com.stepup.android.ui.experience.FeedbackCue.Back,
            )
        } else {
            com.stepup.android.ui.components.BackButton(onBack, Modifier.testTag("blue-back"))
        }
        Spacer(Modifier.weight(1f))
        if (onRules != null) {
            Text(
                stringResource(R.string.ch_rules), style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel,
                modifier = Modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                    .feedbackClickable(role = Role.Button, onClick = onRules).padding(horizontal = 8.dp, vertical = 14.dp)
                    .testTag("challenge-rules"),
            )
        }
    }
}

@Composable
private fun Divider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(StepUpUi.colors.separator))
}

@Composable
private fun SectionHead(title: String, side: String? = null, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Row(modifier.fillMaxWidth().padding(top = 28.dp, bottom = 6.dp), verticalAlignment = Alignment.Bottom) {
        Text(title, style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold), color = c.label,
            modifier = Modifier.weight(1f).semantics { heading() })
        if (side != null) Text(side, style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp), color = c.tertiaryLabel)
    }
}

/** 큰 숫자 + 작은 목표("6.2 / 10 km") */
@Composable
private fun BigProgress(value: String, rest: String, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Row(modifier, verticalAlignment = Alignment.Bottom) {
        Text(value, style = StepUpUi.type.numberStat.copy(fontSize = 48.sp, lineHeight = 50.sp), color = c.label,
            modifier = Modifier.alignByBaseline().testTag("challenge-progress"))
        Text(rest, style = StepUpUi.type.numberStat.copy(fontSize = 24.sp, lineHeight = 26.sp), color = c.secondaryLabel,
            modifier = Modifier.alignByBaseline())
    }
}

@Composable
private fun Challenge.bigParts(value: Double = progress): Pair<String, String> = when (kind) {
    ChallengeKind.WEEK_KM, ChallengeKind.SINGLE_KM -> kmText(value) to " / ${kmText(goal)} km"
    ChallengeKind.STREAK_DAYS -> current.toString() to " " + stringResource(R.string.ch_streak_unit)
    ChallengeKind.NIGHT_RUNS -> countText(value) to " / " + stringResource(R.string.ch_runs_count, Math.round(goal).toInt())
}

/** 회색 면 하나 — 보상 */
@Composable
private fun RewardBox(label: String, value: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.fillSecondary).padding(horizontal = 18.dp, vertical = 16.dp)
            .testTag("challenge-reward"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel, modifier = Modifier.weight(1f))
        Text(value, style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label)
    }
}

/** 이름 | 값 한 줄 */
@Composable
private fun ValueRow(name: String, value: String) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(name, style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp), color = c.secondaryLabel, modifier = Modifier.weight(1f))
        Text(value, style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp), color = c.label)
    }
}

// ── 02 목록 ───────────────────────────────────────────────────────────

@Composable
internal fun ChallengeListPage(
    week: ChallengeWeek?,
    loading: Boolean,
    history: List<ChallengePast>?,
    onOpen: (Challenge) -> Unit,
    onPast: () -> Unit,
    onBack: () -> Unit,
) {
    val c = StepUpUi.colors
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("challenge-list"),
        contentPadding = PaddingValues(bottom = 28.dp),
    ) {
        item(key = "back") { TopRow(onBack) }
        item(key = "head") {
            Column(Modifier.padding(top = 8.dp)) {
                Text(stringResource(R.string.ch_title), style = StepUpUi.type.section.copy(fontSize = 26.sp), color = c.label,
                    modifier = Modifier.semantics { heading() })
            }
        }
        if (week == null) {
            item(key = "wait") {
                Box(Modifier.fillMaxWidth().padding(top = 60.dp), contentAlignment = Alignment.Center) {
                    if (loading) CircularProgressIndicator(color = c.primary, strokeWidth = 3.dp, modifier = Modifier.size(28.dp))
                    else Text(stringResource(R.string.ch_failed), style = StepUpUi.type.rowSubtitle, color = c.secondaryLabel)
                }
            }
            return@LazyColumn
        }
        // 받을 보상 → 도전 중 차례. 맨 앞 하나는 크게
        val mine = week.claimable + week.inProgress
        if (mine.isNotEmpty()) {
            item(key = "doing-head") {
                Text(
                    stringResource(R.string.ch_doing), style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp),
                    color = c.secondaryLabel, modifier = Modifier.padding(top = 28.dp),
                )
            }
            item(key = "lead") { LeadChallenge(week, mine.first(), onOpen) }
            items(mine.drop(1), key = { "doing-" + it.code }) { ch ->
                Divider()
                ChallengeLine(ch, onOpen, showProgress = true)
            }
        }
        val open = week.open
        if (open.isNotEmpty()) {
            item(key = "open-head") { SectionHead(stringResource(R.string.ch_open_list)) }
            items(open, key = { "open-" + it.code }) { ch ->
                ChallengeLine(ch, onOpen, showProgress = false)
                Divider()
            }
        }
        val past = history.orEmpty()
        if (past.isNotEmpty()) {
            item(key = "past") {
                Row(
                    Modifier.padding(top = 18.dp).fillMaxWidth().heightIn(min = 64.dp).clip(RoundedCornerShape(12.dp))
                        .feedbackClickable(role = Role.Button, onClick = onPast).testTag("challenge-past"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(R.string.ch_past), style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold), color = c.label)
                        Text(stringResource(R.string.ch_past_done, past.count { it.achieved }),
                            style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.secondaryLabel)
                    }
                    past.filter { it.achieved }.take(4).forEachIndexed { i, p ->
                        ChallengeBadge(p.kind, 36.dp, modifier = Modifier.padding(start = if (i == 0) 0.dp else 2.dp))
                    }
                    Icon(Icons.Filled.ChevronRight, null, tint = c.tertiaryLabel, modifier = Modifier.size(20.dp))
                }
            }
        }
    }
}

@Composable
private fun LeadChallenge(week: ChallengeWeek, ch: Challenge, onOpen: (Challenge) -> Unit) {
    val c = StepUpUi.colors
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button) { onOpen(ch) }
            .padding(vertical = 6.dp).testTag("challenge-lead-${ch.code}"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(ch.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold), color = c.label)
                Spacer(Modifier.height(10.dp))
                val (big, rest) = ch.bigParts()
                BigProgress(big, rest)
            }
            ChallengeBadge(ch.kind, 92.dp)
        }
        Spacer(Modifier.height(12.dp))
        ChallengeBar(ch.fraction)
        Row(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 10.dp)) {
            Text(
                if (ch.claimable) stringResource(R.string.ch_reached) else stringResource(R.string.ch_days_left, week.daysLeft()),
                style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp), color = if (ch.claimable) c.accentText else c.tertiaryLabel,
                modifier = Modifier.weight(1f),
            )
            Text(stringResource(R.string.ch_reward_value), style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold), color = c.label)
        }
    }
}

@Composable
private fun ChallengeLine(ch: Challenge, onOpen: (Challenge) -> Unit, showProgress: Boolean) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 68.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button) { onOpen(ch) }
            .padding(vertical = 10.dp).testTag("challenge-${ch.code}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            if (showProgress) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(ch.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label,
                        modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(ch.progressText(), style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.secondaryLabel)
                }
                Spacer(Modifier.height(8.dp))
                ChallengeBar(ch.fraction, Modifier.padding(end = 4.dp))
            } else {
                Text(ch.name(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label)
                Text(stringResource(R.string.ch_people, "%,d".format(ch.people)), style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp),
                    color = c.tertiaryLabel)
            }
        }
        Spacer(Modifier.width(12.dp))
        ChallengeBadge(ch.kind, 44.dp)
    }
}

// ── 03 · 06 · 07 · 10 상세 ─────────────────────────────────────────────

@Composable
internal fun ChallengeDetailPage(
    week: ChallengeWeek,
    challenge: Challenge,
    busy: Boolean,
    failed: Boolean,
    onBack: () -> Unit,
    onRules: () -> Unit,
    onJoin: () -> Unit,
    onClaim: () -> Unit,
    onStartSolo: () -> Unit,
) {
    if (challenge.claimable) {
        ChallengeDonePage(week, challenge, busy, failed, onClose = onBack, onClaim = onClaim)
        return
    }
    val c = StepUpUi.colors
    Column(Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("challenge-detail-${challenge.code}")) {
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(bottom = 16.dp)) {
            item(key = "top") { TopRow(onBack, onRules = onRules) }
            item(key = "head") {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f).padding(top = 12.dp)) {
                        Text(challenge.name(), style = StepUpUi.type.section.copy(fontSize = 26.sp), color = c.label,
                            modifier = Modifier.semantics { heading() })
                        Spacer(Modifier.height(14.dp))
                        val (big, rest) = challenge.bigParts()
                        BigProgress(big, rest)
                    }
                    ChallengeBadge(challenge.kind, 112.dp)
                }
            }
            item(key = "bar") { DetailBar(week, challenge) }
            item(key = "runs") { WeekRuns(week, challenge) }
            if (!challenge.joined) {
                item(key = "about") {
                    SectionHead(stringResource(R.string.ch_detail))
                    ValueRow(stringResource(R.string.ch_period), stringResource(R.string.ch_until, week.endText()))
                    Divider()
                    ValueRow(stringResource(R.string.ch_together), stringResource(R.string.ch_people_n, "%,d".format(challenge.people)))
                }
            }
        }
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 12.dp)) {
            if (failed) {
                Text(stringResource(R.string.ch_failed), style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.live,
                    modifier = Modifier.padding(bottom = 8.dp))
            }
            RewardBox(stringResource(R.string.ch_reward), if (challenge.claimed) stringResource(R.string.ch_claimed) else stringResource(R.string.ch_reward_value))
            Spacer(Modifier.height(10.dp))
            if (!challenge.joined) {
                PrimaryButton(stringResource(R.string.ch_join), onJoin, Modifier.fillMaxWidth().testTag("challenge-join"),
                    state = if (busy) ButtonState.Loading else ButtonState.Idle, arrow = false)
            } else if (!challenge.claimed) {
                PrimaryButton(stringResource(R.string.ch_start_solo), onStartSolo, Modifier.fillMaxWidth().testTag("challenge-start"), arrow = false)
            }
        }
    }
}

/** 진행 막대 — 연속은 날짜 칸(월 ~ 일), 나머지는 한 줄 */
@Composable
private fun DetailBar(week: ChallengeWeek, ch: Challenge) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxWidth().padding(top = 12.dp)) {
        if (ch.kind == ChallengeKind.STREAK_DAYS) {
            // 목표 일수만큼 칸(2026-12-14 수정본 — 지금 이어지는 날부터)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                ch.streakWindow(week.week, week.today).forEach { day ->
                    Column(Modifier.weight(1f)) {
                        Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp))
                            .background(if (day in ch.days) c.primary else c.fill))
                        Spacer(Modifier.height(6.dp))
                        Text(
                            if (day == week.today) stringResource(R.string.ch_today) else stringResource(R.string.ch_day_n, day.dayOfMonth),
                            style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp, fontWeight = if (day == week.today) FontWeight.Bold else FontWeight.Normal),
                            color = if (day == week.today) c.accentText else c.tertiaryLabel, maxLines = 1,
                        )
                    }
                }
            }
            Text(stringResource(R.string.ch_streak_rule, kmText(ch.dayKm)), style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp),
                color = c.tertiaryLabel, modifier = Modifier.padding(top = 6.dp))
        } else {
            ChallengeBar(ch.fraction)
            Spacer(Modifier.height(6.dp))
            val note = when {
                ch.kind == ChallengeKind.NIGHT_RUNS -> stringResource(R.string.ch_night_rule, kmText(ch.minKm), ch.nightHour.toString())
                ch.joined && !ch.claimed -> stringResource(R.string.ch_days_left, week.daysLeft())
                else -> null
            }
            if (note != null) Text(note, style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp), color = c.tertiaryLabel)
        }
    }
}

/** 이번 주 기록 — 참여 전은 거리만, 참여 뒤는 오늘 줄(0 km) · +km */
@Composable
private fun WeekRuns(week: ChallengeWeek, ch: Challenge) {
    val runs = week.runs.sortedByDescending { it.startedAt }
    SectionHead(stringResource(R.string.ch_week_record))
    if (ch.joined && runs.none { it.day == week.today }) {
        RunLine(week.today, today = true, title = stringResource(R.string.ch_today), sub = null,
            value = kmText(0.0) + " km", muted = true)
        Divider()
    }
    runs.forEachIndexed { i, r ->
        val counted = when (ch.kind) {
            ChallengeKind.NIGHT_RUNS -> Instant.ofEpochMilli(r.startedAt).atZone(ChallengeWeek.ZONE).hour >= ch.nightHour && r.km >= ch.minKm
            else -> true
        }
        RunLine(
            r.day, today = r.day == week.today, title = stringResource(R.string.ch_solo_run),
            sub = timeOfDayText(r.startedAt),
            value = (if (ch.joined) "+" else "") + kmText(r.km) + " km",
            muted = !counted,
        )
        if (i < runs.lastIndex) Divider()
    }
}

@Composable
private fun RunLine(day: LocalDate, today: Boolean, title: String, sub: String?, value: String, muted: Boolean) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 62.dp).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.width(54.dp)) {
            Text(stringResource(R.string.ch_day_n, day.dayOfMonth), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp),
                color = if (today) c.accentText else c.label)
            Text(day.format(DateTimeFormatter.ofPattern("E", Locale.getDefault())), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp),
                color = c.tertiaryLabel)
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold), color = c.label)
            if (sub != null) Text(sub, style = StepUpUi.type.rowSubtitle.copy(fontSize = 12.sp), color = c.tertiaryLabel)
        }
        Text(value, style = StepUpUi.type.numberStat.copy(fontSize = 18.sp, lineHeight = 22.sp),
            color = if (muted) c.tertiaryLabel else c.label)
    }
}

// ── 10 달성 ───────────────────────────────────────────────────────────

@Composable
internal fun ChallengeDonePage(
    week: ChallengeWeek,
    challenge: Challenge,
    busy: Boolean,
    failed: Boolean,
    onClose: () -> Unit,
    onClaim: () -> Unit,
) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("challenge-done-${challenge.code}")) {
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(bottom = 16.dp)) {
            item(key = "top") { TopRow(onClose, close = true) }
            item(key = "pup") {
                Box(Modifier.fillMaxWidth().padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                    Image(painterResource(R.drawable.challenge_pup_done), contentDescription = null,
                        modifier = Modifier.height(220.dp).widthIn(max = 180.dp), contentScale = ContentScale.Fit)
                }
            }
            item(key = "head") {
                Text(stringResource(R.string.ch_reach_title, challenge.name()), style = StepUpUi.type.section.copy(fontSize = 26.sp), color = c.label,
                    modifier = Modifier.semantics { heading() })
                Spacer(Modifier.height(10.dp))
                val (big, rest) = challenge.bigParts()
                BigProgress(big, rest)
            }
            item(key = "week") {
                SectionHead(stringResource(R.string.ch_week_record))
                ValueRow(stringResource(R.string.ch_solo_run), stringResource(R.string.ch_runs_count, week.runs.size))
                Divider()
                ValueRow(stringResource(R.string.ch_farthest), String.format(Locale.US, "%.2f km", week.bestKm))
            }
        }
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 12.dp)) {
            if (failed) {
                Text(stringResource(R.string.ch_failed), style = StepUpUi.type.rowSubtitle.copy(fontSize = 13.sp), color = c.live,
                    modifier = Modifier.padding(bottom = 8.dp))
            }
            RewardBox(stringResource(R.string.ch_reward_get), stringResource(R.string.ch_reward_value))
            Spacer(Modifier.height(10.dp))
            PrimaryButton(stringResource(R.string.ch_claim), onClaim, Modifier.fillMaxWidth().testTag("challenge-claim"),
                state = if (busy) ButtonState.Loading else ButtonState.Idle, arrow = false)
        }
    }
}

// ── 11 지난 챌린지 ─────────────────────────────────────────────────────

@Composable
internal fun ChallengePastPage(history: List<ChallengePast>, onBack: () -> Unit) {
    val c = StepUpUi.colors
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("challenge-past-page"),
        contentPadding = PaddingValues(bottom = 28.dp),
    ) {
        item(key = "top") { TopRow(onBack) }
        item(key = "head") {
            Text(stringResource(R.string.ch_past), style = StepUpUi.type.section.copy(fontSize = 24.sp), color = c.label,
                modifier = Modifier.padding(top = 8.dp).semantics { heading() })
            BigProgress(history.count { it.achieved }.toString(), " " + stringResource(R.string.ch_done_unit),
                Modifier.padding(top = 8.dp, bottom = 12.dp))
        }
        items(history, key = { it.week.toString() + it.code }) { p ->
            val gray = !p.achieved
            Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.width(64.dp)) {
                    Text(p.week.format(shortDate), style = StepUpUi.type.numberStat.copy(fontSize = 16.sp, lineHeight = 18.sp),
                        color = if (gray) c.tertiaryLabel else c.label)
                    Text("~" + p.week.plusDays(6).format(shortDate), style = StepUpUi.type.rowSubtitle.copy(fontSize = 11.sp), color = c.tertiaryLabel)
                }
                Text(challengeName(p.kind, p.goal), style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold),
                    color = if (gray) c.tertiaryLabel else c.label, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                // 못 채운 주만 어디까지 갔는지("8.4 / 10 km")
                if (gray) {
                    Text(Challenge(code = p.code, kind = p.kind, goal = p.goal).progressText(p.progress),
                        style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.tertiaryLabel,
                        modifier = Modifier.padding(horizontal = 10.dp))
                }
                ChallengeBadge(p.kind, 44.dp, gray = gray)
            }
            Divider()
        }
    }
}

// ── 04 · 12 시트 ────────────────────────────────────────────────────────

@Composable
internal fun ChallengeJoinedSheet(challenge: Challenge, onRunNow: () -> Unit, onLater: () -> Unit) {
    val c = StepUpUi.colors
    RunSheet(onDismiss = onLater, showClose = false, modifier = Modifier.testTag("challenge-joined-sheet")) {
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(challenge.name(), style = StepUpUi.type.section.copy(fontSize = 26.sp), color = c.label)
                Text(stringResource(R.string.ch_joined_title), style = StepUpUi.type.section.copy(fontSize = 26.sp), color = c.label)
            }
            ChallengeBadge(challenge.kind, 84.dp)
        }
        Spacer(Modifier.height(22.dp))
        PrimaryButton(stringResource(R.string.ch_run_now), onRunNow, Modifier.fillMaxWidth().testTag("challenge-run-now"), arrow = false)
        Spacer(Modifier.height(4.dp))
        SheetTextButton(stringResource(R.string.ch_run_later), "challenge-run-later", onLater)
    }
}

@Composable
internal fun ChallengeRulesSheet(onClose: () -> Unit) {
    val c = StepUpUi.colors
    RunSheet(onDismiss = onClose, showClose = false, modifier = Modifier.testTag("challenge-rules-sheet")) {
        Text(stringResource(R.string.ch_rules_title), style = StepUpUi.type.section.copy(fontSize = 22.sp), color = c.label,
            modifier = Modifier.padding(top = 6.dp).semantics { heading() })
        Spacer(Modifier.height(12.dp))
        listOf(R.string.ch_rule_1, R.string.ch_rule_2, R.string.ch_rule_3, R.string.ch_rule_4, R.string.ch_rule_5).forEach { id ->
            Row(Modifier.padding(vertical = 5.dp)) {
                Box(Modifier.padding(top = 8.dp, end = 10.dp).size(4.dp).clip(CircleShape).background(c.secondaryLabel))
                Text(stringResource(id), style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp, lineHeight = 21.sp), color = c.label)
            }
        }
        Spacer(Modifier.height(20.dp))
        PrimaryButton(stringResource(R.string.common_ok), onClose, Modifier.fillMaxWidth().testTag("challenge-rules-ok"), arrow = false)
    }
}

@Composable
private fun ColumnScope.SheetTextButton(text: String, tag: String, onClick: () -> Unit) {
    Text(
        text, style = StepUpUi.type.button, color = StepUpUi.colors.secondaryLabel,
        modifier = Modifier.align(Alignment.CenterHorizontally).heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
            .feedbackClickable(role = Role.Button, onClick = onClick).padding(horizontal = 20.dp, vertical = 13.dp).testTag(tag),
    )
}
