package com.stepup.android.ui.screens.walk

import com.stepup.android.ui.components.showToast

import kotlinx.datetime.toInstant
import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.plusDaysKx
import com.stepup.android.ui.components.SystemBackHandler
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.Draw
import androidx.compose.material.icons.outlined.Route
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.runtime.CompositionLocalProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.repo.BoardSyncState
import com.stepup.android.domain.CrewRoom
import com.stepup.android.domain.CrewRoomRules
import com.stepup.android.domain.CrewRooms
import com.stepup.android.domain.CrewRunMath
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RoomCourse
import com.stepup.android.domain.RunCourse
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpFonts
import kotlin.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.joinShown

/*
 * 크루 러닝 — 열린 대기실(02) · 러닝 만들기(03 · 06) · 코스 고르기(04 · 09) · 코스 상세(05). 2026-10-24 핸드오프, 서버 0072.
 *
 * 배경은 앱의 기존 크루 화면 바탕(crewColors — APP_EXISTING)이다. 터널 사진은 대기실에만 둔다. 승인한 듀얼 레일 틀은 방 카드 ·
 * 코스 묶음에 쓴다. 목록은 보기만 한다 — 들어가는 것은 사용자가 방을 고를 때뿐이다. 방을 연 것만으로 하루 한 번은 쓰이지 않는다.
 *
 * 코스는 골라도 되고 안 골라도 된다(서버 0073, 2026-10-24 사용자 "코스를 내가 선택할 수가 없네") — 안 고르면 자유 코스(각자 원하는 길로).
 * 코스 고르기 맨 위에서 지도에 직접 그린다(CrewCourseDraw).
 */

/** 열린 대기실 목록의 상태 */
sealed interface RoomsUi {
    data object Loading : RoomsUi
    data class Failed(val signIn: Boolean) : RoomsUi
    data class Ready(val rooms: CrewRooms) : RoomsUi
}

/** 목록을 다시 묻는 간격 — 화면이 보이는 동안만(인원 · 준비 수가 바뀐다) */
private const val ROOMS_REFRESH_MS = 10_000L

/**
 * 열린 대기실(02) — 같은 크루의 대기실과 인원 · 코스 · 진행자. 방을 고르면 그 방으로([onOpenRoom]), "새 대기실 만들기"는 러닝 만들기로.
 * 오늘 이미 크루 러닝을 했으면 새로 열 수 없다(서버도 막는다 — 목록은 그대로 보인다).
 */
@Composable
fun CrewRoomsScreen(
    crewId: String,
    onBack: () -> Unit,
    onOpenRoom: (Long) -> Unit,
    onCreate: () -> Unit,
) {
    val repo = AppServices.crewRepository
    var ui by remember { mutableStateOf<RoomsUi>(RoomsUi.Loading) }
    var reload by remember { mutableIntStateOf(0) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(crewId, reload) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                ui = when (val result = repo.rooms(crewId)) {
                    is ServerResult.Ok -> RoomsUi.Ready(result.value)
                    // 받았던 목록이 있으면 잠깐 끊긴 것으로 목록을 비우지 않는다(오류를 빈 목록으로 바꾸지 않는다 — 처음이면 실패)
                    is ServerResult.Retry -> (ui as? RoomsUi.Ready) ?: RoomsUi.Failed(signIn = false)
                    is ServerResult.SignInRequired -> RoomsUi.Failed(signIn = true)
                    is ServerResult.Rejected -> RoomsUi.Failed(signIn = false)
                }
                delay(ROOMS_REFRESH_MS)
            }
        }
    }
    // "오늘 이미 했어요"인데 올린 러닝이 없다 — 출발만 하고 이 폰이 달리지 못한 방이면(앱을 껐다 켜 놓친 출발을 정리하지 못했다)
    // 달리지 않은 오늘 크루 러닝을 돌려받고 목록을 다시 읽는다. 달린 러닝은 건드리지 않는다(2026-11-18 점검)
    val done = (ui as? RoomsUi.Ready)?.rooms?.doneToday == true
    val givenBack = stringResource(Res.string.tlf_unrun_given_back)
    LaunchedEffect(crewId, done) {
        if (!done) return@LaunchedEffect
        val today = AppServices.crewRun.loadToday(crewId) ?: return@LaunchedEffect
        val mine = today.mine
        if (mine.usedToday && repo.recoverUnrunToday(mine.partyId, mine.sessionId, mine.startedAtMs, today.serverNowMs) == true) {
            showToast(givenBack, long = true)
            reload++
        }
    }
    val crewName = repo.crewOf(crewId)?.name.orEmpty()
    // 2026-12-01 함께 뛰기 리디자인 — 예정 러닝(meet-19 모양) · 만나서 방은 들어가기 전에 방 화면(meet-08)
    val crewPoint = AppServices.crewCards.cardNow(crewId)?.point
    var preview by rememberSaveable { mutableStateOf<Long?>(null) }
    val ready = ui as? RoomsUi.Ready
    val picked = preview?.let { id -> ready?.rooms?.rooms?.firstOrNull { it.id == id } }
    if (picked != null) {
        SystemBackHandler { preview = null }
        CrewRoomPreviewContent(
            picked, crewName, crewPoint, rememberNow(), ready?.rooms?.doneToday == true,
            onBack = { preview = null },
            onJoin = { preview = null; onOpenRoom(picked.id) },
        )
        return
    }
    CrewRoomsV3Content(
        ui = ui, crewName = crewName, crewPoint = crewPoint, onBack = onBack, onCreate = onCreate,
        onRetry = {
            ui = RoomsUi.Loading
            reload++
        },
        onOpen = { room -> if (room.needsPreview()) preview = room.id else onOpenRoom(room.id) },
    )
}

