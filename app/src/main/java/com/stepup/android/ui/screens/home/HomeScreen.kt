package com.stepup.android.ui.screens.home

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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Article
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.CardGiftcard
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.android.R
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.background.RunBackground
import com.stepup.android.ui.background.Spot
import com.stepup.android.ui.background.Spots
import com.stepup.android.ui.background.TimeOfDay
import com.stepup.android.ui.background.WeatherLayer
import com.stepup.android.ui.background.currentWeather
import com.stepup.android.ui.background.rememberSpotPhoto
import com.stepup.android.ui.components.AdaptiveNumber
import com.stepup.android.ui.components.CircleIconButton
import com.stepup.android.ui.components.PhotoCard
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RoundControl
import com.stepup.android.ui.components.ShortcutButton
import com.stepup.android.ui.components.StatItem
import com.stepup.android.ui.components.StatRow
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.components.countUpFloat
import com.stepup.android.ui.components.popOnChange
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.guide.GuideTour
import com.stepup.android.ui.guide.guideTarget
import com.stepup.android.ui.theme.Alert
import com.stepup.android.ui.theme.Silver
import com.stepup.android.ui.theme.Snow
import com.stepup.android.ui.theme.Volt
import com.stepup.android.ui.theme.VoltText
import java.time.LocalTime
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.joinSentences

