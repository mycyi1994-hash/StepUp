package com.stepup.android.ui.screens.records

import com.stepup.android.domain.todayIn
import kotlinx.datetime.minusMonth
import kotlinx.datetime.yearMonth
import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.displayName
import com.stepup.android.domain.isAfter
import com.stepup.android.domain.isBefore
import com.stepup.android.domain.minusYearsKx
import com.stepup.android.domain.plusYearsKx
import com.stepup.android.domain.minusMonthsKx
import com.stepup.android.domain.plusMonthsKx
import com.stepup.android.domain.minusWeeksKx
import com.stepup.android.domain.plusWeeksKx
import com.stepup.android.domain.minusDaysKx
import com.stepup.android.domain.plusDaysKx
import com.stepup.android.core.AppServices
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.LocationOff
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.pluralStringResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.data.local.RecordTotals
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RecordPeriod
import com.stepup.android.domain.localDate
import androidx.compose.ui.draw.drawBehind
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.ui.text.style.TextOverflow
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.components.RimKind
import com.stepup.android.domain.mondayOf
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunCard
import com.stepup.android.ui.components.RunMapFrame
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.RunNumber
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSpec
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.RunStat
import com.stepup.android.ui.components.RunStatRow
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts
import kotlinx.datetime.LocalDate
import kotlinx.datetime.YearMonth
import kotlinx.datetime.TimeZone
import com.stepup.android.ui.components.StopBrush

/**
 * 내 기록(2026-12-01 시안 records-01) — 러닝 시작 메뉴의 "내 기록" · 내 정보의 "내 러닝 기록 보기" · 러닝 결과의 "기록".
 *
 * 위부터 주 · 월 · 전체 칸 → 파란 줄무늬 카드(그 기간의 거리 · 러닝 횟수 · 시간 · 평균 페이스, 스댕이) → 주일 때 월 ~ 일 배번 칸
 * (러닝한 날은 파랑, 크루 러닝이 있던 날은 보라, 없는 날은 "-") → 러닝 목록(크루 보라 머리글자 · 번개 파란 번개 · 혼자 회색 러너).
 * 처음엔 이번 주. 월을 한 번 더 누르면 기간 시트(지난 달 · 전체 — 예전 기간 알약이 하던 일). 위 합계는 기간 전체(불러온 줄만의 합이
 * 아니다)이고, 목록은 끝까지 내리면 더 읽는다. 상세 · 통계에 다녀와도 기간과 스크롤 위치는 그대로다.
 */
@Composable
fun RecordsScreen(
    onBack: () -> Unit = {},
    onOpenStats: (YearMonth) -> Unit = {},
    onOpenRun: (Long) -> Unit = {},
    onStartRun: () -> Unit = {},
    viewModel: RecordsViewModel = viewModel(factory = RecordsViewModel.Factory),
) {
    val load by viewModel.load.collectAsStateWithLifecycle()
    val period by viewModel.period.collectAsStateWithLifecycle()
    val first by viewModel.firstRecordAt.collectAsStateWithLifecycle()
    var sheetOpen by rememberSaveable { mutableStateOf(false) }
    val zone = remember { kotlinx.datetime.TimeZone.currentSystemDefault() }
    val today = com.stepup.android.domain.todayIn(zone)
    val thisMonth = YearMonth.from(today)
    // 크루 러닝 줄의 크루 이름 · 색 — 크루 목록(서버)에서. 모르는 크루면 "크루 러닝"
    val crews by remember { AppServices.crewCards.cards }.collectAsStateWithLifecycle()
    RecordsContent(
        load = load, period = period, onBack = onBack,
        onOpenStats = { onOpenStats((period as? RecordPeriod.Month)?.month ?: thisMonth) },
        onOpenPeriod = { sheetOpen = true }, onOpenRun = onOpenRun, onStartRun = onStartRun,
        onShowAll = { viewModel.setPeriod(RecordPeriod.All) }, onReload = viewModel::reload, onLoadMore = viewModel::loadMore,
        route = viewModel::route, cachedRoute = viewModel::cachedRoute, zone = zone, today = today,
        onPeriod = viewModel::setPeriod,
        crewOf = { id -> crews.firstOrNull { it.id == id }?.let { RecordCrew(it.name, it.bg) } },
    )
    if (sheetOpen) {
        PeriodSheet(
            current = period, thisMonth = thisMonth,
            firstMonth = minOf(first?.let { (it.localDate(zone)).yearMonth } ?: thisMonth, thisMonth),
            onApply = {
                viewModel.setPeriod(it)
                sheetOpen = false
            },
            onDismiss = { sheetOpen = false },
        )
    }
}