@Composable
fun CrewRoomsContent(
    ui: RoomsUi,
    crewName: String,
    onBack: () -> Unit,
    onOpenRoom: (Long) -> Unit,
    onCreate: () -> Unit,
    onRetry: () -> Unit,
) {
    val c = crewColors()
    val ready = ui as? RoomsUi.Ready
    val done = ready?.rooms?.doneToday == true
    CrewPage(
        title = stringResource(Res.string.crew5_rooms_header), onBack = onBack, badge = false,
        modifier = Modifier.testTag(
            when (ui) {
                RoomsUi.Loading -> "crew-rooms-loading"
                is RoomsUi.Failed -> "crew-rooms-failed"
                is RoomsUi.Ready -> "crew-rooms"
            },
        ),
        bottom = {
            when (ui) {
                // 로그인이 필요하면 다시 불러와도 소용없다 — 다시 로그인(2026-11-28 디자인 점검)
                is RoomsUi.Failed -> if (ui.signIn) {
                    val scope = rememberCoroutineScope()
                    FreeRunButton(
                        stringResource(Res.string.session_sign_in_again),
                        { scope.launch { runCatching { com.stepup.android.ui.components.returnToSignIn() } } },
                        Modifier.fillMaxWidth().testTag("crew-rooms-sign-in"),
                    )
                } else {
                    FreeRunButton(stringResource(Res.string.crew5_rooms_reload), onRetry, Modifier.fillMaxWidth().testTag("crew-rooms-retry"))
                }
                // 주 행동 하나 — 새 대기실. 오늘 이미 했으면 막는다(이유는 위 안내)
                else -> FreeRunButton(
                    stringResource(Res.string.crew5_rooms_new), onCreate, Modifier.fillMaxWidth().testTag("crew-rooms-new"),
                    enabled = ready != null && !done,
                )
            }
        },
    ) {
        Spacer(Modifier.height(8.dp))
        CrewBigTitle(stringResource(Res.string.crew5_rooms_title), stringResource(Res.string.crew5_rooms_sub))
        Spacer(Modifier.height(18.dp))
        when (ui) {
            RoomsUi.Loading -> Box(Modifier.fillMaxWidth().padding(top = 64.dp), contentAlignment = Alignment.Center) {
                RunSpinner(Modifier.size(40.dp))
            }
            is RoomsUi.Failed -> CrewCenterState(
                Icons.Outlined.CloudOff,
                stringResource(if (ui.signIn) Res.string.crew5_sign_in_title else Res.string.crew5_rooms_failed), null,
            )
            is RoomsUi.Ready -> {
                if (done) {
                    CrewNote(stringResource(Res.string.crew5_rooms_done_today), tag = "crew-rooms-done-today")
                    Spacer(Modifier.height(14.dp))
                }
                val rooms = CrewRoomRules.ordered(ui.rooms.rooms)
                if (rooms.isEmpty()) {
                    CrewCenterState(
                        Icons.Outlined.Route, stringResource(Res.string.crew5_rooms_empty_title),
                        stringResource(Res.string.crew5_rooms_empty_body), modifier = Modifier.testTag("crew-rooms-empty"),
                    )
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
                        rooms.forEach { room -> RoomCard(room, crewName, onOpen = { onOpenRoom(room.id) }) }
                    }
                }
                Spacer(Modifier.height(16.dp))
            }
        }
    }
}

/** 큰 제목 + 한 줄(시안 31sp / 37sp · 보조 12sp) — 앱 바탕 위 글자 색 */
@Composable
fun CrewBigTitle(title: String, sub: String?, modifier: Modifier = Modifier) {
    val c = crewColors()
    Column(modifier.fillMaxWidth()) {
        Text(
            title,
            style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 31.sp, lineHeight = 37.sp,
                letterSpacing = (-0.03).em, color = c.text),
            modifier = Modifier.semantics { heading() }.testTag("crew-big-title"),
        )
        if (sub != null) {
            Spacer(Modifier.height(7.dp))
            Text(sub, style = runTextStyle(13.sp, c.label, FontWeight.Medium, 1.55f))
        }
    }
}

/** 가운데 상태(빈 목록 · 실패) — 아이콘 · 제목 · 설명 */
@Composable
fun CrewCenterState(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
    body: String?,
    modifier: Modifier = Modifier,
) {
    val c = crewColors()
    Column(modifier.fillMaxWidth().padding(vertical = 28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(88.dp).clip(RoundedCornerShape(26.dp)).background(c.inset), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = c.link, modifier = Modifier.size(40.dp))
        }
        Spacer(Modifier.height(19.dp))
        Text(
            title, style = TextStyle(fontFamily = StepUpFonts.sans, fontWeight = FontWeight.ExtraBold, fontSize = 24.sp, lineHeight = 32.sp,
                letterSpacing = (-0.03).em, color = c.text),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.semantics { heading() },
        )
        if (body != null) {
            Spacer(Modifier.height(8.dp))
            Text(body, style = runTextStyle(14.sp, c.label, FontWeight.Medium, 1.55f), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
    }
}

/** 방을 연 시각(이 폰의 시각) — "19:30" */
fun roomTime(ms: Long): String =
    if (ms <= 0L) "" else com.stepup.android.domain.PatternFormatter("HH:mm", androidx.compose.ui.text.intl.Locale.current.language).format(kotlin.time.Instant.fromEpochMilliseconds(ms).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()))

/** 거리 "5" · "5.2" — 소수 한 자리(0 이면 뗀다) */
fun courseKm(km: Double): String =
    if (km % 1.0 < 0.05 || km % 1.0 > 0.95) "${com.stepup.android.domain.formatFixed((km).toDouble(), 0)}" else "${com.stepup.android.domain.formatFixed((km).toDouble(), 1)}"

