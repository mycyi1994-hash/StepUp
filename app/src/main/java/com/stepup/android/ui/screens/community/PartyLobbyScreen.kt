package com.stepup.android.ui.screens.community

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.android.R
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.GeoPoint
import com.stepup.android.service.WalkSessionService
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunCard
import com.stepup.android.ui.components.RunInitials
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.RunPage
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.RunSwitch
import com.stepup.android.ui.components.RunTextAction
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.walk.togetherLobbyLine
import com.stepup.android.ui.screens.walk.togetherLobbyText
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.walk.CrewNotifySheet
import com.stepup.android.ui.screens.walk.CrewReadyCheckSheet
import com.stepup.android.ui.screens.walk.CrewStartConfirmSheet
import com.stepup.android.ui.screens.walk.RunCountdownStage
import com.stepup.android.ui.screens.walk.initialsOf
import com.stepup.android.ui.components.joinShown

/**
 * 크루 러닝 대기실(러닝 전체 리메이크 2026-10-02 · 시안 CR04 · CR05 · CR06 · CR07 · CR08 · CR15 · CR17 · CR20).
 *
 * 크루 대기실과 번개러닝 대기실이 같은 화면을 쓴다. 준비 → 출발 → 같이 측정까지 흐름이 똑같고, 다른 것은 누가 모였는가뿐이다.
 *
 * 방은 서버에 있다. 같은 크루(번개 글)의 대기실을 연 사람들이 한 방에 모이고, 처음 연 사람이 진행자다(역할은 서버 값).
 * 진행자는 사람을 내보낼 수 있고, **준비를 마친 사람들끼리** 출발한다 — 준비 전 인원이 있으면 한 번 묻는다(CR07).
 * 출발 시각은 서버가 정하고 모두 같은 시각에 3-2-1(CR08). 이미 출발한 방에 늦게 온 사람은 서버가 새 방에 넣는다.
 * 준비하기 전에 권한이 없으면 위치 사용 · 위치 공유(기본 끔)를 따로 묻는다(CR17).
 * 준비는 정확한 위치 권한과 위치 기능이 있어야 된다(2026-10-16). 위치 신호는 기다리지 않는다 — 출발 뒤 러닝이 찾는다.
 *
 * @param crewId 크루 대기실이면 크루 id, 번개러닝 대기실이면 빈 문자열
 * @param flashPostId 번개러닝 대기실이면 그 글의 id
 */
