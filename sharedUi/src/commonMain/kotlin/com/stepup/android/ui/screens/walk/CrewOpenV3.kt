package com.stepup.android.ui.screens.walk

import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.number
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
import com.stepup.android.ui.components.RunBackButton
import android.content.Intent
import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.Draw
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.InviteLinks
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.repo.PlaceSearchResult
import com.stepup.android.domain.CrewRoomRules
import com.stepup.android.domain.CrewRules
import com.stepup.android.domain.CrewRunMath
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RoomCourse
import com.stepup.android.domain.RoomMode
import com.stepup.android.domain.RunCourse
import com.stepup.android.domain.StoryPlace
import com.stepup.android.ui.components.BrightMapTone
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpMap
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.community.stories.rangeSpan
import kotlinx.datetime.DayOfWeek
import kotlin.time.Instant
import kotlinx.datetime.LocalDate
import kotlinx.datetime.YearMonth
import java.time.format.TextStyle as DateTextStyle
import androidx.compose.ui.text.intl.Locale
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/*
 * 크루 달리기 열기(2026-12-01 시안 crewopen-01 · 03, meet-01 ~ 07) — 두 단계.
 *
 * 1. 어떻게 달릴까요(crewopen-01): 큰 카드 둘 — 누르면 바로 다음(버튼 없음).
 *    - 랜선: 입력 없이 바로 방을 연다(party_create_v2 REMOTE, 출발은 지금부터 10분 뒤 · 정원 20) → 크루 대기실(crewopen-02).
 *    - 만나서: 장소 · 코스 · 날짜 · 시각 · 정원을 정한다(crewopen-03) → 열었어요(meet-07).
 * 2. 만나서 정하기의 안쪽: 장소(meet-01) · 코스(meet-02, 그리기 meet-03 은 CrewCourseDraw) · 달력(meet-04) · 시각(meet-05) · 크루(meet-06).
 *
 * 크루를 여럿 가졌으면 위 크루 줄에서 고른다. 방은 서버가 방 번호를 준 뒤에만 그 방으로 간다. 같은 입력으로 다시 누르면 같은 요청 번호.
 */

/** 랜선 방 — 출발은 지금부터 이만큼 뒤(시안 "랜선 = 번개러닝과 같다") */
internal const val REMOTE_START_MS = 10 * 60_000L

/** 랜선 방의 정원 — 크루 방의 최대 */
internal val REMOTE_CAPACITY = CrewRunMath.ROOM_MAX

/** 만나서 달리기의 기본 정원 */
internal const val MEET_CAPACITY_DEFAULT = 10

/** 크루 고르기 한 줄 */
internal data class CrewChoice(val id: String, val name: String, val monogram: String, val members: Int, val bg: Int)

/** 열기 단계 */
internal enum class OpenStep { PICK, MEET, PLACE, COURSE, OPENED }

/** 만나는 곳 — 이름과 좌표(좌표는 지도에서 고른 자리, 모르면 null) */
internal data class MeetPlace(val name: String, val point: GeoPoint?)

/** 내 크루(가입 · 운영) — 크루 고르기 */
@Composable
internal fun rememberMyCrews(): List<CrewChoice> {
    val crews by AppServices.crewRepository.crews.collectAsStateWithLifecycle()
    return crews.filter { it.joined || it.owned }.map { crew ->
        CrewChoice(
            crew.id, crew.name, crew.monogram.ifBlank { crew.name.take(1) }, crew.memberCount,
            AppServices.crewCards.cardNow(crew.id)?.bg ?: CrewRules.bgFor(crew.id),
        )
    }
}

/**
 * 크루 달리기 열기 — [onCreated] 는 방을 연 크루 · 방 번호(크루를 바꿔 열었으면 바꾼 크루). 랜선은 연 뒤 바로, 만나서는 "방으로 가기"에서.
 * "열었어요"의 ✕ 는 [onBack] — 방은 서버에 그대로 있다(크루 탭 목록에서 다시 들어간다).
 */
