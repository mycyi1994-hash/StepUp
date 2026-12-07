package com.stepup.android.ui.lite.run

import com.stepup.android.ui.components.showToast
import com.stepup.android.ui.components.SystemBackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.pluralStringResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.ui.screens.walk.CrewLaunch
import com.stepup.android.core.ExternalIntents
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.LiteFlashRow
import com.stepup.android.data.repo.LiteFlashEnter
import com.stepup.android.data.repo.LiteFlashList
import com.stepup.android.data.repo.LiteFlashRooms
import com.stepup.android.data.repo.LiteRuns
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.isoToMillis
import com.stepup.android.domain.LiteRunText
import com.stepup.android.domain.RunEdition
import com.stepup.android.service.RunGroup
import com.stepup.android.service.StartGroup
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.NavHeader
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.LocalFeedback
import com.stepup.android.ui.experience.RunFeedback
import com.stepup.android.ui.screens.community.partyRunPermissions
import com.stepup.android.ui.screens.community.partyStartPermissions
import com.stepup.android.ui.screens.walk.locationServicesOn
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

// ── 메인 카드(시안 02) ─────────────────────────────────────────────

/** 라이트 메인의 "번개러닝" 카드 — 지금 열린 라이트 번개에 모인 사람 수(lite_flash_list). 보이는 동안 30초마다 다시 읽는다 */
@Composable
internal fun LiteFlashCardHost(onOpen: () -> Unit) {
    val list by LiteRuns.flash.list.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) {
        while (true) {
            runCatching { LiteRuns.flash.refresh() }
            delay(LIST_REFRESH_MS)
        }
    }
    LiteFlashCardContent(gathered = (list as? LiteFlashList.Ready)?.gathered, onOpen = onOpen)
}

/** [gathered] — 지금 모인 사람(모르면 null: 읽는 중 · 끊김 · 아직 열 수 없음) */
@Composable
internal fun LiteFlashCardContent(gathered: Int?, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(20.dp)
    val sub = when {
        gathered == null -> null
        gathered > 0 -> pluralStringResource(Res.plurals.lite_flash_gathered, gathered, gathered)
        else -> stringResource(Res.string.lite_flash_none_open)
    }
    Row(
        modifier.fillMaxWidth().pressable(onClick = onOpen).clip(shape).background(c.card).border(1.dp, c.separator, shape)
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .semantics(mergeDescendants = true) { }
            .testTag("lite-flash-card"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(LiteInk.chipFill()),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.Bolt, null, tint = c.primary, modifier = Modifier.size(21.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(Res.string.lite_flash), style = liteText(15.sp, c.label), maxLines = 1)
            if (sub != null) Text(sub, style = liteText(12.sp, c.secondaryLabel), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = c.tertiaryLabel, modifier = Modifier.size(22.dp))
    }
}

private const val LIST_REFRESH_MS = 30_000L

// ── 열린 번개러닝(시안 08) · 열기(시안 09) ───────────────────────────

/** 목록 한 줄 — 제목 · 모인 사람 · 출발 시각 */
internal data class LiteFlashItem(val postId: Long, val title: String, val count: Int, val meetAtMs: Long, val joined: Boolean, val mine: Boolean)

internal fun LiteFlashRow.toItem(): LiteFlashItem =
    LiteFlashItem(id, title, joinedCount.coerceAtLeast(0), meetAt.isoToMillis(), joined, mine)

/** 목록 화면이 그리는 상태 */
internal sealed interface LiteFlashListUi {
    data object Loading : LiteFlashListUi
    data class Ready(val items: List<LiteFlashItem>) : LiteFlashListUi
    data object Unavailable : LiteFlashListUi
    data object Failed : LiteFlashListUi
}

/**
 * 라이트 번개러닝(LiteRunRoutes.FLASH) — 열린 번개 목록(08) · "번개러닝 열기" 시트(09, 언제 출발할지만 — 거리는 대기실에서 각자).
 * 고르거나 열면 대기실로([onOpenLobby]). 서버에 라이트 번개가 아직 없거나 꺼져 있으면 열기를 막고 한 줄로 알린다.
 */
@Composable
internal fun LiteFlashListScreen(onBack: () -> Unit, onOpenLobby: (Long) -> Unit) {
    val list by LiteRuns.flash.list.collectAsStateWithLifecycle()
    var creating by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        while (true) {
            runCatching { LiteRuns.flash.refresh() }
            delay(LIST_REFRESH_MS)
        }
    }
    val scope = rememberCoroutineScope()
    val ui = when (val l = list) {
        LiteFlashList.Loading -> LiteFlashListUi.Loading
        is LiteFlashList.Ready -> LiteFlashListUi.Ready(l.rooms.map { it.toItem() })
        LiteFlashList.Unavailable -> LiteFlashListUi.Unavailable
        LiteFlashList.SignIn, LiteFlashList.Failed -> LiteFlashListUi.Failed
    }
    LiteFlashListContent(
        ui = ui,
        onBack = onBack,
        onPick = { item -> onOpenLobby(item.postId) },
        onOpen = { creating = true },
        onRetry = { scope.launch { runCatching { LiteRuns.flash.refresh() } } },
    )
    if (creating) {
        LiteFlashCreateSheet(
            onOpened = { postId ->
                creating = false
                scope.launch { runCatching { LiteRuns.flash.refresh() } }
                onOpenLobby(postId)
            },
            onDismiss = { creating = false },
        )
    }
}

