package com.stepup.android.ui.screens.gacha

import com.stepup.android.domain.minusYearsKx
import com.stepup.android.domain.plusYearsKx
import com.stepup.android.domain.minusMonthsKx
import com.stepup.android.domain.plusMonthsKx
import com.stepup.android.domain.minusWeeksKx
import com.stepup.android.domain.plusWeeksKx
import com.stepup.android.domain.minusDaysKx
import com.stepup.android.domain.plusDaysKx
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.EventAvailable
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.data.remote.StepBox
import com.stepup.android.domain.BoxStatus
import com.stepup.android.domain.DailyRewards
import com.stepup.android.domain.DrawKind
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.formatSupDown
import com.stepup.android.ui.theme.StepUpFonts
import kotlinx.datetime.LocalDate
import java.time.format.TextStyle as DayStyle

/*
 * 상자 받는 곳(경제 4판 · 서버 0116, 2026-12-01 리디자인 04) — 위까지 올라온 넉넉한 시트.
 * 일반 상자: 오늘 러닝 걸음 막대(서버 문턱마다 상자 표시) · 출석 · 하루 걸음 상자(0128). 상급 상자: 한 주 러닝 막대 · 연속 목표 칸 ·
 * 신발 레벨 5 · 10 · 15 · 20(받은 레벨은 표시). 아래 "SUP로 상자 사기" → 상자 사기 판(16).
 * 숫자 · 받았는지는 모두 서버 값(box_status · step_box_claim · 오늘의 보상)이다 — 모르는 칸은 두지 않는다.
 */

private fun steps(n: Int): String = "${com.stepup.android.domain.formatGrouped((n).toLong())}"

internal fun supText(value: Double): String = formatSupDown(value, if (value % 1.0 == 0.0) 0 else 2)

/** 연속 칸 — 첫 칸의 날 · 채운 칸 수 · 칸 수. 오늘의 보상(0118)이 오늘 것이 아니거나 없으면 null(칸을 두지 않는다) */
internal data class StreakCells(val start: LocalDate, val done: Int, val need: Int)

internal fun streakCells(daily: DailyRewards?, need: Int, today: LocalDate): StreakCells? {
    if (daily == null || need <= 0 || !daily.isFor(today)) return null
    val boxIn = daily.streakBoxIn ?: return null
    val paid = daily.goalPaid != null
    // 남은 날(box_in, 0 = 오늘 채우면) — 오늘 받았으면 오늘까지, 아직이면 어제까지 채운 칸
    val done = (need - boxIn - (if (paid) 0 else 1)).coerceIn(0, need)
    val start = if (paid) today.minusDaysKx((done - 1).coerceAtLeast(0).toLong()) else today.minusDaysKx(done.toLong())
    return StreakCells(start, done, need)
}

/**
 * 상자 받는 곳 시트. 현황을 아직 못 읽었으면([boxes] = null) 불러오는 중 · 못 읽음과 다시 불러오기.
 * [stepBox] 는 하루 걸음 상자(0128 — 꺼졌거나 모르면 null), [daily] 는 연속 칸을 그릴 오늘의 보상.
 */
@Composable
fun BoxSourcesSheet(
    boxes: BoxStatus?,
    loading: Boolean,
    failed: Boolean,
    stepBox: StepBox?,
    runnerOn: Boolean,
    daily: DailyRewards?,
    onShop: () -> Unit,
    onReload: () -> Unit,
    onClose: () -> Unit,
) {
    DrawSheetFrame(
        title = stringResource(Res.string.boxes_title), onDismiss = onClose, modifier = Modifier.testTag("draw-sheet-boxes"), tall = true,
        actions = if (boxes == null && failed && !loading) {
            { SheetActions(stringResource(Res.string.dv2_action_reload), onReload, "boxes-reload") }
        } else null,
    ) {
        BoxSourcesContent(boxes, loading, failed, stepBox, runnerOn, daily, onShop)
    }
}