@Composable
internal fun CrewOpenFlow(crewId: String, onBack: () -> Unit, onCreated: (crewId: String, partyId: Long) -> Unit) {
    val repo = AppServices.crewRepository
    val myCrews = rememberMyCrews()
    var crew by rememberSaveable { mutableStateOf(crewId) }
    val current = myCrews.firstOrNull { it.id == crew }
        ?: repo.crewOf(crew)?.let { CrewChoice(it.id, it.name, it.monogram.ifBlank { it.name.take(1) }, it.memberCount, CrewRules.bgFor(it.id)) }
        ?: CrewChoice(crew, "", "", 0, CrewRules.bgFor(crew))
    var step by rememberSaveable { mutableStateOf(OpenStep.PICK) }
    var pickingCrew by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<CreateProblem?>(null) }
    var opened by rememberSaveable { mutableLongStateOf(0L) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val here = rememberCurrentLocation()
    val crewPoint = AppServices.crewCards.cardNow(crew)?.point

    // 만나서 정하기 — 화면 회전에도 남긴다
    var placeName by rememberSaveable { mutableStateOf("") }
    var placeLat by rememberSaveable { mutableStateOf<Double?>(null) }
    var placeLng by rememberSaveable { mutableStateOf<Double?>(null) }
    var course by rememberSaveable(stateSaver = RoomCourseSaverV3) { mutableStateOf<RoomCourse?>(null) }
    // 날짜와 시각을 같은 기본 출발 시각에서 — 밤 늦게 열면 기본 출발이 다음 날이라, 날짜만 오늘로 두면 하루 전 시각이 되어 만들기가 막혔다
    val defaultStart = remember { kotlin.time.Instant.fromEpochMilliseconds(defaultPlanAt()).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()) }
    var day by rememberSaveable { mutableLongStateOf(defaultStart.date.toEpochDays()) }
    var minuteOfDay by rememberSaveable {
        mutableIntStateOf(defaultStart.time.let { it.hour * 60 + it.minute })
    }
    var capacity by rememberSaveable { mutableIntStateOf(MEET_CAPACITY_DEFAULT) }
    var sheet by rememberSaveable { mutableStateOf("") }
    val place = placeName.takeIf { it.isNotBlank() }?.let { MeetPlace(it, placeLat?.let { la -> placeLng?.let { ln -> GeoPoint(la, ln) } }) }
    val planAt = kotlinx.datetime.LocalDate.fromEpochDays(day).atTime(minuteOfDay / 60, minuteOfDay % 60).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()).toInstant().toEpochMilliseconds()
    val meetKey = rememberSaveable(crew, placeName, placeLat, course?.name, course?.points?.size, planAt, capacity) { com.stepup.android.domain.randomUuid() }

    fun create(mode: RoomMode, key: String) {
        if (busy) return
        if (com.stepup.android.core.AppServices.runActive().value) {
            problem = CreateProblem.Running
            return
        }
        busy = true
        problem = null
        scope.launch {
            val remote = mode == RoomMode.REMOTE
            // 랜선 방 이름은 "준호님의 크루 달리기"(시안 crewopen-02), 만나서는 코스 이름(없으면 만나는 곳)
            val nick = runCatching { AppServices.userPrefs.nickname.first() }.getOrNull().orEmpty().trim()
            val name = if (remote) {
                if (nick.isEmpty()) com.stepup.android.ui.components.stringNow(Res.string.crew3_room_remote) else com.stepup.android.ui.components.stringNow(Res.string.crew3_room_of, nick)
            } else {
                (course?.name ?: placeName).ifBlank { com.stepup.android.ui.components.stringNow(Res.string.crew3_mode_meet) }
            }.let { raw -> CrewRoomRules.normalizeName(raw).let { if (it.length > CrewRoomRules.NAME_MAX) it.take(CrewRoomRules.NAME_MAX).trim() else it } }
            val result = repo.createRoomV2(
                crew, name, if (remote) null else course, key,
                mode = mode,
                meetPlace = if (remote) null else placeName.trim().take(CrewRoomRules.MEET_MAX),
                planAtMs = if (remote) com.stepup.android.domain.epochMillis() + REMOTE_START_MS else planAt,
                capacity = if (remote) REMOTE_CAPACITY else capacity,
                meetPoint = if (remote) null else place?.point,
            )
            busy = false
            when (result) {
                is ServerResult.Ok -> if (remote) onCreated(crew, result.value) else {
                    opened = result.value
                    step = OpenStep.OPENED
                }
                is ServerResult.Retry -> problem = CreateProblem.Network
                is ServerResult.Rejected -> problem = when {
                    result.reason.contains("crew_run_done_today") -> CreateProblem.DoneToday
                    result.reason.contains("room_options_invalid") -> CreateProblem.Options
                    else -> CreateProblem.Rejected(result.reason)
                }
                is ServerResult.SignInRequired -> problem = CreateProblem.Rejected(result.reason)
            }
        }
    }

    when (step) {
        OpenStep.PICK -> {
            val remoteKey = rememberSaveable(crew) { com.stepup.android.domain.randomUuid() }
            CrewOpenPickContent(
                crew = current, multi = myCrews.size > 1, busy = busy, problem = problem,
                meetCenter = crewPoint ?: here,
                onBack = onBack,
                onCrew = { pickingCrew = true },
                onMeet = { problem = null; step = OpenStep.MEET },
                onRemote = { create(RoomMode.REMOTE, remoteKey) },
            )
        }
        OpenStep.MEET -> {
            SystemBackHandler { step = OpenStep.PICK }
            CrewMeetSetupContent(
                place = place, course = course, day = kotlinx.datetime.LocalDate.fromEpochDays(day), minuteOfDay = minuteOfDay, capacity = capacity,
                center = place?.point ?: course?.points?.firstOrNull() ?: crewPoint ?: here,
                busy = busy, problem = problem,
                onBack = { step = OpenStep.PICK },
                onPlace = { step = OpenStep.PLACE },
                onCourse = { step = OpenStep.COURSE },
                onDay = { day = it.toEpochDays(); problem = null },
                onCalendar = { sheet = "calendar" },
                onTime = { sheet = "time" },
                onCapacity = { capacity = it.coerceIn(CrewRoomRules.CAPACITY_MIN, CrewRunMath.ROOM_MAX); problem = null },
                onOpen = { create(RoomMode.TOGETHER, meetKey) },
            )
        }
        OpenStep.PLACE -> {
            SystemBackHandler { step = OpenStep.MEET }
            CrewPlacePicker(
                start = place?.point ?: crewPoint ?: here,
                onBack = { step = OpenStep.MEET },
                onPick = {
                    placeName = it.name
                    placeLat = it.point?.lat
                    placeLng = it.point?.lng
                    problem = null
                    step = OpenStep.MEET
                },
            )
        }
        OpenStep.COURSE -> {
            SystemBackHandler { step = OpenStep.MEET }
            CrewMeetCoursePicker(
                current = course,
                onBack = { step = OpenStep.MEET },
                onPick = {
                    course = it
                    step = OpenStep.MEET
                },
            )
        }
        OpenStep.OPENED -> {
            SystemBackHandler { onBack() }
            CrewOpenedContent(
                crewName = current.name, place = place, course = course, planAt = planAt, capacity = capacity,
                onClose = onBack,
                onRoom = { onCreated(crew, opened) },
                shareText = openedShareText(current.name, place, planAt, crew),
            )
        }
    }
    when (sheet) {
        "calendar" -> CrewCalendarSheet(
            selected = kotlinx.datetime.LocalDate.fromEpochDays(day),
            onPick = { day = it.toEpochDays(); sheet = ""; problem = null },
            onDismiss = { sheet = "" },
        )
        "time" -> CrewTimeSheet(
            minuteOfDay = minuteOfDay,
            onPick = { minuteOfDay = it; sheet = ""; problem = null },
            onDismiss = { sheet = "" },
        )
    }
    if (pickingCrew) {
        CrewChoiceSheet(
            crews = myCrews, selected = crew,
            onPick = {
                if (it != crew) {
                    crew = it
                    problem = null
                }
                pickingCrew = false
            },
            onDismiss = { pickingCrew = false },
        )
    }
}

/** 고른 코스를 화면 회전 · 잠깐 꺼짐에도 지킨다 */
private val RoomCourseSaverV3 = androidx.compose.runtime.saveable.Saver<RoomCourse?, List<String>>(
    save = { course -> course?.let { listOf(it.name, it.km.toString(), it.encodeTrack()) } ?: emptyList() },
    restore = { saved ->
        if (saved.size < 3) null else RoomCourse(0, saved[0], saved[1].toDoubleOrNull() ?: 0.0, RunCourse.decode(saved[2]))
    },
)

// ── 1. 어떻게 달릴까요 ───────────────────────────────────────────────

/** 대한민국 전체가 들어오는 두 끝 — 랜선 카드 · 랜선 대기실 지도 */
internal val KoreaSpan = listOf(GeoPoint(38.2, 126.1), GeoPoint(34.7, 129.4))

