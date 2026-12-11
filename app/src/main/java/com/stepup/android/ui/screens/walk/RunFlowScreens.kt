package com.stepup.android.ui.screens.walk

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.fillMaxSize
import androidx.lifecycle.repeatOnLifecycle
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.material.icons.automirrored.outlined.DirectionsWalk
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.Route
import androidx.compose.material.icons.outlined.TrackChanges
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.ui.semantics.text
import androidx.compose.ui.draw.alpha
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Route
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.ColumnScope
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.components.StepUpUi
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.vectorResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.GoalAttempt
import com.stepup.android.domain.RunGoal
import com.stepup.android.ui.components.KitGap
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunCard
import com.stepup.android.ui.components.RunDivider
import com.stepup.android.ui.components.RunLinkRow
import com.stepup.android.ui.components.RunModeCard
import com.stepup.android.ui.components.RunNumber
import com.stepup.android.ui.components.RunPage
import com.stepup.android.ui.components.RunPillKind
import com.stepup.android.ui.components.RunStat
import com.stepup.android.ui.components.RunStatRow
import com.stepup.android.ui.components.RunStatusPill
import com.stepup.android.ui.components.SupPill
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.joinShown

/**
 * 러닝 시작(2026-12-01 시안 start-01 ~ 04) — 홈의 "러닝 시작"과 첫 안내의 "러닝 시작"에서 연다. 크루를 앞에:
 * 위 큰 카드(내 크루의 다음 러닝 · 예정 없음 · 근처 크루 · 처음 온 사람이면 곧 출발하는 번개러닝) → 열린 번개러닝 → 혼자 러닝 한 줄 →
 * 내 기록 · 크루 순위. 데이터는 함께 뛰기 탭과 같은 저장소(크루 목록 · 크루 방 · 번개 글)에서 읽는다.
 *
 * 혼자 러닝을 누르면 그 뜻을 한 번 기억하고 필요한 권한 안내를 이 화면 위에 차례로 보인다 — 홈을 보는 것만으로는
 * 묻지 않는다. 안내를 닫으면 아무것도 시작하지 않고 이 메뉴에 남는다. 준비가 끝나야 한 번만 [onFreeRun](출발 전 확인)으로 간다.
 *
 * 러닝 챌린지 · 추천 코스 · 다이어트 · AI 코칭(모두 "준비 중" — [RunMenuLocks])은 이 화면에 자리가 없어 뺐다. 길과 화면은 그대로 있다.
 */