/** 크루 러닝 줄의 크루 — 이름 · 크루 색 번호(서버 image_bg) */
data class RecordCrew(val name: String, val bg: Int)

/** 기록 한 줄의 종류 — 크루 러닝 · 번개러닝(함께 출발, 크루 아님) · 혼자 */
internal enum class RecordKind { CREW, FLASH, SOLO }

internal val RunRecordRow.kind: RecordKind
    get() = when {
        crewId.isNotBlank() -> RecordKind.CREW
        partySize > 1 -> RecordKind.FLASH
        else -> RecordKind.SOLO
    }

/** 내 기록의 파랑 · 보라 */
private val RecBlue = Color(0xFF2458E9)
private val RecBlueDeep = Color(0xFF1A44C4)

@Composable
fun RecordsContent(
    load: RecordsLoad,
    period: RecordPeriod,
    onBack: () -> Unit = {},
    onOpenStats: () -> Unit = {},
    onOpenPeriod: () -> Unit = {},
    onOpenRun: (Long) -> Unit = {},
    onStartRun: () -> Unit = {},
    onShowAll: () -> Unit = {},
    onReload: () -> Unit = {},
    onLoadMore: () -> Unit = {},
    @Suppress("UNUSED_PARAMETER") route: suspend (Long) -> List<GeoPoint> = { emptyList() },
    @Suppress("UNUSED_PARAMETER") cachedRoute: (Long) -> List<GeoPoint>? = { null },
    listState: LazyListState = rememberLazyListState(),
    zone: kotlinx.datetime.TimeZone = kotlinx.datetime.TimeZone.currentSystemDefault(),
    today: LocalDate = com.stepup.android.domain.todayIn(zone),
    /** 주 · 월 · 전체 칸을 눌렀다 — 월은 이번 달 */
    onPeriod: (RecordPeriod) -> Unit = {},
    crewOf: (String) -> RecordCrew? = { null },
) {
    val thisMonth = (today).yearMonth
    // 첫 기록 전(H07) · 못 읽음(H10)은 제목만 — 기간 · 통계로 갈 것이 없다
    val firstEmpty = load is RecordsLoad.Ready && load.rows.isEmpty() && (!load.anyRecords || period == RecordPeriod.All)
    val bare = firstEmpty || load == RecordsLoad.Failed
    RecordsFrame(
        onBack, Modifier.testTag("records-screen"),
        crumb = stringResource(Res.string.hv3_records),
        trailing = if (bare) null else ({ HeaderLink(stringResource(Res.string.rec_stats), "records-stats", onOpenStats) }),
    ) {
        if (!bare) {
            PeriodTabs(
                period = period,
                onWeek = { onPeriod(RecordPeriod.Week(mondayOf(today))) },
                onMonth = {
                    // 이번 달이 아닌 달을 고르거나 다시 이번 달로 — 월을 이미 보고 있으면 기간 시트
                    if (period is RecordPeriod.Month) onOpenPeriod() else onPeriod(RecordPeriod.Month(thisMonth))
                },
                onAll = { onPeriod(RecordPeriod.All) },
                thisMonth = thisMonth,
                modifier = Modifier.padding(horizontal = RunSpec.Gutter).padding(top = 4.dp, bottom = 2.dp),
            )
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when (load) {
                RecordsLoad.Loading -> RecordsSkeleton()
                RecordsLoad.Failed -> RecordsState(
                    stringResource(Res.string.run_rec_failed_title), stringResource(Res.string.run_rec_failed_body),
                    Modifier.testTag("records-failed"), actionLabel = stringResource(Res.string.run_rec_reload), onAction = onReload,
                    actionTag = "records-reload", refresh = true,
                    backLabel = stringResource(Res.string.run_rec_back), onBackAction = onBack,
                )
                is RecordsLoad.Ready -> when {
                    firstEmpty -> RecordsState(
                        stringResource(Res.string.run_rec_empty_title), stringResource(Res.string.run_rec_empty_body),
                        Modifier.testTag("records-empty"), actionLabel = stringResource(Res.string.run_rec_start),
                        onAction = onStartRun, actionTag = "records-start-run", actionIcon = Icons.Filled.PlayArrow,
                        backLabel = stringResource(Res.string.run_rec_back), onBackAction = onBack, big = true,
                    )
                    else -> LazyColumn(
                        state = listState, modifier = Modifier.fillMaxSize().testTag("records-list"),
                        contentPadding = PaddingValues(start = RunSpec.Gutter, end = RunSpec.Gutter, top = 10.dp, bottom = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (load.stale) item(key = "stale") { StaleNotice(onReload) }
                        item(key = "summary") { Summary(load.period, load.totals, thisMonth) }
                        val week = load.period as? RecordPeriod.Week
                        if (week != null) item(key = "bibs") { WeekBibs(week.monday, load.rows, zone, today) }
                        if (load.rows.isEmpty()) {
                            item(key = "period-empty") {
                                RecordsState(
                                    stringResource(Res.string.run_rec_period_empty_title), stringResource(Res.string.run_rec_period_empty_body),
                                    Modifier.testTag("records-period-empty"), actionLabel = stringResource(Res.string.rec_show_all),
                                    onAction = onShowAll, actionTag = "records-show-all", art = RecordArt.Period,
                                    // 목록(LazyColumn) 안이라 높이가 끝이 없다 — 스크롤 · 남은 자리 채우기 없이 차례로(넣으면 무한 높이로 멈춘다)
                                    scroll = false,
                                )
                            }
                        }
                        items(load.rows, key = { it.id }) { row -> RecordRow(row, crewOf, zone, today) { onOpenRun(row.id) } }
                        if (load.more) {
                            item(key = "more") {
                                LaunchedEffect(load.rows.size) { onLoadMore() }
                                Box(Modifier.fillMaxWidth().padding(vertical = 18.dp), contentAlignment = Alignment.Center) {
                                    RunSpinner(Modifier.size(26.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** 주 · 월 · 전체 — 옅은 바탕 위 고른 칸만 흰 알약. 월은 고른 달이 이번 달이 아니면 그 달 이름(다시 누르면 기간 시트) */
@Composable
private fun PeriodTabs(
    period: RecordPeriod,
    onWeek: () -> Unit,
    onMonth: () -> Unit,
    onAll: () -> Unit,
    thisMonth: YearMonth,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    val monthLabel = (period as? RecordPeriod.Month)?.month?.takeIf { it != thisMonth }
        ?.let { rememberFormatter(Res.string.rec_month_pattern).format(it) }
        ?: stringResource(Res.string.hv3_rec_month)
    val tabs = listOf(
        Triple(stringResource(Res.string.hv3_rec_week), period is RecordPeriod.Week, onWeek) to "records-tab-week",
        Triple(monthLabel, period is RecordPeriod.Month, onMonth) to "records-period",
        Triple(stringResource(Res.string.hv3_rec_all), period == RecordPeriod.All, onAll) to "records-tab-all",
    )
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.fill).padding(4.dp),
    ) {
        tabs.forEach { (tab, tag) ->
            val (label, on, click) = tab
            Box(
                Modifier.weight(1f).heightIn(min = 46.dp).clip(RoundedCornerShape(14.dp))
                    .background(if (on) c.card else Color.Transparent)
                    .feedbackClickable(role = null, cue = FeedbackCue.Select, onClick = click)
                    .semantics {
                        role = Role.Tab
                        selected = on
                    }
                    .testTag(tag),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label, style = runTextStyle(16.sp, if (on) c.label else c.secondaryLabel, if (on) FontWeight.ExtraBold else FontWeight.SemiBold),
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * 파란 줄무늬 카드(records-01) — 기간 이름 · 큰 거리 · 러닝 · 시간 · 평균 페이스 · 스댕이. 러닝은 있는데 거리를 모르면 0km 로 단정하지 않는다.
 */
@Composable
private fun Summary(period: RecordPeriod, totals: RecordTotals, thisMonth: YearMonth) {
    val unknown = totals.runs > 0 && totals.measured == 0
    val none = totals.runs == 0
    val shape = RoundedCornerShape(26.dp)
    Box(Modifier.fillMaxWidth().testTag("records-summary")) {
        // 아래 두께 — 카드가 살짝 떠 있는 것처럼
        Box(Modifier.matchParentSize().padding(top = 8.dp).clip(shape).background(RecBlueDeep))
        Box(
            Modifier.fillMaxWidth().padding(bottom = 8.dp).clip(shape).background(RecBlue)
                .drawBehind {
                    val stripe = Color.White.copy(alpha = 0.07f)
                    val step = 34.dp.toPx()
                    val w = 14.dp.toPx()
                    var x = -size.height
                    while (x < size.width + size.height) {
                        drawLine(stripe, Offset(x, size.height), Offset(x + size.height * 0.6f, 0f), strokeWidth = w)
                        x += step
                    }
                }
                .padding(start = 24.dp, end = 20.dp, top = 22.dp, bottom = 22.dp),
        ) {
            com.stepup.android.ui.screens.walk.PupFace(
                100.dp, Modifier.align(Alignment.TopEnd), ring = Color.White, ringWidth = 4.dp,
            )
            Column(Modifier.fillMaxWidth()) {
                Text(
                    when (period) {
                        is RecordPeriod.Week -> stringResource(Res.string.hv3_rec_this_week)
                        RecordPeriod.All -> stringResource(Res.string.hv3_rec_all_time)
                        is RecordPeriod.Month -> if (period.month == thisMonth) stringResource(Res.string.hv3_rec_this_month)
                        else rememberFormatter(Res.string.rec_month_pattern).format(period.month)
                    },
                    style = runTextStyle(16.sp, Color.White.copy(alpha = 0.86f), FontWeight.SemiBold),
                )
                Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.padding(top = 2.dp)) {
                    Text(
                        if (unknown || none) "—" else km2(totals.meters),
                        style = TextStyle(fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = 64.sp, lineHeight = 66.sp, color = Color.White),
                        modifier = Modifier.alignByBaseline().testTag("records-distance"),
                    )
                    Spacer(Modifier.width(8.dp))
                    Text("km", style = runTextStyle(24.sp, Color.White, FontWeight.Bold), modifier = Modifier.alignByBaseline())
                }
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                    SummaryStat(stringResource(Res.string.hv3_rec_runs), stringResource(Res.string.hv3_rec_runs_n, totals.runs), "records-runs")
                    SummaryStat(stringResource(Res.string.hv3_rec_time), if (none) "—" else clockText(totals.seconds), "records-time")
                    SummaryStat(
                        stringResource(Res.string.hv3_rec_pace),
                        paceValue(totals.pacedSeconds, totals.pacedMeters) ?: "—", "records-pace",
                    )
                }
            }
        }
    }
}

@Composable
private fun SummaryStat(label: String, value: String, tag: String) {
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        Text(label, style = runTextStyle(14.sp, Color.White.copy(alpha = 0.8f), FontWeight.SemiBold), maxLines = 1)
        Text(
            value, style = TextStyle(fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = 26.sp, lineHeight = 30.sp, color = Color.White),
            maxLines = 1, modifier = Modifier.testTag(tag),
        )
    }
}

/**
 * 월 ~ 일 배번 칸(records-01) — 그날 달린 거리(km 한 자리). 러닝한 날은 파랑, 크루 러닝이 있던 날은 보라, 없는 날은 흰 칸 "-".
 * 아직 오지 않은 날도 흰 칸이다(0km 로 그리지 않는다).
 */
@Composable
private fun WeekBibs(monday: LocalDate, rows: List<RunRecordRow>, zone: kotlinx.datetime.TimeZone, today: LocalDate) {
    val c = StepUpUi.colors
    val locale = androidx.compose.ui.text.intl.Locale.current ?: java.util.Locale.getDefault()
    Row(Modifier.fillMaxWidth().testTag("records-week-bibs"), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        (0L until 7L).forEach { offset ->
            val day = monday.plusDaysKx(offset)
            val runs = rows.filter { it.startedAt.localDate(zone) == day }
            val meters = runs.sumOf { it.distanceMeters.coerceAtLeast(0.0) }
            val crew = runs.any { it.kind == RecordKind.CREW }
            val face = when {
                runs.isEmpty() -> c.card
                crew -> com.stepup.android.ui.screens.walk.CrewV3.Violet
                else -> RecBlue
            }
            val edge = when {
                runs.isEmpty() -> c.separator
                crew -> com.stepup.android.ui.screens.walk.CrewV3.VioletDeep
                else -> RecBlueDeep
            }
            val ink = if (runs.isEmpty()) c.label else Color.White
            val dayName = day.dayOfWeek.displayName(com.stepup.android.domain.DateNameStyle.SHORT, androidx.compose.ui.text.intl.Locale.current.language)
            val value = if (runs.isEmpty()) "-" else km(meters)
            val cd = stringResource(Res.string.hv3_rec_day_cd, dayName, value)
            val shape = RoundedCornerShape(14.dp)
            Box(
                Modifier.weight(1f).height(84.dp).semantics(mergeDescendants = true) { contentDescription = cd }
                    .testTag("records-bib-$offset"),
            ) {
                Box(Modifier.matchParentSize().padding(top = 5.dp).clip(shape).background(edge))
                Box(
                    Modifier.fillMaxWidth().height(79.dp).clip(shape).background(face)
                        .then(if (runs.isEmpty()) Modifier.border(1.dp, c.separator, shape) else Modifier),
                ) {
                    // 배번 구멍 둘
                    Box(Modifier.align(Alignment.TopStart).padding(start = 7.dp, top = 6.dp).size(5.dp).clip(CircleShape)
                        .background(if (runs.isEmpty()) c.separator else Color.White.copy(alpha = 0.55f)))
                    Box(Modifier.align(Alignment.TopEnd).padding(end = 7.dp, top = 6.dp).size(5.dp).clip(CircleShape)
                        .background(if (runs.isEmpty()) c.separator else Color.White.copy(alpha = 0.55f)))
                    Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(dayName, style = runTextStyle(13.sp, if (runs.isEmpty()) c.secondaryLabel else Color.White.copy(alpha = 0.85f), FontWeight.SemiBold), maxLines = 1)
                        Spacer(Modifier.height(4.dp))
                        Text(
                            value,
                            style = TextStyle(fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = 19.sp, lineHeight = 22.sp, color = ink),
                            maxLines = 1,
                        )
                    }
                }
            }
        }
    }
}

/** 기록 한 줄 — 종류 머리글자 · 이름 · 날짜와 시각 · 거리 · 시간. 카드 전체가 누르는 곳 */
@Composable
private fun RecordRow(
    row: RunRecordRow,
    crewOf: (String) -> RecordCrew?,
    zone: kotlinx.datetime.TimeZone,
    today: LocalDate,
    onClick: () -> Unit,
) {
    val c = StepUpUi.colors
    val date = row.startedAt.localDate(zone)
    val dateText = rememberFormatter(if (date.year == today.year) Res.string.run_rec_row_date else Res.string.run_rec_row_date_year).format(date)
    val time = kotlin.time.Instant.fromEpochMilliseconds(row.startedAt).toLocalDateTime(zone).time
    val clock = "${com.stepup.android.domain.zeroPad((time.hour).toLong(), 2)}:${com.stepup.android.domain.zeroPad((time.minute).toLong(), 2)}"
    val kind = row.kind
    val crew = if (kind == RecordKind.CREW) crewOf(row.crewId) else null
    val title = when (kind) {
        RecordKind.CREW -> crew?.name ?: stringResource(Res.string.hv3_rec_crew)
        RecordKind.FLASH -> stringResource(Res.string.hv3_rec_flash)
        RecordKind.SOLO -> stringResource(Res.string.hv3_rec_solo)
    }
    val shape = RoundedCornerShape(22.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 92.dp).clip(shape).background(c.card)
            .stepUpRim(shape, RimKind.Surface)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 14.dp).testTag("record-row-${row.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val iconShape = RoundedCornerShape(15.dp)
        when (kind) {
            RecordKind.CREW -> com.stepup.android.ui.screens.walk.CrewEmblem(
                (crew?.name ?: title).take(1),
                crew?.let { com.stepup.android.ui.screens.walk.CrewV3.emblem(it.bg) } ?: com.stepup.android.ui.screens.walk.CrewV3.Violet,
                54.dp,
            )
            RecordKind.FLASH -> Box(Modifier.size(54.dp).clip(iconShape).background(RecBlue), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Bolt, contentDescription = null, tint = Color.White, modifier = Modifier.size(28.dp))
            }
            RecordKind.SOLO -> Box(Modifier.size(54.dp).clip(iconShape).background(Color(0xFF5B6478)), contentAlignment = Alignment.Center) {
                Icon(Icons.AutoMirrored.Filled.DirectionsRun, contentDescription = null, tint = Color.White, modifier = Modifier.size(26.dp))
            }
        }
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = runTextStyle(17.sp, c.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("$dateText $clock", style = runTextStyle(14.sp, c.secondaryLabel, FontWeight.Medium), maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            Text(
                if (row.distanceMeters > 0) "${km2(row.distanceMeters)}km" else clockText(row.durationSec),
                style = TextStyle(fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 28.sp, color = c.label),
                maxLines = 1,
            )
            if (row.distanceMeters > 0) {
                Text(clockText(row.durationSec), style = runTextStyle(13.sp, c.secondaryLabel, FontWeight.SemiBold), maxLines = 1)
            }
        }
    }
}

/** 다시 읽기 실패 — 앞서 읽은 기록은 그대로 두고 알린다 */
@Composable
private fun StaleNotice(onRetry: () -> Unit) {
    RunNotice(
        stringResource(Res.string.rec_stale), Modifier.padding(vertical = 6.dp), kind = RunNoticeKind.Warn,
        action = stringResource(Res.string.rec_retry), onAction = onRetry, tag = "records-stale",
    )
}

/** 이 기간에는 기록이 없을 때(H08)의 합계 — 값 대신 "—"(0km 를 잰 것처럼 보이지 않는다) */
@Composable
private fun EmptyTotals() {
    val t = runTone()
    RunCard(Modifier.padding(top = 6.dp), padding = PaddingValues(horizontal = 18.dp, vertical = 16.dp)) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(stringResource(Res.string.run_rec_total_distance), style = runTextStyle(15.sp, t.label, FontWeight.SemiBold))
            RunNumber("—", unit = "km", size = 50.sp, unitSize = 22.sp, italicUnit = false)
            Text(stringResource(Res.string.run_rec_none_yet), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
        }
        Spacer(Modifier.height(14.dp))
        RunStatRow(
            listOf(
                RunStat(stringResource(Res.string.run_label_time), "—"),
                RunStat(stringResource(Res.string.run_label_pace), "—"),
                RunStat(stringResource(Res.string.rec_runs_label), "—"),
            ),
            valueSize = 24.sp,
        )
    }
}

/** 읽는 중(H09) — 도는 표시 · 안내 · 합계와 카드 자리. 숫자를 0으로 보이지 않는다 */
@Composable
private fun RecordsSkeleton() {
    val t = runTone()
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = RunSpec.Gutter).testTag("records-loading"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        RunSpinner(Modifier.padding(top = 8.dp).size(40.dp))
        Spacer(Modifier.height(12.dp))
        Text(stringResource(Res.string.run_rec_loading_title), style = runTextStyle(17.sp, t.text, FontWeight.Bold))
        Text(stringResource(Res.string.run_rec_loading_body), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
        Spacer(Modifier.height(18.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Bone(100.dp, 14.dp)
                Bone(176.dp, 38.dp)
            }
            Box(Modifier.padding(horizontal = 16.dp).width(1.5.dp).height(56.dp).background(t.divider))
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Bone(76.dp, 14.dp)
                Bone(100.dp, 28.dp)
            }
        }
        Spacer(Modifier.height(16.dp))
        repeat(3) {
            RunCard(Modifier.padding(vertical = 5.dp), padding = PaddingValues(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    MapBone(Modifier.weight(0.47f).height(98.dp))
                    Column(Modifier.weight(0.53f).padding(start = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Bone(70.dp, 12.dp)
                        Bone(124.dp, 26.dp)
                        Bone(84.dp, 12.dp)
                    }
                    Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = t.muted, modifier = Modifier.size(24.dp))
                }
            }
        }
    }
}

@Composable
private fun Bone(width: androidx.compose.ui.unit.Dp, height: androidx.compose.ui.unit.Dp) {
    val t = runTone()
    Box(Modifier.size(width, height).clip(RoundedCornerShape(height / 2)).background(t.track))
}

/** 썸네일 자리 — 지도를 흉내 내지 않는 옅은 결 */
@Composable
private fun MapBone(modifier: Modifier) {
    val t = runTone()
    val shape = RoundedCornerShape(RunSpec.CardRadius)
    Canvas(modifier.clip(shape).background(t.inset).border(1.dp, t.panelEdge, shape)) {
        val line = t.track
        listOf(0.2f to 0.9f, 0.55f to 1.2f, -0.1f to 0.5f).forEach { (from, to) ->
            drawLine(line, Offset(size.width * from, 0f), Offset(size.width * to, size.height), strokeWidth = 5.dp.toPx())
        }
        drawLine(line, Offset(0f, size.height * 0.62f), Offset(size.width, size.height * 0.38f), strokeWidth = 9.dp.toPx())
    }
}

/**
 * 기간 선택(H03) — 전체 기간 또는 한 달(이번 달부터 첫 기록의 달까지). 시트 안에서 고른 것은 "적용하기"를 눌러야 목록에
 * 들어간다(취소 · 바깥 · 뒤로는 그대로). 아직 오지 않은 달은 목록에 없다.
 */
@Composable
fun PeriodSheet(
    current: RecordPeriod,
    thisMonth: YearMonth,
    firstMonth: YearMonth,
    onApply: (RecordPeriod) -> Unit,
    onDismiss: () -> Unit,
) {
    val t = runTone()
    var pending by remember { mutableStateOf(current) }
    val monthFormat = rememberFormatter(Res.string.rec_month_pattern)
    val months = remember(thisMonth, firstMonth, current) {
        val listed = generateSequence(thisMonth) { it.minusMonth() }.takeWhile { it >= firstMonth }.toList()
        val chosen = (current as? RecordPeriod.Month)?.month?.takeIf { it <= thisMonth }
        (listed + listOfNotNull(chosen)).distinct().sortedDescending()
    }
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("period-sheet"), showClose = false) {
        Text(
            stringResource(Res.string.rec_period_pick),
            style = TextStyle(
                fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 25.sp, lineHeight = 1.3.em,
                letterSpacing = (-0.02).em, color = t.text,
            ),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(14.dp))
        Column(
            Modifier.fillMaxWidth().heightIn(max = 336.dp).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            PeriodChoice(stringResource(Res.string.rec_period_all), pending == RecordPeriod.All, "period-all") {
                pending = RecordPeriod.All
            }
            months.forEach { month ->
                PeriodChoice(monthFormat.format(month), pending == RecordPeriod.Month(month), "period-month-$month") {
                    pending = RecordPeriod.Month(month)
                }
            }
        }
        Spacer(Modifier.height(18.dp))
        RunButton(stringResource(Res.string.run_rec_apply), { onApply(pending) }, Modifier.testTag("period-apply"), italic = true)
        Spacer(Modifier.height(10.dp))
        RunButton(stringResource(Res.string.common_cancel), onDismiss, Modifier.testTag("period-cancel"), kind = RunButtonKind.Secondary)
    }
}

/** 기간 한 줄 — 왼쪽 동그라미(고르면 흰 바탕 체크) · 이름. 고른 줄은 파란 면 */
@Composable
private fun PeriodChoice(label: String, selected: Boolean, tag: String, onSelect: () -> Unit) {
    val t = runTone()
    val shape = RoundedCornerShape(12.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(shape)
            .background(
                if (selected) StopBrush.horizontalGradient(listOf(Color(0xFF0754FF), Color(0xFF1F66FF)))
                else StopBrush.verticalGradient(listOf(t.panelTop, t.panel)),
                shape,
            )
            .border(1.dp, if (selected) Color(0xFF4D8BFF) else t.panelEdge, shape)
            .feedbackClickable(role = Role.RadioButton, cue = FeedbackCue.Select, onClick = onSelect)
            .semantics { this.selected = selected }
            .testTag(tag)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(24.dp).clip(CircleShape)
                .then(if (selected) Modifier.background(Color.White) else Modifier.border(2.dp, t.label.copy(alpha = 0.8f), CircleShape)),
            contentAlignment = Alignment.Center,
        ) {
            if (selected) Icon(Icons.Filled.Check, contentDescription = null, tint = Color(0xFF0754FF), modifier = Modifier.size(17.dp))
        }
        Spacer(Modifier.width(14.dp))
        Text(
            label, style = runTextStyle(17.sp, if (selected) Color.White else t.text, FontWeight.Bold),
            textAlign = TextAlign.Start, modifier = Modifier.weight(1f),
        )
    }
}

/** 남색 러닝 바닥의 고른 면 — 통계 막대 말풍선 등에 쓴다 */
@Composable
fun selectedFace(): Color = if (runTone().dark) Color(0xFF16305A) else Color(0xFFE6EEFC)
