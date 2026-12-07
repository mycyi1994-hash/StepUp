package com.stepup.android.ui.screens.gacha

import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.format
import com.stepup.android.domain.minusYearsKx
import com.stepup.android.domain.plusYearsKx
import com.stepup.android.domain.minusMonthsKx
import com.stepup.android.domain.plusMonthsKx
import com.stepup.android.domain.minusWeeksKx
import com.stepup.android.domain.plusWeeksKx
import com.stepup.android.domain.minusDaysKx
import com.stepup.android.domain.plusDaysKx
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.DailyRewards
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.DrawStatus
import com.stepup.android.domain.RecentReward
import com.stepup.android.domain.RecentRewardKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts
import kotlin.time.Instant
import kotlinx.datetime.LocalDate

/*
 * 기회 내역(2026-12-01 리디자인 17) — 위에 남은 기회(무료 · 상급, 서버 draw_status — 누르면 그 종류의 출처별 남은 수 · 러닝 진행 안내창),
 * 전체 / 무료 / 상급, 아래 날짜별 줄(최근 받은 상자 — 서버 box_status 의 recent, 3일). 앱이 받은 내역만 보인다 —
 * 이번 주에 받은 수 · 쓴 수는 서버가 주지 않아 칸을 두지 않는다. 뽑기로 쓴 기회(−1)도 서버 내역이 없어 줄을 만들지 않는다.
 */

private enum class HistoryFilter { ALL, FREE, PREMIUM }

/** 받은 상자 한 줄이 어느 종류의 기회인가 — 러닝 상자는 일반(무료 뽑기), 한 주 · 연속 · 신발 레벨은 상급 */
internal fun RecentRewardKind.drawKind(): DrawKind? = when (this) {
    RecentRewardKind.RUN_BOX -> DrawKind.FREE
    RecentRewardKind.WEEK_BOX, RecentRewardKind.STREAK_BOX, RecentRewardKind.LEVEL_BOX -> DrawKind.PREMIUM
    RecentRewardKind.GOAL -> null
}

@Composable
internal fun ChanceHistoryPage(
    status: DrawStatus,
    premiumShown: Boolean,
    web3: Boolean,
    recent: List<RecentReward>?,
    onKind: (DrawKind) -> Unit,
    onClose: () -> Unit,
) {
    DrawFullPage(onDismiss = onClose) {
        ChanceHistoryContent(status, premiumShown, web3, recent, onKind, onClose, Modifier.statusBarsPadding().navigationBarsPadding())
    }
}

/** 판의 몸(창 없이) — 화면 확인(캡처)도 이것을 그린다 */
@Composable
internal fun ChanceHistoryContent(
    status: DrawStatus,
    premiumShown: Boolean,
    web3: Boolean,
    recent: List<RecentReward>?,
    onKind: (DrawKind) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    today: LocalDate = DailyRewards.gameDay(com.stepup.android.domain.epochMillis()),
) {
    val c = StepUpUi.colors
    var filter by rememberSaveable { mutableStateOf(HistoryFilter.ALL) }
    Box(Modifier.fillMaxSize().background(c.background).testTag("draw-history")) {
        Column(modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            PageHeader(stringResource(Res.string.sb_history), onClose)
            Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(top = 8.dp, bottom = 20.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    LeftCell(stringResource(Res.string.sb_hist_free_left), status.freeLeft, c.accentText, "draw-history-free", Modifier.weight(1f)) {
                        onKind(DrawKind.FREE)
                    }
                    if (premiumShown) {
                        LeftCell(
                            stringResource(Res.string.sb_hist_premium_left), status.shownLeft(DrawKind.PREMIUM, web3), CardViolet,
                            "draw-history-premium", Modifier.weight(1f),
                        ) { onKind(DrawKind.PREMIUM) }
                    }
                }
                if (premiumShown) {
                    Row(Modifier.padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        FilterChip(stringResource(Res.string.sb_filter_all), filter == HistoryFilter.ALL, "draw-history-all") { filter = HistoryFilter.ALL }
                        FilterChip(stringResource(Res.string.sb_filter_free), filter == HistoryFilter.FREE, "draw-history-only-free") { filter = HistoryFilter.FREE }
                        FilterChip(stringResource(Res.string.sb_filter_premium), filter == HistoryFilter.PREMIUM, "draw-history-only-premium") {
                            filter = HistoryFilter.PREMIUM
                        }
                    }
                }
                val rows = recent.orEmpty().mapNotNull { r -> r.kind.drawKind()?.let { r to it } }
                    .filter { (_, kind) ->
                        when (filter) {
                            HistoryFilter.ALL -> true
                            HistoryFilter.FREE -> kind == DrawKind.FREE
                            HistoryFilter.PREMIUM -> kind == DrawKind.PREMIUM
                        }
                    }
                    .sortedByDescending { it.first.atMs ?: 0L }
                Spacer(Modifier.height(18.dp))
                if (rows.isEmpty()) {
                    WhiteCard {
                        Text(
                            stringResource(Res.string.sb_hist_empty), style = StepUpUi.type.body.copy(color = c.secondaryLabel),
                            modifier = Modifier.padding(horizontal = 18.dp, vertical = 22.dp).testTag("draw-history-empty"),
                        )
                    }
                } else {
                    Timeline(rows, today)
                }
            }
        }
    }
}

