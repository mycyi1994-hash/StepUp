package com.stepup.android.ui.screens.walk

import android.content.Intent
import android.net.Uri
import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.DirectionsRun
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.Logout
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material.icons.outlined.Route
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.InviteLinks
import com.stepup.android.core.AppServices
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.CrewRunRoom
import com.stepup.android.domain.CrewRunToday
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RoomCourse
import com.stepup.android.domain.RoomMode
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/*
 * 크루 대기실 · 방 화면(2026-12-01 시안 crewopen-02, meet-08 ~ 11 · 13 · 14 · 16 ~ 18).
 *
 * - 랜선 방(crewopen-02): 전국 지도 · 보라 남은 시간 카드 · 스댕이 트랙 위 거리 배번(3 · 5 · 7 · 10km) → 준비 완료.
 *   출발은 서버가 정해 둔 시각에 저절로(auto_start, 0132) — 진행자 출발 버튼이 없다. 3분 안에 준비하지 않으면 서버가 뺀다(화면에 경고 글은 없다).
 * - 만나서 방: 출발까지 [SITE_LOBBY_MS] 넘게 남았으면 방 화면(meet-09 — 만나는 곳 길찾기 · 나가기, 뒤로 가도 방에 남는다),
 *   그 안이면 현장 대기실(meet-13 참가자 준비 완료 · meet-14 진행자 출발하기). "오는 중 400m" 같은 거리는 서버에 없어 두지 않는다.
 * - 놓친 출발(meet-16) · 취소된 방(meet-17) · 진행자 바뀜 알림(meet-18).
 */

/** 만나서 방 — 출발까지 이만큼 남으면 현장 대기실(준비 완료 · 출발) */
internal const val SITE_LOBBY_MS = 30 * 60_000L

/** 랜선 방에서 고르는 거리 */
internal val GOAL_CHOICES = listOf(3, 5, 7, 10)

/** 1초마다 바뀌는 지금(ms) */
@Composable
internal fun rememberNow(): Long {
    var now by remember { mutableLongStateOf(com.stepup.android.domain.epochMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1_000)
            now = com.stepup.android.domain.epochMillis()
        }
    }
    return now
}

/** 대기실 3판 — 크루 대기실이 넘겨받은 값과 행동 */
internal class CrewLobbyV3Actions(
    val onBack: () -> Unit,
    val onStepAway: () -> Unit,
    val onReady: () -> Unit,
    val onCancelReady: () -> Unit,
    val onStart: () -> Unit,
    val onKick: (String) -> Unit,
    val onNotify: () -> Unit,
    val onLeave: () -> Unit,
    val onGoal: (Int) -> Unit,
    val onChangeCourse: (RoomCourse?) -> Unit,
    val onCancelRoom: () -> Unit,
    val onPickShoe: (Long?) -> Unit,
    val onReconnect: () -> Unit,
)

/** 크루 대기실 3판 — 방식 · 남은 시간으로 화면을 고른다 */
@Composable
internal fun CrewLobbyV3(
    party: PartyState,
    title: String,
    canNotify: Boolean,
    actions: CrewLobbyV3Actions,
    room: CrewRunRoom?,
    crewToday: CrewRunToday?,
    shoes: List<Sneaker>,
    shoeFailed: Boolean,
    courseFailed: Boolean,
    nowMs: Long = rememberNow(),
) {
    var menu by rememberSaveable { mutableStateOf(false) }
    var sheet by rememberSaveable { mutableStateOf("") }
    var picking by rememberSaveable { mutableStateOf(false) }
    val lobby = party.phase == PartyPhase.LOBBY || party.phase == PartyPhase.IDLE
    if (picking && party.isHost && lobby) {
        SystemBackHandler { picking = false }
        CrewMeetCoursePicker(current = party.course, onBack = { picking = false }, onPick = { picking = false; actions.onChangeCourse(it) })
        return
    }
    val remote = party.roomMode == RoomMode.REMOTE
    val site = !remote && (party.planAtLocal <= 0L || party.msToPlan(nowMs) <= SITE_LOBBY_MS || party.phase != PartyPhase.LOBBY)
    val loading = party.partyId == null
    Box(Modifier.fillMaxSize()) {
    when {
        loading -> CrewV3Page(modifier = Modifier.testTag("party-loading"), top = { CrewV3Top(title, actions.onLeave) }) {
            Box(Modifier.fillMaxWidth().padding(top = 120.dp), contentAlignment = Alignment.Center) { RunSpinner(Modifier.size(40.dp)) }
        }
        // 왼쪽 위 ← 도 시스템 뒤로와 같이 나가기를 한 번 묻는다(확인 없이 나가 준비 · 진행자를 잃던 것)
        remote -> CrewRemoteLobby(party, title, nowMs, actions, onMenu = { menu = true }, crewToday = crewToday, onLeaveAsk = { sheet = "leave" })
        site -> CrewSiteLobby(party, nowMs, actions, onMenu = { menu = true }, onRoster = { sheet = "roster" }, onLeaveAsk = { sheet = "leave" })
        else -> CrewMeetRoom(
            party = party, nowMs = nowMs,
            onBack = actions.onStepAway, onMenu = { menu = true }, onRoster = { sheet = "roster" },
            onCourse = { if (party.course != null) sheet = "course" else if (party.isHost) picking = true },
            primary = {
                MeetDirectionsButton(party.meetPoint, party.meetPlace)
                CrewV3TextButton(stringResource(Res.string.crew3_leave), { sheet = "leave" }, muted = true, tag = "party-leave-open")
            },
        )
    }
    // 진행자가 바뀌었다(meet-18) — 앞 진행자가 나갔을 때 위에 한 번
    HostHandoverBanner(party)
    LobbyLineNotices(party, crewToday, shoeFailed, courseFailed, actions.onReconnect)
    }

    if (menu) {
        CrewRoomMenuSheet(
            host = party.isHost && lobby, hasCourse = party.course != null, canNotify = canNotify, canShoe = room != null,
            onDismiss = { menu = false },
            onPick = { item ->
                menu = false
                when (item) {
                    RoomMenu.COURSE -> picking = true
                    RoomMenu.ROSTER -> sheet = "roster"
                    RoomMenu.SHOE -> sheet = "shoe"
                    RoomMenu.NOTIFY -> actions.onNotify()
                    RoomMenu.CANCEL -> sheet = "cancel"
                    RoomMenu.LEAVE -> sheet = "leave"
                }
            },
        )
    }
    when (sheet) {
        "roster" -> CrewRosterSheetV3(party, canKick = party.isHost && lobby, onKick = actions.onKick, onDismiss = { sheet = "" })
        "leave" -> CrewConfirmSheetV3(
            title = stringResource(Res.string.crew3_leave_title),
            body = stringResource(if (party.isHost) Res.string.crew3_leave_host_body else Res.string.crew3_leave_body),
            confirm = stringResource(Res.string.crew3_leave), danger = false,
            onConfirm = { sheet = ""; actions.onLeave() }, onDismiss = { sheet = "" }, tag = "party-leave-sheet",
        )
        "cancel" -> CrewConfirmSheetV3(
            title = stringResource(Res.string.crew3_cancel_title),
            body = joinShown(meetWhenText(party.planAtLocal), party.meetPlace),
            confirm = stringResource(Res.string.crew3_cancel_room), danger = true,
            onConfirm = { sheet = ""; actions.onCancelRoom() }, onDismiss = { sheet = "" }, tag = "party-cancel-sheet",
        )
        "course" -> party.course?.let { course ->
            CrewCourseDetailSheet(course = course, area = null, onPick = null, onDismiss = { sheet = "" })
        }
        "shoe" -> if (room != null) {
            ShoesSheet(
                shoes = shoes, picked = room.me?.sneakerId, crewLevel = room.crewLevel,
                onConfirm = { id ->
                    sheet = ""
                    if (id != room.me?.sneakerId) actions.onPickShoe(id)
                },
                onClose = { sheet = "" },
            )
        }
    }
    // 뒤로 — 랜선 · 현장 대기실은 나가기를 한 번 묻고, 방 화면(출발 한참 전)은 방에 남은 채 닫는다
    SystemBackHandler(enabled = !loading && lobby && sheet.isEmpty() && !menu) {
        if (!remote && !site) actions.onStepAway() else sheet = "leave"
    }
}