/** 방 카드(02) — 듀얼 레일 틀 · 이름 · 인원 칩 · 코스 · 지도 · 진행자. 가득 찬 방은 누르지 않는다(내 방이면 들어간다) */
@Composable
private fun RoomCard(room: CrewRoom, crewName: String, onOpen: () -> Unit) {
    val canOpen = room.mine || !room.full
    val enter = stringResource(if (room.mine) Res.string.crew5_rooms_back else Res.string.crew5_rooms_enter)
    DualRailFrame(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp))
            .then(if (canOpen) Modifier.feedbackClickable(role = Role.Button, onClick = onOpen) else Modifier.semantics { disabled() })
            .semantics { contentDescription = "${room.name}, $enter" }
            .testTag("crew-room-${room.id}"),
    ) {
        Column(Modifier.fillMaxWidth()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    room.name.ifBlank { crewName }, style = navyText(16.sp, LobbyInk.Text, FontWeight.Bold), maxLines = 1,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(8.dp))
                when {
                    room.mine -> LobbyChip(stringResource(Res.string.crew5_rooms_mine), kind = LobbyChipKind.Soft)
                    room.full -> LobbyChip(stringResource(Res.string.crew5_rooms_full), kind = LobbyChipKind.Warn)
                    else -> LobbyChip(stringResource(Res.string.crew5_rooms_count, room.members, room.capacity), Modifier.testTag("crew-room-count"))
                }
            }
            val course = room.course
            Spacer(Modifier.height(10.dp))
            if (course != null) {
                Text(
                    stringResource(Res.string.crew5_rooms_course, course.name, courseKm(course.km)),
                    style = navyText(14.sp, LobbyInk.Sub, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Spacer(Modifier.height(12.dp))
                CrewCourseMap(course.points, Modifier.fillMaxWidth().height(150.dp))
            } else {
                // 코스 없는 방(0073) — 지도 대신 한 줄
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("crew-room-free")) {
                    Icon(Icons.Outlined.Route, contentDescription = null, tint = LobbyInk.Ice, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(
                        joinShown(stringResource(Res.string.crew5_course_free), stringResource(Res.string.crew5_course_free_sub)),
                        style = navyText(14.sp, LobbyInk.Sub, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
            Text(
                stringResource(Res.string.crew5_rooms_host, room.hostName, roomTime(room.createdAtMs), room.ready),
                style = navyText(12.sp, LobbyInk.Sub, FontWeight.Medium, 1.5f), maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
            if (canOpen) {
                Spacer(Modifier.height(4.dp))
                Text("$enter  ›", style = navyText(14.sp, LobbyInk.Ice, FontWeight.Bold), modifier = Modifier.heightIn(min = 24.dp))
            }
        }
    }
}

/** 코스 지도 — 실제 지도(밝은 거리 지도, 크루 러닝과 같다) 위 경로 · 출발 점. 경로를 아직 받지 못했으면 안내만 */
@Composable
fun CrewCourseMap(points: List<GeoPoint>, modifier: Modifier = Modifier, interactive: Boolean = false) {
    val shape = RoundedCornerShape(15.dp)
    Box(modifier.clip(shape).background(LobbyInk.Map, shape)) {
        if (points.size >= 2) {
            CompositionLocalProvider(LocalMapTone provides CrewBrightMap) {
                LiveRouteMap(points = points, modifier = Modifier.fillMaxSize(), routeColor = LobbyInk.Accent, interactive = interactive)
            }
        } else {
            Text(
                stringResource(Res.string.crew5_course_loading), style = navyText(12.sp, LobbyInk.Sub, FontWeight.Medium),
                modifier = Modifier.align(Alignment.Center).padding(12.dp),
            )
        }
    }
}

// ── 러닝 만들기 ────────────────────────────────────────────────────

/** 고른 코스를 화면 회전 · 잠깐 꺼짐에도 지킨다(이름 · 거리 · 경로) */
private val RoomCourseSaver = Saver<RoomCourse?, List<String>>(
    save = { course -> course?.let { listOf(it.name, it.km.toString(), it.encodeTrack()) } ?: emptyList() },
    restore = { saved ->
        if (saved.size < 3) null else RoomCourse(0, saved[0], saved[1].toDoubleOrNull() ?: 0.0, RunCourse.decode(saved[2]))
    },
)

/** 러닝 만들기의 실패 — 입력 · 고른 코스는 그대로 둔다 */
sealed interface CreateProblem {
    data object DoneToday : CreateProblem
    data object Network : CreateProblem
    /** 출발 시각 · 정원 · 만나는 곳을 서버가 받지 않았다(0074 room_options_invalid) */
    data object Options : CreateProblem

    /**
     * 이 폰에 달리고 있는(멈춰 둔) 러닝이 있다 — 대기실을 만들지 않는다. 만들면 대기실 화면이 그 러닝으로 돌려보내, 아무도 보지 않는
     * 진행자만 있는 방이 목록에 남았다(2026-11-18 점검)
     */
    data object Running : CreateProblem
    data class Rejected(val reason: String) : CreateProblem
}

/** 함께 달릴 코스 칸(2026-10-26 시안) — 직접 설정(코스를 고른다) · 자유 러닝(코스 없이 각자) */
enum class CourseChoice { SET, FREE }

/** 출발 시각 기본값 — 지금부터 15분 넘게 남은 가장 가까운 30분(19:00 · 19:30) */
fun defaultPlanAt(nowMs: Long = com.stepup.android.domain.epochMillis()): Long {
    val zone = kotlinx.datetime.TimeZone.currentSystemDefault()
    // java.time 과 같은 셈 — 초는 버리고, 정각 · 30분이 아니면 다음 30분(그 시각 넘으면 다음 정각)
    val base = kotlin.time.Instant.fromEpochMilliseconds(nowMs + 15 * 60_000L).toLocalDateTime(zone)
    val at = kotlinx.datetime.LocalDateTime(base.date, kotlinx.datetime.LocalTime(base.hour, base.minute))
    val rounded = when {
        at.minute == 0 || at.minute == 30 -> at.toInstant(zone)
        at.minute < 30 -> kotlinx.datetime.LocalDateTime(at.date, kotlinx.datetime.LocalTime(at.hour, 30)).toInstant(zone)
        // plusHours(1) 은 시각(Instant)으로 한 시간 — 여름 시간이 바뀌는 날도 java 와 같다
        else -> (kotlinx.datetime.LocalDateTime(at.date, kotlinx.datetime.LocalTime(at.hour, 0)).toInstant(zone) + kotlin.time.Duration.parse("1h"))
            .toLocalDateTime(zone).let { kotlinx.datetime.LocalDateTime(it.date, kotlinx.datetime.LocalTime(it.hour, 0)) }.toInstant(zone)
    }
    return rounded.toEpochMilliseconds()
}

/** 고른 시 · 분을 다음 그 시각으로 — 10분 넘게 지났으면 내일(서버는 지금 − 10분 ~ 14일만 받는다) */
fun planAtFor(hour: Int, minute: Int, nowMs: Long = com.stepup.android.domain.epochMillis()): Long {
    val zone = kotlinx.datetime.TimeZone.currentSystemDefault()
    val now = kotlin.time.Instant.fromEpochMilliseconds(nowMs).toLocalDateTime(zone)
    var at = kotlinx.datetime.LocalDateTime(now.date, kotlinx.datetime.LocalTime(hour, minute))
    if (at.toInstant(zone).toEpochMilliseconds() < nowMs - 10 * 60_000L) at = kotlinx.datetime.LocalDateTime(at.date.plusDaysKx(1), at.time)
    return at.toInstant(zone).toEpochMilliseconds()
}

/**
 * 새 대기실 만들기(2026-10-26 시안 create-*) — 이름 · 함께 달릴 코스(직접 설정 | 자유 러닝) · 달리는 방식(같이 | 원격) · 만나는 곳(같이) /
 * 출발 위치(원격) · 출발 시각 · 정원(나 포함) · 내 소속 크루 → "대기실 만들기"(서버 0074 party_create_v2).
 * 연타는 막고 서버가 방 번호를 준 뒤에만 대기실로 간다([onCreated]). 실패하면 입력을 그대로 두고 까닭을 알린다.
 * 같은 입력으로 다시 누르면 같은 요청 번호 — 답을 잃었어도 방은 하나다. 출발 시각은 안내일 뿐, 출발은 진행자가 누른다.
 */
@Composable
fun CrewRoomCreateScreen(
    crewId: String,
    onBack: () -> Unit,
    onCreated: (Long) -> Unit,
    /** 크루를 바꿔 열었을 때 그 크루 · 방 번호로 간다 — 없으면 [onCreated](방 번호만) */
    onCreatedIn: ((crewId: String, partyId: Long) -> Unit)? = null,
) {
    // 2026-12-01 함께 뛰기 리디자인 — 크루 달리기 열기 두 단계(만나서 / 랜선, CrewOpenV3.kt)
    CrewOpenFlow(
        crewId = crewId, onBack = onBack,
        onCreated = { crew, party -> if (onCreatedIn != null) onCreatedIn(crew, party) else onCreated(party) },
    )
}

/** 예전 러닝 만들기(2026-10-26 시안 create-*) — 기기 검사가 그대로 그린다 */
@Composable
@Suppress("unused")
internal fun CrewRoomCreateLegacyScreen(crewId: String, onBack: () -> Unit, onCreated: (Long) -> Unit) {
    val repo = AppServices.crewRepository
    var name by rememberSaveable { mutableStateOf("") }
    var course by rememberSaveable(stateSaver = RoomCourseSaver) { mutableStateOf<RoomCourse?>(null) }
    var courseChoice by rememberSaveable { mutableStateOf(CourseChoice.FREE) }
    var mode by rememberSaveable { mutableStateOf(com.stepup.android.domain.RoomMode.TOGETHER) }
    var meet by rememberSaveable { mutableStateOf("") }
    var planAt by rememberSaveable { mutableStateOf(defaultPlanAt()) }
    var capacity by rememberSaveable { mutableIntStateOf(CrewRunMath.ROOM_MAX) }
    var picking by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<CreateProblem?>(null) }
    val chosenCourse = course.takeIf { courseChoice == CourseChoice.SET }
    // 같은 입력으로 다시 보내면 같은 번호(서버가 그때 연 방을 돌려준다), 입력이 바뀌면 새 번호
    val requestKey = rememberSaveable(
        name.trim(), chosenCourse?.encodeTrack()?.hashCode(), chosenCourse?.name, mode, meet.trim(), planAt, capacity,
    ) { com.stepup.android.domain.randomUuid() }
    val scope = rememberCoroutineScope()
    val crew = repo.crewOf(crewId)

    if (picking) {
        SystemBackHandler { picking = false }
        CrewCoursePicker(
            current = course,
            onBack = { picking = false },
            onPick = {
                course = it
                courseChoice = CourseChoice.SET
                picking = false
            },
        )
        return
    }
    val edit: () -> Unit = { problem = null }
    CrewRoomCreateContent(
        crewName = crew?.name.orEmpty(),
        name = name, onName = { name = it; edit() },
        courseChoice = courseChoice, onCourseChoice = { courseChoice = it; edit(); if (it == CourseChoice.SET && course == null) picking = true },
        course = course, onPickCourse = { picking = true },
        mode = mode, onMode = { mode = it; edit() },
        meet = meet, onMeet = { meet = it.take(CrewRoomRules.MEET_MAX * 2); edit() },
        planAt = planAt, onPlanAt = { planAt = it; edit() },
        capacity = capacity, onCapacity = { capacity = it; edit() },
        busy = busy, problem = problem, onBack = onBack,
        onOpen = {
            if (busy || !CrewRoomRules.nameValid(name) || (courseChoice == CourseChoice.SET && course == null)) return@CrewRoomCreateContent
            if (com.stepup.android.core.AppServices.runActive().value) {
                problem = CreateProblem.Running
                return@CrewRoomCreateContent
            }
            busy = true
            problem = null
            scope.launch {
                val result = repo.createRoomV2(
                    crewId, CrewRoomRules.normalizeName(name), chosenCourse, requestKey,
                    mode = mode, meetPlace = meet.trim().take(CrewRoomRules.MEET_MAX), planAtMs = planAt, capacity = capacity,
                )
                busy = false
                when (result) {
                    is ServerResult.Ok -> onCreated(result.value)
                    is ServerResult.Retry -> problem = CreateProblem.Network
                    is ServerResult.Rejected -> problem = when {
                        result.reason.contains("crew_run_done_today") -> CreateProblem.DoneToday
                        result.reason.contains("room_options_invalid") -> CreateProblem.Options
                        else -> CreateProblem.Rejected(result.reason)
                    }
                    is ServerResult.SignInRequired -> problem = CreateProblem.Rejected(result.reason)
                }
            }
        },
    )
}

@Composable
fun CrewRoomCreateContent(
    crewName: String,
    name: String,
    onName: (String) -> Unit,
    courseChoice: CourseChoice,
    onCourseChoice: (CourseChoice) -> Unit,
    course: RoomCourse?,
    onPickCourse: () -> Unit,
    mode: com.stepup.android.domain.RoomMode,
    onMode: (com.stepup.android.domain.RoomMode) -> Unit,
    meet: String,
    onMeet: (String) -> Unit,
    planAt: Long,
    onPlanAt: (Long) -> Unit,
    capacity: Int,
    onCapacity: (Int) -> Unit,
    busy: Boolean,
    problem: CreateProblem?,
    onBack: () -> Unit,
    onOpen: () -> Unit,
) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val type = com.stepup.android.ui.components.StepUpUi.type
    val nameOk = CrewRoomRules.nameValid(name)
    val ready = nameOk && !(courseChoice == CourseChoice.SET && course == null)
    val focus = LocalFocusManager.current
    val pickTime = com.stepup.android.ui.components.rememberTimePicker { h, m -> onPlanAt(planAtFor(h, m)) }
    val remote = mode == com.stepup.android.domain.RoomMode.REMOTE
    CrewPage(
        title = stringResource(Res.string.d26_create_header), onBack = onBack, badge = false,
        modifier = Modifier.testTag(if (course == null) "crew-create" else "crew-create-selected"),
        bottom = {
            com.stepup.android.ui.components.PrimaryButton(
                stringResource(Res.string.d26_create_submit), onOpen,
                state = when {
                    busy -> com.stepup.android.ui.components.ButtonState.Loading
                    !ready -> com.stepup.android.ui.components.ButtonState.Disabled
                    else -> com.stepup.android.ui.components.ButtonState.Idle
                },
                modifier = Modifier.fillMaxWidth().testTag("crew-create-open"),
            )
        },
    ) {
        Spacer(Modifier.height(8.dp))
        // 대기실 이름 — 밑줄만 있는 큰 글자(시안). 1 ~ 30자(서버와 같은 셈)
        Text(stringResource(Res.string.d26_create_name), style = type.rowSubtitle, color = c.secondaryLabel)
        val nameLabel = stringResource(Res.string.d26_create_name)
        BasicTextField(
            value = name,
            onValueChange = { v -> onName(v.take(CrewRoomRules.NAME_LENGTH_LIMIT * 2)) },
            singleLine = true,
            textStyle = type.section.copy(fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, color = c.label),
            cursorBrush = SolidColor(c.primary),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).semantics { contentDescription = nameLabel }.testTag("crew-create-name"),
            decorationBox = { inner ->
                Box(Modifier.padding(vertical = 14.dp), contentAlignment = Alignment.CenterStart) {
                    if (name.isEmpty()) {
                        Text(stringResource(Res.string.d26_create_name_hint),
                            style = type.section.copy(fontSize = 22.sp, fontWeight = FontWeight.ExtraBold), color = c.tertiaryLabel)
                    }
                    inner()
                }
            },
        )
        Box(Modifier.fillMaxWidth().height(1.dp).background(
            if (name.isNotEmpty() && !nameOk) com.stepup.android.ui.components.runTone().errorEdge else c.separator))
        if (name.isNotEmpty() && !nameOk) {
            Text(
                stringResource(Res.string.crew5_create_name_invalid, CrewRoomRules.NAME_LENGTH_LIMIT), style = type.caption, color = c.live,
                modifier = Modifier.padding(top = 6.dp).testTag("crew-create-name-invalid"),
            )
        }
        Spacer(Modifier.height(22.dp))
        CreateSection(stringResource(Res.string.d26_create_course))
        com.stepup.android.ui.components.StepUpTabs(
            items = listOf(stringResource(Res.string.d26_create_course_set), stringResource(Res.string.d26_seg_free)),
            selected = courseChoice.ordinal, onSelect = { onCourseChoice(CourseChoice.entries[it]) },
            tags = listOf("crew-create-course-set", "crew-create-course-free"), height = 46.dp, modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(20.dp))
        CreateSection(stringResource(Res.string.d26_create_mode))
        com.stepup.android.ui.components.StepUpTabs(
            items = listOf(stringResource(Res.string.d26_mode_together), stringResource(Res.string.d26_mode_remote)),
            selected = mode.ordinal, onSelect = { onMode(com.stepup.android.domain.RoomMode.entries[it]) },
            tags = listOf("crew-create-mode-together", "crew-create-mode-remote"), height = 46.dp, modifier = Modifier.fillMaxWidth(),
        )
        Text(
            stringResource(if (remote) Res.string.d26_create_mode_remote_desc else Res.string.d26_create_mode_together_desc),
            style = type.rowSubtitle, color = c.secondaryLabel, modifier = Modifier.padding(top = 10.dp).testTag("crew-create-mode-desc"),
        )
        Spacer(Modifier.height(14.dp))
        val cardShape = RoundedCornerShape(18.dp)
        if (courseChoice == CourseChoice.SET) {
            // 고른 코스 — 지도 띠 · 이름 · 거리 · "설정 변경". 아직 없으면 고르기
            Column(
                Modifier.fillMaxWidth().clip(cardShape).background(c.card, cardShape).border(1.dp, c.separator, cardShape)
                    .testTag("crew-create-course"),
            ) {
                if (course != null && course.points.size >= 2) {
                    CrewCourseMap(course.points, Modifier.fillMaxWidth().height(72.dp))
                }
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            if (course != null) stringResource(Res.string.d26_create_course_km, course.name, courseKm(course.km))
                            else stringResource(Res.string.d26_create_course_none),
                            style = type.rowTitle.copy(fontWeight = FontWeight.Bold), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.testTag(if (course != null) "crew-create-course-name" else "crew-create-course-empty"),
                        )
                        Text(stringResource(Res.string.d26_create_pick_course), style = type.rowSubtitle, color = c.secondaryLabel,
                            modifier = Modifier.padding(top = 2.dp))
                    }
                    Text(
                        stringResource(if (course != null) Res.string.d26_create_course_change else Res.string.d26_create_course_none),
                        style = type.rowTitle.copy(fontWeight = FontWeight.SemiBold), color = c.accentText,
                        modifier = Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(8.dp))
                            .feedbackClickable(role = Role.Button, onClick = onPickCourse).padding(horizontal = 6.dp, vertical = 12.dp)
                            .testTag(if (course != null) "crew-create-change-course" else "crew-create-pick-course"),
                    )
                }
            }
        } else {
            Row(
                Modifier.fillMaxWidth().clip(cardShape).background(c.fill, cardShape).padding(18.dp).testTag("crew-create-free"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Outlined.Route, contentDescription = null, tint = c.secondaryLabel, modifier = Modifier.size(22.dp))
                Spacer(Modifier.width(14.dp))
                Text(stringResource(Res.string.d26_create_free_info), style = type.rowSubtitle, color = c.secondaryLabel)
            }
        }
        Spacer(Modifier.height(18.dp))
        if (remote) {
            Text(stringResource(Res.string.d26_create_start_place), style = type.rowSubtitle, color = c.secondaryLabel)
            Text(
                stringResource(Res.string.d26_create_start_place_value), style = type.rowTitle.copy(fontSize = 17.sp), color = c.label,
                modifier = Modifier.padding(vertical = 14.dp).testTag("crew-create-start-place"),
            )
            Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
        } else {
            Text(stringResource(Res.string.d26_create_meet), style = type.rowSubtitle, color = c.secondaryLabel)
            Spacer(Modifier.height(8.dp))
            val meetLabel = stringResource(Res.string.d26_create_meet)
            BasicTextField(
                value = meet, onValueChange = onMeet, singleLine = true,
                textStyle = type.rowTitle.copy(fontWeight = FontWeight.Bold, color = c.label),
                cursorBrush = SolidColor(c.primary),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(cardShape).background(c.card, cardShape)
                    .border(1.dp, c.separator, cardShape).semantics { contentDescription = meetLabel }.testTag("crew-create-meet"),
                decorationBox = { inner ->
                    Row(Modifier.padding(horizontal = 16.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Outlined.Place, contentDescription = null, tint = c.primary, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(12.dp))
                        Box(Modifier.weight(1f)) {
                            if (meet.isEmpty()) Text(stringResource(Res.string.d26_create_meet_hint), style = type.rowTitle, color = c.tertiaryLabel)
                            inner()
                        }
                    }
                },
            )
        }
        Spacer(Modifier.height(18.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(Res.string.d26_create_time), style = type.rowSubtitle, color = c.secondaryLabel)
                Spacer(Modifier.height(8.dp))
                val at = kotlin.time.Instant.fromEpochMilliseconds(planAt).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault())
                val is24 = com.stepup.android.ui.components.is24HourClock()
                val pickPlan = com.stepup.android.ui.components.rememberTimePicker { h, m -> onPlanAt(planAtFor(h, m)) }
                val timeText = com.stepup.android.domain.PatternFormatter(if (is24) "HH:mm" else "a hh:mm", androidx.compose.ui.text.intl.Locale.current.language).format(at)
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(cardShape).background(c.card, cardShape).border(1.dp, c.separator, cardShape)
                        .feedbackClickable(role = Role.Button) {
                            // 잠금 화면 덮개가 덮이면 그리지 않는다(LockCover)
                            pickPlan(at.hour, at.minute)
                        }
                        .padding(horizontal = 16.dp).testTag("crew-create-time"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(roomWhen(planAt, timeText), style = type.rowTitle.copy(fontSize = 17.sp), color = c.label, modifier = Modifier.weight(1f),
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Icon(Icons.Outlined.Schedule, contentDescription = null, tint = c.label, modifier = Modifier.size(20.dp))
                }
            }
            Column(Modifier.weight(1f)) {
                Text(stringResource(Res.string.d26_create_capacity), style = type.rowSubtitle, color = c.secondaryLabel)
                Spacer(Modifier.height(8.dp))
                var open by remember { mutableStateOf(false) }
                Box {
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(cardShape).background(c.card, cardShape).border(1.dp, c.separator, cardShape)
                            .feedbackClickable(role = Role.Button) { open = true }.padding(horizontal = 16.dp).testTag("crew-create-capacity"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(stringResource(Res.string.d26_create_capacity_value, capacity), style = type.rowTitle.copy(fontSize = 17.sp),
                            color = c.label, modifier = Modifier.weight(1f))
                        Icon(Icons.Outlined.ExpandMore, contentDescription = null, tint = c.label, modifier = Modifier.size(20.dp))
                    }
                    // 잠금 화면 덮개가 덮고 있으면 펼침 메뉴(따로 된 창)를 그리지 않는다(LockCover)
                    if (!com.stepup.android.ui.components.LockCover.hidesWindows()) androidx.compose.material3.DropdownMenu(open, onDismissRequest = { open = false }, modifier = Modifier.heightIn(max = 320.dp)) {
                        (CrewRoomRules.CAPACITY_MIN..CrewRunMath.ROOM_MAX).forEach { n ->
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text(stringResource(Res.string.d26_create_capacity_value, n)) },
                                onClick = { onCapacity(n); open = false },
                                modifier = Modifier.testTag("crew-create-capacity-$n"),
                            )
                        }
                    }
                }
            }
        }
        Text(stringResource(Res.string.d26_create_time_note), style = type.caption, color = c.secondaryLabel, modifier = Modifier.padding(top = 8.dp))
        Spacer(Modifier.height(14.dp))
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(Res.string.d26_create_crew), style = type.rowSubtitle, color = c.secondaryLabel, modifier = Modifier.weight(1f))
            Text(crewName, style = type.rowTitle.copy(fontWeight = FontWeight.ExtraBold), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        when (problem) {
            null -> Unit
            CreateProblem.DoneToday -> CrewError(stringResource(Res.string.crew5_create_failed_done), tag = "crew-create-done-today")
            CreateProblem.Network -> CrewError(stringResource(Res.string.crew5_create_failed_network), tag = "crew-create-network")
            CreateProblem.Options -> CrewError(stringResource(Res.string.d26_create_invalid), tag = "crew-create-options")
            CreateProblem.Running -> CrewError(stringResource(Res.string.tlf_create_running), tag = "crew-create-running")
            is CreateProblem.Rejected -> CrewError(stringResource(Res.string.crew5_create_failed, problem.reason), tag = "crew-create-failed")
        }
        Spacer(Modifier.height(12.dp))
    }
}