/*
 * 러닝 탭 첫 화면 — UI 최종 통합안(2026-10-25) `home`. 아치 · 신발 전시장 없음(클라이언트 요청).
 * 위부터 오늘 걸음(큰 숫자 / 목표) → 둥근 사진 카드(자주 달리는 곳 · 시간대, 좌우 유리 버튼으로 장소 넘기기) →
 * 오늘 SUP · 거리 · 이번 주 러닝 수 → 둥근 러닝 시작(이 화면의 주 행동, 빛번짐 없음).
 * 걸음 칸을 누르면 오늘의 활동(E01) 시트 — 예전 상세 기록(7일 걸음 · 소식 · 에너지)은 그 안에 그대로 있다.
 * 신고 있는 신발 · 이름 바꾸기는 신발 탭으로 옮겼다(시안 `shoes`).
 * 모든 값은 이 기기의 실제 기록에서 온다 — 시안의 "2회" · "여의도 한강공원" 같은 예시를 쓰지 않는다.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    onStartRun: () -> Unit = {},
    onOpenWallet: () -> Unit = {},
    onOpenNews: () -> Unit = {},
    onOpenCustomize: () -> Unit = {},
    /** 기록 보기 — 내 러닝 기록 */
    onOpenRecords: () -> Unit = {},
    /** 코스 찾기 — 코스 목록 */
    onOpenCourses: () -> Unit = {},
    /** 지금 신은 신발 카드(v12 시제품) — 이름 › 신발 상세 · 러닝 아이템 › 아이템 탭 · 신발이 없으면 신발 탭 · 스댕이 줄 */
    onOpenShoe: (Long) -> Unit = {},
    onOpenItems: () -> Unit = {},
    onOpenPup: (() -> Unit)? = null,
    /** 시안 검사(OnboardingDesignTest)만 쓴다 — 첫 러닝 홈(시안 11)을 그려 본다. null 이면 실제 권한 · 기록으로 판단한다 */
    firstRunPreview: Boolean? = null,
    viewModel: HomeViewModel = viewModel(factory = HomeViewModel.Factory),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val earned by viewModel.todayEarned.collectAsStateWithLifecycle()
    val week by viewModel.weekRuns.collectAsStateWithLifecycle()
    val starts by viewModel.runStarts.collectAsStateWithLifecycle()
    // 오늘의 보상(서버 0118) — 서버가 주지 않으면 null 이고 홈은 예전 모습(하루 전체 걸음)
    val bar by viewModel.dailyBar.collectAsStateWithLifecycle()
    val daily by viewModel.daily.collectAsStateWithLifecycle()
    val news by viewModel.rewardNews.collectAsStateWithLifecycle()
    // 서버가 준 새 보상을 알릴 때 소리 한 번 — 하루 목표 보너스가 있으면 sfx_goal_done, 상자뿐이면 sfx_step_box(배치표 2026-11-26)
    val newsFeedback = com.stepup.android.ui.experience.LocalFeedback.current
    LaunchedEffect(news) {
        val items = news?.items ?: return@LaunchedEffect
        newsFeedback?.play(
            if (items.any { it.kind == com.stepup.android.domain.RecentRewardKind.GOAL }) com.stepup.android.ui.experience.FeedbackCue.GoalDone
            else com.stepup.android.ui.experience.FeedbackCue.StepBox,
        )
    }
    val goalNotice by viewModel.goalRuleNotice.collectAsStateWithLifecycle()
    val overnightRun by viewModel.overnightRun.collectAsStateWithLifecycle()
    var goalSheet by rememberSaveable { mutableStateOf(false) }
    var repairShoeId by rememberSaveable { mutableStateOf<Long?>(null) }
    val repairScope = androidx.compose.runtime.rememberCoroutineScope()
    val bag by com.stepup.android.core.ServiceLocator.itemsRepository.bag.collectAsStateWithLifecycle()
    val picks by com.stepup.android.core.ServiceLocator.itemsRepository.picks.collectAsStateWithLifecycle()
    val context = LocalContext.current

    var hasPermission by remember {
        mutableStateOf(StepPermissions.hasActivityRecognition(context))
    }
    var permissionDenied by rememberSaveable { mutableStateOf(false) }
    // 누를 때만 묻는다(홈을 보는 것만으로는 묻지 않는다). 러닝 권한 안내와 같은 이력을 남겨 다음 안내가 맞게 고른다
    val requestActivity = com.stepup.android.ui.screens.walk.rememberActivityPermissionRequest {
        hasPermission = StepPermissions.hasActivityRecognition(context)
        permissionDenied = !hasPermission
        if (hasPermission) viewModel.onPermissionGranted()
    }
    LifecycleResumeEffect(Unit) {
        // 홈이 보일 때 오늘의 보상을 다시 묻는다(30초에 한 번까지) — 다른 폰의 러닝 · 자정이 지난 뒤도 맞게
        viewModel.refreshDaily()
        val granted = StepPermissions.hasActivityRecognition(context)
        if (granted) permissionDenied = false
        if (granted != hasPermission) {
            hasPermission = granted
            if (granted) viewModel.onPermissionGranted()
        }
        onPauseOrDispose { }
    }

    var showDetails by rememberSaveable { mutableStateOf(false) }
    var rulesSheet by rememberSaveable { mutableStateOf(false) }
    var earnSheet by rememberSaveable { mutableStateOf(false) }
    val session by com.stepup.android.service.WalkSessionService.state.collectAsStateWithLifecycle()
    // 오늘 아직 아무것도 안 했는가 — 첫 러닝 홈 판단에 쓴다
    val noActivityYet = state.loaded && state.todaySteps == 0 && (earned ?: 0.0) <= 0.0
    // 첫 러닝 홈(시작·로그인·첫 사용 v1 시안 11) — 걸음 권한 전이고 이 계정의 기록이 하나도 없을 때만.
    // 권한은 여기서 묻지 않는다 — 러닝 시작 → 자유 러닝을 고르면 그때 안내한다. 기록이 있는 사람에게 "첫 러닝"이라고 쓰지 않는다
    val runCount by viewModel.runCount.collectAsStateWithLifecycle()
    val firstHome = firstRunPreview
        ?: com.stepup.android.domain.FirstHomeRules.applies(noActivityYet, hasPermission, runCount, state.lifetimeSteps)
    val largeText = LocalDensity.current.fontScale > 1.2f

    // 사람 없는 배경 15장 중 하나 — 러닝 탭에 들어올 때마다 고른다
    val photoIndex = remember { kotlin.random.Random.nextInt(RunPhotos.names.size) }
    val gps = rememberGpsReadiness()
    val pending by viewModel.pendingUploads.collectAsStateWithLifecycle()
    val runSec by viewModel.todayRunSec.collectAsStateWithLifecycle()
    val runnerLevel = com.stepup.android.ui.screens.profile.rememberRunnerLevel()
    val shoeRules = com.stepup.android.ui.screens.items.rememberShoeRules()
    val earnTime = homeEarnTime(state, shoeRules, runnerLevel)
    HomeContent(
        loaded = state.loaded, todaySteps = state.todaySteps, goal = state.goal,
        hasPermission = hasPermission, firstHome = firstHome, running = session.isActive, largeText = largeText,
        earned = earned, km = if (state.loaded) RewardEconomyKm(state.todaySteps) else null, weekRuns = week?.runs,
        onStartRun = onStartRun,
        onRequestPermission = { requestActivity() }, onOpenDetails = { showDetails = true },
        photoIndex = photoIndex, gps = gps,
        bar = bar,
        newsText = news?.let { com.stepup.android.push.rewardNewsText(context, it) },
        onNewsSeen = { viewModel.consumeRewardNews() },
        goalNotice = goalNotice && bar != null,
        onGoalNotice = { viewModel.dismissGoalRuleNotice(); goalSheet = true },
        overnightRun = overnightRun,
        shoe = state.equipped,
        runItem = HomeRunItem.of(bag, picks),
        onOpenShoe = { state.equipped?.let { onOpenShoe(it.id) } },
        onRepair = { repairShoeId = state.equipped?.id },
        onOpenItems = onOpenItems,
        onOpenShoes = onOpenCustomize,
        onOpenPup = onOpenPup,
        runnerLevel = runnerLevel,
        earnTime = earnTime,
        onOpenEarn = { earnSheet = true },
    )
    if (earnSheet) EarnTimeSheet(earnTime, runnerLevel, onClose = { earnSheet = false })
    if (rulesSheet) bar?.let { RewardRulesSheet(it, daily, onClose = { rulesSheet = false }) }

    // 수리 — 신발 탭 · 러닝 점검과 같은 시트(ShoeCareStore). 여는 것만으로 수리하지 않는다
    repairShoeId?.let { id ->
        val careStore = com.stepup.android.ui.screens.items.ShoeCareStore.shared
        val repairs by careStore.repair.collectAsStateWithLifecycle()
        val repairShoe = state.equipped?.takeIf { it.id == id }
        LaunchedEffect(id) { if (careStore.repair.value[id] == null) careStore.openRepair(id) }
        val closeRepair = {
            repairShoeId = null
            careStore.closeRepair(id)
        }
        if (repairShoe == null || session.isActive) {
            LaunchedEffect(Unit) { closeRepair() }
        } else {
            com.stepup.android.ui.screens.items.ShoeRepairSheet(
                shoe = repairShoe,
                phase = repairs[id] ?: com.stepup.android.ui.screens.items.RepairPhase.Loading,
                onConfirm = { careStore.confirmRepair(id) },
                onRecheck = { careStore.recheckRepair(id) },
                onReload = { careStore.reloadRepair(id) },
                onSignIn = if (!com.stepup.android.core.ServiceLocator.serverEconomyOn) null else ({
                    repairScope.launch { runCatching { com.stepup.android.ui.components.returnToSignIn(context) } }
                }),
                onClose = closeRepair,
            )
        }
    }

    // 리뷰 요청 팝업(2026-11-29) — 러닝 0번도: 처음 연 날에서 7일 · 서로 다른 3일 넘게 열었으면 · 30일에 한 번 · 러닝 중 아님 ·
    // 연 직후가 아니게 4초 뒤 · 업데이트 소식 창이 뜰 판이면 이번엔 건너뛴다(창 둘이 겹치지 않게)
    var reviewOpen by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        val prefs = com.stepup.android.core.ServiceLocator.userPrefs
        val today = com.stepup.android.ui.screens.review.reviewToday()
        runCatching { prefs.noteReviewOpenDay(today) }
        delay(4_000)
        if (prefs.patchNotesSeen() != com.stepup.android.BuildConfig.VERSION_NAME) return@LaunchedEffect
        val st = prefs.reviewState()
        if (com.stepup.android.domain.ReviewPrompt.onHome(st.shownDay, today, st.firstDay, st.openDays,
                running = com.stepup.android.service.WalkSessionService.state.value.isActive)) {
            prefs.setReviewShown(today)
            reviewOpen = true
        }
    }
    if (reviewOpen) {
        com.stepup.android.ui.screens.review.ReviewPromptDialog(com.stepup.android.ui.screens.review.ReviewPlace.HOME) { reviewOpen = false }
    }

    if (goalSheet) {
        // 목표 바꾸기 — 설정과 같은 시트(바꾼 목표는 오늘 달렸으면 내일부터). 닫으면 서버 상태(내일 목표)를 다시 읽는다
        com.stepup.android.ui.screens.settings.DailyGoalSheet(onDismiss = { goalSheet = false; viewModel.refreshDaily(force = true) })
    }

    if (showDetails) {
        // E01 — 오늘의 활동: 걸음 · 목표 · 남은 걸음 · 거리 · 러닝 시간 · 오늘의 SUP(서버 확인 값). 예전 상세 기록
        // (7일 걸음 · 소식 · 에너지)은 지우지 않고 아래 "더 보기"에 둔다
        com.stepup.android.ui.components.RunSheet(onDismiss = { showDetails = false }, modifier = Modifier.testTag("home-details-sheet")) {
            val body: @Composable () -> Unit = {
                TodayActivity(
                    steps = state.todaySteps, goal = state.goal, loaded = state.loaded, hasPermission = hasPermission,
                    km = if (state.loaded) RewardEconomyKm(state.todaySteps) else null,
                    runSec = runSec, earned = earned, pending = pending > 0,
                    onRequestPermission = { requestActivity() },
                    bar = bar, daily = daily,
                    onChangeGoal = { showDetails = false; goalSheet = true },
                    onRules = { rulesSheet = true },
                )
                // 오늘의 보상이 있으면 여기까지(2026-12-09 셋째 — 최소 버전). 없으면 예전처럼 지난 7일 · 소식 · 에너지
                if (bar == null) Column(
                    Modifier.fillMaxWidth()
                        .heightIn(max = 300.dp).verticalScroll(rememberScrollState())
                        .testTag("home-details"),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Spacer(Modifier.height(4.dp))
                    Text(stringResource(R.string.home_activity_more), color = Silver, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag("home-records-title"))
                    run {
                        if (!hasPermission && permissionDenied) {
                            androidx.compose.material3.TextButton(onClick = {
                                com.stepup.android.core.ExternalIntents.openAppSettings(context)
                            }) { Text(stringResource(R.string.cd_open_settings)) }
                        }
                        RecordWeek(state.week, state.todaySteps, state.loaded)
                        ShortcutButton(
                            icon = Icons.AutoMirrored.Filled.Article,
                            label = stringResource(R.string.home_shortcut_news),
                            subtitle = stringResource(R.string.home_shortcut_news_sub),
                            onClick = { showDetails = false; onOpenNews() },
                            modifier = Modifier.fillMaxWidth(),
                        )
                        EnergyLine(earnableSteps = state.earnableSteps, ready = state.loaded && state.energyKnown && state.maxEnergy > 0)
                    }
                }
            }
            if (bar != null) {
                // 오늘의 보상(0118)이 있으면 시트가 길어진다 — 시트 안 전체를 넘긴다(작은 화면 · 큰 글씨)
                Column(Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(rememberScrollState())) { body() }
            } else {
                body()
            }
            Spacer(Modifier.height(14.dp))
            com.stepup.android.ui.components.RunButton(
                stringResource(R.string.home_activity_ok), { showDetails = false },
                modifier = Modifier.testTag("home-details-ok"),
            )
        }
    }
}