/** 대기실 위 짧은 안내 — 연결 끊김 · 누른 것이 막힘 · 오늘 이미 함 · 신발 · 코스 실패(방에는 그대로 있다) */
@Composable
private fun LobbyLineNotices(party: PartyState, crewToday: CrewRunToday?, shoeFailed: Boolean, courseFailed: Boolean, onReconnect: () -> Unit) {
    val text = when {
        party.problem == PartyProblem.NETWORK -> stringResource(Res.string.crew5_lobby_offline)
        party.problem == PartyProblem.FAILED -> stringResource(Res.string.crew5_lobby_failed)
        party.problem == PartyProblem.DONE_TODAY || crewToday?.mine?.usedToday == true -> stringResource(Res.string.crew5_lobby_done_today)
        party.problem == PartyProblem.COURSE_CHANGED -> stringResource(Res.string.tlf_course_changed)
        party.problem == PartyProblem.NEED_TWO || party.needTwo -> stringResource(Res.string.fxc_need_two)
        shoeFailed -> stringResource(Res.string.crew5_shoes_failed)
        courseFailed -> stringResource(Res.string.crew5_course_change_failed)
        else -> null
    } ?: return
    Box(Modifier.fillMaxSize().padding(top = 72.dp), contentAlignment = Alignment.TopCenter) {
        Row(
            Modifier.padding(horizontal = 16.dp).fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Color(0xF21A2340))
                .then(if (party.problem == PartyProblem.NETWORK) Modifier.feedbackClickable(onClick = onReconnect) else Modifier)
                .padding(horizontal = 18.dp, vertical = 14.dp).testTag("party-problem"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(text, style = v3Text(15.sp, Color.White, FontWeight.SemiBold), modifier = Modifier.weight(1f))
            if (party.problem == PartyProblem.NETWORK) {
                Text(stringResource(Res.string.crew5_lobby_reconnect), style = v3Text(14.sp, Color(0xFFB9A8FF), FontWeight.Bold),
                    modifier = Modifier.testTag("party-reconnect"))
            }
        }
    }
}