/** 출발 시각 칸 — 오늘이면 시각만, 내일 · 그 뒤면 날을 붙인다 */
@Composable
private fun roomWhen(ms: Long, time: String): String {
    val zone = kotlinx.datetime.TimeZone.currentSystemDefault()
    val day = kotlin.time.Instant.fromEpochMilliseconds(ms).toLocalDateTime(zone).date
    val today = com.stepup.android.domain.todayIn(zone)
    return when (day) {
        today -> time
        today.plusDaysKx(1) -> stringResource(Res.string.d26_when_tomorrow, time)
        else -> com.stepup.android.domain.PatternFormatter("M/d", androidx.compose.ui.text.intl.Locale.current.language).format(day) + " " + time
    }
}

/** 칸 제목(시안 "함께 달릴 코스" · "달리는 방식") */
@Composable
private fun CreateSection(text: String) {
    Text(
        text, style = com.stepup.android.ui.components.StepUpUi.type.rowTitle.copy(fontSize = 17.sp, fontWeight = FontWeight.ExtraBold),
        color = com.stepup.android.ui.components.StepUpUi.colors.label,
        modifier = Modifier.padding(bottom = 10.dp).semantics { heading() },
    )
}

@Composable
private fun CreateRow(label: String, value: String, sub: String?) {
    val c = crewColors()
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(label, style = runTextStyle(14.sp, c.label, FontWeight.Medium))
            if (sub != null) Text(sub, style = runTextStyle(12.sp, c.muted, FontWeight.Medium, 1.4f))
        }
        if (value.isNotEmpty()) Text(value, style = runTextStyle(15.sp, c.text, FontWeight.Bold))
    }
}

