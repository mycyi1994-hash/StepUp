package com.stepup.android.ui.lite

import kotlinx.datetime.number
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
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.pluralStringResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.data.repo.LiteRepository
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.domain.lite.LiteMonth
import com.stepup.android.domain.lite.LiteRun
import com.stepup.android.ui.components.StepUpIcons
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch
import kotlin.time.Instant
import kotlinx.datetime.LocalDate

/** 내 기록 목록 — 불러오는 중 · 받은 러닝(더 있는지) · 못 읽음 · 라이트 서버 없음 */
sealed interface LiteRunsState {
    data object Loading : LiteRunsState
    data class Ready(val runs: List<LiteRun>, val more: Boolean) : LiteRunsState
    data object Failed : LiteRunsState
    data object Missing : LiteRunsState
}

/** 내 기록 — 최근부터 한 장씩(lite_runs 30개). 처음에는 이번 달 첫날까지 몇 장을 받아 달력 합을 맞춘다(많아야 다섯 장) */
class LiteRecordsViewModel(
    private val repo: LiteRepository = LiteRepository.shared,
    private val zone: kotlinx.datetime.TimeZone = kotlinx.datetime.TimeZone.currentSystemDefault(),
) : ViewModel() {
    private val _state = MutableStateFlow<LiteRunsState>(LiteRunsState.Loading)
    val state: StateFlow<LiteRunsState> = _state.asStateFlow()
    private var loading = false
    /** 읽는 동안 새로 올린 러닝이 있었다 — 끝나면 한 번 더 */
    private var again = false
    /** 처음 화면에 들어온 때는 init 이 이미 읽는다 */
    private var resumedOnce = false

    init {
        reload()
    }

    /** 처음부터 다시 — 불러오는 중을 보인다(다시 시도) */
    fun reload() = load(quiet = false)

    /**
     * 보이는 줄은 그대로 두고 뒤에서 다시 읽는다 — 라이트 러닝을 서버에 올린 뒤 · 화면으로 돌아왔을 때.
     * 못 읽으면 보이던 줄을 그대로 둔다.
     */
    fun refresh() {
        if (loading) { again = true; return }
        load(quiet = true)
    }

    /** 화면이 다시 보였다(기록 상세 · 다른 앱에서 돌아옴) */
    fun onResume() {
        if (!resumedOnce) { resumedOnce = true; return }
        refresh()
    }

    private fun load(quiet: Boolean) {
        if (loading) return
        loading = true
        val shown = _state.value as? LiteRunsState.Ready
        if (!quiet || shown == null) _state.value = LiteRunsState.Loading
        viewModelScope.launch {
            val monthStart = com.stepup.android.domain.todayIn(zone).let { d -> kotlinx.datetime.LocalDate(d.year, d.month, 1) }.atStartOfDayIn(zone).toEpochMilliseconds()
            val all = ArrayList<LiteRun>()
            var more = true
            var pages = 0
            var result: LiteRunsState? = null
            while (more && pages < FIRST_PAGES) {
                when (val r = repo.runs(before = all.lastOrNull()?.startedAt)) {
                    is LiteCall.Ok -> {
                        all += r.value
                        more = r.value.size >= com.stepup.android.data.remote.LiteApi.PAGE
                        pages++
                        if ((all.lastOrNull()?.startedAt ?: 0L) < monthStart) break
                    }
                    LiteCall.Missing -> { result = LiteRunsState.Missing; break }
                    LiteCall.SignIn, LiteCall.Failed -> {
                        result = if (all.isEmpty()) LiteRunsState.Failed else LiteRunsState.Ready(all.toList(), more = true)
                        break
                    }
                }
            }
            val fresh = result ?: LiteRunsState.Ready(all.distinctBy { it.id }, more)
            val now = _state.value as? LiteRunsState.Ready
            _state.value = when {
                // 조용히 다시 읽다 못 읽었다 — 보이던 줄 그대로
                quiet && now != null && fresh !is LiteRunsState.Ready -> now
                quiet && now != null && fresh is LiteRunsState.Ready -> merged(fresh, now)
                else -> fresh
            }
            loading = false
            if (again) {
                again = false
                load(quiet = true)
            }
        }
    }

    /** 새로 읽은 앞 장 + 이미 더 받아 둔 뒤쪽 줄(목록이 짧아져 위로 튀지 않게) */
    private fun merged(fresh: LiteRunsState.Ready, shown: LiteRunsState.Ready): LiteRunsState.Ready {
        val oldest = fresh.runs.lastOrNull()?.startedAt ?: return fresh
        val ids = fresh.runs.mapTo(HashSet()) { it.id }
        val older = shown.runs.filter { it.startedAt < oldest && it.id !in ids }
        return if (older.isEmpty()) fresh else LiteRunsState.Ready(fresh.runs + older, more = shown.more)
    }

    /** 다음 장(목록 끝에 닿았을 때) */
    fun loadMore() {
        val ready = _state.value as? LiteRunsState.Ready ?: return
        if (!ready.more || loading) return
        loading = true
        viewModelScope.launch {
            when (val r = repo.runs(before = ready.runs.lastOrNull()?.startedAt)) {
                is LiteCall.Ok -> _state.value = LiteRunsState.Ready(
                    (ready.runs + r.value).distinctBy { it.id }, more = r.value.size >= com.stepup.android.data.remote.LiteApi.PAGE,
                )
                // 다음 장을 못 읽었다 — 받은 것은 그대로, 더 묻지 않는다(다시 들어오면 처음부터)
                else -> _state.value = ready.copy(more = false)
            }
            loading = false
            // 다음 장을 읽는 동안 새로 올린 러닝이 있었다 — 그 줄 · 달력 합도 이어서 맞춘다
            if (again) {
                again = false
                load(quiet = true)
            }
        }
    }

    private companion object {
        const val FIRST_PAGES = 5
    }
}