@Composable
internal fun ColumnScope.BoxSourcesContent(
    boxes: BoxStatus?,
    loading: Boolean,
    failed: Boolean,
    stepBox: StepBox?,
    runnerOn: Boolean,
    daily: DailyRewards?,
    onShop: () -> Unit,
    today: LocalDate = DailyRewards.gameDay(com.stepup.android.domain.epochMillis()),
) {
    val c = StepUpUi.colors
    if (boxes == null) {
        SheetBody(stringResource(if (failed && !loading) Res.string.boxes_failed else Res.string.boxes_loading))
        return
    }
    val blue = c.accentText
    // ── 일반 상자 ──
    GroupHead(DrawKind.FREE, stringResource(Res.string.boxes_normal), stringResource(Res.string.dv2_rules_daily))
    val runs = boxes.runBoxViews()
    if (runs.isNotEmpty()) {
        LabelValue(stringResource(Res.string.sb_today_run), stringResource(Res.string.sb_steps_value, steps(boxes.stepsToday.coerceAtLeast(0))), blue, "boxes-today")
        MarkerBar(
            value = boxes.stepsToday, marks = runs.map { it.steps to it.got }, kind = DrawKind.FREE, color = StageBlue,
            modifier = Modifier.testTag("boxes-run-bar"),
        )
    }
    val cards = buildList<@Composable (Modifier) -> Unit> {
        if (boxes.dailyFree > 0) add { m -> CheckInCard(boxes.dailyFree, m) }
        if (stepBox != null && stepBox.need > 0) add { m -> DayStepsCard(stepBox, m) }
        if (runnerOn) add { m -> NoteCard(stringResource(Res.string.sb_runner_level), stringResource(Res.string.v13_boxes_runner), m) }
    }
    CardGrid(cards)

    Spacer(Modifier.height(10.dp))
    // ── 상급 상자 ──
    GroupHead(DrawKind.PREMIUM, stringResource(Res.string.boxes_premium), null)
    if (boxes.weekTarget > 0) {
        LabelValue(stringResource(Res.string.sb_week_run), stringResource(Res.string.sb_steps_value, steps(boxes.stepsWeek.coerceAtLeast(0))), CardViolet, "boxes-week")
        MarkerBar(
            value = boxes.stepsWeek, marks = listOf(boxes.weekTarget to boxes.weekGot), kind = DrawKind.PREMIUM, color = CardViolet,
            modifier = Modifier.testTag("boxes-week-bar"),
        )
    }
    val streak = streakCells(daily, boxes.streakDays, today)
    if (streak != null) {
        SectionLabel(stringResource(Res.string.v13_boxes_streak, streak.need))
        StreakRow(streak)
    }
    SectionLabel(stringResource(Res.string.sb_shoe_level))
    LevelRow(boxes.levelsGot)
    if (runnerOn) {
        CardGrid(listOf { m -> NoteCard(stringResource(Res.string.sb_runner_level), stringResource(Res.string.v13_boxes_runner5), m) })
    }
    Spacer(Modifier.height(6.dp))
    ChevronLink(stringResource(Res.string.sb_buy_with_sup), onShop, "boxes-buy-link", Modifier.align(Alignment.CenterHorizontally))
}

/** 묶음 머리 — 작은 상자 그림 · 이름 · 오른쪽 한 마디("매일") */
@Composable
private fun GroupHead(kind: DrawKind, name: String, trailing: String?) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().padding(top = 4.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        BoxArt(kind, Modifier.width(56.dp))
        Spacer(Modifier.width(10.dp))
        Text(name, style = StepUpUi.type.section.copy(fontSize = 19.sp, color = c.label), modifier = Modifier.weight(1f))
        if (trailing != null) Text(trailing, style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp, color = c.secondaryLabel, fontWeight = FontWeight.SemiBold))
    }
}

@Composable
private fun SectionLabel(text: String) {
    Text(text, style = StepUpUi.type.rowTitle.copy(color = StepUpUi.colors.label), modifier = Modifier.padding(top = 8.dp))
}

/** 이름 — 큰 수(색) */
@Composable
private fun LabelValue(label: String, value: String, color: Color, tag: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().padding(top = 4.dp).semantics(mergeDescendants = true) {}.testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = StepUpUi.type.rowTitle.copy(color = c.label), modifier = Modifier.weight(1f))
        NumText(value, 26.sp, color, unitSize = 13.sp, unitColor = c.secondaryLabel)
    }
}

/**
 * 걸음 막대 — 문턱마다 위에 상자(받았으면 색, 아니면 회색) · 아래 문턱 수, 지금 자리에 흰 동그라미. 막대 끝은 가장 큰 문턱의 1.2배.
 */