// ── 코스 고르기 ────────────────────────────────────────────────────

/**
 * 코스 고르기(04 · 09) — 맨 위 지도에서 직접 그리기, 그 아래 내 코스(이 폰)와 공유 코스(서버 게시판). 목록의 코스를 누르면
 * 상세(05)가 뜨고, "이 코스로 달리기"를 눌러야 고른다. 목록에서 스치거나 뒤로 나오면 원래 코스 그대로다.
 * 빈 목록과 불러오기 실패를 따로 보인다. 그리던 코스는 목록으로 돌아와도 남는다(이 화면을 떠나면 버린다).
 */
@Composable
fun CrewCoursePicker(current: RoomCourse?, onBack: () -> Unit, onPick: (RoomCourse) -> Unit) {
    val courseRepo = AppServices.courseRepository
    val mine by courseRepo.courses.collectAsStateWithLifecycle(initialValue = emptyList())
    val board by courseRepo.board.collectAsStateWithLifecycle(initialValue = emptyList())
    val sync by courseRepo.boardSync.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { courseRepo.refreshBoard() }
    var detail by remember { mutableStateOf<RunCourse?>(null) }
    var drawing by rememberSaveable { mutableStateOf(false) }
    var drawn by rememberSaveable(stateSaver = DrawnPointsSaver) { mutableStateOf(emptyList<GeoPoint>()) }
    if (drawing) {
        SystemBackHandler { drawing = false }
        CrewCourseDraw(
            points = drawn, onPoints = { drawn = it },
            onBack = { drawing = false },
            onPick = {
                drawing = false
                onPick(it)
            },
        )
        return
    }
    CrewCoursePickerContent(
        current = current,
        // 내 코스 = 이 폰에서 내가 만든 코스, 공유 코스 = 게시판(서버 · 기본 코스) 중 남이 만든 것
        mine = mine.filter { it.mine && CrewRoomRules.usable(it) },
        shared = board.filter { !it.mine && CrewRoomRules.usable(it) },
        sync = sync,
        onBack = onBack,
        onOpen = { detail = it },
        onRetry = { scope.launch { courseRepo.refreshBoard() } },
        onDraw = { drawing = true },
    )
    detail?.let { course ->
        CrewCourseDetailSheet(
            course = RoomCourse.of(course), area = course.area,
            onPick = {
                detail = null
                onPick(RoomCourse.of(course))
            },
            onDismiss = { detail = null },
        )
    }
}