/**
 * 러닝 탭의 몸통(2026-10-26 시안 `run`) — 상태 없이 그린다. 머리(로고 · 알림)와 하단 탭은 공통 틀이 그린다.
 * 혼자 달리기만 둔다(크루 · 번개러닝은 함께 뛰기 탭). 화면이 낮거나 글자가 크면 본문이 넘어간다.
 */
@Composable
internal fun HomeContent(
    loaded: Boolean,
    todaySteps: Int,
    goal: Int,
    hasPermission: Boolean,
    firstHome: Boolean,
    running: Boolean,
    largeText: Boolean,
    earned: Double?,
    km: Double?,
    weekRuns: Int?,
    onStartRun: () -> Unit,
    onRequestPermission: () -> Unit,
    onOpenDetails: () -> Unit,
    photoIndex: Int = 0,
    gps: GpsReadiness = GpsReadiness.WAITING,
    /** 오늘의 보상 막대(서버 0118) — null 이면 예전 모습(하루 전체 걸음 · 목표 고리) */
    bar: com.stepup.android.domain.DailyBar? = null,
    /** 러닝이 올라간 뒤 새로 받은 보상 한 줄 — 서버가 받았다고 한 것만 */
    newsText: String? = null,
    onNewsSeen: () -> Unit = {},
    /** 기존 사용자에게 한 번 — 목표가 러닝 걸음 기준으로 바뀌었다 */
    goalNotice: Boolean = false,
    onGoalNotice: () -> Unit = {},
    /** 가장 최근 러닝이 어젯밤 시작해 오늘 끝났다 — 막대 아래 "어제 걸음으로 셌어요"(오늘만) */
    overnightRun: Boolean = false,
    /** 지금 신은 신발(v12 시제품 2026-11-26) — 사진 카드 · 숫자 줄 자리. null 이면 신발 탭으로 가는 한 줄 */
    shoe: com.stepup.android.domain.Sneaker? = null,
    runItem: HomeRunItem? = null,
    onOpenShoe: () -> Unit = {},
    onRepair: () -> Unit = {},
    onOpenItems: () -> Unit = {},
    onOpenShoes: () -> Unit = {},
    /** 스댕이 키우기 화면 — null 이면 배너를 누를 때 "준비 중" 팝업(2026-11-29 — 열기 전까지) */
    onOpenPup: (() -> Unit)? = null,
    /** 러너 레벨(서버 runner_me) — null 이면 맨 위 카드의 레벨 줄을 두지 않는다 */
    runnerLevel: com.stepup.android.domain.RunnerLevel? = null,
    /** 오늘 적립 남은 시간 — 모르면 "—" */
    earnTime: HomeEarnTime = HomeEarnTime(null, 0f, null),
    /** 적립 시간 칸 › — 적립 시간 창 */
    onOpenEarn: () -> Unit = onOpenDetails,
) {
    // 2026-12-02 메인(시안 C1): 머리(로고 · SUP · 알림, 공통 틀) 바로 아래 러너 레벨 · 오늘 적립 남은 시간 · 오늘 걸음 카드 → 신발 카드 →
    // 스댕이 키우기 배너 → 러닝 시작(달리는 스댕이 장면을 대신한다). 오늘의 활동 시트(보상 막대 · 하루 전체 걸음)는 두 칸을 누르면 연다.
    // 본문은 넘치면 넘어가고, 이 화면의 주 행동(러닝 시작)은 늘 아래에 보인다
    var pupSoon by rememberSaveable { mutableStateOf(false) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val roomy = !largeText && maxHeight >= 600.dp
        Column(Modifier.fillMaxSize()) {
            Column(
                Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState())
                    .padding(horizontal = StepUpUi.Gutter).testTag("home-content"),
            ) {
                Spacer(Modifier.height(6.dp))
                // 오늘 걸음 — 오늘의 보상(0118)이 있으면 서버가 센 러닝 걸음 · 그 날의 목표, 없으면 폰의 하루 걸음 · 목표(예전 걸음 칸과 같은 값)
                val todayShown = when {
                    bar != null -> HomeTodaySteps(bar.rewardSteps.takeIf { bar.known }, bar.goal.takeIf { bar.known })
                    loaded && hasPermission -> HomeTodaySteps(todaySteps, goal)
                    else -> HomeTodaySteps(null, goal.takeIf { loaded })
                }
                HomeLevelCard(
                    level = runnerLevel, earn = earnTime, today = todayShown,
                    needsPermission = bar == null && !hasPermission,
                    onRequestPermission = onRequestPermission, onOpenDetails = onOpenDetails, onOpenEarn = onOpenEarn,
                )
                Spacer(Modifier.height(14.dp))
                if (newsText != null) {
                    // 새로 받은 보상 — 한 번 보이고 잠시 뒤 걷힌다(누르면 바로)
                    LaunchedEffect(newsText) {
                        delay(12_000)
                        onNewsSeen()
                    }
                    com.stepup.android.ui.components.RunNotice(
                        newsText, kind = com.stepup.android.ui.components.RunNoticeKind.Info,
                        action = stringResource(R.string.home_activity_ok), onAction = onNewsSeen, tag = "home-reward-news",
                    )
                    Spacer(Modifier.height(12.dp))
                } else if (goalNotice) {
                    com.stepup.android.ui.components.RunNotice(
                        stringResource(R.string.dr_goal_notice_title), kind = com.stepup.android.ui.components.RunNoticeKind.Info,
                        action = stringResource(R.string.dr_goal_notice_action), onAction = onGoalNotice, tag = "home-goal-notice",
                    )
                    Spacer(Modifier.height(12.dp))
                }
                // 지금 신은 신발(v12) — 카드 위 "지금 신은 신발" 글자는 뺐다(2026-12-01)
                HomeShoeSection(
                    shoe = shoe, runItem = runItem, onOpenShoe = onOpenShoe, onRepair = onRepair,
                    onOpenItems = onOpenItems, onOpenShoes = onOpenShoes,
                )
                Spacer(Modifier.height(14.dp))
                // 스댕이 키우기 — 열 때까지 누르면 "준비 중" 팝업(2026-11-29 사용자). 열면 onOpenPup(스댕이 화면)으로
                com.stepup.android.ui.screens.pup.PupBanner(onClick = { onOpenPup?.invoke() ?: run { pupSoon = true } })
                Spacer(Modifier.height(if (roomy) 4.dp else 16.dp))
            }
            Box(Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 8.dp, bottom = 12.dp)) {
                // 이 화면의 주 행동 — 블루 알약(시안 "러닝 시작 →"). 누르면 러닝 시작 메뉴(U01), 달리는 중이면 그 러닝
                PrimaryButton(
                    stringResource(if (running) R.string.home_continue_run else R.string.home_start_run), onStartRun,
                    modifier = Modifier.fillMaxWidth().guideTarget(GuideTour.Targets.HOME_START_RUN).testTag("home-start-run"),
                    large = true,
                )
            }
        }
    }
    if (pupSoon) com.stepup.android.ui.screens.pup.PupSoonDialog(onDismiss = { pupSoon = false })
}