@Composable
fun RunStartMenuScreen(
    onBack: () -> Unit,
    onFreeRun: () -> Unit,
    onGoals: () -> Unit,
    onDiet: (() -> Unit)?,
    /** 권한 안내의 "홈으로 돌아가기" */
    onHome: () -> Unit = onBack,
    onCrew: (() -> Unit)? = null,
    onCourse: (() -> Unit)? = null,
    onRecords: () -> Unit = {},
    onOpenWallet: (() -> Unit)? = null,
    /** AI 코칭(오늘 · 분석 · 변화) — 지금은 이 화면에 두지 않는다(RunMenuLocks.COACHING) */
    onCoaching: (() -> Unit)? = null,
    /** 크루 순위 */
    onLeaderboard: (() -> Unit)? = null,
    /** 크루 방 — 만나서 방에 아직 들어가지 않았으면 방 화면(preview), 아니면 대기실 */
    onOpenCrewRoom: (crewId: String, partyId: Long, preview: Boolean) -> Unit = { _, _, _ -> onCrew?.invoke() },
    /** 크루 달리기 열기(그 크루의 새 대기실) */
    onOpenCrewRun: (crewId: String) -> Unit = { onCrew?.invoke() },
    /** 크루 찾기 — 함께 뛰기 › 크루 */
    onFindCrew: () -> Unit = { onCrew?.invoke() },
    /** 크루 보기(가입 전이면 크루 소개) */
    onOpenCrew: (crewId: String) -> Unit = { onFindCrew() },
    /** 번개러닝 대기실 */
    onOpenFlashLobby: (postId: Long) -> Unit = {},
    /** 번개러닝 열기를 서버가 아직 모를 때 — 예전 번개 글쓰기 */
    onComposeFlash: () -> Unit = {},
    /** 이번 주 챌린지(0144) — 고른 챌린지 코드(없으면 목록) */
    onChallenges: (code: String?) -> Unit = {},
) {
    // 한 번 고른 혼자 러닝 — 권한 안내를 지나는 동안(회전 · 설정 다녀오기 포함) 이 값 하나로 잇는다
    var freeRunPending by rememberSaveable { mutableStateOf(false) }
    val balance by ServiceLocator.rewardRepository.balance.collectAsState(initial = null)
    // 챌린지 화면의 "지금 달리기"로 돌아왔으면 혼자 러닝을 바로 연다
    LaunchedEffect(Unit) { if (RunMenuIntent.take()) freeRunPending = true }
    // 이번 주 챌린지(0144) — 혼자 러닝 아래 한 줄. 화면에 올 때마다 다시 읽는다
    val challengeWeek by com.stepup.android.data.repo.ChallengeStore.week.collectAsState()
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        val job = kotlinx.coroutines.MainScope().launch { runCatching { com.stepup.android.data.repo.ChallengeStore.refresh() } }
        onPauseOrDispose { job.cancel() }
    }

    // 크루 — 함께 뛰기 › 크루와 같은 목록 · 같은 방 읽기(보이는 동안 10초마다)
    val crewList: com.stepup.android.ui.screens.community.crew.CrewListViewModel =
        androidx.lifecycle.viewmodel.compose.viewModel(factory = com.stepup.android.ui.screens.community.crew.CrewListViewModel.Factory)
    val cards by crewList.cards.collectAsState()
    val visible by crewList.visible.collectAsState()
    val sync by crewList.sync.collectAsState()
    val here = com.stepup.android.ui.components.rememberCurrentLocation()
    LaunchedEffect(here) { crewList.setHere(here) }
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        crewList.refreshOnResume()
        onPauseOrDispose {}
    }
    val mine = cards.filter { it.role == com.stepup.android.domain.CrewRole.MEMBER || it.role == com.stepup.android.domain.CrewRole.OWNER }
    val myCrew = mine.firstOrNull()
    var rooms by remember(myCrew?.id) { mutableStateOf<com.stepup.android.domain.CrewRooms?>(null) }
    var roomsFailed by remember(myCrew?.id) { mutableStateOf(false) }
    val lifecycle = androidx.lifecycle.compose.LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(myCrew?.id) {
        val id = myCrew?.id ?: return@LaunchedEffect
        lifecycle.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.RESUMED) {
            while (true) {
                when (val result = ServiceLocator.crewRepository.rooms(id)) {
                    is com.stepup.android.data.remote.ServerResult.Ok -> { rooms = result.value; roomsFailed = false }
                    else -> if (rooms == null) roomsFailed = true
                }
                kotlinx.coroutines.delay(10_000)
            }
        }
    }

    // 번개러닝 — 함께 뛰기 › 번개러닝과 같은 글(가까운 시각 먼저)
    val community: com.stepup.android.ui.screens.community.CommunityViewModel =
        androidx.lifecycle.viewmodel.compose.viewModel(factory = com.stepup.android.ui.screens.community.CommunityViewModel.Factory)
    val posts by community.boardPosts.collectAsState()
    val now by androidx.compose.runtime.produceState(System.currentTimeMillis()) {
        while (true) { value = System.currentTimeMillis(); kotlinx.coroutines.delay(1_000) }
    }
    val flashes = remember(posts, now / 30_000) { com.stepup.android.ui.screens.community.TogetherList.flashes(posts, System.currentTimeMillis()) }

    // 처음 온 사람 — 이 계정의 러닝 기록이 하나도 없다(읽기 전엔 모른다)
    val hasRuns by androidx.compose.runtime.produceState<Boolean?>(null) {
        ServiceLocator.stepRepository.observeLatestSession().collect { value = it != null }
    }

    val crewLoading = cards.isEmpty() && (sync == com.stepup.android.data.repo.CrewSyncState.Loading || sync == com.stepup.android.data.repo.CrewSyncState.Idle)
    val nearby = visible.filter {
        (it.role == com.stepup.android.domain.CrewRole.VISITOR || it.role == com.stepup.android.domain.CrewRole.PENDING) && it.recruiting && !it.full
    }
    val state: StartCrew = when {
        myCrew != null -> {
            val r = rooms
            val next = r?.let { upcomingRooms(it.rooms).firstOrNull() }
            when {
                next != null -> StartCrew.Next(myCrew, next)
                r != null -> StartCrew.NoRoom(myCrew, doneToday = r.doneToday)
                roomsFailed -> StartCrew.NoRoom(myCrew, failed = true)
                else -> StartCrew.Loading
            }
        }
        crewLoading || hasRuns == null -> StartCrew.Loading
        hasRuns == false -> StartCrew.FirstTime(flashes.firstOrNull { it.meetAt > now } ?: flashes.firstOrNull(), nearby.firstOrNull())
        else -> StartCrew.NoCrew(nearby.take(3))
    }

    // 번개 들어가기 · 열기 — 함께 뛰기 › 번개러닝과 같은 길(참가한 뒤 대기실, 찬 방이면 한 줄 알림)
    var entering by remember { mutableStateOf<Long?>(null) }
    var fullOf by remember { mutableStateOf<String?>(null) }
    var opening by remember { mutableStateOf(false) }
    var request by rememberSaveable { mutableStateOf(java.util.UUID.randomUUID().toString()) }
    // 바로 여는 번개의 제목 — 이 폰의 언어로 된 기본 제목 가운데 하나(서버가 한국어로 짓지 않게)
    val flashTitles = androidx.compose.ui.res.stringArrayResource(R.array.flash_title_templates)
    val enterFlash: (com.stepup.android.domain.Post) -> Unit = { post ->
        if (entering == null) {
            if (post.isFull && !post.joined && !post.mine) {
                fullOf = post.author
            } else {
                entering = post.id
                community.enterFlash(post.id) { result ->
                    entering = null
                    when (result) {
                        com.stepup.android.ui.screens.community.FlashEnter.ENTER -> onOpenFlashLobby(post.id)
                        com.stepup.android.ui.screens.community.FlashEnter.FULL -> fullOf = post.author
                        com.stepup.android.ui.screens.community.FlashEnter.FAILED -> Unit
                    }
                }
            }
        }
    }
    val openFlash = {
        if (!opening) {
            opening = true
            community.openFlashQuick(
                request,
                flashTitles.randomOrNull(),
                onOpened = { postId ->
                    opening = false
                    request = java.util.UUID.randomUUID().toString()
                    onOpenFlashLobby(postId)
                },
                onFallback = { opening = false; onComposeFlash() },
                onFailed = { opening = false },
            )
        }
    }

    Box(Modifier.fillMaxSize()) {
        RunStartMenuContent(
            onBack = onBack,
            onFreeRun = { if (!freeRunPending) freeRunPending = true },
            onGoals = onGoals,
            onDiet = onDiet,
            onRecords = onRecords,
            balance = balance,
            onOpenWallet = onOpenWallet,
            onLeaderboard = onLeaderboard,
            challenges = challengeWeek,
            crew = state,
            flashes = flashes,
            now = now,
            entering = entering,
            opening = opening,
            actions = RunStartActions(
                onSolo = { if (!freeRunPending) freeRunPending = true },
                onRecords = onRecords,
                onRanking = { onLeaderboard?.invoke() },
                onOpenRoom = onOpenCrewRoom,
                onOpenCrewRun = onOpenCrewRun,
                onFindCrew = onFindCrew,
                onEnterFlash = enterFlash,
                onOpenFlash = openFlash,
                onOpenCrew = onOpenCrew,
                onChallenges = onChallenges,
            ),
        )
        com.stepup.android.ui.screens.community.FlashFullToast(
            fullOf, { fullOf = null }, Modifier.align(Alignment.BottomCenter).padding(bottom = 24.dp),
        )
    }
    if (freeRunPending) {
        // 혼자 러닝 줄에서만 오는 권한 안내 — 자유 러닝의 짧은 카드(2026-10-14 v2)
        RunPermissionFlow(
            minimal = true,
            onReady = {
                freeRunPending = false
                onFreeRun()
            },
            onCancel = { freeRunPending = false },
            onHome = {
                freeRunPending = false
                onHome()
            },
        )
    }
}