// ── 랜선 대기실(crewopen-02) ────────────────────────────────────────

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CrewRemoteLobby(
    party: PartyState,
    title: String,
    nowMs: Long,
    actions: CrewLobbyV3Actions,
    onMenu: () -> Unit,
    crewToday: CrewRunToday? = null,
    here: GeoPoint? = rememberCurrentLocation(),
    /** 왼쪽 위 ← — 나가기를 한 번 묻는다. 기본은 바로 나가기 */
    onLeaveAsk: () -> Unit = actions.onLeave,
) {
    val ink = crewV3Ink()
    val me = party.members.firstOrNull { it.isMe }
    val myGoal = me?.goalKm
    val doneToday = crewToday?.mine?.usedToday == true
    // 남은 시간은 서버 시계로(폰 시계가 틀려도 0 이 될 때 서버가 출발시킨다)
    val left = party.msToPlan(nowMs)
    val screenH = with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() }
    CrewV3Page(
        modifier = Modifier.testTag("party-lobby"),
        top = {
            CrewV3Top(
                party.roomName.ifBlank { title }, onLeaveAsk,
                kicker = stringResource(Res.string.crew3_kicker_remote, party.crewName.ifBlank { title }),
                action = { CrewV3IconButton(Icons.Outlined.MoreHoriz, stringResource(Res.string.crew3_menu), onMenu, filled = true) },
            )
        },
        bottom = {
            // 준비 마감(0132 — 3분) — 글 없이 버튼 위 줄어드는 막대로만(대기실에 경고 글은 두지 않는다)
            ReadyDeadlineBar(party, me, nowMs, CrewV3.Violet)
            ReadyButton(party, doneToday, onReady = {
                if (myGoal == null) actions.onGoal(5)
                actions.onReady()
            }, actions)
        },
    ) {
        // 전국 지도 — 나는 내 자리에, 크루원은 고른 거리와 함께(크루원의 자리는 서버에 없어 지도 아래 줄에 둔다)
        CrewV3Card {
            val pup = androidx.compose.ui.graphics.ImageBitmap.imageResource(if (ink.dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track)
            val measurer = androidx.compose.ui.text.rememberTextMeasurer()
            val meLabel = if (myGoal != null) stringResource(Res.string.crew3_me_goal, myGoal) else stringResource(Res.string.crew3_me)
            val labelStyle = v3Text(13.sp, ink.label, FontWeight.Bold)
            val ring = StepUpUi.colors.primary
            CrewV3Map(
                null, Modifier.fillMaxWidth().height((screenH * 0.40f).dp.coerceIn(240.dp, 380.dp)), focus = KoreaSpan,
                draw = { plan -> here?.let { drawPupAt(plan.toScreen(it), pup, ink.dark, ring, measurer.measure(meLabel, labelStyle)) } },
            ) {
                val others = party.members.filterNot { it.isMe }
                if (others.isNotEmpty()) {
                    FlowRow(
                        Modifier.align(Alignment.BottomStart).padding(10.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        others.take(8).forEach { m -> MemberGoalPill(m) }
                        if (others.size > 8) MapPill("+${others.size - 8}")
                    }
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        val ready = party.members.count { it.ready }
        val span = (party.planAtLocal - party.roomCreatedAt).takeIf { party.roomCreatedAt > 0 && it > 0 }
        CrewCountdownCard(
            clock = clockText(left), caption = stringResource(if (left > 0) Res.string.crew3_until_start else Res.string.crew3_starting),
            fraction = span?.let { ((party.serverNow(nowMs) - party.roomCreatedAt).toFloat() / it).coerceIn(0f, 1f) },
        ) {
            Column(horizontalAlignment = Alignment.End) {
                val readyKeys = party.members.filter { it.ready }.map { it.id }
                if (readyKeys.isNotEmpty()) FaceStack(readyKeys, 30.dp, Modifier.width(faceStackWidth(readyKeys.take(3).size, 30.dp)), max = 3)
                Spacer(Modifier.height(6.dp))
                Text(
                    stringResource(Res.string.crew3_ready_of, ready, party.members.size),
                    style = v3Text(15.sp, Color.White, FontWeight.Bold),
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.18f)).padding(horizontal = 14.dp, vertical = 6.dp)
                        .testTag("crew3-ready-count"),
                )
            }
        }
        Spacer(Modifier.height(14.dp))
        GoalScene(myGoal, enabled = true, onGoal = actions.onGoal)
        Spacer(Modifier.height(6.dp))
    }
}

/** 지도 아래 크루원 한 명 — 얼굴 · 이름 · 고른 거리(준비하면 초록 테) */
@Composable
private fun MemberGoalPill(m: PartyMember) {
    val ink = crewV3Ink()
    Row(
        Modifier.clip(RoundedCornerShape(50)).background(if (ink.dark) Color(0xEE0F1829) else Color.White)
            .padding(start = 4.dp, end = 12.dp, top = 4.dp, bottom = 4.dp).testTag("crew3-member-${m.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PersonDot(m.id, 28.dp, border = if (m.ready) ReadyGreen else Color.White)
        Spacer(Modifier.width(6.dp))
        val label = if (m.goalKm != null) stringResource(Res.string.crew3_name_goal, m.name, m.goalKm) else m.name
        Text(label, style = v3Text(13.sp, if (m.ready) ReadyGreenText else ink.label, FontWeight.Bold), maxLines = 1)
    }
}

internal val ReadyGreen = Color(0xFF22A45D)
private val ReadyGreenText = Color(0xFF1B8A4C)

/** 스댕이 트랙 위 거리 배번 — 고른 거리를 말풍선으로 */
@Composable
internal fun GoalScene(goal: Int?, enabled: Boolean, onGoal: (Int) -> Unit) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(26.dp)
    Box(Modifier.fillMaxWidth().clip(shape).testTag("crew3-goal")) {
        TrackScene(Modifier.matchParentSize())
        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp).padding(top = 14.dp, bottom = 16.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                PupFace(70.dp, ring = Color.White, ringWidth = 4.dp)
                Spacer(Modifier.width(10.dp))
                Text(
                    if (goal != null) stringResource(Res.string.crew3_goal_say, goal) else stringResource(Res.string.crew3_goal_ask),
                    style = v3Text(17.sp, ink.violet, FontWeight.ExtraBold),
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White).padding(horizontal = 18.dp, vertical = 10.dp),
                )
            }
            Spacer(Modifier.height(14.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GOAL_CHOICES.forEach { km ->
                    CrewV3Bib(
                        km.toString(), "km", selected = goal == km, onClick = { if (enabled) onGoal(km) },
                        modifier = Modifier.weight(1f), numeric = true, tag = "crew3-goal-$km",
                    )
                }
            }
        }
    }
}