/**
 * 오늘 적립 남은 시간 — 오늘 남은 에너지로 신은 신발이 적립할 걸음([todayEarnableSteps] — 출발 전 점검과 같은 셈) ÷ 분당 165보.
 * 에너지를 아직 모르면(첫 동기화 전) 분을 짓지 않는다. 막대는 남은 에너지 ÷ 하루 에너지(러너 레벨이 있으면 그 값), 하루 N분은 러너 레벨의 분
 */
internal fun homeEarnTime(
    state: HomeViewModel.UiState,
    rules: com.stepup.android.domain.ShoeRules,
    level: com.stepup.android.domain.RunnerLevel?,
): HomeEarnTime {
    val steps = if (state.loaded && state.energyKnown) {
        com.stepup.android.ui.screens.walk.todayEarnableSteps(state.energy, state.equipped, rules)
    } else null
    val minutes = steps?.let { s ->
        if (s <= 0) 0 else (s / com.stepup.android.domain.RewardEconomy.RUN_STEPS_PER_MINUTE).coerceAtLeast(1)
    }
    val max = level?.energyMax?.takeIf { it > 0 } ?: state.maxEnergy
    val fraction = if (minutes != null && max > 0) (state.energy / max).toFloat().coerceIn(0f, 1f) else 0f
    return HomeEarnTime(minutes, fraction, level?.energyMinutes)
}