@Composable
fun CrewCoursePickerContent(
    current: RoomCourse?,
    mine: List<RunCourse>,
    shared: List<RunCourse>,
    sync: BoardSyncState,
    onBack: () -> Unit,
    onOpen: (RunCourse) -> Unit,
    onRetry: () -> Unit,
    onDraw: () -> Unit = {},
) {
    CrewPage(
        title = stringResource(Res.string.crew5_courses_header), onBack = onBack, badge = false,
        modifier = Modifier.testTag(if (mine.isEmpty() && shared.isEmpty()) "crew-courses-empty" else "crew-courses"),
    ) {
        val c = crewColors()
        Spacer(Modifier.height(6.dp))
        // 지도에서 직접 그리기 — 저장한 코스가 없어도 바로 내 코스를 만든다
        DualRailFrame(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).feedbackClickable(role = Role.Button, onClick = onDraw)
                .testTag("crew-courses-draw"),
            padding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(44.dp).clip(RoundedCornerShape(13.dp)).background(LobbyInk.Text), contentAlignment = Alignment.Center) {
                    Icon(Icons.Outlined.Draw, contentDescription = null, tint = LobbyInk.Accent, modifier = Modifier.size(24.dp))
                }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(stringResource(Res.string.crew5_courses_draw), style = navyText(16.sp, LobbyInk.Text, FontWeight.Bold))
                    Text(stringResource(Res.string.crew5_courses_draw_body), style = navyText(13.sp, LobbyInk.Sub, FontWeight.Medium, 1.45f),
                        modifier = Modifier.padding(top = 2.dp))
                }
                Text("›", style = navyText(20.sp, LobbyInk.Ice, FontWeight.Bold))
            }
        }
        Spacer(Modifier.height(20.dp))
        Text(stringResource(Res.string.crew5_courses_mine), style = runTextStyle(15.sp, c.text, FontWeight.Bold), modifier = Modifier.semantics { heading() })
        Spacer(Modifier.height(8.dp))
        if (mine.isEmpty()) {
            CrewCenterState(
                Icons.Outlined.Route, stringResource(Res.string.crew5_courses_empty_title), stringResource(Res.string.crew5_courses_empty_body),
                modifier = Modifier.testTag("crew-courses-mine-empty"),
            )
        } else {
            mine.forEach { CourseRow(it, current, onOpen) }
        }
        Spacer(Modifier.height(18.dp))
        Text(stringResource(Res.string.crew5_courses_shared), style = runTextStyle(15.sp, c.text, FontWeight.Bold), modifier = Modifier.semantics { heading() })
        Spacer(Modifier.height(8.dp))
        when {
            shared.isNotEmpty() -> shared.forEach { CourseRow(it, current, onOpen) }
            sync is BoardSyncState.Failed || sync == BoardSyncState.SignInRequired -> {
                CrewError(stringResource(Res.string.crew5_courses_shared_failed), tag = "crew-courses-shared-failed")
                CrewTextAction(stringResource(Res.string.crew5_rooms_reload), onRetry, Modifier.testTag("crew-courses-retry"), chevron = true)
            }
            sync == BoardSyncState.Loading || sync == BoardSyncState.Idle ->
                Row(Modifier.padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    RunSpinner(Modifier.size(20.dp))
                    Spacer(Modifier.width(10.dp))
                    Text(stringResource(Res.string.crew5_courses_loading), style = runTextStyle(14.sp, c.label, FontWeight.Medium))
                }
            else -> Text(stringResource(Res.string.crew5_courses_empty_title), style = runTextStyle(14.sp, c.label, FontWeight.Medium))
        }
        Spacer(Modifier.height(20.dp))
    }
}