/** 준비 완료 — 누르면 준비, 준비한 뒤에는 회색(다시 누르면 준비 취소). 서버가 저절로 출발시키지 않는 방(예전 서버)의 진행자는 출발 */
@Composable
private fun ReadyButton(party: PartyState, doneToday: Boolean, onReady: () -> Unit, actions: CrewLobbyV3Actions) {
    val lobby = party.phase == PartyPhase.LOBBY
    when {
        !party.autoStart && party.isHost && party.myReady && lobby ->
            PrimaryButton(stringResource(Res.string.crew3_start), actions.onStart, modifier = Modifier.fillMaxWidth().testTag("party-start"))
        else -> PrimaryButton(
            stringResource(Res.string.crew3_ready), { if (party.myReady) actions.onCancelReady() else onReady() },
            state = when {
                !lobby || doneToday || party.problem == PartyProblem.NETWORK -> ButtonState.Disabled
                party.myReady -> ButtonState.Done
                else -> ButtonState.Idle
            },
            tappableWhenDone = true,
            modifier = Modifier.fillMaxWidth().testTag(if (party.myReady) "party-cancel-ready" else "party-ready"),
        )
    }
}

/** 준비 마감을 재는 길이 — 서버 room_ready_sec 기본값(0132). 막대의 꽉 찬 길이일 뿐, 마감은 서버 값([PartyMember.readyByLocal]) */
internal const val READY_WINDOW_MS = 180_000L

/**
 * 준비 마감(0132) — 준비 전인 내게만, 마감까지 남은 몫만큼 줄어드는 얇은 막대. 글은 두지 않는다(사용자 결정 — 대기실에 경고 글 없음).
 * 마감을 모르는 방(진행자가 출발하는 방 · 예전 앱으로 들어옴)이면 그리지 않는다
 */
@Composable
internal fun ReadyDeadlineBar(party: PartyState, me: PartyMember?, nowMs: Long, color: Color) {
    val by = me?.readyByLocal ?: 0L
    if (me == null || me.ready || by <= 0L || party.phase != PartyPhase.LOBBY || !party.autoStart) return
    val fraction = ((by - nowMs).toFloat() / READY_WINDOW_MS).coerceIn(0f, 1f)
    Box(
        Modifier.fillMaxWidth(0.6f).height(5.dp).clip(RoundedCornerShape(50)).background(color.copy(alpha = 0.18f))
            .progressSemantics(fraction).testTag("party-ready-deadline"),
    ) {
        Box(Modifier.fillMaxWidth(fraction).height(5.dp).clip(RoundedCornerShape(50)).background(color))
    }
}

// ── 만나서 방(meet-08 · 09 · 10) ────────────────────────────────────

/**
 * 만나서 방 — 지도 위 만나는 곳 둘레의 자리(정원) · 장소 · 코스 · 언제 · 들어온 사람 → [primary].
 * 참가 전(meet-08 · 10)과 참가 뒤(meet-09)가 같은 모습이다. 진행자는 오른쪽 위 ⋯, 그 밖은 공유.
 */
@Composable
internal fun CrewMeetRoomFrame(
    title: String,
    capacity: Int,
    memberKeys: List<String>,
    memberNames: List<String>,
    memberCount: Int,
    hostName: String,
    hostIsMe: Boolean,
    meIn: Boolean,
    center: GeoPoint?,
    meetPlace: String?,
    course: RoomCourse?,
    planAt: Long,
    nowMs: Long,
    onBack: () -> Unit,
    onCourse: (() -> Unit)?,
    onPlace: (() -> Unit)?,
    onRoster: (() -> Unit)?,
    action: @Composable () -> Unit,
    banner: (@Composable () -> Unit)? = null,
    primary: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit,
    tag: String,
) {
    val ink = crewV3Ink()
    val screenH = with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() }
    Box(Modifier.fillMaxSize()) {
        CrewV3Page(
            modifier = Modifier.testTag(tag),
            top = { CrewV3Top(title, onBack, action = action) },
            bottom = primary,
        ) {
            CrewV3Card {
                CrewV3Map(center, Modifier.fillMaxWidth().height((screenH * 0.46f).dp.coerceIn(240.dp, 460.dp)), spanMeters = 650) {
                    SeatRing(capacity.coerceAtLeast(memberCount), memberKeys, Modifier.fillMaxSize().padding(vertical = 10.dp), meIn = meIn)
                    MapPill(
                        if (hostIsMe) stringResource(Res.string.crew3_host_me) else stringResource(Res.string.crew3_host_opened, hostName),
                        Modifier.align(Alignment.TopStart).padding(14.dp),
                        lead = { if (hostIsMe) PupFace(32.dp, ring = null) else PersonDot(hostName, 32.dp, borderWidth = 0.dp) },
                    )
                    if (capacity > 0) {
                        CountChip(stringResource(Res.string.crew3_count_of, memberCount, capacity), Modifier.align(Alignment.TopEnd).padding(14.dp))
                    }
                }
                CrewV3Rows(
                    listOfNotNull(
                        meetPlace?.let { CrewV3Row(stringResource(Res.string.crew3_row_place), it, onClick = onPlace, tag = "crew3-room-place") },
                        CrewV3Row(
                            stringResource(Res.string.crew3_row_course),
                            course?.let { stringResource(Res.string.crew3_course_value, it.name, courseKm(it.km)) } ?: stringResource(Res.string.crew3_course_none),
                            onClick = onCourse.takeIf { course != null }, tag = "crew3-room-course",
                        ),
                        CrewV3Row(stringResource(Res.string.crew3_row_when), meetWhenText(planAt), accent = leftText(planAt, nowMs), tag = "crew3-room-when"),
                    ),
                    divideTop = true,
                )
            }
            Spacer(Modifier.height(14.dp))
            FacesCard(
                memberKeys, namesLine(memberNames, memberCount), null, me = meIn,
                onClick = onRoster, modifier = Modifier.testTag("crew3-room-members"),
            )
            Spacer(Modifier.height(8.dp))
        }
        banner?.invoke()
    }
}