/** 오늘 걸음으로 잰 거리(km) — 예전 홈과 같은 걸음 기준 */
private fun RewardEconomyKm(steps: Int): Double = com.stepup.android.domain.RewardEconomy.distanceMeters(steps) / 1000.0

/**
 * 오늘의 활동 시트 — 큰 걸음 수 · 목표 · 막대와 달성 % · 남은 걸음, 거리 | 러닝 시간, 오늘의 SUP.
 * SUP 은 서버가 원장에 적은 값만(앱이 셈한 예상은 쓰지 않는다). 올리는 중인 러닝이 있으면 "확인 중".
 */
@Composable
internal fun TodayActivity(
    steps: Int,
    goal: Int,
    loaded: Boolean,
    hasPermission: Boolean,
    km: Double?,
    runSec: Long,
    earned: Double?,
    pending: Boolean,
    onRequestPermission: () -> Unit,
    /** 오늘의 보상(서버 0118) — 있으면 걸음 칸이 러닝 걸음 막대 · 이번 주 · 연속 · 목표 바꾸기가 된다 */
    bar: com.stepup.android.domain.DailyBar? = null,
    daily: com.stepup.android.domain.DailyRewards? = null,
    onChangeGoal: () -> Unit = {},
    /** 제목 옆 ⓘ — 보상 받는 법(오늘의 보상이 있을 때만) */
    onRules: (() -> Unit)? = null,
) {
    val t = com.stepup.android.ui.components.runTone()
    Column(Modifier.fillMaxWidth().testTag("home-activity")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.home_activity_title), color = t.text, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.semantics { heading() })
            if (bar != null && onRules != null) {
                val cd = stringResource(R.string.dr_rules_title)
                Spacer(Modifier.width(4.dp))
                Box(
                    Modifier.size(36.dp).clip(androidx.compose.foundation.shape.CircleShape)
                        .feedbackClickable(role = Role.Button, onClick = onRules)
                        .semantics { contentDescription = cd }.testTag("home-activity-rules"),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Outlined.Info, contentDescription = null, tint = t.label, modifier = Modifier.size(22.dp)) }
            }
        }
        Spacer(Modifier.height(12.dp))
        if (bar != null) {
            TodayRewards(bar = bar, daily = daily, onChangeGoal = onChangeGoal)
            return@Column
        }
        if (!hasPermission) {
            PermissionStrip(onClick = onRequestPermission)
        } else {
            com.stepup.android.ui.components.RunNumber(
                if (loaded) "%,d".format(steps) else "—", unit = stringResource(R.string.home_steps_unit),
                size = 56.sp, unitSize = 22.sp, align = Alignment.CenterHorizontally,
                modifier = Modifier.fillMaxWidth(), valueTag = "home-activity-steps",
            )
            Text(
                stringResource(R.string.home_activity_goal, "%,d".format(goal)), color = t.label, fontSize = 15.sp,
                textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
            )
            Spacer(Modifier.height(10.dp))
            val fraction = if (goal > 0) (steps.toFloat() / goal).coerceIn(0f, 1f) else 0f
            Row(verticalAlignment = Alignment.CenterVertically) {
                com.stepup.android.ui.components.RunMeter(if (loaded) fraction else 0f, height = 12.dp, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(10.dp))
                Text(
                    if (loaded && goal > 0) "${(steps * 100L / goal)}%" else "—", color = t.cyan, fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold, modifier = Modifier.testTag("home-goal-percent"),
                )
            }
            Text(
                when {
                    !loaded -> ""
                    steps >= goal -> stringResource(R.string.home_activity_done)
                    else -> stringResource(R.string.home_activity_left, "%,d".format(goal - steps))
                },
                color = t.label, fontSize = 13.sp, textAlign = TextAlign.End, modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
            )
        }
        Spacer(Modifier.height(12.dp))
        com.stepup.android.ui.components.RunStatRow(
            listOf(
                com.stepup.android.ui.components.RunStat(stringResource(R.string.stat_distance), km?.let { "%.1f".format(it) } ?: "—", "km",
                    tag = "home-activity-distance"),
                com.stepup.android.ui.components.RunStat(stringResource(R.string.home_activity_run_time), "${runSec / 60}",
                    stringResource(R.string.home_activity_minutes), tag = "home-activity-time"),
            ),
            framed = true, valueSize = 30.sp,
        )
        Spacer(Modifier.height(12.dp))
        Row(Modifier.fillMaxWidth().testTag("home-activity-sup"), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.home_activity_sup), color = t.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f))
            com.stepup.android.ui.components.RunNumber(
                earned?.let { "+" + com.stepup.android.ui.components.formatSupDown(it, 2) } ?: "—",
                size = 28.sp, color = t.cyan, valueTag = "home-activity-sup-value",
            )
            if (pending) {
                Spacer(Modifier.width(8.dp))
                com.stepup.android.ui.components.RunChip(stringResource(R.string.home_activity_checking),
                    modifier = Modifier.testTag("home-activity-pending"))
            }
        }
        Text(stringResource(R.string.home_activity_sup_note), color = t.label, fontSize = 13.sp, textAlign = TextAlign.End,
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp))
    }
}

// ── 오늘의 보상(서버 0118) ───────────────────────────────────────


/** 눈금의 보상 글 — 상자 · +N SUP · 둘 다(목표 4,000 = 둘째 상자). 금액을 모르면 "목표" */
@Composable
private fun tickReward(slot: com.stepup.android.domain.TickSlot, bar: com.stepup.android.domain.DailyBar): String {
    val amount = (if (slot.got) bar.goalPaid else null) ?: bar.goalBonus
    val sup = amount?.let { com.stepup.android.domain.DailyRewardsBar.supText(it) }
    return when {
        slot.box && slot.goal -> if (sup != null) stringResource(R.string.dr_tick_box_goal, sup) else stringResource(R.string.dr_tick_box_goal_plain)
        slot.goal -> if (sup != null) stringResource(R.string.dr_tick_goal, sup) else stringResource(R.string.dr_tick_goal_plain)
        else -> stringResource(R.string.dr_tick_box)
    }
}

