package com.stepup.android.ui.screens.walk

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
import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.foundation.background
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.domain.CrewRoom
import com.stepup.android.domain.CrewRooms
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RoomMode
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.experience.feedbackClickable
import kotlin.time.Instant
import kotlinx.datetime.LocalDate
import java.time.format.TextStyle as DateTextStyle
import androidx.compose.ui.text.intl.Locale
import kotlinx.coroutines.delay

/*
 * 크루의 예정 러닝(2026-12-01 시안 crew-07 · meet-19) — 첫 방은 큰 카드(지도 위 자리 · 인원), 나머지는 한 줄씩.
 * 만나서 방은 들어가기 전에 방 화면(meet-08 · 10)을 보이고 "참가하기"로 들어간다. 랜선 방 · 내가 들어간 방은 바로 대기실로.
 */

/** 큰 카드 · 줄의 순서 — 내가 들어간 방, 그다음 출발이 가까운 방 */
internal fun upcomingRooms(rooms: List<CrewRoom>): List<CrewRoom> = rooms
    .filter { it.open && !it.kicked }
    .sortedWith(compareByDescending<CrewRoom> { it.mine }.thenBy { if (it.planAtMs > 0) it.planAtMs else Long.MAX_VALUE }.thenByDescending { it.id })

/** 들어가기 전에 방 화면을 보일까 — 만나서 방이고 아직 들어가지 않았다 */
internal fun CrewRoom.needsPreview(): Boolean = mode == RoomMode.TOGETHER && !mine

/** 큰 카드(crew-07 첫 칸) */
@Composable
internal fun CrewRoomBigCard(room: CrewRoom, crewPoint: GeoPoint?, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    val remote = room.mode == RoomMode.REMOTE
    val mapHeight = (with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() } * 0.34f).dp.coerceIn(190.dp, 340.dp)
    CrewV3Card(modifier.testTag("crew-room-${room.id}"), onClick = onOpen) {
        CrewV3Map(
            room.meetPoint ?: room.course?.points?.firstOrNull() ?: crewPoint, Modifier.fillMaxWidth().height(mapHeight),
            spanMeters = 650, focus = if (remote) KoreaSpan else null,
        ) {
            if (remote) {
                Row(Modifier.align(Alignment.Center), horizontalArrangement = Arrangement.spacedBy((-10).dp), verticalAlignment = Alignment.CenterVertically) {
                    room.memberNames.take(4).forEach { PersonDot(it, 44.dp) }
                    PupFace(62.dp)
                }
            } else {
                SeatRing(room.capacity, room.memberNames, Modifier.fillMaxSize().padding(vertical = 8.dp))
            }
            MapPill(
                stringResource(if (remote) Res.string.crew3_mode_remote_short else Res.string.crew3_mode_meet_short),
                Modifier.align(Alignment.TopStart).padding(14.dp), accent = true,
                lead = { Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(20.dp)) },
            )
            CountChip(
                if (remote) room.members.toString() else stringResource(Res.string.crew3_count_short, room.members, room.capacity),
                Modifier.align(Alignment.TopEnd).padding(14.dp),
            )
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(roomDayTime(room.planAtMs), style = v3Text(26.sp, ink.label, FontWeight.ExtraBold, 1.2f), maxLines = 1)
                Text(roomSub(room), style = v3Text(16.sp, ink.sub, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(24.dp))
        }
    }
}

/** 방 한 줄(crew-07 아래 목록) — 시각 · 날 · 이름 · 한 줄 · 얼굴 · 인원 */
@Composable
internal fun CrewRoomRow(room: CrewRoom, onOpen: () -> Unit) {
    val ink = crewV3Ink()
    val remote = room.mode == RoomMode.REMOTE
    Row(
        Modifier.fillMaxWidth().heightIn(min = 82.dp).feedbackClickable(role = Role.Button, onClick = onOpen)
            .semantics { contentDescription = room.name }.padding(horizontal = 20.dp, vertical = 12.dp).testTag("crew-room-${room.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.width(78.dp)) {
            Text(roomClock(room.planAtMs), style = v3Number(24.sp, ink.label))
            Text(roomDay(room.planAtMs), style = v3Text(14.sp, ink.sub), maxLines = 1)
        }
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    if (remote) stringResource(Res.string.crew3_mode_remote) else room.name.ifBlank { stringResource(Res.string.crew3_mode_meet) },
                    style = v3Text(18.sp, ink.label, FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (room.mine) {
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(Res.string.crew3_in_room), style = v3Text(12.sp, ink.violetText, FontWeight.Bold),
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(ink.violetSoft).padding(horizontal = 8.dp, vertical = 2.dp))
                }
            }
            Text(roomSub(room), style = v3Text(14.sp, ink.sub), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        val faces = room.memberNames.take(3)
        if (faces.isNotEmpty()) FaceStack(faces, 30.dp, Modifier.width(faceStackWidth(faces.size, 30.dp)), max = 3)
        Spacer(Modifier.width(8.dp))
        Text(
            if (remote) room.members.toString() else stringResource(Res.string.crew3_count_short, room.members, room.capacity),
            style = v3Number(16.sp, ink.sub),
        )
    }
}