/** 내 기록(시안 14) — 이번 달 달력(달린 날 파랑 · 거리 합 · 횟수), 아래 러닝 줄(혼자 · 번개, 날짜, 거리 · 시간) */
@Composable
fun LiteRecordsScreen(onBack: () -> Unit, onOpen: (String) -> Unit, model: LiteRecordsViewModel = viewModel { LiteRecordsViewModel() }) {
    val state by model.state.collectAsStateWithLifecycle()
    // 라이트 러닝을 서버에 올렸다 · 화면으로 돌아왔다 — 보이는 줄은 그대로 두고 다시 읽는다
    LaunchedEffect(model) {
        com.stepup.android.data.repo.LiteRuns.uploads.changed.collect { model.refresh() }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { model.onResume() }
    LiteRecordsContent(state, onBack = onBack, onOpen = onOpen, onRetry = model::reload, onMore = model::loadMore)
}

/** 내 기록 — 상태 없는 그림 */
@Composable
fun LiteRecordsContent(
    state: LiteRunsState,
    onBack: () -> Unit = {},
    onOpen: (String) -> Unit = {},
    onRetry: () -> Unit = {},
    onMore: () -> Unit = {},
    today: LocalDate = com.stepup.android.domain.todayIn(),
    zone: kotlinx.datetime.TimeZone = kotlinx.datetime.TimeZone.currentSystemDefault(),
) {
    val c = Lite.colors
    val list = rememberLazyListState()
    val runs = (state as? LiteRunsState.Ready)?.runs.orEmpty()
    // 목록 끝 셋 줄 앞에 닿으면 다음 장
    val nearEnd by remember { derivedStateOf { list.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0 } }
    LaunchedEffect(list, state) {
        snapshotFlow { nearEnd }.distinctUntilChanged().filter { it >= list.layoutInfo.totalItemsCount - 3 }.collect { onMore() }
    }
    Column(Modifier.fillMaxSize().testTag("lite-records")) {
        LiteHeader(stringResource(Res.string.lsh_records_title), onBack)
        LazyColumn(
            Modifier.fillMaxSize(), state = list,
            contentPadding = PaddingValues(start = Lite.Gutter, end = Lite.Gutter, top = 6.dp, bottom = 20.dp),
        ) {
            item {
                MonthCard(
                    month = if (state is LiteRunsState.Ready) LiteMonth.of(runs, today.year, today.month.number, zone) else null,
                    today = today,
                )
            }
            item {
                Text(
                    stringResource(Res.string.lsh_runs_section), style = liteText(18.sp, c.text, FontWeight.Bold),
                    modifier = Modifier.padding(start = 4.dp, top = 22.dp, bottom = 10.dp).semantics { heading() },
                )
            }
            when (state) {
                LiteRunsState.Loading -> item { NoteCard(stringResource(Res.string.lsh_records_loading)) }
                LiteRunsState.Failed, LiteRunsState.Missing -> item {
                    NoteCard(stringResource(Res.string.lsh_records_failed), action = stringResource(Res.string.lsh_retry), onAction = onRetry)
                }
                is LiteRunsState.Ready -> if (runs.isEmpty()) {
                    item { NoteCard(stringResource(Res.string.lsh_records_empty)) }
                } else {
                    itemsIndexed(runs, key = { _, run -> run.id }) { index, run ->
                        RunRow(run, first = index == 0, last = index == runs.lastIndex, today = today, zone = zone) { onOpen(run.id) }
                    }
                }
            }
        }
    }
}

/** 이번 달 카드 — "11월" · 거리 합 · 횟수, 아래 1일부터 칸(달린 날 파랑) */
@Composable
private fun MonthCard(month: LiteMonth?, today: LocalDate) {
    val c = Lite.colors
    val locale = androidx.compose.ui.text.intl.Locale.current ?: Locale.getDefault()
    val days = today.lengthOfMonth()
    LiteCard(Modifier.fillMaxWidth().testTag("lite-records-month")) {
        Column(Modifier.padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    today.month.getDisplayName(TextStyle.FULL_STANDALONE, locale),
                    style = liteText(16.sp, c.text, FontWeight.Bold), modifier = Modifier.weight(1f).semantics { heading() },
                )
                if (month != null) {
                    Text(
                        pluralStringResource(Res.plurals.lsh_month_summary, month.runs, LiteFormat.km1(month.meters / 1000.0), month.runs),
                        style = liteNum(14.sp, c.label), modifier = Modifier.testTag("lite-records-summary"),
                    )
                }
            }
            Spacer(Modifier.height(10.dp))
            (1..days).chunked(7).forEach { week ->
                Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    week.forEach { day ->
                        val ran = month?.days?.contains(day) == true
                        Box(
                            Modifier.weight(1f).aspectRatio(1f).clip(RoundedCornerShape(10.dp))
                                .background(if (ran) c.blue else c.adFill),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(day.toString(), style = liteNum(13.sp, if (ran) Color.White else c.muted))
                        }
                    }
                    repeat(7 - week.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

/** 러닝 한 줄 — 왼쪽 아이콘 칸(혼자 회색 · 번개 파랑), 종류 · 날짜, 오른쪽 거리 · 시간. 묶음 카드의 위 · 아래 모서리만 둥글다 */
@Composable
private fun RunRow(run: LiteRun, first: Boolean, last: Boolean, today: LocalDate, zone: kotlinx.datetime.TimeZone, onClick: () -> Unit) {
    val c = Lite.colors
    val r = Lite.CardRadius
    val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
    val kind = stringResource(if (run.flash) Res.string.lsh_kind_flash else Res.string.lsh_kind_solo)
    val whenText = liteWhen(run.startedAt, today, zone)
    Column(Modifier.fillMaxWidth().clip(shape).background(c.panel).testTag("lite-run-${run.id}")) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 72.dp).feedbackClickable(onClick = onClick)
                .padding(horizontal = 16.dp, vertical = 14.dp)
                .semantics(mergeDescendants = true) { contentDescription = "$kind $whenText ${LiteFormat.km2(run.km)}km" },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).background(if (run.flash) c.blueSoft else c.adFill),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    if (run.flash) Icons.Rounded.Bolt else StepUpIcons.TabRun, null,
                    tint = if (run.flash) c.blue else c.label, modifier = Modifier.size(24.dp),
                )
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(kind, style = liteText(16.sp, c.text, FontWeight.SemiBold))
                Text(whenText, style = liteText(14.sp, c.muted, FontWeight.SemiBold))
            }
            Column(horizontalAlignment = Alignment.End) {
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(LiteFormat.km2(run.km), style = liteNum(21.sp, if (run.void) c.muted else c.text), modifier = Modifier.alignByBaseline())
                    Text(stringResource(Res.string.lsh_km), style = liteText(13.sp, c.label, FontWeight.SemiBold), modifier = Modifier.padding(start = 2.dp).alignByBaseline())
                }
                Text(LiteFormat.duration(run.activeSec), style = liteNum(14.sp, c.label))
            }
        }
        if (!last) Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(c.divider))
    }
}