/**
 * 오늘의 활동 시트의 오늘의 보상(2026-12-09 셋째 — 사용자 "최소 버전 · 설명 글 다 지워"). 큰 걸음 / 목표 · 막대 하나(눈금은 상자 그림,
 * 누르면 그 자리 말풍선) · 이번 주 · 연속 두 줄 · 목표 바꾸기. 규칙은 제목 옆 ⓘ([RewardRulesSheet]). 모든 수는 서버 상태 그대로.
 */
@Composable
private fun TodayRewards(
    bar: com.stepup.android.domain.DailyBar,
    daily: com.stepup.android.domain.DailyRewards?,
    onChangeGoal: () -> Unit,
) {
    val t = com.stepup.android.ui.components.runTone()
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.Bottom) {
        Text(
            if (bar.known) "%,d".format(bar.rewardSteps) else "—",
            style = StepUpUi.type.numberHero.copy(fontSize = 60.sp, lineHeight = 62.sp), color = t.text, maxLines = 1,
            modifier = Modifier.alignByBaseline().testTag("home-activity-steps"),
        )
        Text(
            " / " + (if (bar.goal > 0) "%,d".format(bar.goal) else "—"), color = t.label, fontSize = 18.sp, fontWeight = FontWeight.SemiBold,
            maxLines = 1, modifier = Modifier.alignByBaseline().testTag("home-activity-goal"),
        )
    }
    Spacer(Modifier.height(22.dp))
    RewardTrackA(bar, hole = t.sheet)

    if (daily != null && bar.known) {
        val rows = buildList<@Composable (Boolean) -> Unit> {
            if (daily.weekTarget > 0) add { last ->
                SheetRow(
                    stringResource(R.string.dr_week_title),
                    if (daily.weekGot) stringResource(R.string.boxes_got)
                    else "%,d / %,d".format(daily.stepsWeek.coerceAtMost(daily.weekTarget), daily.weekTarget),
                    "home-activity-week", last = last,
                )
            }
            daily.streak?.let { streak ->
                val inWeek = com.stepup.android.domain.DailyRewardsBar.streakInWeek(streak, paidToday = daily.goalPaid != null)
                add { last ->
                    SheetRow(stringResource(R.string.dr_streak_label), stringResource(R.string.dr_streak_value, inWeek),
                        "home-activity-streak", last = last)
                }
            }
        }
        if (rows.isNotEmpty()) {
            Spacer(Modifier.height(18.dp))
            com.stepup.android.ui.components.RunCard(
                padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 2.dp), tag = "home-activity-week-group",
            ) {
                rows.forEachIndexed { index, row -> row(index == rows.lastIndex) }
            }
        }
    }

    Spacer(Modifier.height(10.dp))
    Text(
        stringResource(R.string.dr_goal_change), color = t.cobaltText, fontSize = 15.sp, fontWeight = FontWeight.Bold,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onChangeGoal)
            .padding(vertical = 12.dp).testTag("home-activity-change-goal"),
    )
}

/**
 * 오늘의 활동 막대 — 눈금 자리에 상자 그림(받았으면 파란 체크), 아래는 걸음 수만. 진한 구간 = 서버가 확인한 걸음, 옅은 구간 = 확인 중.
 * 눈금을 누르면 그 자리 아래 말풍선 한 줄("2,000보 상자") — 다른 곳을 누르면 닫힌다.
 */
@Composable
private fun RewardTrackA(bar: com.stepup.android.domain.DailyBar, hole: androidx.compose.ui.graphics.Color) {
    val c = StepUpUi.colors
    val node = 28.dp
    var open by remember(bar.slots) { mutableStateOf<Int?>(null) }
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth().testTag("home-reward-bar")) {
        val half = node / 2
        val inner = (maxWidth - node).coerceAtLeast(1.dp)
        Column(Modifier.fillMaxWidth()) {
            androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(node)) {
                val r = half.toPx()
                val h = 8.dp.toPx()
                val w = (size.width - 2 * r).coerceAtLeast(1f)
                val top = size.height / 2 - h / 2
                val corner = androidx.compose.ui.geometry.CornerRadius(h / 2, h / 2)
                drawRoundRect(c.separator, androidx.compose.ui.geometry.Offset(r, top), androidx.compose.ui.geometry.Size(w, h), corner)
                if (bar.pendingFraction > bar.confirmedFraction) {
                    drawRoundRect(c.primary.copy(alpha = 0.3f), androidx.compose.ui.geometry.Offset(r, top),
                        androidx.compose.ui.geometry.Size(w * bar.pendingFraction, h), corner)
                }
                if (bar.confirmedFraction > 0f) {
                    drawRoundRect(c.primary, androidx.compose.ui.geometry.Offset(r, top),
                        androidx.compose.ui.geometry.Size(w * bar.confirmedFraction, h), corner)
                }
            }
            Spacer(Modifier.height(6.dp))
            Box(Modifier.fillMaxWidth().height(18.dp)) {
                bar.slots.forEach { slot ->
                    Text(
                        "%,d".format(slot.steps), style = StepUpUi.type.caption, color = c.secondaryLabel, maxLines = 1,
                        modifier = Modifier.align(Alignment.TopStart).offset(x = inner * slot.position + half)
                            .layout { m, k ->
                                val pl = m.measure(k.copy(minWidth = 0))
                                layout(pl.width, pl.height) { pl.place(-pl.width / 2, 0) }
                            },
                    )
                }
            }
        }
        bar.slots.forEachIndexed { index, slot ->
            val got = slot.got && bar.known
            val reward = tickReward(slot, bar)
            val bubble = stringResource(R.string.dr_tick_bubble, "%,d".format(slot.steps), reward)
            val description = stringResource(if (got) R.string.dr_tick_got_cd else R.string.dr_tick_open_cd, "%,d".format(slot.steps), reward)
            Box(
                Modifier.offset(x = inner * slot.position).size(node).clip(androidx.compose.foundation.shape.CircleShape)
                    .background(if (got) c.primary else hole)
                    .border(if (got) 0.dp else 2.dp, if (got) androidx.compose.ui.graphics.Color.Transparent else c.separator,
                        androidx.compose.foundation.shape.CircleShape)
                    .feedbackClickable(role = Role.Button, onClick = { open = if (open == index) null else index })
                    .semantics { contentDescription = description }
                    .testTag("home-reward-tick-${slot.steps}"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    if (got) Icons.Filled.Check else Icons.Outlined.CardGiftcard, contentDescription = null,
                    tint = if (got) c.onPrimary else c.tertiaryLabel, modifier = Modifier.size(if (got) 16.dp else 15.dp),
                )
                if (open == index && !com.stepup.android.ui.components.LockCover.hidesWindows()) {
                    androidx.compose.ui.window.Popup(
                        alignment = Alignment.TopCenter,
                        offset = androidx.compose.ui.unit.IntOffset(0, with(LocalDensity.current) { (node + 26.dp).roundToPx() }),
                        onDismissRequest = { open = null },
                    ) {
                        Text(
                            if (got) "$bubble ✓" else bubble, color = androidx.compose.ui.graphics.Color.White, fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold, maxLines = 1,
                            modifier = Modifier.clip(RoundedCornerShape(12.dp)).background(androidx.compose.ui.graphics.Color(0xFF10192C))
                                .padding(horizontal = 12.dp, vertical = 9.dp).testTag("home-reward-bubble"),
                        )
                    }
                }
            }
        }
    }
}

