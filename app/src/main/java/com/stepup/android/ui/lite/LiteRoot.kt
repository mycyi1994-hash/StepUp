package com.stepup.android.ui.lite

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.repo.LiteRepository
import com.stepup.android.domain.lite.Edition
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.components.BlueToast
import com.stepup.android.ui.components.StepUpIcons
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.lite.run.LiteRunRoutes
import com.stepup.android.ui.lite.run.liteRunGraph
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 라이트 셸의 길 — PRO 길(StepUpRoot 의 Routes)과 섞이지 않게 모두 "lite/" 로 시작한다. 러닝 · 번개는 [LiteRunRoutes](앱 B) */
object LiteRoutes {
    const val HOME = "lite/home"
    const val ME = "lite/me"
    const val RECORDS = "lite/records"
    const val RECORD = "lite/record/{id}"
    const val POINTS = "lite/points"
    const val SHOE = "lite/shoe"
    const val SHOP = "lite/shop"
    const val NOADS = "lite/noads"
    const val SETTINGS = "lite/settings"
    const val SETTINGS_NOTIFICATIONS = "lite/settings/notifications"
    const val SETTINGS_LANGUAGE = "lite/settings/language"
    const val SETTINGS_THEME = "lite/settings/theme"
    const val SETTINGS_EXPERIENCE = "lite/settings/experience"
    const val SETTINGS_PRIVACY = "lite/settings/privacy"
    const val SETTINGS_SUPPORT = "lite/settings/support"
    const val SETTINGS_CONNECTED = "lite/settings/connected"

    fun record(id: String) = "lite/record/$id"

    /** 아래 탭 줄이 보이는 길 — 시안 02 · 13 · 14 · 16 */
    val TABBED = setOf(HOME, ME, RECORDS, POINTS)

    /** 그 길이 어느 탭 밑인가 */
    fun tabOf(route: String?): LiteTab = when (route) {
        HOME -> LiteTab.RUN
        else -> LiteTab.ME
    }
}

/** 라이트 아래 탭 — 러닝 · 내 정보 둘(함께 뛰기 · 신발 탭 없음) */
enum class LiteTab(val route: String) { RUN(LiteRoutes.HOME), ME(LiteRoutes.ME) }

/**
 * LITE 셸(2026-12-01 라이트 시안 02 · 13 ~ 22) — 판이 LITE 일 때 PRO 셸(MainScaffold) 대신 뜬다. 자기 길 묶음 · 아래 탭(러닝 · 내 정보).
 *
 * 들어올 때 · 앱으로 돌아올 때마다: 이 계정으로 처음이면 lite_join 한 번(LiteRepository.ensureJoined), 그다음 lite_me.
 * 화면 바깥 여백(상태바 · 내비바)은 화면마다 스스로 둔다 — 러닝 쪽(앱 B)은 지도 · 연출을 끝까지 그릴 수 있게.
 */