@Composable
fun PartyLobbyScreen(
    crewId: String = "",
    flashPostId: Long? = null,
    /** 목록에서 고른(또는 방금 연) 크루 대기실 번호(0072). 없으면 예전처럼 크루의 열린 방 하나에(번개러닝 · 옛 길) */
    partyId: Long? = null,
    onBack: () -> Unit,
    onRunStarted: () -> Unit,
    /** 크루에게 알리기를 보낸 뒤 "크루 채팅 보기"(CR20) — 그 크루의 채팅방 */
    onOpenChat: (String) -> Unit = {},
    /** 고른 방이 닫혔다 · 내보내졌다 · 찼다 · 출발했다 — 같은 크루의 열린 대기실 목록으로 */
    onOtherRooms: (String) -> Unit = {},
    /** 크루 방의 출발을 놓쳤다(meet-16) — "혼자 달리기"(자유 러닝). null 이면 그 버튼을 두지 않는다 */
    onSoloRun: (() -> Unit)? = null,
    /** 놓친 출발 · 취소된 방의 "크루 홈으로" — 그 크루의 홈. null 이면 같은 크루의 대기실 목록 */
    onCrewHome: ((String) -> Unit)? = null,
    viewModel: PartyLobbyViewModel = viewModel(factory = PartyLobbyViewModel.Factory),
    community: CommunityViewModel = viewModel(factory = CommunityViewModel.Factory),
) {
    val context = LocalContext.current
    val party by viewModel.party.collectAsStateWithLifecycle()
    val resultPoints by viewModel.resultServerPoints.collectAsStateWithLifecycle()

    // 번개러닝이면 글에서 제목을 가져온다.
    val posts by community.allPosts.collectAsStateWithLifecycle()
    val flashPost = flashPostId?.let { id -> posts.firstOrNull { it.id == id } }
    val title = party.crewName.ifBlank { flashPost?.title.orEmpty() }
    // 크루 대기실만 크루 달리기 v2 모습 — 번개러닝 대기실은 예전 모습 그대로
    val crewRoom = flashPostId == null && crewId.isNotEmpty()

    val needPrecise = stringResource(R.string.run_gps_need_precise)
    // 출발 시각에 러닝을 켜는 일 · 출발 연출 · 준비 중 화면 켜 두기는 앱 화면(PartyRunStartHost)이 맡는다 —
    // 준비를 마친 사람이 크루 채팅에 가 있거나 화면이 꺼졌다 켜져도 함께 출발하게(2026-11-03)
    // 권한이 모두 있으면 바로 준비 — 위치 신호는 기다리지 않는다. 휴대폰 위치 기능이 꺼져 있으면 켜는 곳으로 보낸다
    val locationOff = stringResource(R.string.run_loc_off_body)
    val markReady: () -> Unit = {
        if (com.stepup.android.ui.screens.walk.locationServicesOn(context)) {
            viewModel.setReady(true)
        } else {
            android.widget.Toast.makeText(context, locationOff, android.widget.Toast.LENGTH_LONG).show()
            com.stepup.android.core.ExternalIntents.openLocationSettings(context)
        }
    }
    // 준비 · 출발을 막는 까닭(2026-11-18 점검) — 과속으로 멈춘 뒤 10분(혼자 러닝과 같은 안내) · 끝나지 않은 러닝이 남아 있다.
    // 그대로 출발하면 서버에는 오늘 크루 러닝을 한 사람으로 적히는데 이 폰의 러닝은 켜지지 않는다(러닝 서비스가 시작을 거절한다)
    val runBanUntil by com.stepup.android.core.ServiceLocator.userPrefs.runBanUntil.collectAsStateWithLifecycle(0L)
    val unfinishedRun = stringResource(R.string.tlf_ready_unfinished_run)
    val startBlock: () -> String? = {
        val banLeft = com.stepup.android.domain.RunOverspeed.banLeftMinutes(runBanUntil, System.currentTimeMillis())
        when {
            banLeft > 0 -> context.resources.getQuantityString(R.plurals.run_overspeed_ban, banLeft, banLeft)
            WalkSessionService.recovery.value != null -> unfinishedRun
            else -> null
        }
    }
    // 알림 권한은 준비할 때 한 번 묻는다(출발 순간에 묻지 않는다 — 권한 창에 답할 때까지 러닝이 늦게 켜졌다). 거절해도 준비한다
    var askedNotify by rememberSaveable { mutableStateOf(false) }
    val notifyLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { markReady() }
    // CR17 — 준비 전 확인에서 "위치 사용 허용": OS 창의 결과를 다시 읽어 걸음 권한 · 정확한 위치가 있으면 준비한다
    var readyCheck by rememberSaveable { mutableStateOf(false) }
    val readyLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        readyCheck = false
        askedNotify = true
        when {
            !StepPermissions.hasActivityRecognition(context) -> Unit
            StepPermissions.hasPreciseLocation(context) -> markReady()
            // 대략적인 위치만 허용했거나 거절했다 — 설정에서 정확한 위치를 켜야 준비할 수 있다
            else -> android.widget.Toast.makeText(context, needPrecise, android.widget.Toast.LENGTH_LONG).show()
        }
    }
    /** 준비에 필요한 권한 — 걸음 · 알림 · 위치. 대략적인 위치만 있으면 정확한 위치를 다시 묻는다(Android 12+ 는 바꾸기 창) */
    fun readyPermissions(): Array<String> = partyRunPermissions(context)
    var confirmStart by rememberSaveable { mutableStateOf(false) }
    var notify by rememberSaveable { mutableStateOf(false) }
    // 번개러닝 대기실의 내보내기 — 한 번 묻는다(크루 대기실은 대기실 안 시트가 묻는다). 내보낸 사람은 이 번개의 대기실에 다시 못 들어온다
    var kickTarget by rememberSaveable { mutableStateOf<String?>(null) }
    // 번개러닝 대기실의 "나가기"(2026-12-09 사용자 "번개러닝 나가기 되어야 함") — 묻고, 방에서 나오며 번개 참여도 취소한다
    var exitAsk by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(crewId, flashPostId, partyId) {
        // 이미 달리는 중이면 새 대기실을 열지 않고 지금 러닝으로 간다 — 다른 방을 열면 달리던 방에서 말없이
        // 나오고, 그 방 진행자가 출발하면 러닝이 하나 더 켜졌다
        if (WalkSessionService.state.value.isActive) {
            onRunStarted()
            return@LaunchedEffect
        }
        when {
            flashPostId != null -> viewModel.openFlashLobby(flashPostId, flashPost?.title.orEmpty())
            // 고른 방 — 같은 크루의 다른 방에 저절로 들어가지 않는다(0072)
            crewId.isNotEmpty() && partyId != null -> viewModel.openRoom(crewId, partyId)
            crewId.isNotEmpty() -> viewModel.openLobby(crewId)
        }
    }
    val leave = {
        viewModel.leaveLobby()
        onBack()
    }
    val otherRooms = {
        val crew = party.crewId?.takeIf { it.isNotBlank() } ?: crewId
        viewModel.leaveLobby()
        onOtherRooms(crew)
    }
    // 진행자의 코스 바꾸기(07) — 서버가 받지 않으면 지금 코스 그대로 두고 알린다
    var courseFailed by remember { mutableStateOf(false) }
    val courseScope = androidx.compose.runtime.rememberCoroutineScope()
    // 시스템 뒤로 가기도 화살표와 같이 방에서 나간다. 그냥 화면만 닫으면 앱 전체 수명의 폴링이 계속 돌아,
    // 서버에는 떠난 사람이 방에 남는다(진행자면 아무도 출발 못 한다).
    BackHandler { leave() }

    val canNotify = flashPostId == null && !party.crewId.isNullOrBlank()
    // 크루 대기실이면 크루 러닝 3판(0070) — 오늘 했는지 · 방의 크루 체력 미리보기 · 고른 신발
    val runCrew = if (flashPostId == null) party.crewId?.takeIf { it.isNotBlank() } ?: crewId.takeIf { it.isNotEmpty() } else null
    val crewRunRepo = com.stepup.android.core.ServiceLocator.crewRun
    val todayFlow = remember(runCrew) { runCrew?.let { crewRunRepo.today(it) } ?: kotlinx.coroutines.flow.flowOf(null) }
    val crewToday by todayFlow.collectAsStateWithLifecycle(initialValue = runCrew?.let { crewRunRepo.todayNow(it) })
    // 준비가 "오늘 이미 했어요"로 거절됐으면 오늘 값을 다시 읽는다 — 들어올 때 읽지 못했거나 옛 값이었다(준비 버튼이 그 값으로 막힌다)
    LaunchedEffect(runCrew, party.problem == PartyProblem.DONE_TODAY) { runCrew?.let { crewRunRepo.loadToday(it) } }
    val roomId = party.partyId.takeIf { runCrew != null }
    val roomFlow = remember(roomId) { roomId?.let { crewRunRepo.room(it) } ?: kotlinx.coroutines.flow.flowOf(null) }
    val crewRunRoom by roomFlow.collectAsStateWithLifecycle(initialValue = roomId?.let { crewRunRepo.roomNow(it) })
    // 사람이 오가거나 준비 · 출발이 바뀌면 다시 센다(인원 · 크루 체력 미리보기)
    val roster = party.members.map { it.id to it.ready }
    LaunchedEffect(roomId, roster, party.phase) { roomId?.let { crewRunRepo.loadRoom(it) } }
    val shoes by com.stepup.android.core.ServiceLocator.sneakerRepository.inventory
        .collectAsStateWithLifecycle(initialValue = emptyList())
    var shoeFailed by remember { mutableStateOf(false) }
    val shoeScope = androidx.compose.runtime.rememberCoroutineScope()
    // 번개러닝 대기실은 전국 지도에 내 자리를 그린다 — 대기실에서도 지금 자리를 받는다
    val here = rememberCurrentLocation(
        enabled = (party.phase == PartyPhase.COUNTDOWN || (flashPostId != null && party.phase == PartyPhase.LOBBY)) &&
            StepPermissions.hasLocation(context),
    )
    var sharing by rememberSaveable { mutableStateOf(false) }
    if (sharing && flashPost != null) FlashInviteShareSheet(flashPost, onDismiss = { sharing = false })
    val monogram = party.crewId?.let { com.stepup.android.core.ServiceLocator.crewRepository.crewOf(it)?.monogram }.orEmpty()
    PartyLobbyContent(
        party = party, title = title, resultPoints = resultPoints, canNotify = canNotify, here = here, monogram = monogram,
        onBack = leave,
        onReady = {
            val block = startBlock()
            when {
                block != null -> android.widget.Toast.makeText(context, block, android.widget.Toast.LENGTH_LONG).show()
                // 걸음 · 정확한 위치 권한이 없으면 먼저 묻는다(CR17) — 둘 다 있으면 바로 준비
                !(StepPermissions.hasActivityRecognition(context) && StepPermissions.hasPreciseLocation(context)) -> readyCheck = true
                // 알림 권한이 없으면 한 번 묻고(거절해도) 준비한다 — 출발했을 때 앱이 뒤에 있으면 알림으로 알린다
                !StepPermissions.hasNotificationPermission(context) && !askedNotify -> {
                    askedNotify = true
                    notifyLauncher.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                }
                else -> markReady()
            }
        },
        onCancelReady = { viewModel.setReady(false) },
        // 크루 대기실은 대기실 안 시트(33 · 34)가 묻고, 번개러닝 대기실은 예전처럼 준비 전 인원이 있을 때만 묻는다
        onStart = {
            val block = startBlock()
            when {
                block != null -> android.widget.Toast.makeText(context, block, android.widget.Toast.LENGTH_LONG).show()
                crewRoom || party.allReady -> viewModel.startParty()
                else -> confirmStart = true
            }
        },
        onShare = viewModel::setShare,
        onKick = { id -> if (crewRoom) viewModel.kick(id) else kickTarget = id },
        onNotify = { notify = true },
        onRetry = viewModel::retry,
        onLeave = leave,
        onDismissResult = {
            viewModel.dismissResult()
            onBack()
        },
        // 서버에 닿지 못한 동안 — 걸려 있던 물음 · 방 열기를 기다리지 않고 지금 다시 묻는다
        onReconnect = { com.stepup.android.core.ServiceLocator.crewRepository.wakeParty() },
        crewToday = crewToday?.takeIf { it.isToday() },
        room = crewRunRoom,
        shoes = shoes,
        onPickShoe = { id ->
            val pid = roomId
            if (pid != null) shoeScope.launch { shoeFailed = !crewRunRepo.pickShoe(pid, id) }
        },
        shoeFailed = shoeFailed,
        onOtherRooms = otherRooms,
        onChangeCourse = { course ->
            courseFailed = false
            courseScope.launch {
                courseFailed = viewModel.setCourse(course) !is com.stepup.android.data.remote.ServerResult.Ok
            }
        },
        courseFailed = courseFailed,
        onAcknowledgeCourse = viewModel::acknowledgeCourse,
        overlay = readyCheck || notify || (confirmStart && !crewRoom),
        // 함께 달린 사람의 문턱(서버 0120) — 번개는 글의 거리가 목표(글을 못 읽었으면 한 줄을 두지 않는다)
        together = com.stepup.android.ui.screens.items.rememberShoeRules().together.let { if (crewRoom) it else it.forFlash() },
        flashGoalKm = flashPost?.distanceKm,
        flashHost = flashPost?.author.orEmpty(),
        flashPlanAt = flashPost?.meetAt ?: 0L,
        onGoal = viewModel::setGoal,
        onShareRoom = flashPost?.let { { sharing = true } },
        // 준비 마감으로 빠진 뒤 "다른 번개러닝 보기" — 대기실에서 나와 함께 뛰기 번개러닝 목록으로
        onOtherFlashes = leave,
        onFlashExit = if (flashPostId != null) ({ exitAsk = true }) else null,
        onSoloRun = onSoloRun,
        onCrewHome = onCrewHome?.let { home -> party.crewId?.takeIf { it.isNotBlank() }?.let { id -> { home(id) } } },
    )
    if (readyCheck && party.phase == PartyPhase.LOBBY) {
        CrewReadyCheckSheet(
            locationAllowed = StepPermissions.hasPreciseLocation(context), share = party.myShare, onShare = viewModel::setShare,
            onAllow = {
                val missing = readyPermissions()
                if (missing.isEmpty()) {
                    readyCheck = false
                    markReady()
                } else {
                    readyLauncher.launch(missing)
                }
            },
            onLater = { readyCheck = false },
            v2 = crewRoom,
        )
    }
    if (confirmStart && party.phase == PartyPhase.LOBBY && party.canStart) {
        // 열려 있는 동안 방 상태가 바뀌면 숫자도 바뀐다. 그새 모두 준비했으면 묻지 않고 출발 버튼 그대로
        CrewStartConfirmSheet(
            ready = party.readyCount, notReady = party.partySize - party.readyCount,
            onGo = {
                confirmStart = false
                viewModel.startParty()
            },
            onWait = { confirmStart = false },
            v2 = crewRoom,
        )
    }
    if (exitAsk && flashPostId != null && party.phase != PartyPhase.COUNTDOWN && party.phase != PartyPhase.RUNNING) {
        val mine = flashPost?.mine == true
        FlashExitSheet(
            mine = mine,
            onExit = {
                exitAsk = false
                // 참여를 뺀다 — 화면이 닫혀도 끝까지(저장소 범위). 내가 연 번개는 글이 남는다(번개 취소는 글의 ⋯)
                if (!mine && flashPost?.joined != false) com.stepup.android.core.ServiceLocator.communityRepository.leaveFlashLater(flashPostId)
                leave()
            },
            onCancel = { exitAsk = false },
        )
    }
    // 번개러닝 대기실의 내보내기 확인 — 그사이 그 사람이 나갔거나 진행자가 바뀌었으면 닫는다
    val kickWho = kickTarget?.let { id -> party.members.firstOrNull { it.id == id } }
        ?.takeIf { party.isHost && party.phase == PartyPhase.LOBBY }
    LaunchedEffect(kickTarget, kickWho == null) { if (kickTarget != null && kickWho == null) kickTarget = null }
    if (kickWho != null) {
        FlashKickSheet(
            kickWho.name,
            onKick = {
                kickTarget = null
                viewModel.kick(kickWho.id)
            },
            onCancel = { kickTarget = null },
        )
    }
    val notifyCrew = party.crewId
    if (notify && canNotify && notifyCrew != null) {
        CrewNotifySheet(
            crewId = notifyCrew, crewName = title, waiting = party.partySize, onDismiss = { notify = false },
            // 채팅에 가 있어도 출발은 놓치지 않는다 — 출발 시각에 러닝을 켜는 일은 앱 화면(PartyRunStartHost)이 맡는다(2026-11-03)
            onOpenChat = { onOpenChat(notifyCrew) },
        )
    }
}