/** 러닝 시작 화면 — 상태 없이 그린다(시안 검사가 권한 안내를 이 위에 얹어 찍는다) */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun RunStartMenuContent(
    onBack: () -> Unit,
    onFreeRun: () -> Unit,
    onGoals: () -> Unit,
    onDiet: (() -> Unit)?,
    /** 예전 칸(크루 달리기 · 추천 코스 · AI 코칭)의 길 — 지금 화면은 [actions] 로 잇는다 */
    onCrew: (() -> Unit)? = null,
    onCourse: (() -> Unit)? = null,
    onRecords: () -> Unit = {},
    balance: Double? = null,
    onOpenWallet: (() -> Unit)? = null,
    onCoaching: (() -> Unit)? = null,
    onLeaderboard: (() -> Unit)? = null,
    lastRun: String? = null,
    crewRank: String? = null,
    /** 위 큰 카드 */
    crew: StartCrew = StartCrew.Loading,
    /** 열린 번개러닝(가까운 시각 먼저) */
    flashes: List<com.stepup.android.domain.Post> = emptyList(),
    now: Long = System.currentTimeMillis(),
    entering: Long? = null,
    opening: Boolean = false,
    /** 이번 주 챌린지 — 없으면(서버가 껐거나 0144 전) 줄을 두지 않는다 */
    challenges: com.stepup.android.domain.ChallengeWeek? = null,
    actions: RunStartActions = RunStartActions(
        onSolo = onFreeRun, onRecords = onRecords, onRanking = { onLeaderboard?.invoke() },
        onFindCrew = { onCrew?.invoke() },
    ),
) {
    RunPage(
        onBack = onBack,
        modifier = Modifier.testTag("run-menu"),
        crumb = stringResource(R.string.runflow_menu_title),
        trailing = { SupPill(balance, onOpenWallet) },
        scroll = false,
    ) {
        RunStartV3Body(
            crew = crew, flashes = flashes, now = now, actions = actions, entering = entering, opening = opening,
            challenges = challenges,
            modifier = Modifier.weight(1f),
        )
    }
}