@Composable
fun LiteRoot(nav: NavHostController = rememberNavController()) {
    val repo = remember { LiteRepository.shared }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = Lite.colors

    // 걸음은 PRO 와 같은 기기 걸음(오늘 걸음) — 권한이 있으면 센다(MainActivity 도 켠다)
    LaunchedEffect(Unit) {
        if (StepPermissions.hasActivityRecognition(context)) ServiceLocator.stepRepository.startTracking()
    }
    // 광고 SDK 를 깨운다(테스트 판만 — 스토어 판은 빈 자리). 여러 번 불러도 된다
    LaunchedEffect(Unit) { runCatching { com.stepup.android.ads.LiteAdsImpl.init(context.applicationContext) } }
    // 경제 2판 — 광고 자리의 모습(플러스 · 광고 없는 하루면 없음). 광고 없는 하루가 끝나는 순간(자정) 다시 본다
    val meNow by rememberLiteMe()
    var adTick by remember { mutableIntStateOf(0) }
    val adMode = remember(meNow, adTick) { LiteAds.mode(meNow, System.currentTimeMillis()) }
    LaunchedEffect(meNow?.economy?.noadsUntilMs, meNow?.economy?.plus?.untilMs) {
        val now = System.currentTimeMillis()
        val next = listOfNotNull(meNow?.economy?.noadsUntilMs, meNow?.economy?.plus?.untilMs).filter { it > now }.minOrNull()
        if (next != null) {
            delay((next - now).coerceAtMost(6 * 60 * 60_000L) + 1_000)
            adTick++
        }
    }
    // 플러스를 Play 에서 샀는데 서버가 모르면(다른 폰 · 확인이 끊김) 한 번 다시 확인시킨다
    LaunchedEffect(meNow?.economy != null) {
        val economy = meNow?.economy ?: return@LaunchedEffect
        com.stepup.android.data.repo.LitePlusFlow.restoreOnce(context, economy.plus.activeAt(System.currentTimeMillis()))
    }
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        val job = scope.launch {
            repo.ensureJoined()
            repo.refresh()
        }
        onPauseOrDispose { job.cancel() }
    }

    // 잠근 칸("준비 중")을 누르면 아래에 잠깐 "곧 열려요" · 광고로 받기 같은 한 줄 결과
    var notice by remember { mutableStateOf<String?>(null) }
    var noticeOk by remember { mutableStateOf(false) }
    val soonText = stringResource(R.string.lsh_soon)
    val deletedText = stringResource(R.string.lsh_deleted)
    LaunchedEffect(notice) {
        val shown = notice
        if (shown != null) {
            // 긴 글(광고 · 결제 결과 두 문장)은 조금 더 오래
            delay(if (shown.length > 24) 3_200 else 2_000)
            notice = null
        }
    }
    // 21 PRO 로 바꾸기 확인
    var switchOpen by rememberSaveable { mutableStateOf(false) }

    val backStack by nav.currentBackStackEntryAsState()
    val route = backStack?.destination?.route
    val showBar = route in LiteRoutes.TABBED
    // 메인 · 내 정보로 돌아오면(러닝을 마치고 오는 길 포함) 포인트 · 신발을 다시 읽는다
    LaunchedEffect(route) {
        if (route == LiteRoutes.HOME || route == LiteRoutes.ME) repo.refresh()
    }
    // 라이트 러닝을 서버에 올린 뒤 — 포인트 · 신발 레벨을 바로 다시 읽는다
    LaunchedEffect(Unit) {
        com.stepup.android.data.repo.LiteRuns.uploads.changed.collect { repo.refresh() }
    }
    // 알림 · 링크로 들어왔다(2026-12-01 점검) — 번개 알림(flash/<id> · 번개 공유 링크)은 라이트 번개 목록으로(라이트 방이면 거기 있다 —
    // 링크 하나로 방에 바로 들어가지 않는다, 프로와 같은 까닭). 대기실 · 달리는 중이면 그 화면 그대로(대기실이 출발을 맡는다).
    // 프로의 자리(글 · 크루 방 · 크루 · 채팅 · 가방 …)는 라이트에 없다 — 남겨 두었다가 프로로 바꾼 뒤 엉뚱하게 열리지 않게 버린다
    val pendingPush by com.stepup.android.core.InviteLinks.pendingPush.collectAsState()
    LaunchedEffect(pendingPush) {
        val target = pendingPush ?: return@LaunchedEffect
        com.stepup.android.core.InviteLinks.consumePush()
        if (target !is com.stepup.android.core.InviteLinks.PushTarget.Flash) return@LaunchedEffect
        val here = nav.currentDestination?.route
        val run = com.stepup.android.service.WalkSessionService.state.value
        when {
            run.isActive && run.lite -> if (here?.startsWith("lite/run") != true) nav.navigate(LiteRunRoutes.START) { launchSingleTop = true }
            here?.startsWith(LiteRunRoutes.FLASH) == true -> Unit
            else -> nav.navigate(LiteRunRoutes.FLASH) { launchSingleTop = true }
        }
    }
    val pendingCrew by com.stepup.android.core.InviteLinks.pendingCrew.collectAsState()
    LaunchedEffect(pendingCrew) { if (pendingCrew != null) com.stepup.android.core.InviteLinks.consume() }
    val pendingChat by com.stepup.android.core.InviteLinks.pendingChat.collectAsState()
    LaunchedEffect(pendingChat) { if (pendingChat != null) com.stepup.android.core.InviteLinks.consumeChat() }

    // 앱을 다시 열었는데 라이트 러닝이 달리는 중이면 — 러닝 화면으로(START 가 달리는 화면으로 넘긴다)
    LaunchedEffect(Unit) {
        val run = com.stepup.android.service.WalkSessionService.state.value
        if (run.isActive && run.lite && nav.currentDestination?.route?.startsWith("lite/run") != true) {
            nav.navigate(LiteRunRoutes.START)
        }
    }

    ProvideLiteSoon({ noticeOk = false; notice = soonText }) {
      androidx.compose.runtime.CompositionLocalProvider(
          LocalLiteAdMode provides adMode,
          LocalLiteNotice provides { text, ok -> noticeOk = ok; notice = text },
      ) {
        Box(Modifier.fillMaxSize().background(c.bg).testTag("lite-root")) {
            Scaffold(
                containerColor = c.bg,
                contentWindowInsets = WindowInsets(0, 0, 0, 0),
                bottomBar = { if (showBar) LiteTabBar(LiteRoutes.tabOf(route), onSelect = { nav.switchLiteTab(it) }) },
            ) { inner ->
                NavHost(nav, startDestination = LiteRoutes.HOME, modifier = Modifier.padding(inner)) {
                    composable(LiteRoutes.HOME) {
                        LiteHomeScreen(
                            onStart = { nav.navigate(LiteRunRoutes.START) { launchSingleTop = true } },
                            onFlash = { nav.navigate(LiteRunRoutes.FLASH) { launchSingleTop = true } },
                        )
                    }
                    composable(LiteRoutes.ME) {
                        LiteMeScreen(
                            onSettings = { nav.navigate(LiteRoutes.SETTINGS) { launchSingleTop = true } },
                            onRecords = { nav.navigate(LiteRoutes.RECORDS) { launchSingleTop = true } },
                            onPoints = { nav.navigate(LiteRoutes.POINTS) { launchSingleTop = true } },
                            onShoe = { nav.navigate(LiteRoutes.SHOE) { launchSingleTop = true } },
                            onSwitchPro = { switchOpen = true },
                        )
                    }
                    composable(LiteRoutes.RECORDS) {
                        LiteRecordsScreen(
                            onBack = { nav.popBackStack() },
                            onOpen = { id -> nav.navigate(LiteRoutes.record(id)) },
                        )
                    }
                    composable(
                        LiteRoutes.RECORD,
                        arguments = listOf(navArgument("id") { type = NavType.StringType }),
                    ) { entry ->
                        LiteRecordDetailScreen(id = entry.arguments?.getString("id").orEmpty(), onBack = { nav.popBackStack() })
                    }
                    composable(LiteRoutes.POINTS) { LitePointsScreen(onBack = { nav.popBackStack() }) }
                    composable(LiteRoutes.SHOE) {
                        LiteShoeScreen(onBack = { nav.popBackStack() }, onShop = { nav.navigate(LiteRoutes.SHOP) { launchSingleTop = true } })
                    }
                    composable(LiteRoutes.SHOP) { LiteShopScreen(onBack = { nav.popBackStack() }) }
                    composable(LiteRoutes.NOADS) { LiteNoAdsScreen(onBack = { nav.popBackStack() }) }
                    composable(LiteRoutes.SETTINGS) {
                        LiteSettingsScreen(
                            onBack = { nav.popBackStack() },
                            onOpen = { target -> nav.navigate(target) { launchSingleTop = true } },
                        )
                    }
                    // 설정 상세는 PRO 화면 그대로(같은 기기 설정 · 같은 계정) — 상태바 · 내비바 여백만 여기서
                    composable(LiteRoutes.SETTINGS_NOTIFICATIONS) {
                        Insets { com.stepup.android.ui.screens.settings.NotificationSettingsScreen(onBack = { nav.popBackStack() }) }
                    }
                    composable(LiteRoutes.SETTINGS_LANGUAGE) {
                        Insets { com.stepup.android.ui.screens.settings.LanguageScreen(onBack = { nav.popBackStack() }) }
                    }
                    composable(LiteRoutes.SETTINGS_THEME) {
                        Insets { com.stepup.android.ui.screens.settings.ThemeScreen(onBack = { nav.popBackStack() }) }
                    }
                    composable(LiteRoutes.SETTINGS_EXPERIENCE) {
                        Insets { com.stepup.android.ui.screens.settings.ExperienceSettingsScreen { nav.popBackStack() } }
                    }
                    composable(LiteRoutes.SETTINGS_PRIVACY) {
                        Insets { com.stepup.android.ui.screens.settings.PrivacyScreen(onBack = { nav.popBackStack() }) }
                    }
                    composable(LiteRoutes.SETTINGS_SUPPORT) {
                        // 앱 사용 안내(PRO 첫 안내 다시 보기)는 라이트에 없다 — 그 줄을 숨긴다
                        Insets { com.stepup.android.ui.screens.settings.SupportScreen(onBack = { nav.popBackStack() }, onOpenGuide = null) }
                    }
                    composable(LiteRoutes.SETTINGS_CONNECTED) {
                        // 로그아웃은 PRO 와 같은 화면 · 같은 정리. 삭제는 라이트 계정만(lite_account_delete — 프로 계정 · 로그인은 그대로,
                        // 2026-12-01 점검: 예전엔 PRO 의 계정 삭제가 열려 프로 계정까지 지웠다). 지갑 연결 줄은 라이트에 없다(블록체인 없음)
                        Insets {
                            com.stepup.android.ui.screens.settings.ConnectedAccountsScreen(
                                onBack = { nav.popBackStack() }, showWallet = false, lite = true,
                                onLiteDeleted = {
                                    noticeOk = false
                                    notice = deletedText
                                    nav.popBackStack()
                                },
                            )
                        }
                    }
                    liteRunGraph(nav)
                }
            }
            BlueToast(
                notice, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 24.dp, vertical = 88.dp),
                success = noticeOk, tag = "lite-soon-notice",
            )
            if (switchOpen) {
                LiteSwitchDialog(
                    target = Edition.PRO,
                    onConfirm = {
                        switchOpen = false
                        scope.launch { LiteSwitch.to(Edition.PRO) }
                    },
                    onDismiss = { switchOpen = false },
                )
            }
        }
      }
    }
}