/** "준호, 소라, 현우 외 1명" */
@Composable
internal fun namesLine(names: List<String>, count: Int): String {
    val shown = names.filter { it.isNotBlank() }.take(3)
    if (shown.isEmpty()) return stringResource(Res.string.crew3_people_n, count)
    val rest = count - shown.size
    val head = shown.joinShown()
    return if (rest > 0) stringResource(Res.string.crew3_names_more, head, rest) else head
}

/** 들어가 있는 만나서 방(meet-09) — 뒤로 가도 방에 남는다 */
@Composable
private fun CrewMeetRoom(
    party: PartyState,
    nowMs: Long,
    onBack: () -> Unit,
    onMenu: () -> Unit,
    onRoster: () -> Unit,
    onCourse: () -> Unit,
    primary: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit,
) {
    val context = LocalContext.current
    val ordered = party.members.sortedBy { it.isMe }
    CrewMeetRoomFrame(
        title = party.crewName.ifBlank { party.roomName },
        capacity = party.capacity,
        memberKeys = ordered.filterNot { it.isMe }.map { it.id } + listOfNotNull(party.members.firstOrNull { it.isMe }?.id),
        memberNames = party.members.sortedByDescending { it.isHost }.filterNot { it.isMe }.map { it.name },
        memberCount = party.members.size,
        hostName = party.host?.name.orEmpty(),
        hostIsMe = party.isHost,
        meIn = party.members.any { it.isMe },
        center = party.meetPoint ?: party.course?.points?.firstOrNull() ?: party.crewId?.let { AppServices.crewCards.cardNow(it)?.point },
        meetPlace = party.meetPlace,
        course = party.course,
        planAt = party.planAtLocal,
        nowMs = nowMs,
        onBack = onBack,
        onCourse = onCourse,
        onPlace = party.meetPoint?.let { p -> { openDirections(context, p, party.meetPlace) } },
        onRoster = onRoster,
        action = {
            if (party.isHost) CrewV3IconButton(Icons.Outlined.MoreHoriz, stringResource(Res.string.crew3_menu), onMenu, Modifier.testTag("crew3-room-menu-open"))
            else RoomShareButton(party)
        },
        primary = primary,
        tag = "party-lobby",
    )
}

/** 방 공유 — 크루 이름 · 언제 · 어디 · 크루 링크 */
@Composable
private fun RoomShareButton(party: PartyState) {
    val context = LocalContext.current
    val title = stringResource(Res.string.crew3_share_link)
    val head = stringResource(Res.string.crew3_share_head, party.crewName)
    val whenText = meetWhenText(party.planAtLocal)
    CrewV3IconButton(Icons.Outlined.IosShare, title, {
        val text = listOf(head, listOf(whenText, party.meetPlace).joinShown(), party.crewId?.let(InviteLinks::crewLink).orEmpty())
            .filter { it.isNotBlank() }.joinToString("\n")
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        runCatching { context.startActivity(Intent.createChooser(send, title)) }
    })
}

/** 만나는 곳 길찾기 — 지도 앱으로(좌표가 있으면 그 자리, 없으면 장소 이름으로 찾기) */
@Composable
internal fun MeetDirectionsButton(point: GeoPoint?, place: String?) {
    val context = LocalContext.current
    PrimaryButton(
        stringResource(Res.string.crew3_directions), { openDirections(context, point, place) },
        state = if (point == null && place.isNullOrBlank()) ButtonState.Disabled else ButtonState.Idle,
        modifier = Modifier.fillMaxWidth().testTag("crew3-directions"),
    )
}

internal fun openDirections(context: android.content.Context, point: GeoPoint?, place: String?) {
    val label = com.stepup.android.domain.uriEncode(place.orEmpty())
    val uri = if (point != null) Uri.parse("geo:${point.lat},${point.lng}?q=${point.lat},${point.lng}($label)")
    else Uri.parse("geo:0,0?q=$label")
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** 앞 진행자가 나가 진행자가 바뀌었다(meet-18) — 몇 초 동안 위에 */
@Composable
private fun HostHandoverBanner(party: PartyState) {
    val hostId = party.host?.id
    var lastHost by remember(party.partyId) { mutableStateOf<Pair<String, String>?>(null) }
    var shown by remember(party.partyId) { mutableStateOf<Pair<String, String>?>(null) }
    LaunchedEffect(hostId, party.partyId) {
        val now = party.host
        val before = lastHost
        if (now != null && before != null && before.first != now.id && party.members.none { it.id == before.first }) {
            shown = before.second to now.name
            delay(5_000)
            shown = null
        }
        if (now != null) lastHost = now.id to now.name
    }
    AnimatedVisibility(shown != null, enter = fadeIn(), exit = fadeOut()) {
        val (old, next) = shown ?: ("" to "")
        Box(Modifier.fillMaxWidth().padding(top = 70.dp, start = 12.dp, end = 12.dp)) {
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Color(0xFF1A2340)).padding(horizontal = 16.dp, vertical = 14.dp)
                    .testTag("crew3-host-handover"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PersonDot(next, 40.dp)
                Spacer(Modifier.width(14.dp))
                Text(stringResource(Res.string.crew3_host_handover, old, next), style = v3Text(16.sp, Color.White, FontWeight.Bold))
            }
        }
    }
}

// ── 현장 대기실(meet-13 · 14) ──────────────────────────────────────