/** 코스 한 줄 — 이름 · 거리 · 동네. 지금 코스면 표시(같은 경로) */
@Composable
private fun CourseRow(course: RunCourse, current: RoomCourse?, onOpen: (RunCourse) -> Unit) {
    val c = crewColors()
    val isCurrent = current != null && current.name == CrewRoomRules.courseName(course.name) &&
        current.points.size == CrewRoomRules.fitTrack(course.points).size
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).clip(RoundedCornerShape(12.dp))
            .feedbackClickable(role = Role.Button, onClick = { onOpen(course) }).padding(horizontal = 4.dp, vertical = 10.dp)
            .testTag("crew-course-${course.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(course.name, style = runTextStyle(16.sp, c.text, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                if (course.area.isNotBlank()) stringResource(Res.string.crew5_courses_item, courseKm(course.distanceKm), course.area)
                else stringResource(Res.string.crew5_courses_item_km, courseKm(course.distanceKm)),
                style = runTextStyle(13.sp, c.label, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
        if (isCurrent) {
            Text(stringResource(Res.string.crew5_courses_current), style = runTextStyle(12.sp, c.link, FontWeight.Bold))
            Spacer(Modifier.width(8.dp))
        }
        Text("›", style = runTextStyle(18.sp, c.muted, FontWeight.Bold))
    }
    CrewLine()
}