@Composable
internal fun CrewOpenPickContent(
    crew: CrewChoice,
    multi: Boolean,
    busy: Boolean,
    problem: CreateProblem?,
    meetCenter: GeoPoint?,
    onBack: () -> Unit,
    onCrew: () -> Unit,
    onMeet: () -> Unit,
    onRemote: () -> Unit,
) {
    val ink = crewV3Ink()
    CrewV3Page(
        modifier = Modifier.testTag("crew3-open"),
        scroll = false,
        top = { CrewV3Top(stringResource(Res.string.crew3_open_title), onBack, close = true) },
    ) {
        CrewV3Card(onClick = if (multi) onCrew else null, modifier = Modifier.testTag("crew3-open-crew")) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                CrewEmblem(crew.monogram, CrewV3.emblem(crew.bg), 52.dp)
                Spacer(Modifier.width(16.dp))
                Column(Modifier.weight(1f)) {
                    Text(crew.name, style = v3Text(19.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(stringResource(Res.string.crew3_members_n, crew.members), style = v3Text(15.sp, ink.sub))
                }
                if (multi) Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(22.dp))
            }
        }
        CrewOpenProblem(problem)
        CrewV3Label(stringResource(Res.string.crew3_open_how))
        ModeCard(
            title = stringResource(Res.string.crew3_mode_meet), sub = stringResource(Res.string.crew3_mode_meet_sub),
            modifier = Modifier.weight(1f).testTag("crew3-open-meet"), enabled = !busy, onClick = onMeet,
        ) {
            CrewV3Map(meetCenter, Modifier.fillMaxSize(), spanMeters = 600)
        }
        Spacer(Modifier.height(14.dp))
        ModeCard(
            title = stringResource(Res.string.crew3_mode_remote), sub = stringResource(Res.string.crew3_mode_remote_sub),
            modifier = Modifier.weight(1f).testTag("crew3-open-remote"), enabled = !busy, busy = busy, onClick = onRemote,
        ) {
            CrewV3Map(null, Modifier.fillMaxSize(), focus = KoreaSpan)
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
internal fun CrewOpenProblem(problem: CreateProblem?) {
    val text = when (problem) {
        null -> null
        CreateProblem.DoneToday -> stringResource(Res.string.crew5_create_failed_done)
        CreateProblem.Network -> stringResource(Res.string.crew3_open_failed_network)
        CreateProblem.Options -> stringResource(Res.string.d26_create_invalid)
        CreateProblem.Running -> stringResource(Res.string.tlf_create_running)
        is CreateProblem.Rejected -> stringResource(Res.string.crew3_open_failed)
    } ?: return
    Text(
        text, style = v3Text(14.sp, StepUpUi.colors.live, FontWeight.SemiBold), modifier = Modifier.padding(top = 10.dp, start = 4.dp)
            .testTag("crew3-open-problem"),
    )
}

/** 방식 카드 — 위 지도(스댕이) · 아래 제목 · 한 줄 · 보라 원 화살표. 누르면 바로 다음 */
@Composable
private fun ModeCard(
    title: String,
    sub: String,
    modifier: Modifier,
    enabled: Boolean,
    onClick: () -> Unit,
    busy: Boolean = false,
    map: @Composable () -> Unit,
) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(26.dp)
    Column(
        modifier.fillMaxWidth().clip(shape).background(ink.card).border(1.dp, ink.line, shape)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = "$title, $sub" },
    ) {
        Box(Modifier.weight(1f).fillMaxWidth()) {
            map()
            PupFace(84.dp, Modifier.align(Alignment.BottomEnd).padding(end = 18.dp, bottom = 14.dp), ring = Color.White, ringWidth = 4.dp)
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = v3Text(23.sp, ink.label, FontWeight.ExtraBold, 1.25f))
                Text(sub, style = v3Text(15.sp, ink.sub))
            }
            Box(Modifier.size(52.dp).clip(CircleShape).background(ink.violetSoft), contentAlignment = Alignment.Center) {
                if (busy) {
                    com.stepup.android.ui.components.RunSpinner(Modifier.size(22.dp))
                } else {
                    Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.violetText, modifier = Modifier.size(28.dp))
                }
            }
        }
    }
}

// ── 2. 만나서 정하기 ─────────────────────────────────────────────────

/** 날짜 배번 셋째 칸 — 내일 다음의 가장 가까운 주말(토 · 일) */
internal fun weekendAfterTomorrow(today: LocalDate): LocalDate =
    (2L..8L).map { today.plusDaysKx(it) }.first { it.dayOfWeek == DayOfWeek.SATURDAY || it.dayOfWeek == DayOfWeek.SUNDAY }