@Composable
private fun MarkerBar(value: Int, marks: List<Pair<Int, Boolean>>, kind: DrawKind, color: Color, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val top = (marks.maxOfOrNull { it.first } ?: 1).coerceAtLeast(1) * 1.2f
    val fraction = (value.coerceAtLeast(0) / top).coerceIn(0f, 1f)
    BoxWithConstraints(modifier.fillMaxWidth().height(92.dp)) {
        val w = maxWidth
        val barY = 46.dp
        Canvas(Modifier.fillMaxWidth().height(92.dp)) {
            val h = 10.dp.toPx()
            val y = barY.toPx() - h / 2
            drawRoundRect(c.fill, Offset(0f, y), Size(size.width, h), CornerRadius(h / 2))
            drawRoundRect(color, Offset(0f, y), Size(size.width * fraction, h), CornerRadius(h / 2))
        }
        marks.forEach { (at, got) ->
            val x = w * (at / top)
            BoxArt(kind, Modifier.offset(x = x - 30.dp, y = barY - 34.dp).width(60.dp), gray = !got)
            Text(
                steps(at), textAlign = TextAlign.Center,
                style = TextStyle(fontFamily = com.stepup.android.ui.theme.StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = 15.sp,
                    color = if (got || value >= at) c.label else c.secondaryLabel),
                modifier = Modifier.offset(x = x - 40.dp, y = barY + 14.dp).width(80.dp),
            )
        }
        // 지금 자리 — 흰 동그라미(테두리 색)
        Box(
            Modifier.offset(x = (w * fraction - 14.dp).coerceIn(0.dp, w - 28.dp), y = barY - 14.dp).size(28.dp).clip(CircleShape)
                .background(Color.White).border(4.dp, color, CircleShape),
        )
    }
}

/** 둘씩 한 줄 */
@Composable
private fun CardGrid(cards: List<@Composable (Modifier) -> Unit>) {
    cards.chunked(2).forEach { row ->
        Row(Modifier.fillMaxWidth().height(androidx.compose.foundation.layout.IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            row.forEach { it(Modifier.weight(1f).fillMaxHeight()) }
            if (row.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

@Composable
private fun SoftCard(modifier: Modifier, tag: String, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier.heightIn(min = 84.dp).clip(RoundedCornerShape(20.dp)).background(StepUpUi.colors.fillSecondary)
            .padding(horizontal = 16.dp, vertical = 14.dp).semantics(mergeDescendants = true) {}.testTag(tag),
        verticalArrangement = Arrangement.Center,
        content = content,
    )
}

/** 출석 — 하루 N개(서버 값) */
@Composable
private fun CheckInCard(perDay: Int, modifier: Modifier) {
    val c = StepUpUi.colors
    SoftCard(modifier, "boxes-check-in") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(40.dp).clip(CircleShape).background(CheckGreen), contentAlignment = Alignment.Center) {
                Icon(Icons.Outlined.EventAvailable, contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Text(stringResource(Res.string.boxes_check_in), style = StepUpUi.type.rowTitle.copy(color = c.label))
                Text(stringResource(Res.string.boxes_per_day, perDay), style = StepUpUi.type.rowSubtitle.copy(color = c.secondaryLabel))
            }
        }
    }
}

/** 하루 걸음 상자(0128) — 기준 · 막대 · 지금 / 기준(서버 값) */
@Composable
private fun DayStepsCard(box: StepBox, modifier: Modifier) {
    val c = StepUpUi.colors
    val fraction = if (box.got) 1f else (box.steps.toFloat() / box.need).coerceIn(0f, 1f)
    SoftCard(modifier, "boxes-day-steps") {
        Text(stringResource(Res.string.v13_boxes_day_steps, steps(box.need)), style = StepUpUi.type.rowTitle.copy(color = c.label), maxLines = 1)
        Box(Modifier.padding(top = 10.dp).fillMaxWidth().height(8.dp).clip(CircleShape).background(c.fill)) {
            if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction).height(8.dp).clip(CircleShape).background(StageBlue))
        }
        if (box.got) {
            Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.Check, contentDescription = null, tint = CheckGreen, modifier = Modifier.size(16.dp))
                Text(stringResource(Res.string.boxes_got), style = StepUpUi.type.rowSubtitle.copy(color = c.secondaryLabel, fontWeight = FontWeight.SemiBold))
            }
        } else {
            NumText(
                "${steps(box.steps.coerceAtMost(box.need))} / ${steps(box.need)}", 15.sp, c.secondaryLabel,
                Modifier.padding(top = 6.dp),
            )
        }
    }
}

/** 이름 · 한 마디(러너 레벨 상자) */
@Composable
private fun NoteCard(title: String, body: String, modifier: Modifier) {
    val c = StepUpUi.colors
    SoftCard(modifier, "boxes-runner") {
        Text(title, style = StepUpUi.type.rowTitle.copy(color = c.label))
        Text(body, style = StepUpUi.type.rowSubtitle.copy(color = c.secondaryLabel))
    }
}

/** 연속 목표 칸 — 요일 글자, 채운 칸은 보라 */
@Composable
private fun StreakRow(streak: StreakCells) {
    val c = StepUpUi.colors
    val locale = androidx.compose.ui.text.intl.Locale.current
    Row(Modifier.fillMaxWidth().testTag("boxes-streak"), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        repeat(streak.need) { i ->
            val on = i < streak.done
            val day = streak.start.plusDaysKx(i.toLong()).dayOfWeek.getDisplayName(DayStyle.SHORT, locale)
            Box(
                Modifier.weight(1f).heightIn(min = 46.dp).clip(RoundedCornerShape(14.dp)).background(if (on) CardViolet else c.fillSecondary),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    day, maxLines = 1,
                    style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.Bold, fontSize = 15.sp, color = if (on) Color.White else c.tertiaryLabel),
                )
            }
        }
    }
}