@Composable
private fun CrewSiteLobby(
    party: PartyState,
    nowMs: Long,
    actions: CrewLobbyV3Actions,
    onMenu: () -> Unit,
    onRoster: () -> Unit,
    /** 왼쪽 위 ← — 나가기를 한 번 묻는다 */
    onLeaveAsk: () -> Unit = actions.onLeave,
) {
    val ink = crewV3Ink()
    val screenH = with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() }
    val ready = party.members.filter { it.ready }
    val waiting = party.members.filterNot { it.ready }
    val left = party.msToPlan(nowMs)
    // 진행자 — 준비 전이면 준비부터 하고 준비가 닿으면 바로 출발한다
    var startAfterReady by remember(party.partyId) { mutableStateOf(false) }
    LaunchedEffect(startAfterReady, party.myReady) {
        if (startAfterReady && party.myReady) {
            startAfterReady = false
            actions.onStart()
        }
    }
    CrewV3Page(
        modifier = Modifier.testTag("party-lobby"),
        top = {
            CrewV3Top(
                party.crewName.ifBlank { party.roomName }, onLeaveAsk,
                action = { CrewV3IconButton(Icons.Outlined.MoreHoriz, stringResource(Res.string.crew3_menu), onMenu, Modifier.testTag("crew3-room-menu-open")) },
            )
        },
        bottom = {
            val lobby = party.phase == PartyPhase.LOBBY
            if (party.isHost) {
                PrimaryButton(
                    stringResource(Res.string.crew3_start), {
                        if (party.myReady) actions.onStart() else {
                            startAfterReady = true
                            actions.onReady()
                        }
                    },
                    state = if (!lobby || party.problem == PartyProblem.NETWORK) ButtonState.Disabled else ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().testTag("party-start"),
                )
            } else {
                ReadyButton(party, false, onReady = actions.onReady, actions)
            }
        },
    ) {
        CrewV3Card {
            CrewV3Map(party.meetPoint ?: party.course?.points?.firstOrNull(), Modifier.fillMaxWidth().height((screenH * 0.52f).dp.coerceIn(260.dp, 520.dp)),
                spanMeters = 320) {
                SitePeople(party.members)
                party.meetPlace?.let { place ->
                    MapPill(place, Modifier.align(Alignment.TopStart).padding(14.dp), lead = {
                        Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(22.dp))
                    })
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        CrewCountdownCard(
            clock = clockText(left), caption = stringResource(if (left > 0) Res.string.crew3_until_start else Res.string.crew3_starting),
        ) {
            Column(horizontalAlignment = Alignment.End) {
                Text(stringResource(Res.string.crew3_ready), style = v3Text(15.sp, Color.White, FontWeight.Bold))
                Text("${ready.size}/${party.members.size}", style = v3Number(30.sp, Color.White), modifier = Modifier.testTag("crew3-ready-count"))
            }
        }
        Spacer(Modifier.height(14.dp))
        FacesCard(
            keys = ready.filterNot { it.isMe }.map { it.id },
            title = stringResource(Res.string.crew3_ready_n, ready.size),
            sub = waiting.filterNot { it.isMe }.take(3).map { it.name }.takeIf { it.isNotEmpty() }
                ?.let { stringResource(Res.string.crew3_waiting_for, it.joinShown()) },
            me = party.myReady,
            onClick = onRoster,
            modifier = Modifier.testTag("crew3-site-members"),
        )
        Spacer(Modifier.height(8.dp))
    }
}

/** 만나는 곳 둘레의 사람 — 준비한 사람은 초록 테와 이름, 나는 스댕이 */
@Composable
private fun SitePeople(members: List<PartyMember>) {
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val r = (minOf(maxWidth, maxHeight) * 0.30f)
        Box(Modifier.size(r * 2 + 40.dp).clip(CircleShape).background(CrewV3.Violet.copy(alpha = 0.16f)).border(1.5.dp, CrewV3.Violet.copy(alpha = 0.5f), CircleShape))
        Icon(Icons.Rounded.Place, contentDescription = null, tint = CrewV3.Violet, modifier = Modifier.size(44.dp).offset(y = (-14).dp))
        val shown = members.sortedBy { it.isMe }.take(12)
        shown.forEachIndexed { i, m ->
            val angle = -PI / 2 + 2 * PI * (i + 0.5) / shown.size.coerceAtLeast(1)
            val dx = (r.value * cos(angle)).dp
            val dy = (r.value * sin(angle)).dp
            Column(Modifier.offset(x = dx, y = dy), horizontalAlignment = Alignment.CenterHorizontally) {
                if (m.isMe) PupFace(50.dp, ring = CrewV3.Violet, ringWidth = 3.dp)
                else PersonDot(m.id, 46.dp, border = if (m.ready) ReadyGreen else Color.White, borderWidth = 3.dp)
                Text(
                    if (m.isMe) stringResource(Res.string.crew3_me) else m.name,
                    style = v3Text(13.sp, if (m.ready) ReadyGreenText else Color(0xFF3A4255), FontWeight.Bold), maxLines = 1,
                    modifier = Modifier.offset(y = (-4).dp).clip(RoundedCornerShape(50)).background(Color.White).padding(horizontal = 8.dp, vertical = 2.dp),
                )
            }
        }
    }
}

// ── 놓친 출발(meet-16) · 취소된 방(meet-17) ──────────────────────────