@Composable
internal fun CrewMeetSetupContent(
    place: MeetPlace?,
    course: RoomCourse?,
    day: LocalDate,
    minuteOfDay: Int,
    capacity: Int,
    center: GeoPoint?,
    busy: Boolean,
    problem: CreateProblem?,
    onBack: () -> Unit,
    onPlace: () -> Unit,
    onCourse: () -> Unit,
    onDay: (LocalDate) -> Unit,
    onCalendar: () -> Unit,
    onTime: () -> Unit,
    onCapacity: (Int) -> Unit,
    onOpen: () -> Unit,
    today: LocalDate = com.stepup.android.domain.todayIn(),
    nowMs: Long = com.stepup.android.domain.epochMillis(),
) {
    val ink = crewV3Ink()
    val planAt = day.atTime(minuteOfDay / 60, minuteOfDay % 60).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()).toInstant().toEpochMilliseconds()
    val past = planAt < nowMs - 5 * 60_000L
    val mapHeight = (with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() } * 0.42f).dp.coerceIn(220.dp, 420.dp)
    CrewV3Page(
        modifier = Modifier.testTag("crew3-meet"),
        top = { CrewV3Top(stringResource(Res.string.crew3_mode_meet), onBack) },
        bottom = {
            PrimaryButton(
                stringResource(Res.string.crew3_open_submit), onOpen,
                state = when {
                    busy -> ButtonState.Loading
                    place == null || past -> ButtonState.Disabled
                    else -> ButtonState.Idle
                },
                modifier = Modifier.fillMaxWidth().testTag("crew-create-open"),
            )
        },
    ) {
        CrewV3Card {
            CrewV3Map(center, Modifier.fillMaxWidth().height(mapHeight), spanMeters = 650) {
                SeatRing(capacity, emptyList(), Modifier.fillMaxSize().padding(vertical = 10.dp))
                MapPill(
                    stringResource(Res.string.crew3_capacity_upto, capacity), Modifier.align(Alignment.TopEnd).padding(14.dp),
                    accent = true,
                )
            }
            CrewV3Rows(
                listOf(
                    CrewV3Row(stringResource(Res.string.crew3_row_place), place?.name ?: stringResource(Res.string.crew3_pick), onClick = onPlace,
                        tag = "crew3-meet-place"),
                    CrewV3Row(
                        stringResource(Res.string.crew3_row_course),
                        course?.let { stringResource(Res.string.crew3_course_value, it.name, courseKm(it.km)) } ?: stringResource(Res.string.crew3_course_none),
                        onClick = onCourse, tag = "crew3-meet-course",
                    ),
                ),
                divideTop = true,
            )
        }
        CrewV3Label(stringResource(Res.string.crew3_row_when))
        val tomorrow = today.plusDaysKx(1)
        val weekend = weekendAfterTomorrow(today)
        val custom = day != today && day != tomorrow && day != weekend
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CrewV3Bib(stringResource(Res.string.crew3_today), monthDay(today), day == today, { onDay(today) }, Modifier.weight(1f), tag = "crew3-day-today")
            CrewV3Bib(stringResource(Res.string.crew3_tomorrow), monthDay(tomorrow), day == tomorrow, { onDay(tomorrow) }, Modifier.weight(1f),
                tag = "crew3-day-tomorrow")
            CrewV3Bib(weekdayShort(weekend), monthDay(weekend), day == weekend, { onDay(weekend) }, Modifier.weight(1f), tag = "crew3-day-weekend")
            CrewV3Bib(
                if (custom) monthDay(day) else stringResource(Res.string.crew3_other_day),
                if (custom) weekdayShort(day) else stringResource(Res.string.crew3_calendar),
                custom, onCalendar, Modifier.weight(1f), tag = "crew3-day-other",
            )
        }
        Spacer(Modifier.height(12.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CrewV3Card(Modifier.weight(1f).testTag("crew3-meet-time"), onClick = onTime) {
                Column(Modifier.padding(horizontal = 20.dp, vertical = 16.dp)) {
                    Text(stringResource(Res.string.crew3_row_time), style = v3Text(15.sp, ink.sub, FontWeight.SemiBold))
                    Spacer(Modifier.height(8.dp))
                    TimeValue(minuteOfDay)
                }
            }
            CrewV3Card(Modifier.weight(1f)) {
                Column(Modifier.padding(horizontal = 20.dp, vertical = 16.dp)) {
                    Text(stringResource(Res.string.crew3_row_capacity), style = v3Text(15.sp, ink.sub, FontWeight.SemiBold))
                    Spacer(Modifier.height(6.dp))
                    CrewV3Stepper(
                        capacity, onMinus = { onCapacity(capacity - 1) }, onPlus = { onCapacity(capacity + 1) },
                        minusEnabled = capacity > CrewRoomRules.CAPACITY_MIN, plusEnabled = capacity < CrewRunMath.ROOM_MAX,
                    )
                }
            }
        }
        if (past) {
            Text(stringResource(Res.string.crew3_time_past), style = v3Text(14.sp, StepUpUi.colors.live, FontWeight.SemiBold),
                modifier = Modifier.padding(top = 10.dp, start = 4.dp))
        }
        CrewOpenProblem(problem)
        Spacer(Modifier.height(8.dp))
    }
}

/** "8:00 오후" — 큰 숫자 · 작은 오전 / 오후 */
@Composable
private fun TimeValue(minuteOfDay: Int) {
    val ink = crewV3Ink()
    val h = minuteOfDay / 60
    val m = minuteOfDay % 60
    val h12 = if (h % 12 == 0) 12 else h % 12
    Row(verticalAlignment = Alignment.Bottom) {
        Text("${h12}:${com.stepup.android.domain.zeroPad((m).toLong(), 2)}", style = v3Number(32.sp, ink.label))
        Spacer(Modifier.width(6.dp))
        Text(stringResource(if (h < 12) Res.string.crew3_am else Res.string.crew3_pm), style = v3Text(16.sp, ink.label, FontWeight.Bold),
            modifier = Modifier.padding(bottom = 3.dp))
    }
}

@Composable
internal fun monthDay(day: LocalDate): String = stringResource(Res.string.crew3_month_day, day.month.number, day.day)

@Composable
internal fun weekdayShort(day: LocalDate): String {
    val locale = androidx.compose.ui.text.intl.Locale.current ?: Locale.current
    return day.dayOfWeek.displayName(com.stepup.android.domain.DateNameStyle.SHORT, androidx.compose.ui.text.intl.Locale.current.language)
}

/** "오늘 오후 8:00" · "내일 오전 7:00" · "12/5 토 오후 8:00" */
@Composable
internal fun meetWhenText(planAt: Long, today: LocalDate = com.stepup.android.domain.todayIn()): String {
    if (planAt <= 0L) return ""
    val at = kotlin.time.Instant.fromEpochMilliseconds(planAt).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault())
    val time = timeOfDay(at.hour * 60 + at.minute)
    val day = at.date
    return when (day) {
        today -> stringResource(Res.string.crew3_when_today, time)
        today.plusDaysKx(1) -> stringResource(Res.string.crew3_when_tomorrow, time)
        else -> stringResource(Res.string.crew3_when_day, monthDay(day), weekdayShort(day), time)
    }
}

/** "오후 8:00" */
@Composable
internal fun timeOfDay(minuteOfDay: Int): String {
    val h = minuteOfDay / 60
    val m = minuteOfDay % 60
    val h12 = if (h % 12 == 0) 12 else h % 12
    return stringResource(if (h < 12) Res.string.crew3_am_time else Res.string.crew3_pm_time, "${h12}:${com.stepup.android.domain.zeroPad((m).toLong(), 2)}")
}

/** 남은 시간 "1시간 40분 뒤" · "12분 뒤" — 지났으면 null */
@Composable
internal fun leftText(planAt: Long, nowMs: Long): String? {
    val left = planAt - nowMs
    if (planAt <= 0 || left <= 0) return null
    val minutes = ((left + 59_999) / 60_000).toInt()
    val days = minutes / (24 * 60)
    val hours = (minutes % (24 * 60)) / 60
    val mins = minutes % 60
    return when {
        days > 0 -> stringResource(Res.string.crew3_left_days, days)
        hours > 0 && mins > 0 -> stringResource(Res.string.crew3_left_hm, hours, mins)
        hours > 0 -> stringResource(Res.string.crew3_left_h, hours)
        else -> stringResource(Res.string.crew3_left_m, mins)
    }
}