/** 신발 레벨 5 · 10 · 15 · 20 — 받은 레벨은 보라 동그라미에 체크, 아니면 회색 상자 */
@Composable
private fun LevelRow(got: List<Int>) {
    val c = StepUpUi.colors
    Row(Modifier.fillMaxWidth().testTag("boxes-levels"), horizontalArrangement = Arrangement.SpaceEvenly) {
        BOX_LEVELS.forEach { lv ->
            val on = lv in got
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                Box(
                    Modifier.size(64.dp).clip(CircleShape).background(if (on) CardViolet else c.fillSecondary),
                    contentAlignment = Alignment.Center,
                ) {
                    if (on) Icon(Icons.Filled.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(28.dp))
                    else BoxArt(DrawKind.PREMIUM, Modifier.width(42.dp), gray = true)
                }
                NumText(
                    stringResource(Res.string.sb_lv, lv), 16.sp, if (on) CardViolet else c.secondaryLabel, Modifier.padding(top = 6.dp),
                    unitSize = 14.sp,
                )
            }
        }
    }
}

/** 방금 산 결과 · 거절 까닭 한 줄 */
@Composable
internal fun BoxNoteLine(note: BoxNote, boxes: BoxStatus) {
    when (note) {
        is BoxNote.Bought -> RunNotice(
            stringResource(if (note.kind == BoxKind.NORMAL) Res.string.boxes_bought_normal else Res.string.boxes_bought_premium),
            kind = RunNoticeKind.Info, tag = "boxes-bought",
        )
        is BoxNote.Refused -> RunNotice(
            when (note.why) {
                BoxRefusal.NOT_ENOUGH -> stringResource(Res.string.boxes_refused_not_enough)
                BoxRefusal.LIMIT -> if (note.kind == BoxKind.NORMAL) stringResource(Res.string.boxes_refused_limit_day, boxes.normalLimit)
                else stringResource(Res.string.boxes_refused_limit_week, boxes.premiumLimit)
                BoxRefusal.NOT_SELLING -> stringResource(Res.string.boxes_block_selling)
                BoxRefusal.SIGN_IN -> stringResource(Res.string.boxes_refused_sign_in)
                BoxRefusal.OFFLINE, BoxRefusal.OTHER -> stringResource(Res.string.boxes_refused_other)
            },
            kind = RunNoticeKind.Warn, tag = "boxes-refused",
        )
    }
}

/**
 * "N SUP 로 살까요?" — 확인을 눌러야 보낸다. [buying] 이면 버튼이 도는 표시이고 닫히지 않는다.
 * [retry] 면 앞 요청의 답을 받지 못했다 — 다시 눌러도 한 번만 산다(같은 요청 번호).
 */
@Composable
internal fun BoxConfirmSheet(
    boxes: BoxStatus,
    kind: BoxKind,
    retry: Boolean,
    buying: Boolean,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val view = boxes.buyView(kind)
    val price = supText(view.price)
    DrawSheetFrame(
        title = stringResource(if (kind == BoxKind.NORMAL) Res.string.boxes_confirm_title_normal else Res.string.boxes_confirm_title_premium),
        onDismiss = { if (!buying) onCancel() },
        modifier = Modifier.testTag("draw-sheet-box-confirm"),
        actions = {
            DrawButton(
                if (retry) stringResource(Res.string.boxes_retry) else stringResource(Res.string.boxes_confirm_buy, price),
                onConfirm, Modifier.testTag("boxes-confirm"), loading = buying,
            )
            DrawButton(stringResource(Res.string.common_cancel), onCancel, Modifier.testTag("boxes-cancel"), DrawButtonStyle.Ghost, enabled = !buying)
        },
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            BoxArt(if (kind == BoxKind.NORMAL) DrawKind.FREE else DrawKind.PREMIUM, Modifier.width(180.dp))
        }
        SheetLine(
            stringResource(if (kind == BoxKind.NORMAL) Res.string.boxes_buy_today_label else Res.string.boxes_buy_week_label),
            stringResource(Res.string.boxes_of, view.bought, view.limit),
        )
        SheetLine(stringResource(Res.string.boxes_balance), stringResource(Res.string.price_sup, supText(boxes.balance)))
        if (retry) {
            RunNotice(stringResource(Res.string.boxes_retry_note), kind = RunNoticeKind.Warn, tag = "boxes-retry-note")
        }
    }
}