@Composable
internal fun CrewMissedPage(
    party: PartyState,
    nowMs: Long,
    onBack: () -> Unit,
    onSolo: (() -> Unit)?,
    onCrewHome: () -> Unit,
) {
    val ink = crewV3Ink()
    val screenH = with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height.toDp().value.toInt() }
    val minutes = if (party.startsAtLocal > 0) ((nowMs - party.startsAtLocal) / 60_000).toInt().coerceAtLeast(1) else 0
    CrewV3Page(
        modifier = Modifier.testTag("party-terminal-missed"),
        top = { CrewV3Top(party.crewName.ifBlank { party.roomName }, onBack) },
        bottom = {
            if (onSolo != null) {
                PrimaryButton(stringResource(Res.string.crew3_run_solo), onSolo, modifier = Modifier.fillMaxWidth().testTag("crew3-run-solo"))
                CrewV3TextButton(stringResource(Res.string.crew3_to_crew_home), onCrewHome, tag = "crew3-crew-home")
            } else {
                PrimaryButton(stringResource(Res.string.crew3_to_crew_home), onCrewHome, modifier = Modifier.fillMaxWidth().testTag("crew3-crew-home"))
            }
        },
    ) {
        CrewV3Card {
            CrewV3Map(
                party.meetPoint ?: party.course?.points?.firstOrNull(), Modifier.fillMaxWidth().height((screenH * 0.40f).dp.coerceIn(240.dp, 400.dp)),
                spanMeters = 900, focus = party.course?.points?.takeIf { it.size >= 2 },
            ) {
                if (party.course?.hasTrack == true) {
                    CompositionLocalProviderRoute(party.course.points)
                }
                if (minutes > 0) {
                    MapPill(stringResource(Res.string.crew3_left_ago, minutes), Modifier.align(Alignment.TopStart).padding(14.dp),
                        lead = { PersonDot(party.host?.name ?: "-", 32.dp, borderWidth = 0.dp) })
                }
            }
        }
        Spacer(Modifier.height(18.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            PupSleeping(120.dp)
            Spacer(Modifier.width(18.dp))
            Text(stringResource(Res.string.crew3_missed_title), style = v3Text(24.sp, ink.label, FontWeight.ExtraBold, 1.3f), modifier = Modifier.weight(1f))
        }
        Spacer(Modifier.height(14.dp))
        val others = party.members.filterNot { it.isMe }
        if (others.isNotEmpty()) {
            FacesCard(others.map { it.id }, namesLine(others.map { it.name }, others.size), stringResource(Res.string.crew3_running_now))
        }
        when (party.missedFreed) {
            true -> Text(stringResource(Res.string.crew5_missed_body), style = v3Text(14.sp, ink.sub), modifier = Modifier.padding(top = 12.dp, start = 4.dp))
            else -> Unit
        }
        Spacer(Modifier.height(8.dp))
    }
}

/** 지도 위 코스 경로(보라) — 이미 지도가 코스에 맞춰져 있다 */
@Composable
private fun CompositionLocalProviderRoute(points: List<GeoPoint>) {
    androidx.compose.runtime.CompositionLocalProvider(com.stepup.android.ui.components.LocalMapTone provides com.stepup.android.ui.components.BrightMapTone) {
        com.stepup.android.ui.components.LiveRouteMap(points = points, modifier = Modifier.fillMaxSize(), routeColor = CrewV3.Violet)
    }
}

/** 진행자가 방을 취소했어요(meet-17) — 방 위 가운데 창 */
@Composable
internal fun CrewCancelledDialog(hostName: String, detail: String, onOk: () -> Unit) {
    val ink = crewV3Ink()
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.45f)).feedbackClickable(role = null) {}, contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(horizontal = 20.dp).fillMaxWidth().clip(RoundedCornerShape(30.dp)).background(ink.card)
                .padding(horizontal = 24.dp, vertical = 28.dp).testTag("party-terminal-closed"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            PupSleeping(150.dp)
            Spacer(Modifier.height(16.dp))
            Text(
                if (hostName.isNotBlank()) stringResource(Res.string.crew3_cancelled_by, hostName) else stringResource(Res.string.crew3_cancelled),
                style = v3Text(22.sp, ink.label, FontWeight.ExtraBold), textAlign = TextAlign.Center,
            )
            if (detail.isNotBlank()) {
                Spacer(Modifier.height(6.dp))
                Text(detail, style = v3Text(15.sp, ink.sub), textAlign = TextAlign.Center)
            }
            Spacer(Modifier.height(22.dp))
            PrimaryButton(stringResource(Res.string.common_confirm), onOk, arrow = false, modifier = Modifier.fillMaxWidth().testTag("party-other-rooms"))
        }
    }
}

// ── 시트 ──────────────────────────────────────────────────────────

internal enum class RoomMenu { COURSE, ROSTER, SHOE, NOTIFY, CANCEL, LEAVE }

/** 방 메뉴(meet-11) — 진행자는 코스 바꾸기 · 방 취소, 모두 크루원 · 신발 · 알리기 · 나가기. 날짜 · 장소 · 정원 바꾸기는 서버에 아직 없다 */
@Composable
private fun CrewRoomMenuSheet(
    host: Boolean,
    hasCourse: Boolean,
    canNotify: Boolean,
    canShoe: Boolean,
    onDismiss: () -> Unit,
    onPick: (RoomMenu) -> Unit,
) {
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag("crew3-room-menu")) {
        if (host) MenuRow(Icons.Outlined.Route, stringResource(if (hasCourse) Res.string.crew3_menu_course else Res.string.crew3_menu_course_add), "crew3-menu-course") { onPick(RoomMenu.COURSE) }
        MenuRow(Icons.Outlined.Groups, stringResource(Res.string.crew3_menu_roster), "crew3-menu-roster") { onPick(RoomMenu.ROSTER) }
        if (canShoe) MenuRow(Icons.AutoMirrored.Outlined.DirectionsRun, stringResource(Res.string.crew3_menu_shoe), "crew3-menu-shoe") { onPick(RoomMenu.SHOE) }
        if (canNotify) MenuRow(Icons.Outlined.NotificationsActive, stringResource(Res.string.crew3_menu_notify), "crew3-menu-notify") { onPick(RoomMenu.NOTIFY) }
        if (host) MenuRow(Icons.Outlined.Close, stringResource(Res.string.crew3_cancel_room), "crew3-menu-cancel", danger = true) { onPick(RoomMenu.CANCEL) }
        else MenuRow(Icons.Outlined.Logout, stringResource(Res.string.crew3_leave), "crew3-menu-leave") { onPick(RoomMenu.LEAVE) }
        Spacer(Modifier.height(8.dp))
    }
}