@Composable
internal fun LiteFlashListContent(
    ui: LiteFlashListUi,
    onBack: () -> Unit,
    onPick: (LiteFlashItem) -> Unit,
    onOpen: () -> Unit,
    onRetry: () -> Unit,
    nowMs: Long? = null,
) {
    val c = StepUpUi.colors
    val now = nowMs ?: rememberNowMs()
    Column(Modifier.fillMaxSize().background(c.background).statusBarsPadding().navigationBarsPadding().testTag("lite-flash-list")) {
        NavHeader(stringResource(Res.string.lite_flash), onBack = onBack, backTag = "lite-flash-back")
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val art = (maxHeight * 0.48f).coerceIn(150.dp, 320.dp)
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
                LitePupTrack(Modifier.fillMaxWidth().height(art), radius = 26.dp, focus = 0.45f)
                val items = (ui as? LiteFlashListUi.Ready)?.items.orEmpty()
                Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 16.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(Res.string.lite_flash_open_list), style = liteText(17.sp, c.label, FontWeight.Bold), modifier = Modifier.weight(1f))
                    if (ui is LiteFlashListUi.Ready) {
                        Text(pluralStringResource(Res.plurals.lite_flash_count, items.size, items.size), style = liteText(13.sp, c.secondaryLabel))
                    }
                }
                when (ui) {
                    LiteFlashListUi.Loading -> Unit
                    LiteFlashListUi.Unavailable -> LiteEmptyLine(stringResource(Res.string.lite_flash_unavailable))
                    LiteFlashListUi.Failed -> LiteEmptyLine(stringResource(Res.string.lite_flash_failed), onRetry)
                    is LiteFlashListUi.Ready -> if (items.isEmpty()) {
                        LiteEmptyLine(stringResource(Res.string.lite_flash_none_open))
                    } else {
                        items.forEach { item ->
                            LiteFlashRowCard(item, now, onClick = { onPick(item) })
                            Spacer(Modifier.height(8.dp))
                        }
                    }
                }
            }
        }
        PrimaryButton(
            stringResource(Res.string.lite_flash_open), onOpen,
            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp).heightIn(min = 60.dp).testTag("lite-flash-open"),
            state = if (ui == LiteFlashListUi.Unavailable) ButtonState.Disabled else ButtonState.Idle,
        )
    }
}

@Composable
private fun LiteEmptyLine(text: String, onRetry: (() -> Unit)? = null) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxWidth().padding(vertical = 18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(text, style = liteText(14.sp, c.secondaryLabel, FontWeight.Medium), modifier = Modifier.testTag("lite-flash-empty"))
        if (onRetry != null) {
            Spacer(Modifier.height(8.dp))
            Text(
                stringResource(Res.string.lite_flash_retry), style = liteText(14.sp, c.primary, FontWeight.Bold),
                modifier = Modifier.pressable(onClick = onRetry).padding(horizontal = 12.dp, vertical = 8.dp),
            )
        }
    }
}

/** 열린 번개 한 장 — 제목 · 동그라미 셋 · "N명", 오른쪽 "출발까지 m:ss" */
@Composable
private fun LiteFlashRowCard(item: LiteFlashItem, now: Long, onClick: () -> Unit) {
    val c = StepUpUi.colors
    LiteCard(Modifier.fillMaxWidth().pressable(onClick = onClick).testTag("lite-flash-row-${item.postId}")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(item.title, style = liteText(17.sp, c.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (item.count > 0) {
                        LiteFaces(List(minOf(item.count, 3)) { i -> "${item.postId}-$i" to false }, 26.dp, max = 3)
                        Spacer(Modifier.width(8.dp))
                    }
                    Text(pluralStringResource(Res.plurals.lite_flash_people, item.count, item.count), style = liteText(13.sp, c.secondaryLabel))
                }
            }
            if (item.meetAtMs > 0) {
                Column(horizontalAlignment = Alignment.End) {
                    Text(stringResource(Res.string.lite_flash_until_start), style = liteText(13.sp, c.secondaryLabel))
                    Text(LiteRunText.countdown(item.meetAtMs - now), style = liteNumber(22.sp, c.primary))
                }
            }
        }
    }
}