/** 오늘 07:12 · 어제 07:12 · 11월 29일 19:30 */
@Composable
internal fun liteWhen(millis: Long, today: LocalDate, zone: kotlinx.datetime.TimeZone): String {
    val at = kotlin.time.Instant.fromEpochMilliseconds(millis).toLocalDateTime(zone)
    val time = "${com.stepup.android.domain.zeroPad((at.hour).toLong(), 2)}:${com.stepup.android.domain.zeroPad((at.minute).toLong(), 2)}"
    return when (at.date) {
        today -> stringResource(Res.string.lsh_today_at, time)
        today.minusDaysKx(1) -> stringResource(Res.string.lsh_yesterday_at, time)
        else -> liteDate(millis, zone)
    }
}

/** 11월 30일 07:12(언어마다 모양은 글자 자원) */
@Composable
internal fun liteDate(millis: Long, zone: kotlinx.datetime.TimeZone): String {
    val locale = androidx.compose.ui.text.intl.Locale.current ?: Locale.getDefault()
    val pattern = stringResource(Res.string.lsh_date_pattern)
    return remember(millis, pattern, locale, zone) {
        runCatching { com.stepup.android.domain.PatternFormatter(pattern, (locale).language).format(kotlin.time.Instant.fromEpochMilliseconds(millis).toLocalDateTime(zone)) }.getOrDefault("")
    }
}

/** 안내 카드 — 불러오는 중 · 없음 · 못 읽음(다시 시도) */
@Composable
internal fun NoteCard(text: String, action: String? = null, onAction: () -> Unit = {}) {
    val c = Lite.colors
    LiteCard(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(text, style = liteText(15.sp, c.label, FontWeight.SemiBold), textAlign = TextAlign.Center)
            if (action != null) {
                Spacer(Modifier.height(12.dp))
                Box(
                    Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(22.dp)).border(2.dp, c.blue, RoundedCornerShape(22.dp))
                        .feedbackClickable(onClick = onAction).padding(horizontal = 20.dp).testTag("lite-retry"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(action, style = liteText(15.sp, c.blue, FontWeight.Bold))
                }
            }
        }
    }
}