// ── 장소(meet-01) ────────────────────────────────────────────────────

/** 장소 고르기 — 지도 가운데 핀(지도를 움직여 고른다) · 장소 검색 · 목록 → "여기로 정하기" */
@OptIn(FlowPreview::class)
@Composable
internal fun CrewPlacePicker(start: GeoPoint?, onBack: () -> Unit, onPick: (MeetPlace) -> Unit) {
    val places = AppServices.placeSearch
    var query by rememberSaveable { mutableStateOf("") }
    var results by remember { mutableStateOf<List<StoryPlace>>(emptyList()) }
    var centered by remember { mutableStateOf<StoryPlace?>(null) }
    var picked by remember { mutableStateOf<StoryPlace?>(null) }
    var center by remember { mutableStateOf(start) }
    var mapKey by remember { mutableIntStateOf(0) }
    var focus by remember { mutableStateOf(start) }
    LaunchedEffect(Unit) {
        snapshotFlow { query }.debounce(400).collect { text ->
            results = if (text.isBlank()) emptyList()
            else (places.search(text, center) as? PlaceSearchResult.Found)?.places.orEmpty().take(6)
        }
    }
    LaunchedEffect(Unit) {
        snapshotFlow { center }.debounce(500).collect { point ->
            centered = point?.let { runCatching { places.nameAt(it) }.getOrNull() }
        }
    }
    CrewPlacePickerContent(
        focus = focus, mapKey = mapKey, query = query, results = results, centered = centered, picked = picked,
        onQuery = { query = it },
        onCenter = { center = it; if (picked != null && it != picked?.point) picked = null },
        onResult = {
            picked = it
            focus = it.point
            mapKey++
        },
        onBack = onBack,
        onPick = {
            val chosen = picked ?: centered
            if (chosen != null) onPick(MeetPlace(chosen.name, chosen.point))
        },
    )
}

@Composable
internal fun CrewPlacePickerContent(
    focus: GeoPoint?,
    mapKey: Int,
    query: String,
    results: List<StoryPlace>,
    centered: StoryPlace?,
    picked: StoryPlace?,
    onQuery: (String) -> Unit,
    onCenter: (GeoPoint) -> Unit,
    onResult: (StoryPlace) -> Unit,
    onBack: () -> Unit,
    onPick: () -> Unit,
) {
    val ink = crewV3Ink()
    val c = StepUpUi.colors
    val chosen = picked ?: centered
    Box(Modifier.fillMaxSize().background(ink.card).testTag("crew3-place")) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
                val points = focus?.let { remember(it) { rangeSpan(it, 400) } }
                if (points != null) {
                    key(mapKey) {
                        CompositionLocalProvider(LocalMapTone provides BrightMapTone) {
                            StepUpMap(
                                focus = points, modifier = Modifier.fillMaxSize(), interactive = true, seed = 21, controlsTop = 76.dp,
                                onViewport = { s, w, n, e -> onCenter(GeoPoint((s + n) / 2, (w + e) / 2)) },
                            )
                        }
                    }
                } else {
                    Box(Modifier.fillMaxSize().background(if (ink.dark) Color(0xFF1A2233) else Color(0xFFEDEBE4)))
                }
                // 가운데 핀 — 지도를 움직여 고른다
                Column(Modifier.align(Alignment.Center).offset(y = (-22).dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    MapPill(stringResource(Res.string.crew3_place_here), accent = true)
                    Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(46.dp))
                }
                PupFace(64.dp, Modifier.align(Alignment.Center).offset(x = (-96).dp, y = 40.dp), ring = Color.White, ringWidth = 3.dp)
                Row(Modifier.fillMaxWidth().safeDrawingPadding().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    RunBackButton(onBack, tag = "crew3-back", tint = ink.label, size = 52.dp, background = ink.card)
                    Spacer(Modifier.width(10.dp))
                    Row(
                        Modifier.weight(1f).height(52.dp).clip(RoundedCornerShape(50)).background(ink.card).padding(horizontal = 18.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Outlined.Search, contentDescription = null, tint = ink.sub, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(10.dp))
                        val hint = stringResource(Res.string.crew3_place_search)
                        BasicTextField(
                            value = query, onValueChange = { onQuery(it.take(40)) }, singleLine = true,
                            textStyle = v3Text(16.sp, ink.label, FontWeight.Medium), cursorBrush = SolidColor(c.primary),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                            modifier = Modifier.weight(1f).semantics { contentDescription = hint }.testTag("crew3-place-search"),
                            decorationBox = { inner ->
                                Box(contentAlignment = Alignment.CenterStart) {
                                    if (query.isEmpty()) Text(hint, style = v3Text(16.sp, ink.faint, FontWeight.Medium))
                                    inner()
                                }
                            },
                        )
                    }
                }
            }
            val sheetShape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
            Column(
                Modifier.fillMaxWidth().offset(y = (-20).dp).clip(sheetShape).background(ink.card).padding(top = 10.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.size(width = 44.dp, height = 5.dp).clip(RoundedCornerShape(3.dp)).background(ink.line))
                Spacer(Modifier.height(8.dp))
                val rows = (listOfNotNull(centered.takeIf { query.isBlank() }) + results).distinctBy { it.key }.take(4)
                rows.forEach { p ->
                    val on = chosen?.key == p.key
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 72.dp).background(if (on) ink.violetSoft else Color.Transparent)
                            .feedbackClickable(role = Role.RadioButton) { onResult(p) }.semantics { selected = on }
                            .padding(horizontal = 20.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(44.dp).clip(CircleShape).background(ink.violetSoft), contentAlignment = Alignment.Center) {
                            Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(22.dp))
                        }
                        Spacer(Modifier.width(16.dp))
                        Column(Modifier.weight(1f)) {
                            Text(p.name, style = v3Text(17.sp, ink.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            if (p.address.isNotBlank()) Text(p.address, style = v3Text(14.sp, ink.sub), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 10.dp, bottom = 12.dp).safeDrawingPadding()) {
                    PrimaryButton(
                        stringResource(Res.string.crew3_place_pick), onPick,
                        state = if (chosen == null) ButtonState.Disabled else ButtonState.Idle,
                        modifier = Modifier.fillMaxWidth().testTag("crew3-place-pick"),
                    )
                }
            }
        }
    }
}

// ── 코스(meet-02) ────────────────────────────────────────────────────