@Composable
private fun MenuRow(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, tag: String, danger: Boolean = false, onClick: () -> Unit) {
    val ink = crewV3Ink()
    val red = Color(0xFFE5484D)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).clip(RoundedCornerShape(16.dp)).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(52.dp).clip(CircleShape).background(if (danger) red.copy(alpha = 0.12f) else ink.violetSoft), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = if (danger) red else ink.violetText, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.width(18.dp))
        Text(label, style = v3Text(18.sp, if (danger) red else ink.label, FontWeight.Bold))
    }
}

/** 들어온 사람 — 진행자는 내보내기(출발 전) */
@Composable
private fun CrewRosterSheetV3(party: PartyState, canKick: Boolean, onKick: (String) -> Unit, onDismiss: () -> Unit) {
    val ink = crewV3Ink()
    var kick by remember { mutableStateOf<PartyMember?>(null) }
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag("party-roster-sheet")) {
        Text(stringResource(Res.string.crew3_people_n, party.members.size), style = v3Text(21.sp, ink.label, FontWeight.ExtraBold), modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(10.dp))
        Column(Modifier.heightIn(max = 460.dp).verticalScroll(rememberScrollState())) {
            party.members.sortedWith(compareByDescending<PartyMember> { it.isHost }.thenByDescending { it.isMe }).forEach { m ->
                Row(Modifier.fillMaxWidth().heightIn(min = 62.dp).testTag("party-roster-${m.id}"), verticalAlignment = Alignment.CenterVertically) {
                    if (m.isMe) PupFace(42.dp, ring = CrewV3.Violet, ringWidth = 2.dp)
                    else PersonDot(m.id, 42.dp, border = if (m.ready) ReadyGreen else Color.White)
                    Spacer(Modifier.width(14.dp))
                    Text(if (m.isMe) stringResource(Res.string.crew3_me) else m.name, style = v3Text(17.sp, ink.label, FontWeight.Bold), maxLines = 1,
                        overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (m.isHost) {
                        Spacer(Modifier.width(8.dp))
                        Text(stringResource(Res.string.crew3_host), style = v3Text(12.sp, Color.White, FontWeight.Bold),
                            modifier = Modifier.clip(RoundedCornerShape(50)).background(CrewV3.Violet).padding(horizontal = 8.dp, vertical = 2.dp))
                    }
                    Spacer(Modifier.weight(1f))
                    if (m.goalKm != null) Text(stringResource(Res.string.crew3_km, m.goalKm.toString()), style = v3Number(18.sp, ink.sub))
                    if (m.ready) {
                        Spacer(Modifier.width(10.dp))
                        Text(stringResource(Res.string.crew3_ready), style = v3Text(13.sp, ReadyGreenText, FontWeight.Bold))
                    }
                    if (canKick && !m.isMe) {
                        Spacer(Modifier.width(4.dp))
                        Box(
                            Modifier.size(44.dp).clip(CircleShape).feedbackClickable { kick = m }
                                .semantics { contentDescription = m.name }.testTag("party-kick-${m.id}"),
                            contentAlignment = Alignment.Center,
                        ) { Icon(Icons.Outlined.Close, contentDescription = null, tint = ink.faint, modifier = Modifier.size(20.dp)) }
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        PrimaryButton(stringResource(Res.string.common_confirm), onDismiss, arrow = false, modifier = Modifier.fillMaxWidth().testTag("party-roster-close"))
    }
    kick?.let { who ->
        CrewConfirmSheetV3(
            title = stringResource(Res.string.crew3_kick_title, who.name), body = "", confirm = stringResource(Res.string.run_cr_kick), danger = true,
            onConfirm = { kick = null; onKick(who.id) }, onDismiss = { kick = null }, tag = "party-kick-sheet",
        )
    }
}

/** 확인 시트 — 제목 · 한 줄 · 주 버튼(빨강이면 경고) · 그만두기 */
@Composable
internal fun CrewConfirmSheetV3(
    title: String,
    body: String,
    confirm: String,
    danger: Boolean,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    tag: String,
) {
    val ink = crewV3Ink()
    RunSheet(onDismiss = onDismiss, showClose = false, modifier = Modifier.testTag(tag)) {
        Text(title, style = v3Text(21.sp, ink.label, FontWeight.ExtraBold), modifier = Modifier.fillMaxWidth())
        if (body.isNotBlank()) {
            Spacer(Modifier.height(8.dp))
            Text(body, style = v3Text(16.sp, ink.sub), modifier = Modifier.fillMaxWidth())
        }
        Spacer(Modifier.height(22.dp))
        if (danger) {
            Box(
                Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(RoundedCornerShape(50)).background(Color(0xFFE5484D))
                    .feedbackClickable(role = Role.Button, onClick = onConfirm).testTag("$tag-confirm"),
                contentAlignment = Alignment.Center,
            ) { Text(confirm, style = v3Text(17.sp, Color.White, FontWeight.Bold)) }
        } else {
            PrimaryButton(confirm, onConfirm, arrow = false, modifier = Modifier.fillMaxWidth().testTag("$tag-confirm"))
        }
        CrewV3TextButton(stringResource(Res.string.crew3_stay), onDismiss, muted = true, tag = "$tag-stay")
    }
}