/** 1초마다 흐르는 지금 시각 — 남은 시간 글 */
@Composable
private fun rememberNowMs(): Long {
    val now by produceState(com.stepup.android.domain.epochMillis()) {
        while (true) {
            delay(1_000)
            value = com.stepup.android.domain.epochMillis()
        }
    }
    return now
}

/** 열기에서 고를 수 있는 출발 시각(분 뒤) — 시안 09 */
internal val LiteFlashLeadMinutes = listOf(5, 10, 30)

/**
 * "번개러닝 열기" 시트(시안 09) — 언제 출발할지만 고른다(거리는 대기실에서 각자). 누르면 라이트 번개 글과 대기실을 함께 만든다(lite_flash_open).
 * 같은 시트에서 다시 누르면 같은 요청 번호 — 답을 잃었어도 방이 둘이 되지 않는다.
 */
@Composable
internal fun LiteFlashCreateSheet(onOpened: (Long) -> Unit, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val request = rememberSaveable { com.stepup.android.domain.randomUuid() }
    // 기본 제목 하나(flash_titles.xml — 프로 번개 글쓰기와 같은 목록). 시트를 여는 동안 같은 제목 — 다시 눌러도 같은 요청이다
    val templates = androidx.compose.ui.res.stringArrayResource(Res.array.flash_title_templates)
    val pickedTitle = rememberSaveable { (templates.indices.randomOrNull() ?: -1) }
    val title = templates.getOrNull(pickedTitle)
    var lead by rememberSaveable { mutableIntStateOf(10) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val unavailable = stringResource(Res.string.lite_flash_unavailable)
    val failed = stringResource(Res.string.lite_flash_failed)
    val signIn = stringResource(Res.string.lite_flash_sign_in)
    val opened by rememberUpdatedState(onOpened)
    LiteFlashCreateContent(
        lead = lead, onLead = { lead = it; problem = null }, busy = busy, problem = problem,
        onOpen = {
            if (!busy) {
                busy = true
                problem = null
                scope.launch {
                    when (val r = LiteRuns.flash.open(request, lead, title)) {
                        is LiteFlashEnter.Ok -> opened(r.postId)
                        LiteFlashEnter.Unavailable -> problem = unavailable
                        LiteFlashEnter.SignIn -> problem = signIn
                        // 서버 글(한국어)을 그대로 보이지 않는다 — 아는 까닭만 이 앱의 글로, 모르면 "지금은 열 수 없어요"
                        is LiteFlashEnter.Refused -> problem = com.stepup.android.ui.components.stringNow(liteFlashRefusalRes(r.reason, Res.string.lite_flash_unavailable))
                        LiteFlashEnter.Failed -> problem = failed
                    }
                    busy = false
                }
            }
        },
        onDismiss = onDismiss,
    )
}

@Composable
internal fun LiteFlashCreateContent(
    lead: Int,
    onLead: (Int) -> Unit,
    busy: Boolean,
    problem: String?,
    onOpen: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = StepUpUi.colors
    RunSheet(onDismiss = onDismiss, dismissible = !busy, modifier = Modifier.testTag("lite-flash-create")) {
        Text(
            stringResource(Res.string.lite_flash_open), style = liteText(21.sp, c.label, FontWeight.Bold),
            modifier = Modifier.fillMaxWidth().padding(end = 40.dp),
        )
        Spacer(Modifier.height(10.dp))
        Text(stringResource(Res.string.lite_flash_when), style = liteText(14.sp, c.secondaryLabel), modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(10.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            LiteFlashLeadMinutes.forEach { minutes ->
                val on = minutes == lead
                val label = stringResource(Res.string.lite_flash_after_minutes, minutes)
                Box(
                    Modifier.weight(1f).height(58.dp).pressable(onClick = { onLead(minutes) }, cue = FeedbackCue.Select, role = Role.RadioButton)
                        .clip(RoundedCornerShape(16.dp)).background(if (on) c.primary else c.fillSecondary)
                        .semantics { selected = on; contentDescription = label }
                        .testTag("lite-flash-lead-$minutes"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(label, style = liteText(17.sp, if (on) c.onPrimary else c.label), maxLines = 1)
                }
            }
        }
        if (problem != null) {
            Spacer(Modifier.height(12.dp))
            Text(problem, style = liteText(13.sp, LiteInk.Stop, FontWeight.Medium), modifier = Modifier.fillMaxWidth().testTag("lite-flash-create-problem"))
        }
        Spacer(Modifier.height(20.dp))
        PrimaryButton(
            stringResource(Res.string.lite_flash_open_go), onOpen, Modifier.fillMaxWidth().padding(bottom = 4.dp).testTag("lite-flash-create-go"),
            arrow = false, state = if (busy) ButtonState.Loading else ButtonState.Idle,
        )
    }
}

// ── 대기실(시안 10) ────────────────────────────────────────────────

/** 대기실에서 고를 수 있는 거리(km) — 서버 party_goal_set(0132)이 받는 값과 같다 */
internal val LiteFlashGoals = listOf(3, 5, 7, 10)

/** 고르지 않았을 때 보이는 · 보내는 거리 */
internal const val LITE_FLASH_DEFAULT_GOAL = 5

/** 대기실이 그리는 값 */
internal data class LiteLobbyUi(
    val title: String,
    /** 출발 예정까지 남은 시간(ms) — 모르면 null */
    val leftMs: Long?,
    val members: List<LiteLobbyMember>,
    val myGoal: Int,
    val myReady: Boolean,
    /** 준비 완료 마감까지 남은 시간(ms) — 준비 전이고 마감을 알 때만 */
    val readyLeftMs: Long? = null,
    /** 방 위 안내(끊김 · 닫힘 · 빠짐 …) — 있으면 아래 버튼이 "번개러닝 목록"이 된다(끊김 제외) */
    val problem: String? = null,
    val problemLeaves: Boolean = false,
    val waiting: Boolean = false,
)

internal data class LiteLobbyMember(val id: String, val name: String, val me: Boolean, val goalKm: Int?, val ready: Boolean)

/**
 * 라이트 번개 대기실(LiteRunRoutes 의 대기실) — 프로와 같은 방(party_* — [com.stepup.android.data.repo.CrewRepository.openFlashLobby])에
 * 들어가 각자 거리를 고르고 준비 완료. 출발 예정 시각에 서버가 출발시키면(0132 auto_start) 이 화면이 라이트 러닝(edition = LITE,
 * flash_post_id)을 켜고 달리는 중으로 간다 — 프로의 모임 출발(PartyRunStartHost)은 라이트 방을 건너뛴다([LiteFlashRooms]).
 * 뒤로 가면 방에서 나오고 참가를 거둔다(번개를 연 사람이면 참가는 남긴다 — 글의 주인).
 */
@Composable
internal fun LiteFlashLobbyScreen(postId: Long, onBack: () -> Unit, onRunStarted: () -> Unit) {
    val context = LocalContext.current
    val repo = AppServices.crewRepository
    val party by repo.party.collectAsStateWithLifecycle()
    val list by LiteRuns.flash.list.collectAsStateWithLifecycle()
    val row = (list as? LiteFlashList.Ready)?.rooms?.firstOrNull { it.id == postId }
    val feedback = LocalFeedback.current
    val scope = rememberCoroutineScope()
    var enterProblem by remember { mutableStateOf<String?>(null) }
    val started by rememberUpdatedState(onRunStarted)
    val unavailable = stringResource(Res.string.lite_flash_unavailable)
    val failed = stringResource(Res.string.lite_flash_failed)
    val signIn = stringResource(Res.string.lite_flash_sign_in)
    RunFeedback()

    // 들어오기 — 라이트 방으로 적고(프로 출발이 건너뛰게), 참가하지 않았으면 참가한 뒤 대기실(party_open)
    LaunchedEffect(postId) {
        LiteFlashRooms.mark(postId)
        if (com.stepup.android.core.AppServices.run.state.value.let { it.isActive && it.lite }) {
            started()
            return@LaunchedEffect
        }
        val inThis = repo.party.value.let { it.flashPostId == postId && it.inRoom }
        if (!inThis) {
            val known = (LiteRuns.flash.list.value as? LiteFlashList.Ready)?.rooms?.firstOrNull { it.id == postId }
            if (known?.joined != true && known?.mine != true && !LiteFlashRooms.joined(postId)) {
                when (val r = LiteRuns.flash.join(postId)) {
                    is LiteFlashEnter.Ok -> Unit
                    LiteFlashEnter.Unavailable -> { enterProblem = unavailable; return@LaunchedEffect }
                    LiteFlashEnter.SignIn -> { enterProblem = signIn; return@LaunchedEffect }
                    is LiteFlashEnter.Refused -> {
                        // 서버 글(한국어)을 그대로 보이지 않는다 — 아는 까닭만 이 앱의 글로, 모르면 "지금은 들어갈 수 없어요"
                        enterProblem = com.stepup.android.ui.components.stringNow(liteFlashRefusalRes(r.reason, Res.string.lite_flash_refused))
                        return@LaunchedEffect
                    }
                    LiteFlashEnter.Failed -> { enterProblem = failed; return@LaunchedEffect }
                }
            }
            repo.openFlashLobby(postId, known?.title.orEmpty())
        }
    }
    // 고른 거리가 없으면 기본(5km)을 한 번 보낸다 — 화면이 처음부터 5km 를 고른 것으로 보인다(시안 10)
    val me = party.members.firstOrNull { it.isMe }
    LaunchedEffect(party.partyId, me != null) {
        if (party.flashPostId == postId && party.phase == PartyPhase.LOBBY && me != null && me.goalKm == null) {
            repo.setMyGoal(LITE_FLASH_DEFAULT_GOAL)
        }
    }

    val needPrecise = stringResource(Res.string.run_gps_need_precise)
    val locationOff = stringResource(Res.string.lite_run_notice_location_off)
    // 앱이 죽어 끝나지 않은 러닝이 이 폰에 남아 있으면 준비하지 않는다(2026-12-01 점검 — 프로 대기실과 같다). 그대로 준비하면 서버는 출발
    // 명단에 세는데 이 폰의 러닝은 켜지지 않는다(러닝 서비스가 시작을 거절한다). 먼저 그 러닝을 이어 달리거나 끝내게 묻는다
    val unfinishedRun = stringResource(Res.string.tlf_ready_unfinished_run)
    val recovery by com.stepup.android.core.AppServices.run.recovery.collectAsStateWithLifecycle()
    var recoveryOpen by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) { runCatching { com.stepup.android.core.AppServices.run.checkRecovery() } }
    // 출발 연출의 로고 · 스댕이 그림을 미리 푼다(대기실에 있는 동안)
    LaunchedEffect(Unit) { com.stepup.android.ui.components.prewarmRunStartWordmark(context) }
    val markReady: () -> Unit = {
        if (com.stepup.android.core.AppServices.run.recovery.value != null) {
            showToast(unfinishedRun, long = true)
            recoveryOpen = true
        } else if (locationServicesOn(context)) {
            repo.setMyReady(true)
            feedback?.play(FeedbackCue.CrewReady)
        } else {
            showToast(locationOff, long = true)
            ExternalIntents.openLocationSettings()
        }
    }
    val readyLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        when {
            !com.stepup.android.ui.StepPermissions.hasActivityRecognition() -> Unit
            com.stepup.android.ui.StepPermissions.hasPreciseLocation() -> markReady()
            else -> showToast(needPrecise, long = true)
        }
    }

    // 출발 — 서버가 방을 출발시키면 이 폰의 라이트 러닝을 켠다(한 방에 한 번). 켜지 못했으면 방에서 나온다(놓친 출발)
    var handled by rememberSaveable { mutableLongStateOf(-1L) }
    val title = party.crewName.ifBlank { row?.title.orEmpty() }
    val startRun: (Long) -> Unit = { id ->
        val room = repo.party.value
        val refusals = com.stepup.android.core.AppServices.run.startRefusals.value
        repo.startingRoom = id
        com.stepup.android.core.AppServices.run.start(room.partySize, StartGroup.of(room, title).copy(group = RunGroup.FLASH, crewId = ""),
            edition = RunEdition.LITE, flashPostId = postId,
        )
        scope.launch {
            val ok = try {
                withTimeoutOrNull(START_WAIT_MS) {
                    combine(com.stepup.android.core.AppServices.run.state, com.stepup.android.core.AppServices.run.startRefusals) { run, refused ->
                        when {
                            run.isActive -> true
                            refused != refusals -> false
                            else -> null
                        }
                    }.filterNotNull().first()
                }
            } finally {
                if (repo.startingRoom == id) repo.startingRoom = null
            }
            when {
                ok == true || com.stepup.android.core.AppServices.run.state.value.let { it.isActive && it.lite } -> started()
                ok == false && repo.party.value.partyId == id -> repo.missedStart(blocked = true)
                else -> Unit
            }
        }
    }
    val startLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        val room = repo.party.value
        val id = room.partyId
        if (room.phase == PartyPhase.RUNNING && id != null) {
            when {
                !com.stepup.android.ui.StepPermissions.hasActivityRecognition() || !com.stepup.android.ui.StepPermissions.hasPreciseLocation() -> repo.missedStart(blocked = true)
                !repo.startIsFresh() -> repo.missedStart(false)
                else -> startRun(id)
            }
        }
    }
    LaunchedEffect(party.phase, party.partyId) {
        val id = party.partyId ?: return@LaunchedEffect
        if (party.flashPostId != postId || party.phase != PartyPhase.RUNNING || handled == id) return@LaunchedEffect
        handled = id
        val run = com.stepup.android.core.AppServices.run.state.value
        when {
            run.isActive && run.lite && run.group != RunGroup.NONE -> started()
            // 다른 러닝이 달리는 중 — 함께 출발할 수 없다. 방에서 나온다(그 러닝은 그대로)
            run.isActive -> repo.missedStart(blocked = true)
            !repo.startIsFresh() -> repo.missedStart(false)
            else -> {
                val missing = partyStartPermissions(context)
                if (missing.isEmpty()) startRun(id) else startLauncher.launch(missing)
            }
        }
    }

    // 준비한 동안 화면을 켜 둔다 — 꺼지면 출발 때 이 폰의 러닝을 켤 수 없고, 대기실을 보지 않는 준비 인원은 출발에서 빠진다
    val waiting = party.flashPostId == postId && party.inRoom && party.myReady &&
        (party.phase == PartyPhase.LOBBY || party.phase == PartyPhase.COUNTDOWN)
    val view = LocalView.current
    DisposableEffect(view, waiting) {
        if (waiting) view.keepScreenOn = true
        onDispose { if (waiting) view.keepScreenOn = false }
    }

    val leave: () -> Unit = {
        val mine = row?.mine == true
        CrewLaunch.end()
        repo.leaveLobby()
        if (!mine) scope.launch { LiteRuns.flash.leave(postId) }
        onBack()
    }
    val now = rememberNowMs()
    val inThisRoom = party.flashPostId == postId
    val problem = enterProblem?.let { it to true } ?: party.problem?.takeIf { inThisRoom }?.let { liteLobbyProblem(it, party.readyTimeout) }
    val ui = LiteLobbyUi(
        title = title.ifBlank { stringResource(Res.string.lite_flash) },
        leftMs = party.planAtLocal.takeIf { inThisRoom && it > 0 }?.let { it - now }
            ?: row?.meetAt?.isoToMillis()?.takeIf { it > 0 }?.let { it - now },
        members = if (inThisRoom) party.members.map { LiteLobbyMember(it.id, it.name, it.isMe, it.goalKm, it.ready) } else emptyList(),
        myGoal = me?.goalKm ?: LITE_FLASH_DEFAULT_GOAL,
        myReady = inThisRoom && party.myReady,
        readyLeftMs = me?.takeIf { inThisRoom && !it.ready && it.readyByLocal > 0 }?.let { it.readyByLocal - now },
        problem = problem?.first,
        problemLeaves = problem?.second == true,
        waiting = inThisRoom && party.partyId == null && problem == null,
    )
    // 카운트다운 중의 뒤로 가기는 삼킨다(혼자 러닝의 3 · 2 · 1 과 같다) — 예전엔 길 묶음으로 넘어가 이 화면만 닫히고 방에는 남아, 출발해도
    // 이 폰의 러닝이 켜지지 않았다(출발을 켜는 것이 이 화면이다, 2026-12-01 점검)
    SystemBackHandler { if (party.phase != PartyPhase.COUNTDOWN) leave() }
    LiteFlashLobbyContent(
        ui = ui,
        onBack = leave,
        onGoal = { km -> repo.setMyGoal(km) },
        onReady = {
            val missing = partyRunPermissions(context)
            val core = com.stepup.android.ui.StepPermissions.hasActivityRecognition() && com.stepup.android.ui.StepPermissions.hasPreciseLocation()
            if (core) markReady() else readyLauncher.launch(missing)
        },
        onCancelReady = { repo.setMyReady(false) },
        onReconnect = { repo.wakeParty() },
    )
    // 서버 출발 시각에 맞춘 출발 연출 — 프로 크루 · 번개와 같은 3 · 2 · 1 · 0 → StepUP! → 펼침(앱 맨 위 겹 CrewLaunchOverlay 가 그린다,
    // 2026-12-02 사용자 "라이트랑 pro 랑 똑같이"). 예전 라이트 숫자는 남은 초(번개는 4초)를 1 ~ 3 으로 눌러 "3"이 2초 동안 보였다.
    // 기록은 출발 시각(RUNNING)에 켜고, 연출은 그 시각에 지도를 펼친다
    LaunchedEffect(inThisRoom, party.phase, party.partyId, party.startsAtLocal) {
        val id = party.partyId
        if (id == null) {
            CrewLaunch.end()
            return@LaunchedEffect
        }
        if (!inThisRoom) return@LaunchedEffect
        when (party.phase) {
            PartyPhase.COUNTDOWN -> if (party.startsAtLocal > 0) CrewLaunch.begin(id, party.startsAtLocal)
            PartyPhase.LOBBY, PartyPhase.IDLE -> CrewLaunch.end(id)
            else -> Unit
        }
    }
    // 끝나지 않은 러닝 — 이어 달리면 방에서 나와 그 러닝으로(라이트 러닝만), 끝내면 저장하고 이 대기실에 머문다(다시 준비할 수 있다)
    val left = recovery
    if (recoveryOpen && left != null && party.phase == PartyPhase.LOBBY) {
        val liteLeft = left.state.edition == RunEdition.LITE
        LiteRecoverySheet(
            lite = liteLeft,
            onResume = {
                recoveryOpen = false
                val mine = row?.mine == true
                repo.leaveLobby()
                if (!mine) scope.launch { LiteRuns.flash.leave(postId) }
                com.stepup.android.core.AppServices.run.recover(finish = false)
                started()
            },
            onFinish = {
                recoveryOpen = false
                com.stepup.android.core.AppServices.run.recover(finish = true)
            },
            onDismiss = { recoveryOpen = false },
        )
    } else if (recoveryOpen && left == null) {
        LaunchedEffect(Unit) { recoveryOpen = false }
    }
}