/** 코스 고르기 — 코스 없이 · 지도에서 그리기 · 크루 코스(내 코스 · 공유 코스). [onPick] 의 null 은 코스 없이 */
@Composable
internal fun CrewMeetCoursePicker(current: RoomCourse?, onBack: () -> Unit, onPick: (RoomCourse?) -> Unit) {
    val courseRepo = AppServices.courseRepository
    val mine by courseRepo.courses.collectAsStateWithLifecycle(initialValue = emptyList())
    val board by courseRepo.board.collectAsStateWithLifecycle(initialValue = emptyList())
    LaunchedEffect(Unit) { courseRepo.refreshBoard() }
    var drawing by rememberSaveable { mutableStateOf(false) }
    var drawn by rememberSaveable(stateSaver = DrawnPointsSaver) { mutableStateOf(emptyList<GeoPoint>()) }
    if (drawing) {
        SystemBackHandler { drawing = false }
        CrewCourseDraw(points = drawn, onPoints = { drawn = it }, onBack = { drawing = false }, onPick = { drawing = false; onPick(it) })
        return
    }
    val courses = (mine.filter { it.mine } + board.filter { !it.mine }).filter { CrewRoomRules.usable(it) }.distinctBy { it.id }
    CrewMeetCoursePickerContent(current = current, courses = courses, onBack = onBack, onDraw = { drawing = true }, onPick = onPick)
}

@Composable
internal fun CrewMeetCoursePickerContent(
    current: RoomCourse?,
    courses: List<RunCourse>,
    onBack: () -> Unit,
    onDraw: () -> Unit,
    onPick: (RoomCourse?) -> Unit,
) {
    val ink = crewV3Ink()
    // 고른 것 — "free" · 코스 id · 지금 코스("current")
    var choice by rememberSaveable {
        mutableStateOf(
            if (current == null) "free"
            else courses.firstOrNull { CrewRoomRules.courseName(it.name) == current.name }?.id?.toString() ?: "current",
        )
    }
    CrewV3Page(
        modifier = Modifier.testTag("crew3-course"),
        top = { CrewV3Top(stringResource(Res.string.crew3_row_course), onBack) },
        bottom = {
            PrimaryButton(
                stringResource(Res.string.crew3_course_pick), {
                    when (choice) {
                        "free" -> onPick(null)
                        "current" -> onPick(current)
                        else -> courses.firstOrNull { it.id.toString() == choice }?.let { onPick(RoomCourse.of(it)) }
                    }
                },
                modifier = Modifier.fillMaxWidth().testTag("crew3-course-pick"),
            )
        },
    ) {
        CoursePickRow(
            title = stringResource(Res.string.crew3_course_none), sub = stringResource(Res.string.crew3_course_none_sub),
            selected = choice == "free", onClick = { choice = "free" }, tag = "crew3-course-free",
            thumb = { Box(Modifier.fillMaxSize().background(ink.violetSoft), contentAlignment = Alignment.Center) { PupFace(52.dp, ring = null) } },
        )
        Spacer(Modifier.height(12.dp))
        CoursePickRow(
            title = stringResource(Res.string.crew3_course_draw), sub = stringResource(Res.string.crew3_course_draw_sub),
            selected = null, onClick = onDraw, tag = "crew-courses-draw",
            thumb = {
                Box(Modifier.fillMaxSize().background(ink.violetSoft), contentAlignment = Alignment.Center) {
                    Icon(Icons.Outlined.Draw, contentDescription = null, tint = ink.violetText, modifier = Modifier.size(28.dp))
                }
            },
        )
        if (current != null && choice == "current") {
            Spacer(Modifier.height(12.dp))
            CoursePickRow(
                title = current.name, sub = stringResource(Res.string.crew3_km, courseKm(current.km)), selected = true, onClick = {},
                tag = "crew3-course-current", thumb = { CourseThumb(current.points) },
            )
        }
        if (courses.isNotEmpty()) {
            CrewV3Label(stringResource(Res.string.crew3_course_crew))
            courses.forEach { course ->
                val sub = if (course.runCount > 0) stringResource(Res.string.crew3_course_runs, courseKm(course.distanceKm), course.runCount)
                else stringResource(Res.string.crew3_km, courseKm(course.distanceKm))
                CoursePickRow(
                    title = course.name, sub = sub, selected = choice == course.id.toString(), onClick = { choice = course.id.toString() },
                    tag = "crew-course-${course.id}", thumb = { CourseThumb(course.points) },
                )
                Spacer(Modifier.height(12.dp))
            }
        }
        Spacer(Modifier.height(8.dp))
    }
}

@Composable
private fun CoursePickRow(title: String, sub: String, selected: Boolean?, onClick: () -> Unit, tag: String, thumb: @Composable () -> Unit) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(22.dp)
    val on = selected == true
    Row(
        Modifier.fillMaxWidth().clip(shape).background(if (on) ink.violetSoft else ink.card)
            .border(if (on) 2.dp else 1.dp, if (on) ink.violet else ink.line, shape)
            .feedbackClickable(role = if (selected == null) Role.Button else Role.RadioButton, onClick = onClick)
            .semantics { if (selected != null) this.selected = on }
            .padding(horizontal = 18.dp, vertical = 16.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(width = 92.dp, height = 72.dp).clip(RoundedCornerShape(16.dp))) { thumb() }
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = v3Text(18.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(sub, style = v3Text(15.sp, ink.sub), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        when (selected) {
            null -> Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(22.dp))
            true -> Box(Modifier.size(30.dp).clip(CircleShape).background(ink.violet), contentAlignment = Alignment.Center) {
                Box(Modifier.size(12.dp).clip(CircleShape).background(Color.White))
            }
            false -> Box(Modifier.size(30.dp).clip(CircleShape).border(2.dp, ink.line, CircleShape))
        }
    }
}

/** 코스 작은 지도 — 밝은 지도 위 보라 경로 */
@Composable
internal fun CourseThumb(points: List<GeoPoint>, modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    Box(modifier.fillMaxSize().background(if (ink.dark) Color(0xFF1A2233) else Color(0xFFEDEBE4))) {
        if (points.size >= 2) {
            CompositionLocalProvider(LocalMapTone provides BrightMapTone) {
                LiveRouteMap(points = points, modifier = Modifier.fillMaxSize(), routeColor = CrewV3.Violet)
            }
        }
    }
}

// ── 달력(meet-04) · 시각(meet-05) · 크루(meet-06) ────────────────────