/**
 * 대기실의 모습 — 상태 없이 그린다(시안 검사도 이것을 그대로 그린다).
 * 머리(뒤로 · "크루 러닝 대기실" · 로고) · 크루 이름 · 참여 | 준비 완료 · 크루원 줄 · 내 위치 공유 · 아래 버튼.
 */
@Composable
fun PartyLobbyContent(
    party: PartyState,
    title: String,
    resultPoints: Double?,
    canNotify: Boolean,
    here: GeoPoint?,
    onBack: () -> Unit,
    onReady: () -> Unit,
    onCancelReady: () -> Unit,
    onStart: () -> Unit,
    onShare: (Boolean) -> Unit,
    onKick: (String) -> Unit,
    onNotify: () -> Unit,
    onRetry: () -> Unit,
    onLeave: () -> Unit,
    onDismissResult: () -> Unit,
    /** 크루가 정한 이니셜(번개러닝이면 비어 있다) */
    monogram: String = "",
    /** 서버에 닿지 못한 동안 "다시 연결" — 걸려 있던 물음을 기다리지 않고 지금 다시 묻는다 */
    onReconnect: () -> Unit = {},
    /** 크루 대기실의 크루 러닝 3판(0070) — 번개러닝 대기실은 쓰지 않는다 */
    crewToday: com.stepup.android.domain.CrewRunToday? = null,
    room: com.stepup.android.domain.CrewRunRoom? = null,
    shoes: List<com.stepup.android.domain.Sneaker> = emptyList(),
    onPickShoe: (Long?) -> Unit = {},
    shoeFailed: Boolean = false,
    onOtherRooms: () -> Unit = {},
    onChangeCourse: (com.stepup.android.domain.RoomCourse?) -> Unit = {},
    courseFailed: Boolean = false,
    onAcknowledgeCourse: () -> Unit = {},
    overlay: Boolean = false,
    /** 함께 달린 사람의 문턱(서버 0120 `together`) — 크루 · 번개 대기실의 한 줄. null 이면 예전 글 */
    together: com.stepup.android.domain.TogetherRule? = null,
    /** 번개러닝 글의 거리(km) — 함께 달린 사람의 목표. 글을 아직 못 읽었으면 null(한 줄을 두지 않는다), 거리가 없는 글이면 0 */
    flashGoalKm: Double? = null,
    /** 번개러닝을 연 사람 — 방 이름 "○○님의 방"(2026-12-01) */
    flashHost: String = "",
    /** 번개러닝 글의 출발 시각 — 방에 정한 시각이 아직 없을 때 */
    flashPlanAt: Long = 0L,
    /** 대기실에서 내가 달릴 거리를 고른다(3 · 5 · 7 · 10km) */
    onGoal: (Int) -> Unit = {},
    /** 번개러닝 공유 — 글을 아직 못 읽었으면 null(버튼을 두지 않는다) */
    onShareRoom: (() -> Unit)? = null,
    /** 준비 마감으로 빠진 뒤 "다른 번개러닝 보기" */
    onOtherFlashes: () -> Unit = onLeave,
    onFlashExit: (() -> Unit)? = null,
    /** 크루 방의 놓친 출발(meet-16) — "혼자 달리기". null 이면 그 버튼을 두지 않는다 */
    onSoloRun: (() -> Unit)? = null,
    /** 놓친 출발 · 취소된 방의 "크루 홈으로" — null 이면 같은 크루의 대기실 목록 */
    onCrewHome: (() -> Unit)? = null,
) {
    val t = runTone()
    // 크루 대기실 · 동시 출발은 크루 달리기 v2 모습(2026-10-16). 번개러닝 대기실은 아래 예전 모습 그대로
    if (party.flashPostId == null && !party.crewId.isNullOrBlank()) {
        com.stepup.android.ui.screens.walk.CrewLobbyContent(
            party = party, title = title, resultPoints = resultPoints, canNotify = canNotify,
            onBack = onBack, onReady = onReady, onCancelReady = onCancelReady, onStart = onStart, onShare = onShare,
            onKick = onKick, onNotify = onNotify, onRetry = onRetry, onLeave = onLeave, onDismissResult = onDismissResult,
            onReconnect = onReconnect, crewToday = crewToday, room = room, shoes = shoes, onPickShoe = onPickShoe,
            shoeFailed = shoeFailed, onOtherRooms = onOtherRooms, onChangeCourse = onChangeCourse, courseFailed = courseFailed,
            onAcknowledgeCourse = onAcknowledgeCourse, overlay = overlay, together = together,
            onSoloRun = onSoloRun, onCrewHome = onCrewHome,
        )
        return
    }
    // CR08 — 서버가 정한 시각에 모두 같이. 한 사람이 끊을 수 없다(나가기는 뒤로)
    if (party.phase == PartyPhase.COUNTDOWN) {
        RunCountdownStage(
            title = stringResource(R.string.run_crew_title), subtitle = title.ifBlank { null },
            kicker = stringResource(R.string.run_cr_go_soon), digit = party.countdown.coerceAtLeast(1),
            caption = stringResource(R.string.run_cr_go_soon), here = here, onCancel = null,
            modifier = Modifier.testTag("party-countdown"),
            headline = {
                // "함께 출발 27명" — 숫자만 시안 색으로 크게
                val line = stringResource(R.string.run_cr_go_together, party.readyCount)
                val count = party.readyCount.toString()
                val at = line.indexOf(count)
                Text(
                    androidx.compose.ui.text.buildAnnotatedString {
                        append(line)
                        if (at >= 0) {
                            addStyle(
                                androidx.compose.ui.text.SpanStyle(
                                    color = t.cyan, fontSize = 34.sp, fontStyle = androidx.compose.ui.text.font.FontStyle.Italic,
                                    fontWeight = FontWeight.ExtraBold,
                                ),
                                at, at + count.length,
                            )
                        }
                    },
                    style = runTextStyle(24.sp, t.text, FontWeight.ExtraBold), modifier = Modifier.testTag("party-countdown-together"),
                )
            },
        )
        return
    }
    // 번개러닝 대기실(2026-12-01 flash-02) — 전국 지도 · 남은 시간 · 스댕이 트랙과 거리 배번 · 준비 완료. 결과 · 달리는 중은 아래 예전 모습
    if (party.phase == PartyPhase.LOBBY || party.phase == PartyPhase.IDLE) {
        FlashLobbyV3(
            party = party,
            hostName = flashHost.ifBlank { party.host?.name.orEmpty() },
            planFallback = flashPlanAt,
            here = here,
            onBack = onBack,
            onShare = onShareRoom,
            onReady = onReady,
            onCancelReady = onCancelReady,
            onStart = onStart,
            onGoal = onGoal,
            onRetry = onRetry,
            onReconnect = onReconnect,
            onLeave = onLeave,
            onOtherFlashes = onOtherFlashes,
            onExit = onFlashExit,
        )
        return
    }
    val alone = party.partySize <= 1
    val lobby = party.phase == PartyPhase.LOBBY || party.phase == PartyPhase.IDLE
    RunPage(
        onBack = onBack, modifier = Modifier.testTag("party-lobby"), crumb = stringResource(R.string.run_cr_room_title),
        bottom = {
            when {
                party.phase == PartyPhase.FINISHED ->
                    RunButton(stringResource(R.string.common_ok), onDismissResult, Modifier.testTag("party-result-ok"))
                // 누른 것이 막힌 것뿐(FAILED)이거나 새 대기실 안내면 방에 그대로 있으니 버튼도 그대로 — 다시 누르면 문제가 풀린다
                !lobby || !party.inRoom || party.problem == PartyProblem.NETWORK -> Unit
                !party.myReady -> {
                    RunButton(stringResource(R.string.run_cr_get_ready), onReady, Modifier.testTag("party-ready"))
                    if (alone && canNotify) {
                        RunButton(stringResource(R.string.run_cr_notify), onNotify, Modifier.testTag("party-notify"),
                            kind = RunButtonKind.Secondary)
                    }
                }
                party.isHost -> {
                    RunButton(
                        if (alone) stringResource(R.string.run_cr_start_alone) else stringResource(R.string.run_cr_start_n, party.readyCount),
                        onStart, Modifier.testTag("party-start"),
                    )
                    if (alone && canNotify) {
                        RunButton(stringResource(R.string.run_cr_notify), onNotify, Modifier.testTag("party-notify"),
                            kind = RunButtonKind.Secondary)
                    } else {
                        RunButton(stringResource(R.string.run_cr_cancel_ready), onCancelReady, Modifier.testTag("party-cancel-ready"),
                            kind = RunButtonKind.Secondary)
                    }
                }
                // 크루원 준비 완료(CR05) — 출발은 진행자가 · 서버가
                else -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    RunButton(stringResource(R.string.run_cr_waiting_start), {}, Modifier.weight(1.5f).testTag("party-waiting"),
                        enabled = false)
                    RunButton(stringResource(R.string.run_cr_cancel_ready), onCancelReady, Modifier.weight(1f).testTag("party-cancel-ready"),
                        kind = RunButtonKind.Secondary)
                }
            }
        },
    ) {
        FlashTitleRow(title, monogram.ifBlank { initialsOf(title) })
        // 달리는 방식 · 모임 시각 · 만나는 곳(원격이면 각자의 위치) — 번개 글에서 받은 값(0076)
        if (party.partyId != null) {
            val plan = buildList {
                add(stringResource(if (party.roomMode == com.stepup.android.domain.RoomMode.REMOTE) R.string.d26_mode_remote else R.string.d26_mode_together))
                if (party.planAtLocal > 0) add(com.stepup.android.ui.screens.home.whenText(party.planAtLocal))
                when {
                    party.roomMode == com.stepup.android.domain.RoomMode.REMOTE -> add(stringResource(R.string.d26_room_remote_line))
                    party.meetPlace != null -> add(stringResource(R.string.d26_room_meet, party.meetPlace))
                }
            }
            Text(
                plan.joinShown(), style = runTextStyle(13.sp, t.label, FontWeight.SemiBold),
                modifier = Modifier.padding(top = 8.dp).testTag("party-lobby-plan"),
            )
        }
        Spacer(Modifier.height(14.dp))
        // 방에 못 들어갔거나 멈췄으면 왜인지부터
        party.problem?.let { problem ->
            ProblemNotice(problem, onRetry, onReconnect, onLeave)
            Spacer(Modifier.height(12.dp))
        }
        when (party.phase) {
            PartyPhase.FINISHED -> ResultCard(resultPoints)
            PartyPhase.RUNNING -> RunNotice(
                stringResource(R.string.crew_running_together, party.partySize), icon = Icons.AutoMirrored.Filled.DirectionsRun,
                tag = "party-running",
            )
            // 방을 더 묻지 않게 된 뒤(내보냄 · 닫힘 · 나를 빼고 출발 등)에는 굳은 명단을 두지 않는다 — 위 안내만
            else -> if (party.inRoom) {
                Counts(party)
                Spacer(Modifier.height(8.dp))
                // 러너 레벨 배지(서버 0121) — 방 사람들을 한 번에 묻고(바뀔 때만), 받기 전에도 명단은 그대로
                val runnerBadges = com.stepup.android.ui.screens.profile.rememberRunnerBadges(party.members.map { it.id })
                RunCard(padding = PaddingValues(horizontal = 14.dp, vertical = 4.dp), tag = "party-members") {
                    party.members.forEachIndexed { index, member ->
                        if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(t.divider))
                        MemberRow(
                            member, canKick = lobby && party.isHost && !member.isMe, onKick = { onKick(member.id) },
                            mark = com.stepup.android.ui.screens.profile.runnerNameMark(runnerBadges[member.id]),
                        )
                    }
                    if (alone) {
                        Box(Modifier.fillMaxWidth().height(1.dp).background(t.divider))
                        Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Filled.Groups, contentDescription = null, tint = t.muted, modifier = Modifier.size(26.dp))
                            Spacer(Modifier.width(12.dp))
                            Text(stringResource(R.string.run_cr_alone_body), style = runTextStyle(13.sp, t.label, FontWeight.Medium),
                                modifier = Modifier.testTag("party-alone"))
                        }
                    }
                }
                Spacer(Modifier.height(10.dp))
                ShareRow(party.myShare, onShare)
                if (canNotify && !alone && lobby) {
                    RunTextAction(stringResource(R.string.run_cr_notify), onNotify, Modifier.fillMaxWidth().testTag("party-notify-link"),
                        chevron = true)
                }
                // 인원 보너스는 함께 출발한 사람 모두(0076 — 거리 · 원격 상관없이). 이미 출발한 번개의 새 대기실이면 약속하지 않는다 —
                // 인원 보너스는 번개 글 하나에 한 번이다(서버 0117)
                // 함께 달린 사람만 세는 규칙(0120)이면 "함께 출발한 모두"가 아니다 — 글의 거리 절반 · 분(거리가 없는 글은 분만)
                val togetherLine = togetherLobbyText(togetherLobbyLine(together, flashGoalKm, course = false))
                Text(
                    when {
                        party.reopened -> stringResource(R.string.tlf_flash_bonus_once)
                        togetherLine != null -> togetherLine
                        else -> stringResource(R.string.tg_party_rule)
                    },
                    style = runTextStyle(12.sp, t.muted), modifier = Modifier.padding(top = 6.dp).testTag("party-lobby-together"),
                )
            }
        }
    }
}