/**
 * 보상 받는 법 — 오늘의 활동 제목 옆 ⓘ. 오늘(눈금마다 걸음 | 보상) · 이번 주(상급 상자 · 스텝 서지) · 연속 상자. 서버가 준 줄만 그린다.
 */
@Composable
internal fun RewardRulesSheet(
    bar: com.stepup.android.domain.DailyBar,
    daily: com.stepup.android.domain.DailyRewards?,
    onClose: () -> Unit,
) {
    val t = com.stepup.android.ui.components.runTone()
    com.stepup.android.ui.components.RunSheet(onDismiss = onClose, modifier = Modifier.testTag("home-reward-rules")) {
        Column(Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(rememberScrollState())) {
            Text(stringResource(R.string.dr_rules_title), color = t.text, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.padding(end = 40.dp).semantics { heading() })
            if (bar.slots.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                SheetGroup(stringResource(R.string.dr_today_title), "home-rules-today") {
                    bar.slots.forEachIndexed { index, slot ->
                        SheetRow(stringResource(R.string.dr_steps_value, "%,d".format(slot.steps)), tickReward(slot, bar),
                            "home-rules-tick-${slot.steps}", last = index == bar.slots.lastIndex)
                    }
                }
            }
            if (daily != null) {
                val week = buildList<@Composable (Boolean) -> Unit> {
                    if (daily.weekTarget > 0) add { last ->
                        SheetRow(stringResource(R.string.dr_steps_value, "%,d".format(daily.weekTarget)),
                            stringResource(R.string.dr_week_box_short), "home-rules-week", last = last)
                    }
                    daily.surge?.takeIf { it.target > 0 }?.let { surge ->
                        add { last ->
                            SheetRow(stringResource(R.string.dr_steps_value, "%,d".format(surge.target)),
                                stringResource(R.string.dr_tick_goal, com.stepup.android.domain.DailyRewardsBar.supText(surge.reward)),
                                "home-rules-surge", last = last)
                        }
                    }
                    if (daily.streak != null) add { last ->
                        SheetRow(stringResource(R.string.dr_rules_streak), stringResource(R.string.dr_tick_box), "home-rules-streak", last = last)
                    }
                }
                if (week.isNotEmpty()) {
                    Spacer(Modifier.height(16.dp))
                    SheetGroup(stringResource(R.string.dr_week_title), "home-rules-week-group") {
                        week.forEachIndexed { index, row -> row(index == week.lastIndex) }
                    }
                }
            }
        }
        Spacer(Modifier.height(18.dp))
        com.stepup.android.ui.components.RunButton(stringResource(R.string.common_ok), onClose, Modifier.testTag("home-reward-rules-ok"))
    }
}

/**
 * 적립 시간 — 홈 카드의 오늘 적립 남은 시간 칸 ›. 남은 분 / 하루 분 · 막대, 러너 레벨이 켜져 있으면 다음 레벨의 하루 분.
 */
@Composable
internal fun EarnTimeSheet(earn: HomeEarnTime, level: com.stepup.android.domain.RunnerLevel?, onClose: () -> Unit) {
    val t = com.stepup.android.ui.components.runTone()
    com.stepup.android.ui.components.RunSheet(onDismiss = onClose, modifier = Modifier.testTag("home-earn-sheet")) {
        Text(stringResource(R.string.hc1_earn_left), color = t.text, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
            modifier = Modifier.padding(end = 40.dp).semantics { heading() })
        Row(Modifier.fillMaxWidth().padding(top = 20.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.Bottom) {
            Text(
                earn.minutesLeft?.toString() ?: "—", style = StepUpUi.type.numberHero.copy(fontSize = 60.sp, lineHeight = 62.sp),
                color = t.text, maxLines = 1, modifier = Modifier.alignByBaseline().testTag("home-earn-sheet-left"),
            )
            Text(
                earn.dailyMinutes?.let { " / " + stringResource(R.string.dr_minutes_value, it) } ?: " " + stringResource(R.string.hc1_min_unit),
                color = t.label, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.alignByBaseline(),
            )
        }
        Spacer(Modifier.height(18.dp))
        com.stepup.android.ui.components.RunMeter(if (earn.minutesLeft != null) earn.fraction else 0f, height = 10.dp)
        val next = level?.takeIf { it.enabled }?.nextEnergyMinutes
        val now = earn.dailyMinutes ?: level?.energyMinutes
        if (next != null && now != null && next > now) {
            Spacer(Modifier.height(18.dp))
            com.stepup.android.ui.components.RunCard(
                padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 2.dp), tag = "home-earn-sheet-next",
            ) {
                SheetRow(stringResource(R.string.et_next_level), stringResource(R.string.dr_minutes_value, next), "home-earn-next", last = true)
            }
        }
        Spacer(Modifier.height(20.dp))
        com.stepup.android.ui.components.RunButton(stringResource(R.string.common_ok), onClose, Modifier.testTag("home-earn-sheet-ok"))
    }
}