/** 서버 · 이 폰의 출발 거절을 기다리는 시간 */
private const val START_WAIT_MS = 10_000L

/** 방의 문제를 화면 글로 — (글, 대기실을 떠날 일인가). 끊김은 머문 채 다시 잇는다 */
@Composable
private fun liteLobbyProblem(problem: PartyProblem, readyTimeout: Boolean): Pair<String, Boolean> = when (problem) {
    PartyProblem.NETWORK -> stringResource(Res.string.lite_flash_offline) to false
    PartyProblem.REMOVED -> stringResource(if (readyTimeout) Res.string.lite_flash_ready_timeout else Res.string.lite_flash_removed) to true
    PartyProblem.CLOSED, PartyProblem.FLASH_CLOSED -> stringResource(Res.string.lite_flash_closed) to true
    PartyProblem.MISSED_START, PartyProblem.LEFT_BEHIND, PartyProblem.STARTED -> stringResource(Res.string.lite_flash_left_behind) to true
    PartyProblem.START_BLOCKED -> stringResource(Res.string.lite_flash_start_blocked) to true
    PartyProblem.FULL -> stringResource(Res.string.lite_flash_full) to true
    PartyProblem.SIGN_IN -> stringResource(Res.string.lite_flash_sign_in) to true
    else -> stringResource(Res.string.lite_flash_failed) to (problem.keepsRoom.not())
}