/** 예정 러닝 — 큰 카드 하나와 나머지 줄 */
@Composable
internal fun CrewUpcomingRooms(rooms: List<CrewRoom>, crewPoint: GeoPoint?, onOpen: (CrewRoom) -> Unit) {
    val ink = crewV3Ink()
    val list = upcomingRooms(rooms)
    val first = list.firstOrNull() ?: return
    CrewRoomBigCard(first, crewPoint, onOpen = { onOpen(first) })
    val rest = list.drop(1)
    if (rest.isNotEmpty()) {
        Spacer(Modifier.height(14.dp))
        CrewV3Card {
            rest.forEachIndexed { i, room ->
                if (i > 0) Box(Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(1.dp).background(ink.line))
                CrewRoomRow(room) { onOpen(room) }
            }
        }
    }
}

/** 열린 방이 없을 때 — 스댕이와 한 줄 */
@Composable
internal fun CrewNoRooms(modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    CrewV3Card(modifier.testTag("crew-rooms-empty")) {
        Box(Modifier.fillMaxWidth().height(180.dp)) {
            TrackScene(Modifier.fillMaxSize())
            PupFace(96.dp, Modifier.align(Alignment.Center), ring = androidx.compose.ui.graphics.Color.White, ringWidth = 4.dp)
        }
        Text(
            stringResource(Res.string.crew3_no_rooms), style = v3Text(18.sp, ink.label, FontWeight.Bold),
            modifier = Modifier.padding(horizontal = 24.dp, vertical = 20.dp),
        )
    }
}

@Composable
private fun roomSub(room: CrewRoom): String = if (room.mode == RoomMode.REMOTE) stringResource(Res.string.crew3_mode_remote_sub)
else listOf(
    room.meetPlace,
    room.course?.let { stringResource(Res.string.crew3_course_value, it.name, courseKm(it.km)) },
).joinShown().ifBlank { stringResource(Res.string.crew3_mode_meet_short) }

/** "20:00" */
internal fun roomClock(ms: Long): String = if (ms <= 0) "" else roomTime(ms)

/** "오늘" · "내일" · "토요일"(이번 주) · "12/9 수" */
@Composable
internal fun roomDay(ms: Long, today: LocalDate = com.stepup.android.domain.todayIn()): String {
    if (ms <= 0) return ""
    val day = kotlin.time.Instant.fromEpochMilliseconds(ms).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()).date
    val locale = androidx.compose.ui.text.intl.Locale.current ?: Locale.current
    return when {
        day == today -> stringResource(Res.string.crew3_today)
        day == today.plusDaysKx(1) -> stringResource(Res.string.crew3_tomorrow)
        day.isBefore(today.plusDaysKx(7)) -> day.dayOfWeek.displayName(com.stepup.android.domain.DateNameStyle.FULL, androidx.compose.ui.text.intl.Locale.current.language)
        else -> "${monthDay(day)} ${weekdayShort(day)}"
    }
}

/** "오늘 20:00" */
@Composable
internal fun roomDayTime(ms: Long): String = if (ms <= 0) "" else stringResource(Res.string.crew3_day_time, roomDay(ms), roomClock(ms))

// ── 들어가기 전 방 화면(meet-08 · 10) ─────────────────────────────────

@Composable
internal fun CrewRoomPreviewContent(
    room: CrewRoom,
    crewName: String,
    crewPoint: GeoPoint?,
    nowMs: Long,
    doneToday: Boolean,
    onBack: () -> Unit,
    onJoin: () -> Unit,
) {
    val context = LocalContext.current
    var course by remember { mutableStateOf(false) }
    CrewMeetRoomFrame(
        title = crewName.ifBlank { room.name },
        capacity = room.capacity,
        memberKeys = room.memberNames,
        memberNames = room.memberNames,
        memberCount = room.members,
        hostName = room.hostName,
        hostIsMe = false,
        meIn = false,
        center = room.meetPoint ?: room.course?.points?.firstOrNull() ?: crewPoint,
        meetPlace = room.meetPlace,
        course = room.course,
        planAt = room.planAtMs,
        nowMs = nowMs,
        onBack = onBack,
        onCourse = { course = true },
        onPlace = room.meetPoint?.let { p -> { openDirections(context, p, room.meetPlace) } },
        onRoster = null,
        action = {},
        primary = {
            PrimaryButton(
                stringResource(if (room.full) Res.string.crew3_room_full else Res.string.crew3_join), onJoin,
                // 오늘 크루 러닝을 이미 했으면 오늘 출발하는 방만 막는다(다른 날 만나는 방은 들어간다)
                state = if (room.full || (doneToday && room.startsToday(nowMs))) ButtonState.Disabled else ButtonState.Idle,
                modifier = Modifier.fillMaxWidth().testTag("crew3-room-join"),
            )
        },
        tag = if (room.full) "crew3-room-full" else "crew3-room-preview",
    )
    if (course) room.course?.let { CrewCourseDetailSheet(course = it, area = null, onPick = null, onDismiss = { course = false }) }
}