/** 시트의 묶음 카드 — 위 작은 제목(없어도 됨) · 안에 이름 | 값 줄 */
@Composable
private fun SheetGroup(title: String?, tag: String, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
    val t = com.stepup.android.ui.components.runTone()
    if (title != null) {
        Text(title, color = t.text, fontSize = 17.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(start = 4.dp, bottom = 8.dp).semantics { heading() })
    }
    com.stepup.android.ui.components.RunCard(
        padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 2.dp), tag = tag, content = content,
    )
}

/**
 * 카드 안 한 줄 — 이름(왼쪽) · 값(오른쪽), 아래 작은 설명 · 가는 막대(있으면). [onClick] 이 있으면 줄 전체를 누르고 끝에 ›.
 * 줄 사이 선은 [SheetGroup] 을 쓰는 쪽이 넣거나([last] 가 아니면 이 줄이 아래에 긋는다)
 */
@Composable
private fun SheetRow(
    label: String,
    value: String,
    tag: String,
    sub: String? = null,
    fraction: Float? = null,
    valueColor: androidx.compose.ui.graphics.Color? = null,
    onClick: (() -> Unit)? = null,
    last: Boolean = fraction != null,
) {
    val t = com.stepup.android.ui.components.runTone()
    Column(
        Modifier.fillMaxWidth()
            .then(if (onClick != null) Modifier.feedbackClickable(onClick = onClick) else Modifier)
            .semantics(mergeDescendants = true) {}
            .padding(vertical = 14.dp).testTag(tag),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, color = t.text, fontSize = 15.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
            if (value.isNotEmpty()) {
                Spacer(Modifier.width(12.dp))
                Text(value, color = valueColor ?: t.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.End,
                    maxLines = 1, modifier = Modifier.testTag("$tag-value"))
            }
            if (onClick != null) {
                Spacer(Modifier.width(4.dp))
                Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = t.label, modifier = Modifier.size(20.dp))
            }
        }
        if (sub != null) {
            Text(sub, color = t.muted, fontSize = 12.sp, modifier = Modifier.padding(top = 2.dp))
        }
        if (fraction != null) {
            Spacer(Modifier.height(8.dp))
            com.stepup.android.ui.components.RunMeter(fraction, height = 6.dp)
        }
    }
    if (!last) com.stepup.android.ui.components.RunDivider()
}

/**
 * 오늘 더 적립할 수 있는 걸음 — 에너지를 한 줄로.
 *
 * 다 썼으면 그 사실과 충전까지 남은 시간을 적는다. 러닝을 막지는 않는다 —
 * 에너지가 없어도 뛰는 것 자체는 기록된다.
 */
@Composable
private fun EnergyLine(earnableSteps: Int, ready: Boolean) {
    var secondsLeft by remember { mutableIntStateOf(86_400 - LocalTime.now().toSecondOfDay()) }
    LaunchedEffect(Unit) {
        while (true) {
            secondsLeft = 86_400 - LocalTime.now().toSecondOfDay()
            delay(1_000)
        }
    }
    val countdown = "%02d:%02d".format(secondsLeft / 3600, (secondsLeft % 3600) / 60)
    val empty = ready && earnableSteps <= 0
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        Icon(
            Icons.Filled.Bolt,
            contentDescription = null,
            tint = if (empty) Alert else Volt,
            modifier = Modifier.size(16.dp),
        )
        Box(Modifier.width(6.dp))
        Text(
            text = when {
                !ready -> stringResource(R.string.home_energy_loading)
                empty -> joinSentences(
                    stringResource(R.string.cj_sentence_sep),
                    listOf(stringResource(R.string.home_energy_empty), stringResource(R.string.home_recharge_in, countdown)),
                )
                else -> stringResource(R.string.home_energy_can, "%,d".format(earnableSteps))
            },
            fontSize = 14.sp,
            color = if (empty) Alert else Silver,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun PermissionStrip(onClick: () -> Unit) {
    val c = StepUpUi.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clip(RoundedCornerShape(StepUpUi.FieldRadius))
            .background(c.fill)
            .feedbackClickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp)
            .testTag("home-permission"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.AutoMirrored.Filled.DirectionsWalk, contentDescription = null, tint = c.accentText, modifier = Modifier.size(20.dp))
        Text(
            text = stringResource(R.string.perm_allow),
            modifier = Modifier.weight(1f),
            style = StepUpUi.type.rowTitle,
            color = c.label,
        )
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(18.dp))
    }
}

@Composable
private fun RecordWeek(week: List<com.stepup.android.data.local.DailyStepsEntity>, todaySteps: Int, loaded: Boolean) {
    val today = java.time.LocalDate.now()
    val days = (6 downTo 0).map { today.minusDays(it.toLong()) }
    val recorded = week.associateBy { it.epochDay }
    val values = days.map { if (it == today) todaySteps else recorded[it.toEpochDay()]?.steps ?: 0 }
    val maximum = (values.maxOrNull() ?: 0).coerceAtLeast(1)
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
    Text(stringResource(R.string.home_recent_week), style = MaterialTheme.typography.titleMedium, color = Snow)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        days.forEachIndexed { index, day ->
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                AdaptiveNumber(if (loaded) "%,d".format(values[index]) else "—", 12.sp,
                    color = if (day == today) VoltText else Silver, textAlign = TextAlign.Center)
                Box(Modifier.fillMaxWidth().height(44.dp), contentAlignment = Alignment.BottomCenter) {
                    Box(Modifier.fillMaxWidth(0.72f)
                        .height(if (loaded) (40f * values[index].toFloat() / maximum).coerceAtLeast(2f).dp else 2.dp)
                        .clip(RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp))
                        .background(if (day == today) Volt else Volt.copy(alpha = 0.4f)))
                }
                Text(day.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, locale),
                    style = MaterialTheme.typography.labelSmall, color = Silver)
            }
        }
    }
    }
}