/**
 * 코스 상세(05) — 전체 경로 · 거리 · 출발 점. "이 코스로 달리기"를 눌러야 고른다(닫기 · 바깥 · 뒤로는 그대로).
 * 대기실의 코스 보기(25) · 바뀐 코스(08)도 이 모습이다 — 그때는 [onPick] 이 없고 확인만 있다.
 */
@Composable
fun CrewCourseDetailSheet(
    course: RoomCourse,
    area: String?,
    onPick: (() -> Unit)?,
    onDismiss: () -> Unit,
    title: String = course.name,
    note: String? = null,
    confirm: String? = null,
) {
    val c = crewColors()
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag(if (onPick != null) "crew-course-detail" else "crew-course-view")) {
        CrewSheetTitle(title)
        Spacer(Modifier.height(6.dp))
        Text(
            listOfNotNull(stringResource(Res.string.crew5_course_detail_meta, courseKm(course.km)), area?.takeIf { it.isNotBlank() }).joinShown(),
            style = runTextStyle(13.sp, c.label, FontWeight.Medium),
        )
        if (title != course.name) {
            Text(course.name, style = runTextStyle(16.sp, c.text, FontWeight.Bold), modifier = Modifier.padding(top = 4.dp))
        }
        Spacer(Modifier.height(12.dp))
        CrewCourseMap(course.points, Modifier.fillMaxWidth().height(280.dp), interactive = true)
        if (note != null) {
            Spacer(Modifier.height(12.dp))
            CrewNote(note)
        }
        Spacer(Modifier.height(16.dp))
        if (onPick != null) {
            FreeRunButton(stringResource(Res.string.crew5_course_pick), onPick, Modifier.fillMaxWidth().testTag("crew-course-pick"))
            Spacer(Modifier.height(8.dp))
            FreeRunButton(stringResource(Res.string.crew5_course_other), onDismiss, Modifier.fillMaxWidth().testTag("crew-course-other"),
                kind = FreeButtonKind.Secondary)
        } else {
            FreeRunButton(confirm ?: stringResource(Res.string.common_confirm), onDismiss, Modifier.fillMaxWidth().testTag("crew-course-ok"))
        }
    }
}