/** 남은 기회 칸 — 이름 · 큰 수. 누르면 그 종류의 출처별 남은 수 */
@Composable
private fun LeftCell(label: String, value: Int, color: Color, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(22.dp)
    Column(
        modifier.heightIn(min = 96.dp).clip(shape).background(c.card).border(1.dp, c.rim, shape)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 14.dp).semantics(mergeDescendants = true) {}.testTag(tag),
        verticalArrangement = Arrangement.Center,
    ) {
        Text(label, style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp, color = c.secondaryLabel, fontWeight = FontWeight.SemiBold))
        NumText(stringResource(Res.string.dv2_count, value), 38.sp, color, Modifier.padding(top = 4.dp), unitSize = 17.sp)
    }
}

@Composable
private fun FilterChip(text: String, on: Boolean, tag: String, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val ink = if (c.dark) Color.Black else Color.White
    Box(
        Modifier.heightIn(min = 44.dp).clip(CircleShape)
            .background(if (on) c.label else c.card).border(1.dp, if (on) c.label else c.separator, CircleShape)
            .feedbackClickable(role = Role.Tab, onClick = onClick).semantics { selected = on }
            .padding(horizontal = 20.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.Bold, fontSize = 16.sp, color = if (on) ink else c.secondaryLabel))
    }
}

/** 날짜별 묶음 — 왼쪽 세로 줄의 점 · 날짜, 오른쪽 흰 카드에 그날의 줄들 */
@Composable
private fun Timeline(rows: List<Pair<RecentReward, DrawKind>>, today: LocalDate) {
    val c = StepUpUi.colors
    val locale = androidx.compose.ui.text.intl.Locale.current
    val dayFormat = com.stepup.android.domain.PatternFormatter(com.stepup.android.core.bestDatePattern(androidx.compose.ui.text.intl.Locale.current.language, "MMMd"), (locale).language)
    val timeFormat = com.stepup.android.domain.PatternFormatter("HH:mm", (locale).language)
    val groups = rows.groupBy { (r, _) -> r.atMs?.let(DailyRewards::gameDay) ?: r.day ?: today }.entries.sortedByDescending { it.key }.associate { it.key to it.value }
    val dotColor = c.primary
    Column(
        Modifier.fillMaxWidth().drawBehind {
            // 왼쪽 세로 줄(점들을 잇는다)
            val x = 9.dp.toPx()
            drawLine(c.separator, Offset(x, 12.dp.toPx()), Offset(x, size.height), 2.dp.toPx())
        }.testTag("draw-history-list"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        groups.forEach { (day, items) ->
            val label = when (day) {
                today -> stringResource(Res.string.sb_today)
                today.minusDaysKx(1) -> stringResource(Res.string.sb_yesterday)
                else -> day.format(dayFormat)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(18.dp).clip(CircleShape).background(dotColor))
                Spacer(Modifier.width(14.dp))
                Text(label, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp, color = c.secondaryLabel))
            }
            Box(Modifier.padding(start = 30.dp)) {
                WhiteCard {
                    items.forEachIndexed { i, (r, kind) ->
                        if (i > 0) CardDivider()
                        val time = r.atMs?.let { kotlin.time.Instant.fromEpochMilliseconds(it).toLocalDateTime(DailyRewards.GAME_ZONE).format(timeFormat) }
                        HistoryRow(r.kind, kind, time)
                    }
                }
            }
        }
    }
}

@Composable
private fun HistoryRow(reward: RecentRewardKind, kind: DrawKind, time: String?) {
    val c = StepUpUi.colors
    val title = stringResource(
        when (reward) {
            RecentRewardKind.RUN_BOX -> Res.string.sb_hist_run_box
            RecentRewardKind.WEEK_BOX -> Res.string.sb_week_run
            RecentRewardKind.STREAK_BOX -> Res.string.sb_hist_streak
            else -> Res.string.sb_shoe_level
        },
    )
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).padding(horizontal = 14.dp, vertical = 10.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BoxArt(kind, Modifier.width(64.dp))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp, color = c.label))
            if (time != null) {
                Text(time, style = TextStyle(fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = c.secondaryLabel))
            }
        }
        NumText("+1", 24.sp, if (kind == DrawKind.FREE) c.accentText else CardViolet)
    }
}