/** 참여 N명 | ✓ 준비 완료 M명 */
@Composable
private fun Counts(party: PartyState) {
    val t = runTone()
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).testTag("party-counts"), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Filled.Groups, contentDescription = null, tint = t.label, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(8.dp))
        Text(stringResource(R.string.run_cr_joined, party.partySize), style = runTextStyle(16.sp, t.text, FontWeight.Bold),
            modifier = Modifier.weight(1f))
        Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = t.cobaltText, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(6.dp))
        Text(stringResource(R.string.run_cr_ready_count, party.readyCount), style = runTextStyle(16.sp, t.text, FontWeight.Bold))
    }
}

/** 크루원 한 줄 — 이니셜 · 이름(· 나) · 진행자 · 준비 상태. 진행자는 대기실에서 내보낼 수 있다 */
@Composable
private fun MemberRow(member: PartyMember, canKick: Boolean, onKick: () -> Unit, mark: String? = null) {
    val t = runTone()
    val name = when {
        member.isMe && member.name.isNotBlank() -> stringResource(R.string.run_cr_me, member.name)
        member.isMe -> stringResource(R.string.run_cr_me_only)
        else -> member.name
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).semantics(mergeDescendants = true) {}.testTag("party-member-${member.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RunInitials(initialsOf(member.name.ifBlank { name }), size = 38.dp, filled = member.isMe)
        Spacer(Modifier.width(12.dp))
        Text(name, style = runTextStyle(16.sp, t.text, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false))
        // 러너 레벨 배지 — 색 면 없이 흐린 작은 글자
        if (mark != null) {
            Spacer(Modifier.width(8.dp))
            Text(mark, style = runTextStyle(12.sp, t.label, FontWeight.SemiBold), maxLines = 1,
                modifier = Modifier.testTag("party-member-runner-mark"))
        }
        if (member.isHost) {
            Spacer(Modifier.width(8.dp))
            Text(
                stringResource(R.string.run_cr_host), style = runTextStyle(12.sp, t.cobaltText, FontWeight.Bold),
                modifier = Modifier.clip(RoundedCornerShape(50)).background(t.chipFace).padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
        Spacer(Modifier.weight(1f))
        Icon(
            if (member.ready) Icons.Filled.CheckCircle else Icons.Outlined.Circle, contentDescription = null,
            tint = if (member.ready) t.cobaltText else t.label, modifier = Modifier.size(20.dp),
        )
        Spacer(Modifier.width(6.dp))
        Text(
            stringResource(if (member.ready) R.string.run_cr_ready else R.string.run_cr_not_ready),
            style = runTextStyle(14.sp, if (member.ready) t.cobaltText else t.label, FontWeight.SemiBold),
        )
        if (canKick) {
            val label = stringResource(R.string.run_cr_kick)
            Box(
                Modifier.size(48.dp).clip(CircleShape).feedbackClickable(onClick = onKick)
                    .semantics { contentDescription = label }.testTag("party-kick-${member.id}"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.Close, contentDescription = null, tint = t.muted, modifier = Modifier.size(18.dp))
            }
        }
    }
}

/** 내 위치 공유 — 기본 끔. 대기실 · 달리는 중에 바꿀 수 있다(다음 방에서도 이 값으로 시작) */
@Composable
private fun ShareRow(share: Boolean, onShare: (Boolean) -> Unit) {
    val t = runTone()
    RunCard(padding = PaddingValues(horizontal = 14.dp, vertical = 10.dp), tag = "party-share-location") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(if (share) R.string.run_cr_share_on else R.string.run_cr_share_off),
                    style = runTextStyle(15.sp, t.text, FontWeight.Bold))
                Text(stringResource(if (share) R.string.run_my_share_on else R.string.run_my_share_off), style = runTextStyle(12.sp, t.label))
            }
            RunSwitch(share, onShare, Modifier.testTag("party-share-toggle"))
        }
    }
}