@Composable
internal fun LiteFlashLobbyContent(
    ui: LiteLobbyUi,
    onBack: () -> Unit,
    onGoal: (Int) -> Unit,
    onReady: () -> Unit,
    onCancelReady: () -> Unit,
    onReconnect: () -> Unit,
) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxSize().background(c.background).statusBarsPadding().navigationBarsPadding().testTag("lite-flash-lobby")) {
        NavHeader(ui.title, onBack = onBack, backTag = "lite-flash-lobby-back") {
            ui.leftMs?.let { left ->
                Text(
                    LiteRunText.countdown(left), style = liteNumber(22.sp, c.primary),
                    modifier = Modifier.padding(end = 14.dp).testTag("lite-flash-lobby-left"),
                )
            }
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            // 스댕이 그림은 남는 자리를 채운다(시안 10) — 명단 한 줄 약 69 · 거리 머리 44 · 거리 칸 76. 사람이 많아 넘치면 아래로 스크롤
            val used = (ui.members.size * 69).dp + 44.dp + 76.dp + 8.dp
            val art = (maxHeight - used).coerceIn(80.dp, 360.dp)
            val colors = liteColors(ui.members.map { it.id to it.me })
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
                if (ui.members.isNotEmpty()) {
                    LiteCard(Modifier.fillMaxWidth().testTag("lite-flash-members")) {
                        Column(Modifier.padding(horizontal = 16.dp)) {
                            ui.members.forEachIndexed { i, m ->
                                if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.separator))
                                LiteLobbyRow(m, colors[m.id])
                            }
                        }
                    }
                }
                Text(
                    stringResource(Res.string.lite_flash_my_distance), style = liteText(17.sp, c.label, FontWeight.Bold),
                    modifier = Modifier.padding(start = 4.dp, top = 16.dp, bottom = 8.dp),
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    LiteFlashGoals.forEach { km -> LiteGoalKey(km, on = km == ui.myGoal, enabled = !ui.myReady, onClick = { onGoal(km) }, Modifier.weight(1f)) }
                }
                Spacer(Modifier.height(12.dp))
                LitePupTrack(Modifier.fillMaxWidth().height(art), radius = 22.dp)
                Spacer(Modifier.height(8.dp))
            }
        }
        val problem = ui.problem
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            when {
                problem != null -> {
                    LiteNotice(problem, warn = ui.problemLeaves)
                    Spacer(Modifier.height(10.dp))
                    if (ui.problemLeaves) {
                        PrimaryButton(stringResource(Res.string.lite_flash_back_to_list), onBack, Modifier.fillMaxWidth().testTag("lite-flash-lobby-leave"), arrow = false)
                    } else {
                        SecondaryButton(stringResource(Res.string.lite_flash_reconnect), onReconnect, Modifier.fillMaxWidth().testTag("lite-flash-lobby-reconnect"))
                    }
                }
                ui.myReady -> SecondaryButton(
                    stringResource(Res.string.lite_flash_ready_cancel), onCancelReady, Modifier.fillMaxWidth().testTag("lite-flash-ready-cancel"),
                )
                else -> {
                    ui.readyLeftMs?.let { left ->
                        Text(
                            stringResource(Res.string.lite_flash_ready_by, LiteRunText.countdown(left)),
                            style = liteText(13.sp, c.secondaryLabel), modifier = Modifier.padding(bottom = 8.dp).testTag("lite-flash-ready-by"),
                        )
                    }
                    PrimaryButton(
                        stringResource(Res.string.lite_flash_ready), onReady,
                        Modifier.fillMaxWidth().heightIn(min = 60.dp).testTag("lite-flash-ready"),
                        state = if (ui.waiting) ButtonState.Loading else ButtonState.Idle,
                    )
                }
            }
        }
    }
}