/** 달력 — 오늘부터 13일 뒤까지 고를 수 있다(서버가 14일까지 받는다) */
@Composable
internal fun CrewCalendarSheet(selected: LocalDate, onPick: (LocalDate) -> Unit, onDismiss: () -> Unit, today: LocalDate = com.stepup.android.domain.todayIn()) {
    val ink = crewV3Ink()
    var month by remember { mutableStateOf(YearMonth.from(selected)) }
    var chosen by remember { mutableStateOf(selected) }
    val last = today.plusDaysKx(13)
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag("crew3-calendar")) {
        val locale = androidx.compose.ui.text.intl.Locale.current ?: Locale.current
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            val canPrev = month > YearMonth.from(today)
            val canNext = month < YearMonth.from(last)
            Text("‹", style = v3Text(26.sp, if (canPrev) ink.sub else ink.line, FontWeight.Bold),
                modifier = Modifier.size(44.dp).clip(CircleShape).feedbackClickable(enabled = canPrev) { month = month.minusMonthsKx(1) }
                    .padding(top = 4.dp), textAlign = TextAlign.Center)
            Text(stringResource(Res.string.crew3_year_month, month.year, month.month.number), style = v3Text(21.sp, ink.label, FontWeight.ExtraBold),
                textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            Text("›", style = v3Text(26.sp, if (canNext) ink.sub else ink.line, FontWeight.Bold),
                modifier = Modifier.size(44.dp).clip(CircleShape).feedbackClickable(enabled = canNext) { month = month.plusMonthsKx(1) }
                    .padding(top = 4.dp), textAlign = TextAlign.Center)
        }
        Spacer(Modifier.height(8.dp))
        val order = listOf(DayOfWeek.SUNDAY, DayOfWeek.MONDAY, DayOfWeek.TUESDAY, DayOfWeek.WEDNESDAY, DayOfWeek.THURSDAY, DayOfWeek.FRIDAY, DayOfWeek.SATURDAY)
        val sunday = Color(0xFFE5484D)
        val saturday = StepUpUi.colors.accentText
        Row(Modifier.fillMaxWidth()) {
            order.forEach { d ->
                Text(d.displayName(com.stepup.android.domain.DateNameStyle.SHORT, androidx.compose.ui.text.intl.Locale.current.language), style = v3Text(15.sp,
                    when (d) { DayOfWeek.SUNDAY -> sunday; DayOfWeek.SATURDAY -> saturday; else -> ink.sub }, FontWeight.SemiBold),
                    textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            }
        }
        Spacer(Modifier.height(6.dp))
        val first = month.atDay(1)
        val lead = first.dayOfWeek.isoDayNumber % 7
        val cells = lead + month.lengthOfMonth()
        val weeks = (cells + 6) / 7
        for (w in 0 until weeks) {
            Row(Modifier.fillMaxWidth()) {
                for (d in 0 until 7) {
                    val n = w * 7 + d - lead + 1
                    Box(Modifier.weight(1f).height(58.dp), contentAlignment = Alignment.Center) {
                        if (n in 1..month.lengthOfMonth()) {
                            val date = month.atDay(n)
                            val enabled = !date.isBefore(today) && !date.isAfter(last)
                            val on = date == chosen
                            val isToday = date == today
                            val color = when {
                                on -> Color.White
                                !enabled -> ink.faint
                                date.dayOfWeek == DayOfWeek.SUNDAY -> sunday
                                date.dayOfWeek == DayOfWeek.SATURDAY -> saturday
                                else -> ink.label
                            }
                            Box(
                                Modifier.size(52.dp, 46.dp).clip(RoundedCornerShape(14.dp))
                                    .background(if (on) ink.violet else Color.Transparent)
                                    .then(if (isToday && !on) Modifier.border(2.dp, ink.violet, RoundedCornerShape(14.dp)) else Modifier)
                                    .feedbackClickable(enabled = enabled, role = Role.Button) { chosen = date }
                                    .testTag("crew3-cal-$n"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(n.toString(), style = v3Number(20.sp, if (isToday && !on) ink.violetText else color))
                            }
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        PrimaryButton(
            stringResource(Res.string.crew3_calendar_pick, chosen.month.number, chosen.day, chosen.dayOfWeek.displayName(com.stepup.android.domain.DateNameStyle.FULL, androidx.compose.ui.text.intl.Locale.current.language)),
            { onPick(chosen) }, modifier = Modifier.fillMaxWidth().testTag("crew3-calendar-pick"),
        )
    }
}

/** 출발 시각 — 오전 / 오후 · 시 · 10분 단위 돌림판 */
@Composable
internal fun CrewTimeSheet(minuteOfDay: Int, onPick: (Int) -> Unit, onDismiss: () -> Unit) {
    val ink = crewV3Ink()
    var pm by remember { mutableStateOf(minuteOfDay >= 12 * 60) }
    var hour12 by remember { mutableIntStateOf((minuteOfDay / 60).let { if (it % 12 == 0) 12 else it % 12 }) }
    var minute by remember { mutableIntStateOf((minuteOfDay % 60) / 10 * 10) }
    val picked = ((hour12 % 12) + if (pm) 12 else 0) * 60 + minute
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag("crew3-time")) {
        Text(stringResource(Res.string.crew3_time_title), style = v3Text(21.sp, ink.label, FontWeight.ExtraBold), modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(14.dp))
        Box(Modifier.fillMaxWidth().height(WheelRow * 5)) {
            Box(Modifier.fillMaxWidth().height(WheelRow).align(Alignment.Center).clip(RoundedCornerShape(14.dp)).background(ink.violetSoft))
            Row(Modifier.fillMaxSize()) {
                val am = stringResource(Res.string.crew3_am)
                val pmText = stringResource(Res.string.crew3_pm)
                Wheel(listOf(am, pmText), if (pm) 1 else 0, { pm = it == 1 }, Modifier.weight(1f), numbers = false)
                Wheel((1..12).map { it.toString() }, hour12 - 1, { hour12 = it + 1 }, Modifier.weight(1f))
                Wheel((0..5).map { "${com.stepup.android.domain.zeroPad((it * 10).toLong(), 2)}" }, minute / 10, { minute = it * 10 }, Modifier.weight(1f))
            }
        }
        Spacer(Modifier.height(18.dp))
        PrimaryButton(timeOfDay(picked), { onPick(picked) }, modifier = Modifier.fillMaxWidth().testTag("crew3-time-pick"))
    }
}

private val WheelRow = 46.dp

/** 돌림판 한 줄 — 가운데 칸이 고른 값. 넘기다 멈추면 그 값, 누르면 그 값으로 간다 */
@Composable
private fun Wheel(items: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier, numbers: Boolean = true) {
    val ink = crewV3Ink()
    val state = rememberLazyListState(initialFirstVisibleItemIndex = selected)
    val scope = rememberCoroutineScope()
    LaunchedEffect(state) {
        snapshotFlow { state.isScrollInProgress }.collect { moving ->
            if (!moving) {
                val index = state.firstVisibleItemIndex + if (state.firstVisibleItemScrollOffset > 0) 1 else 0
                onSelect(index.coerceIn(0, items.lastIndex))
            }
        }
    }
    LazyColumn(
        modifier.height(WheelRow * 5), state = state, flingBehavior = rememberSnapFlingBehavior(state),
        contentPadding = PaddingValues(vertical = WheelRow * 2), horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        itemsIndexed(items) { i, label ->
            val on = i == selected
            val far = kotlin.math.abs(i - selected)
            Box(
                Modifier.fillMaxWidth().height(WheelRow).feedbackClickable(role = Role.Button) {
                    onSelect(i)
                    scope.launch { state.animateScrollToItem(i) }
                },
                contentAlignment = Alignment.Center,
            ) {
                val color = when {
                    on -> ink.violetText
                    far == 1 -> ink.sub.copy(alpha = 0.7f)
                    else -> ink.faint.copy(alpha = 0.5f)
                }
                Text(label, style = if (numbers) v3Number(if (on) 34.sp else 24.sp, color) else v3Text(if (on) 26.sp else 19.sp, color, FontWeight.Bold))
            }
        }
    }
}

/** 어느 크루와 달릴까요(meet-06) */
@Composable
internal fun CrewChoiceSheet(crews: List<CrewChoice>, selected: String, onPick: (String) -> Unit, onDismiss: () -> Unit) {
    val ink = crewV3Ink()
    var chosen by remember { mutableStateOf(selected) }
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag("crew3-crew-pick")) {
        Text(stringResource(Res.string.crew3_crew_pick_title), style = v3Text(21.sp, ink.label, FontWeight.ExtraBold), modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(14.dp))
        Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            crews.forEach { crew ->
                val on = crew.id == chosen
                val shape = RoundedCornerShape(22.dp)
                Row(
                    Modifier.fillMaxWidth().clip(shape).background(if (on) ink.violetSoft else ink.card)
                        .border(if (on) 2.dp else 1.dp, if (on) ink.violet else ink.line, shape)
                        .feedbackClickable(role = Role.RadioButton) { chosen = crew.id }.semantics { this.selected = on }
                        .padding(horizontal = 20.dp, vertical = 14.dp).testTag("crew3-crew-${crew.id}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CrewEmblem(crew.monogram, CrewV3.emblem(crew.bg), 50.dp)
                    Spacer(Modifier.width(16.dp))
                    Column(Modifier.weight(1f)) {
                        Text(crew.name, style = v3Text(18.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(stringResource(Res.string.crew3_members_n, crew.members), style = v3Text(14.sp, ink.sub))
                    }
                    if (on) {
                        Box(Modifier.size(30.dp).clip(CircleShape).background(ink.violet), contentAlignment = Alignment.Center) {
                            Box(Modifier.size(12.dp).clip(CircleShape).background(Color.White))
                        }
                    } else {
                        Box(Modifier.size(30.dp).clip(CircleShape).border(2.dp, ink.line, CircleShape))
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
        PrimaryButton(stringResource(Res.string.crew3_crew_pick), { onPick(chosen) }, modifier = Modifier.fillMaxWidth().testTag("crew3-crew-pick-ok"))
    }
}

// ── 열었어요(meet-07) ────────────────────────────────────────────────

@Composable
internal fun CrewOpenedContent(
    crewName: String,
    place: MeetPlace?,
    course: RoomCourse?,
    planAt: Long,
    capacity: Int,
    onClose: () -> Unit,
    onRoom: () -> Unit,
    shareText: String,
) {
    val ink = crewV3Ink()
    val context = LocalContext.current
    val shareTitle = stringResource(Res.string.crew3_share_link)
    CrewV3Page(
        modifier = Modifier.testTag("crew3-opened"),
        top = { CrewV3Top("", onClose, close = true) },
        bottom = {
            PrimaryButton(
                shareTitle, {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, shareText)
                    runCatching { context.startActivity(Intent.createChooser(send, shareTitle)) }
                },
                modifier = Modifier.fillMaxWidth().testTag("crew3-opened-share"),
            )
            CrewV3TextButton(stringResource(Res.string.crew3_go_room), onRoom, tag = "crew3-opened-room")
        },
    ) {
        Box(Modifier.fillMaxWidth().aspectRatio(1f).padding(horizontal = 8.dp)) {
            SeatRing(capacity, emptyList(), Modifier.fillMaxSize())
            MapPill(stringResource(Res.string.crew3_waiting_crew), Modifier.align(Alignment.TopEnd).padding(top = 18.dp), accent = true)
        }
        Spacer(Modifier.height(12.dp))
        Text(
            stringResource(Res.string.crew3_opened_title, crewName), style = v3Text(25.sp, ink.label, FontWeight.ExtraBold, 1.3f),
            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(18.dp))
        CrewV3Card {
            CrewV3Rows(
                listOfNotNull(
                    place?.let { CrewV3Row(stringResource(Res.string.crew3_row_place), it.name) },
                    CrewV3Row(stringResource(Res.string.crew3_row_course),
                        course?.let { stringResource(Res.string.crew3_course_value, it.name, courseKm(it.km)) } ?: stringResource(Res.string.crew3_course_none)),
                    CrewV3Row(stringResource(Res.string.crew3_row_when), meetWhenText(planAt)),
                    CrewV3Row(stringResource(Res.string.crew3_row_capacity), stringResource(Res.string.crew3_people_n, capacity)),
                ),
            )
        }
        Spacer(Modifier.height(8.dp))
    }
}

/** 열었어요의 공유 글 — 크루 이름 · 언제 · 어디 · 크루 링크(받은 사람이 크루에 들어와 방을 본다) */
@Composable
private fun openedShareText(crewName: String, place: MeetPlace?, planAt: Long, crewId: String): String {
    val head = stringResource(Res.string.crew3_share_head, crewName)
    val whenText = meetWhenText(planAt)
    return listOf(head, listOf(whenText, place?.name).joinShown(), InviteLinks.crewLink(crewId)).filter { it.isNotBlank() }.joinToString("\n")
}