/**
 * 멈춘 까닭 — 서버에 닿지 못한 것은 저절로 다시 묻는다(기다리지 않으려면 다시 연결). 나머지는 사람이 정한다.
 * 나를 빼고 출발한 번개는 "새 대기실 열기"를 눌러야만 새 방이 열린다(다시 시도가 말없이 새 방에 넣지 않는다 — 2026-11-18 점검).
 */
@Composable
internal fun ProblemNotice(
    problem: PartyProblem,
    onRetry: () -> Unit,
    onReconnect: () -> Unit,
    onLeave: () -> Unit,
    /** 나를 빼고 출발했을 때 "새 대기실 열기"를 둘까 — 바로 연 번개(저절로 출발)는 출발한 뒤 새 대기실을 열지 않는다(서버 0132) */
    reopen: Boolean = true,
) {
    val message = stringResource(
        when (problem) {
            PartyProblem.SIGN_IN -> R.string.party_problem_sign_in
            // 고른 방이 찬 것(0072)은 크루 대기실에서만 — 번개러닝 대기실은 빠진 것과 같다
            PartyProblem.REMOVED, PartyProblem.FULL -> R.string.party_problem_removed
            // 이미 출발한 번개(0132 — 바로 연 번개는 출발한 뒤 새 대기실을 열지 않는다)
            PartyProblem.STARTED -> R.string.crew5_started_title
            PartyProblem.NETWORK -> R.string.party_problem_network
            PartyProblem.CLOSED -> R.string.party_problem_closed
            PartyProblem.FAILED -> R.string.party_problem_failed
            PartyProblem.NEED_TWO -> R.string.fxc_need_two
            PartyProblem.MISSED_START -> R.string.party_problem_missed_start
            PartyProblem.LEFT_BEHIND -> R.string.tlf_flash_left_behind
            PartyProblem.NOT_MEMBER -> R.string.tlf_flash_not_member
            PartyProblem.START_BLOCKED -> R.string.tlf_flash_start_blocked
            PartyProblem.DONE_TODAY -> R.string.tlf_done_today
            PartyProblem.COURSE_CHANGED -> R.string.tlf_course_changed
            PartyProblem.FLASH_CLOSED -> R.string.tlf_flash_lobby_closed
            PartyProblem.QUEST_BUSY -> R.string.uq_busy_together
        },
    )
    // 방이 닫혔거나 빠졌으면 다시 열기, 연결이 끊긴 동안이면 지금 다시 묻기(나가기만 있으면 기다리거나 떠나야 했다)
    val action = when (problem) {
        PartyProblem.CLOSED, PartyProblem.REMOVED -> stringResource(R.string.crew_retry)
        PartyProblem.NETWORK -> stringResource(R.string.run_crew_reconnect)
        PartyProblem.LEFT_BEHIND -> stringResource(R.string.tlf_open_new_lobby).takeIf { reopen }
        else -> null
    }
    val onAction = when (problem) {
        PartyProblem.CLOSED, PartyProblem.REMOVED -> onRetry
        PartyProblem.LEFT_BEHIND -> onRetry.takeIf { reopen }
        PartyProblem.NETWORK -> onReconnect
        else -> null
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        RunNotice(
            message,
            kind = if (problem == PartyProblem.NETWORK || problem == PartyProblem.MISSED_START || problem == PartyProblem.LEFT_BEHIND) {
                RunNoticeKind.Warn
            } else {
                RunNoticeKind.Error
            },
            tag = "party-problem",
            action = action,
            onAction = onAction,
        )
        // 누른 것이 막힌 것뿐이거나 새 대기실 안내면 방에는 그대로 있다
        if (!problem.keepsRoom && problem != PartyProblem.MISSED_START) {
            RunButton(stringResource(R.string.run_cr_leave), onLeave, Modifier.testTag("party-leave"), kind = RunButtonKind.Secondary)
        }
    }
}