/** 설정 상세(PRO 화면) 둘레 — 상태바 · 내비바 여백 */
@Composable
private fun Insets(content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize().systemBarsPadding()) { content() }
}

private fun NavHostController.switchLiteTab(tab: LiteTab) {
    navigate(tab.route) {
        popUpTo(graph.findStartDestination().id) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}

/** 아래 탭 줄(시안 — 옅은 바닥 · 위 선 · 러닝 / 내 정보) */
@Composable
internal fun LiteTabBar(selected: LiteTab, onSelect: (LiteTab) -> Unit, modifier: Modifier = Modifier) {
    val c = Lite.colors
    Column(modifier.fillMaxWidth().background(c.tabBar).testTag("lite-tab-bar")) {
        Spacer(Modifier.fillMaxWidth().height(1.dp).background(c.line))
        Row(Modifier.fillMaxWidth().navigationBarsPadding().height(66.dp)) {
            LiteTabItem(StepUpIcons.TabRun, stringResource(R.string.lsh_tab_run), selected == LiteTab.RUN, "lite-tab-run", Modifier.weight(1f)) {
                onSelect(LiteTab.RUN)
            }
            LiteTabItem(Icons.Outlined.Person, stringResource(R.string.lsh_tab_me), selected == LiteTab.ME, "lite-tab-me", Modifier.weight(1f)) {
                onSelect(LiteTab.ME)
            }
        }
    }
}

@Composable
private fun LiteTabItem(icon: ImageVector, label: String, on: Boolean, tag: String, modifier: Modifier, onClick: () -> Unit) {
    val c = Lite.colors
    val tint = if (on) c.blue else c.tabIdle
    Column(
        modifier.fillMaxSize().feedbackClickable(cue = FeedbackCue.Tap, role = Role.Tab, onClick = onClick)
            .semantics(mergeDescendants = true) { selected = on }.testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = androidx.compose.foundation.layout.Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
        Spacer(Modifier.height(4.dp))
        Text(label, style = liteText(11.sp, tint, FontWeight.SemiBold, 1.1f))
    }
}

/** 판 바꾸기 — 폰에 적은 판만 바꾼다(계정 · 기록은 그대로). 뿌리(StepUpRoot)가 그 값을 보고 PRO · LITE 셸을 바꿔 그린다 */
object LiteSwitch {
    /**
     * 판을 바꾼다 — 바꿀 수 없으면([blocked]) false. 2026-12-01 라이트 점검:
     * - 크루 · 번개 대기실(출발 전)에 있으면 먼저 나온다 — 다른 판으로 간 뒤에도 그 방에 남아 출발 인원에 세어지고 러닝은 켜지지 않던 것.
     *   나오지 못했으면(이 방의 러닝을 켜는 중) 바꾸지 않는다.
     * - 앞 판의 알림 대상(아직 열지 않은 글 · 번개 · 방 · 크루 · 채팅)은 지운다 — 다른 판의 화면에서 엉뚱한 곳을 열지 않게.
     * - 프로로 바꾸면 그때 한 번 프로 경제를 맞춘다(라이트 동안은 하지 않는다 — EditionGate).
     */
    suspend fun to(edition: Edition): Boolean {
        val crew = ServiceLocator.crewRepository
        if (blocked(com.stepup.android.service.WalkSessionService.state.value.isActive, crew.party.value.phase)) return false
        if (crew.party.value.phase == com.stepup.android.data.repo.PartyPhase.LOBBY) {
            crew.leaveLobby()
            if (crew.party.value.phase != com.stepup.android.data.repo.PartyPhase.IDLE) return false
        }
        com.stepup.android.core.InviteLinks.consumePush()
        com.stepup.android.core.InviteLinks.consumeChat()
        com.stepup.android.core.InviteLinks.consume()
        ServiceLocator.userPrefs.setEdition(edition)
        if (edition == Edition.PRO) ServiceLocator.refreshEconomyInBackground()
        return true
    }

    /**
     * 지금은 바꾸지 않는다 — 달리는 중(러닝 화면이 사라지지 않게) · 함께 뛰기가 출발했다(카운트다운 · 달리는 중 — 방을 나오면 출발을 놓친다).
     * 출발 전 대기실은 막지 않는다([to] 가 나온 뒤 바꾼다)
     */
    fun blocked(runActive: Boolean, partyPhase: com.stepup.android.data.repo.PartyPhase): Boolean =
        runActive || partyPhase == com.stepup.android.data.repo.PartyPhase.COUNTDOWN ||
            partyPhase == com.stepup.android.data.repo.PartyPhase.RUNNING
}

/** 지금 로그인 · 라이트 값이 바뀌면(로그아웃) 앞 계정의 라이트 값을 비운다 — StepUpRoot 가 부른다 */
@Composable
internal fun LiteAccountWatch(loginMethod: String?) {
    LaunchedEffect(loginMethod) {
        if (loginMethod.isNullOrEmpty()) LiteRepository.shared.forgetAccount()
    }
}

/** 라이트 숫자 — 화면이 함께 읽는다(아직 못 읽었거나 서버에 라이트가 없으면 null) */
@Composable
internal fun rememberLiteMe() = remember { LiteRepository.shared.me }.collectAsStateWithLifecycle()

@Composable
internal fun rememberLiteMissing() = remember { LiteRepository.shared.missing }.collectAsState()