/** 방 화면(meet-08) — 크루의 방 목록에서 [partyId] 를 찾아 보인다. 들어가면 [onJoin](대기실) */
@Composable
internal fun CrewRoomPreviewScreen(crewId: String, partyId: Long, onBack: () -> Unit, onJoin: () -> Unit) {
    val repo = AppServices.crewRepository
    var rooms by remember { mutableStateOf<CrewRooms?>(null) }
    var failed by remember { mutableStateOf(false) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(crewId) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                when (val result = repo.rooms(crewId)) {
                    is ServerResult.Ok -> { rooms = result.value; failed = false }
                    else -> if (rooms == null) failed = true
                }
                delay(10_000)
            }
        }
    }
    val room = rooms?.rooms?.firstOrNull { it.id == partyId }
    val crewName = repo.crewOf(crewId)?.name.orEmpty()
    when {
        room != null -> CrewRoomPreviewContent(
            room, crewName, AppServices.crewCards.cardNow(crewId)?.point, rememberNow(), rooms?.doneToday == true, onBack,
            // 이미 들어간 방이면 바로 대기실
            onJoin = onJoin,
        )
        rooms != null || failed -> CrewV3Page(
            modifier = Modifier.testTag("crew3-room-gone"),
            top = { CrewV3Top(crewName, onBack) },
            bottom = { PrimaryButton(stringResource(Res.string.common_confirm), onBack, arrow = false, modifier = Modifier.fillMaxWidth()) },
        ) {
            Spacer(Modifier.height(80.dp))
            PupSleeping(160.dp, Modifier.align(Alignment.CenterHorizontally))
            Spacer(Modifier.height(18.dp))
            Text(
                stringResource(if (failed) Res.string.crew5_rooms_failed else Res.string.crew3_room_gone),
                style = v3Text(20.sp, crewV3Ink().label, FontWeight.ExtraBold), modifier = Modifier.align(Alignment.CenterHorizontally),
            )
        }
        else -> CrewV3Page(top = { CrewV3Top(crewName, onBack) }) {
            Box(Modifier.fillMaxWidth().padding(top = 120.dp), contentAlignment = Alignment.Center) { RunSpinner(Modifier.size(40.dp)) }
        }
    }
}

// ── 크루의 열린 방 목록(길 crew-rooms) ────────────────────────────────

@Composable
internal fun CrewRoomsV3Content(
    ui: RoomsUi,
    crewName: String,
    crewPoint: GeoPoint?,
    onBack: () -> Unit,
    onCreate: () -> Unit,
    onRetry: () -> Unit,
    onOpen: (CrewRoom) -> Unit,
) {
    val ink = crewV3Ink()
    val ready = ui as? RoomsUi.Ready
    val done = ready?.rooms?.doneToday == true
    CrewV3Page(
        modifier = Modifier.testTag(
            when (ui) {
                RoomsUi.Loading -> "crew-rooms-loading"
                is RoomsUi.Failed -> "crew-rooms-failed"
                is RoomsUi.Ready -> "crew-rooms"
            },
        ),
        top = { CrewV3Top(crewName.ifBlank { stringResource(Res.string.crew3_runs_title) }, onBack) },
        bottom = {
            if (ui is RoomsUi.Failed) {
                PrimaryButton(stringResource(Res.string.crew5_rooms_reload), onRetry, arrow = false, modifier = Modifier.fillMaxWidth().testTag("crew-rooms-retry"))
            } else {
                PrimaryButton(
                    stringResource(Res.string.crew3_open_title), onCreate,
                    // 오늘 이미 했어도 다른 날 만나는 러닝은 열 수 있다(오늘 출발하는 랜선은 서버가 까닭과 함께 막는다)
                    state = if (ready == null) ButtonState.Disabled else ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().testTag("crew-rooms-new"),
                )
            }
        },
    ) {
        Spacer(Modifier.height(4.dp))
        when (ui) {
            RoomsUi.Loading -> Box(Modifier.fillMaxWidth().padding(top = 120.dp), contentAlignment = Alignment.Center) { RunSpinner(Modifier.size(40.dp)) }
            is RoomsUi.Failed -> Text(
                stringResource(if (ui.signIn) Res.string.crew5_sign_in_title else Res.string.crew5_rooms_failed),
                style = v3Text(18.sp, ink.label, FontWeight.Bold), modifier = Modifier.padding(top = 40.dp, start = 4.dp),
            )
            is RoomsUi.Ready -> {
                if (done) {
                    Text(stringResource(Res.string.crew5_rooms_done_today), style = v3Text(14.sp, ink.sub), modifier = Modifier.padding(bottom = 12.dp, start = 4.dp)
                        .testTag("crew-rooms-done-today"))
                }
                if (upcomingRooms(ui.rooms.rooms).isEmpty()) CrewNoRooms() else CrewUpcomingRooms(ui.rooms.rooms, crewPoint, onOpen)
            }
        }
        Spacer(Modifier.height(8.dp))
    }
}