/** 번개러닝 대기실의 내보내기 확인 — 내보낸 사람은 이 번개의 대기실에 다시 들어오지 못한다(잘못 누른 한 번으로 내보내지 않게) */
@Composable
private fun FlashExitSheet(mine: Boolean, onExit: () -> Unit, onCancel: () -> Unit) {
    RunSheet(onDismiss = onCancel, modifier = Modifier.testTag("party-exit-sheet"), showClose = false) {
        RunSheetText(
            stringResource(R.string.flash_exit_title),
            body = stringResource(if (mine) R.string.flash_exit_body_mine else R.string.flash_exit_body),
        )
        Spacer(Modifier.height(16.dp))
        RunButton(stringResource(R.string.flash_exit), onExit, Modifier.testTag("party-exit-confirm"), kind = RunButtonKind.Danger)
        Spacer(Modifier.height(10.dp))
        RunButton(stringResource(R.string.common_cancel), onCancel, Modifier.testTag("party-exit-cancel"), kind = RunButtonKind.Secondary)
    }
}

@Composable
private fun FlashKickSheet(name: String, onKick: () -> Unit, onCancel: () -> Unit) {
    RunSheet(onDismiss = onCancel, modifier = Modifier.testTag("party-kick-sheet"), showClose = false) {
        RunSheetText(stringResource(R.string.crew5_kick_title, name), body = stringResource(R.string.tlf_flash_kick_body))
        Spacer(Modifier.height(16.dp))
        RunButton(stringResource(R.string.crew5_kick_go), onKick, Modifier.testTag("party-kick-confirm"), kind = RunButtonKind.Danger)
        Spacer(Modifier.height(10.dp))
        RunButton(stringResource(R.string.common_cancel), onCancel, Modifier.testTag("party-kick-cancel"), kind = RunButtonKind.Secondary)
    }
}