/** 챌린지 화면의 "지금 달리기" — 러닝 시작 화면이 돌아왔을 때 혼자 러닝을 한 번 연다 */
object RunMenuIntent {
    @Volatile var solo: Boolean = false

    fun take(): Boolean = solo.also { solo = false }
}

/** 러닝 시작 메뉴에서 아직 열지 않은 곳(2026-10-27) — 혼자 러닝 · 크루만 연다. false 로 바꾸면 다시 열린다 */
internal object RunMenuLocks {
    const val CHALLENGE = true
    const val COURSE = true
    const val DIET = true
    const val COACHING = true
}

/** 러닝 챌린지(시안 U02) — 10분 · 1km · 3km 같은 크기의 카드. 카드를 누르면 그 도전이 바로 시작된다(안에 버튼을 또 두지 않는다) */
@Composable
fun RunGoalsScreen(
    onBack: () -> Unit,
    onStart: (RunGoal) -> Unit,
    onHistory: () -> Unit,
) {
    val t = runTone()
    RunPage(
        onBack = onBack,
        modifier = Modifier.testTag("run-goals"),
        title = stringResource(R.string.runflow_goals_title),
        subtitle = stringResource(R.string.run_challenge_sub),
        display = true,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            RunGoal.entries.forEach { goal ->
                val (big, title, sub) = when (goal) {
                    RunGoal.TEN_MIN -> Triple(R.string.run_challenge_10_big, R.string.run_challenge_10_title, R.string.run_challenge_10_sub)
                    RunGoal.ONE_KM -> Triple(R.string.run_challenge_1k_big, R.string.run_challenge_1k_title, R.string.run_challenge_1k_sub)
                    RunGoal.THREE_KM -> Triple(R.string.run_challenge_3k_big, R.string.run_challenge_3k_title, R.string.run_challenge_3k_sub)
                }
                val name = goalName(goal)
                RunCard(
                    onClick = { onStart(goal) },
                    padding = androidx.compose.foundation.layout.PaddingValues(start = 20.dp, end = 12.dp, top = 14.dp, bottom = 14.dp),
                    tag = "run-goal-${goal.key}",
                    modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = name },
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            RunNumber(stringResource(big), size = 54.sp)
                            Text(stringResource(title), style = runTextStyle(21.sp, t.text, FontWeight.ExtraBold))
                            Text(stringResource(sub), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
                        }
                        Icon(Icons.AutoMirrored.Filled.DirectionsRun, null, tint = if (t.dark) androidx.compose.ui.graphics.Color(0xFFCFE0FF) else t.cobalt, modifier = Modifier.size(60.dp))
                        Icon(Icons.Filled.ChevronRight, null, tint = t.label, modifier = Modifier.size(28.dp))
                    }
                }
            }
            Spacer(Modifier.height(4.dp))
            RunDivider()
            Spacer(Modifier.height(4.dp))
            RunLinkRow(stringResource(R.string.runflow_goals_history), onHistory, Modifier.testTag("run-goals-history"))
        }
    }
}

@Composable
fun goalName(goal: RunGoal): String = stringResource(when (goal) {
    RunGoal.TEN_MIN -> R.string.goal_10min
    RunGoal.ONE_KM -> R.string.goal_1km
    RunGoal.THREE_KM -> R.string.goal_3km
})