/** 대기실 한 줄 — 동그라미 · 이름(나는 "나") · 고른 거리 · 준비 완료 / 기다리는 중 */
@Composable
private fun LiteLobbyRow(m: LiteLobbyMember, color: androidx.compose.ui.graphics.Color?) {
    val c = StepUpUi.colors
    val dark = c.dark
    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp).semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically) {
        LitePersonDot(m.id, 40.dp, me = m.me, color = color)
        Spacer(Modifier.width(12.dp))
        Text(
            if (m.me) stringResource(Res.string.lite_run_me) else m.name, style = liteText(16.sp, c.label),
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
        )
        Text(
            m.goalKm?.let { stringResource(Res.string.lite_flash_goal_km, it) } ?: "—",
            style = liteNumber(16.sp, c.secondaryLabel), modifier = Modifier.padding(end = 10.dp),
        )
        val ready = m.ready
        Text(
            stringResource(if (ready) Res.string.lite_flash_ready_done else Res.string.lite_flash_waiting),
            style = liteText(12.sp, if (ready) (if (dark) LiteInk.PointTextDark else LiteInk.PointText) else c.tertiaryLabel),
            modifier = Modifier.clip(RoundedCornerShape(14.dp))
                .background(if (ready) (if (dark) LiteInk.PointFillDark else LiteInk.PointFill) else c.fillSecondary)
                .padding(horizontal = 10.dp, vertical = 5.dp),
        )
    }
}

/** 거리 고르기 한 칸(시안 10 — 눌린 키) */
@Composable
private fun LiteGoalKey(km: Int, on: Boolean, enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(16.dp)
    val label = stringResource(Res.string.lite_flash_goal_km, km)
    Column(
        modifier.offset(y = if (on) 3.dp else 0.dp).height(64.dp)
            .shadow(if (on) 2.dp else 1.dp, shape, clip = false)
            .clip(shape).background(if (on) c.primary else c.card)
            .pressable(enabled = enabled, onClick = onClick, cue = FeedbackCue.Select, role = Role.RadioButton)
            .semantics { selected = on; contentDescription = label }
            .testTag("lite-flash-goal-$km"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text("$km", style = liteNumber(24.sp, if (on) c.onPrimary else c.label))
        Text(stringResource(Res.string.lite_run_km), style = liteText(11.sp, (if (on) c.onPrimary else c.label).copy(alpha = .8f)))
    }
}