/** 끝난 크루 러닝 — 금액은 서버가 확인한 뒤에만(그 전에는 "서버 확인 중") */
@Composable
private fun ResultCard(resultPoints: Double?) {
    val t = runTone()
    RunCard(padding = PaddingValues(18.dp), tag = "party-result") {
        Text(stringResource(R.string.crew_result_title), style = runTextStyle(18.sp, t.text, FontWeight.ExtraBold))
        Spacer(Modifier.height(8.dp))
        if (resultPoints != null) {
            Text(stringResource(R.string.run_cr_result_points), style = runTextStyle(13.sp, t.label))
            com.stepup.android.ui.components.RunNumber(
                "+%.2f".format(resultPoints), unit = "SUP", size = 34.sp, color = t.cyan,
                modifier = Modifier.testTag("party-result-points"),
            )
        } else {
            Text(stringResource(R.string.finish_pending_short), style = runTextStyle(16.sp, t.label, FontWeight.SemiBold),
                modifier = Modifier.testTag("party-result-pending"))
        }
    }
}

/** 번개러닝 대기실의 이름 줄 — 예전 모습 그대로(크루 대기실은 크루 달리기 v2 의 머리를 쓴다) */
@Composable
private fun FlashTitleRow(name: String, mark: String) {
    val t = runTone()
    Row(verticalAlignment = Alignment.CenterVertically) {
        val shape = RoundedCornerShape(56.dp * 0.28f)
        Box(
            Modifier.size(56.dp).clip(shape)
                .background(androidx.compose.ui.graphics.Brush.linearGradient(
                    listOf(androidx.compose.ui.graphics.Color(0xFF1D6BFF), androidx.compose.ui.graphics.Color(0xFF0A3FC0)),
                )),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                mark.take(2).uppercase(),
                style = androidx.compose.ui.text.TextStyle(
                    fontFamily = com.stepup.android.ui.theme.StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 20.sp,
                    color = androidx.compose.ui.graphics.Color.White,
                ),
                maxLines = 1,
            )
        }
        Spacer(Modifier.width(14.dp))
        Text(
            name,
            style = androidx.compose.ui.text.TextStyle(
                fontFamily = com.stepup.android.ui.theme.StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 30.sp,
                letterSpacing = (-0.03).em, color = t.text,
            ),
            maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).semantics { heading() }.testTag("crew-title"),
        )
    }
}