/** 지난 도전(시안 C03) — 저장한 챌린지 러닝. 줄을 누르면 그 러닝의 기록 상세(없으면 펼쳐서 페이스 · 목표) */
@Composable
fun RunGoalHistoryScreen(
    onBack: () -> Unit,
    onNewChallenge: () -> Unit = onBack,
    onOpenRecord: (Long) -> Unit = {},
) {
    val attempts by ServiceLocator.userPrefs.goalAttempts.collectAsState(initial = null)
    var open by rememberSaveable { mutableStateOf<Long?>(null) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val t = runTone()
    RunPage(
        onBack = onBack,
        modifier = Modifier.testTag("run-goal-history"),
        title = stringResource(R.string.runflow_history_title),
        bottom = {
            RunButton(stringResource(R.string.run_challenge_new), onNewChallenge, modifier = Modifier.testTag("run-goal-history-new"))
        },
    ) {
        val rows = attempts
        if (rows != null) {
            Text(
                stringResource(R.string.run_challenge_history_count, rows.count { it.achieved }),
                style = runTextStyle(17.sp, t.label, FontWeight.SemiBold),
                modifier = Modifier.testTag("run-goal-history-count"),
            )
            Spacer(Modifier.height(16.dp))
        }
        if (rows != null && rows.isEmpty()) {
            Text(stringResource(R.string.runflow_history_empty), style = runTextStyle(16.sp, t.label),
                modifier = Modifier.testTag("run-goal-history-empty"))
        }
        // 기록 찾는 중에 한 번 더 눌러도 기록 화면을 두 번 쌓지 않는다
        var finding by remember { mutableStateOf(false) }
        Column(verticalArrangement = Arrangement.spacedBy(KitGap)) {
            rows.orEmpty().forEach { attempt ->
                GoalAttemptRow(attempt, expanded = open == attempt.startedAt, onOpen = {
                    if (finding) return@GoalAttemptRow
                    finding = true
                    scope.launch {
                        val id = ServiceLocator.runRecordsRepository.idForStart(attempt.startedAt)
                        // 찾기는 다른 스레드에서 끝날 수 있다 — 화면 이동은 메인에서
                        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main.immediate) {
                            finding = false
                            if (id != null) onOpenRecord(id)
                            else open = if (open == attempt.startedAt) null else attempt.startedAt
                        }
                    }
                })
            }
        }
    }
}

@Composable
private fun GoalAttemptRow(attempt: GoalAttempt, expanded: Boolean, onOpen: () -> Unit) {
    val t = runTone()
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val day = Instant.ofEpochMilli(attempt.startedAt).atZone(ZoneId.systemDefault()).toLocalDate()
    val dayLabel = day.format(DateTimeFormatter.ofPattern(stringResource(R.string.date_month_day), locale))
    RunCard(onClick = onOpen, padding = androidx.compose.foundation.layout.PaddingValues(16.dp), tag = "run-goal-row-${attempt.startedAt}") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(52.dp).clip(CircleShape).background(t.inset).border(1.dp, t.panelEdge, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.AutoMirrored.Filled.DirectionsRun, null, tint = t.cyan, modifier = Modifier.size(28.dp))
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(goalName(attempt.goal), style = runTextStyle(19.sp, t.text, FontWeight.ExtraBold))
                Text(
                    joinShown(dayLabel, "%.2f km".format(attempt.distanceKm)),
                    style = runTextStyle(14.sp, t.label, FontWeight.Medium),
                )
            }
            RunStatusPill(
                stringResource(if (attempt.achieved) R.string.run_challenge_done else R.string.run_challenge_tried),
                if (attempt.achieved) RunPillKind.Live else RunPillKind.Neutral,
                icon = if (attempt.achieved) Icons.Filled.CheckCircle else null,
            )
            Icon(Icons.Filled.ChevronRight, null, tint = t.label, modifier = Modifier.size(24.dp))
        }
        if (expanded) {
            Spacer(Modifier.height(12.dp))
            // 50m 이상일 때만 — 러닝 중 · 결과와 같은 기준(RunPace). 몇 m 로 나누면 1분 도전이 수십 분/km 로 보였다
            val pace = com.stepup.android.domain.RunPace.secPerKm(attempt.elapsedSec, attempt.distanceKm * 1000)
                ?.let { formatPace(it.toLong()) } ?: "—"
            RunStatRow(
                listOf(
                    RunStat(stringResource(R.string.runflow_time_label), formatDuration(attempt.elapsedSec)),
                    RunStat(stringResource(R.string.runflow_pace_label), pace),
                ),
                valueSize = 24.sp,
            )
        }
    }
}
