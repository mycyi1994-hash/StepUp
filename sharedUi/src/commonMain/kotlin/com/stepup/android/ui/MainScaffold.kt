package com.stepup.android.ui

import kotlinx.datetime.toLocalDateTime
import kotlinx.coroutines.IO
import com.stepup.android.ui.screens.community.crew.openCrewRoom
import com.stepup.android.ui.screens.community.home.openCrewHome
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map

import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.statusBarsPadding
import com.stepup.android.ui.components.MainHeader
import com.stepup.android.ui.theme.StepUpDesign
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import com.stepup.android.ui.experience.*
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Inventory2
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.outlined.Settings
import com.stepup.android.ui.screens.customize.RunnerMarketScreen
import com.stepup.android.ui.screens.customize.CustomizeScreen
import com.stepup.android.ui.components.StepUpIcons
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import kotlinx.coroutines.launch
import com.stepup.android.core.blocked
import com.stepup.ui.res.*
import com.stepup.android.ui.components.showToast
import com.stepup.android.core.InviteLinks
import com.stepup.android.core.AppServices
import com.stepup.android.ui.components.HairlineDivider
import com.stepup.android.ui.components.NightCanvas
import com.stepup.android.ui.guide.GuideOverlay
import com.stepup.android.ui.guide.GuideTour
import com.stepup.android.ui.guide.guideTarget
import com.stepup.android.ui.screens.community.CommunityScreen
import com.stepup.android.ui.screens.community.CrewBoardScreen
import com.stepup.android.ui.screens.community.crew.crewGraph
import com.stepup.android.ui.screens.community.chat.chatGraph
import com.stepup.android.ui.screens.community.home.crewHomeGraph
import com.stepup.android.ui.screens.coaching.coachingGraph
import com.stepup.android.ui.screens.community.chat.openChatRoom
import com.stepup.android.ui.screens.community.FlashRunDetailScreen
import com.stepup.android.ui.screens.community.FocusedCommentSheetHost
import com.stepup.android.ui.screens.community.PartyLobbyScreen
import com.stepup.android.ui.screens.community.PostComposeScreen
import com.stepup.android.ui.screens.events.EventsScreen
import com.stepup.android.ui.screens.events.NewsScreen
import com.stepup.android.ui.screens.home.HomeScreen
import com.stepup.android.ui.screens.gacha.MysteryBoxScreen
import com.stepup.android.ui.screens.market.MarketModelScreen
import com.stepup.android.ui.screens.items.ItemsScreen
import com.stepup.android.ui.screens.items.SneakerDetailScreen
import com.stepup.android.ui.screens.items.SneakerDexScreen
import com.stepup.android.ui.screens.notifications.NotificationsScreen
import com.stepup.android.ui.screens.profile.AchievementsScreen
import com.stepup.android.ui.screens.profile.AnalyticsScreen
import com.stepup.android.ui.screens.profile.HistoryMapScreen
import com.stepup.android.ui.screens.map.MapScreen
import com.stepup.android.ui.screens.profile.ProfileScreen
import com.stepup.android.ui.screens.rewards.WalletScreen
import com.stepup.android.ui.screens.settings.ConnectedAccountsScreen
import com.stepup.android.ui.screens.settings.LanguageScreen
import com.stepup.android.ui.screens.settings.ThemeScreen
import com.stepup.android.ui.screens.settings.NotificationSettingsScreen
import com.stepup.android.ui.screens.settings.PrivacyScreen
import com.stepup.android.ui.screens.settings.SupportScreen
import com.stepup.android.ui.screens.splash.SplashScreen
import com.stepup.android.ui.screens.walk.CourseHubScreen
import com.stepup.android.ui.screens.walk.RunScreen
import com.stepup.android.ui.theme.Carbon
import com.stepup.android.ui.theme.Night
import com.stepup.android.ui.theme.Slate
import com.stepup.android.ui.theme.VoltText



/**
 * 하단 목적지 탭은 다섯이다 — 러닝 / 신발 / 뽑기 / 커뮤니티 / 내 정보(신발 화면 확정안 2026-09-28).
 * 뽑기는 가운데 독립 탭이고, 신발 탭 위의 글자 탭은 내 신발 · 신발 보관함이다.
 *
 * 예전의 뉴스 · 마켓 · 이벤트 탭은 없어진 것이 아니라 자리를 옮겼다.
 *
 *   * 뉴스(대회·건강 소식) → 러닝 안의 "소식"
 *   * 이벤트(챌린지·미션) → 러닝 안의 "챌린지"
 *   * 마켓(스토어·NFT 마켓·보관함) → 꾸미기 안의 "러너 마켓" · "신발 보관함"
 *
 * 길 이름("news" · "events" · "items")은 그대로라, 알림이나 다른 화면에서
 * 그 자리로 가는 이동은 전처럼 동작한다.
 */
private val bottomTabs get() = AppChromePolicy.tabs

/**
 * 하위 화면이 어느 탭 밑에 있는가.
 *
 * 소식을 보고 있으면 러닝 탭에 불이 들어와 있어야 "지금 러닝 안에 있다"가
 * 읽힌다. 불이 꺼지면 사용자는 길을 잃은 것처럼 느낀다.
 */
fun parentTabOf(route: String?): Screen? = AppChromePolicy.destination(route)?.parent






@Composable
fun MainScaffold(
    startTour: Boolean = false,
    initialTab: Screen = Screen.Run,
    initialRoute: String = initialTab.route,
) {
    // 내가 붙인 신발 이름(2026-10-17) — 신발 이름을 쓰는 모든 화면이 같은 값을 본다
    val nicknames by AppServices.userPrefs.shoeNicknames.collectAsState(initial = emptyMap())
    androidx.compose.runtime.CompositionLocalProvider(com.stepup.android.ui.components.LocalShoeNicknames provides nicknames) {
        MainScaffoldContent(startTour, initialTab, initialRoute)
    }
}

@Composable
private fun MainScaffoldContent(
    startTour: Boolean,
    initialTab: Screen,
    initialRoute: String,
) {
    RunFeedback()
    val motion = LocalMotion.current
    val scope = rememberCoroutineScope()

    // 첫 사용 안내(시작·로그인·첫 사용 v1 시안 02)는 한 장짜리 시트다 — 아래 FirstGuideSheet. 예전 스포트라이트 투어는 시작하지 않는다.
    // 고른 뒤에는 이 화면에서 다시 열지 않는다("봤음"을 적기 전에 다시 그려져도)
    var firstGuideClosed by rememberSaveable { mutableStateOf(false) }
    // Browsing the app never prompts for run permissions. Start passive tracking only when already allowed.
    LaunchedEffect(Unit) {
        if (com.stepup.android.ui.StepPermissions.hasActivityRecognition()) {
            AppServices.stepRepository.startTracking()
            // 앱이 꺼진 동안의 걸음(구글 Play 서비스 기록)을 오늘 · 지난 날에 채운다 — 걸음 기록을 처음 켜는 것도 여기
            runCatching { AppServices.onStepTrackingStarted() }
        }
    }

    val navController = rememberNavController()

    // 앱이 죽어 멈춘 러닝이 있으면 묻는다. 저장하던 중에 죽었으면 묻지 않고 다시 저장한다.
    // 걸음 권한이 없으면 러닝 서비스를 띄울 수 없으므로(안드로이드 14 건강 서비스) 권한이 있을 때만.
    LaunchedEffect(Unit) { com.stepup.android.core.AppServices.run.checkRecovery() }
    val pendingRun by com.stepup.android.core.AppServices.run.recovery.collectAsState()
    // 지금 로그인한 계정 — 다른 계정(또는 로그인 전)에서 멈춘 러닝은 이어 달리지 않고 저장만 한다
    var currentOwner by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(pendingRun) {
        currentOwner = runCatching { AppServices.sessionHolder.recordingOwner() }.getOrNull()
    }
    // WEB3 지갑 고르기(2026-10-18) — 앱의 "지갑 연결" 버튼은 모두 이 창을 연다(MetaMask · OKX · Rabby, GIWA 준비 중)
    var walletPicker by rememberSaveable { mutableStateOf(false) }
    // 스토어 판(WEB3 = false)에는 지갑 연결이 없다 — 여는 버튼도 숨기지만, 혹시 남은 길이 있어도 창을 열지 않는다
    if (walletPicker && com.stepup.android.core.AppBuild.WALLET_LINK) com.stepup.android.ui.screens.rewards.WalletConnectSheet(onDismiss = { walletPicker = false })

    pendingRun?.takeIf { currentOwner != null }?.let { checkpoint ->
        if (com.stepup.android.ui.StepPermissions.hasActivityRecognition()) {
            if (checkpoint.phase == com.stepup.android.service.RunCheckpointPhase.SETTLING) {
                LaunchedEffect(checkpoint.state.startedAt) {
                    com.stepup.android.core.AppServices.run.recover(finish = true)
                }
            } else {
                // 라이트에서 남은 러닝(2026-12-01 라이트 점검) — 프로 화면에서 이어 달리지 않고 라이트 기록에 저장만 한다(라이트가 프로 것을
                // 다루는 방식과 같다). 저장한 뒤 프로 러닝 화면으로 가지 않는다 — 결과는 라이트 기록에 있다
                val liteLeft = checkpoint.state.edition == com.stepup.android.domain.RunEdition.LITE
                RunRecoveryDialog(
                    checkpoint = checkpoint,
                    sameAccount = checkpoint.state.recordingOwner == currentOwner,
                    lite = liteLeft,
                    onResume = {
                        com.stepup.android.core.AppServices.run.recover(finish = false)
                        navController.navigate(Routes.RUN)
                    },
                    onFinish = {
                        com.stepup.android.core.AppServices.run.recover(finish = true)
                        if (!liteLeft) navController.navigate(Routes.RUN)
                    },
                )
            }
        }
    }

    // 로그인이 필요해 멈췄던 초대 — 로그인하고 새로 열린 앱 화면이면 알림함에서 그 초대를 다시 보인다(자동 수락 없음)
    val scaffoldOpenedAt = remember { com.stepup.android.domain.monotonicMillis() }
    val reopenInvite by AppServices.notificationRepository.inviteAfterSignIn.collectAsState()
    LaunchedEffect(reopenInvite) {
        val request = reopenInvite ?: return@LaunchedEffect
        if (request.requestedAt < scaffoldOpenedAt) navController.navigate(Routes.NOTIFICATIONS) { launchSingleTop = true }
    }

    // 크루 채팅 알림(crew-chat/<id>)으로 들어왔으면 그 방을 연다 — 지금 멤버가 아니면 방이 32 로 넘긴다
    val pendingChat by InviteLinks.pendingChat.collectAsState()
    LaunchedEffect(pendingChat) {
        val crewId = pendingChat ?: return@LaunchedEffect
        navController.openChatRoom(crewId)
        InviteLinks.consumeChat()
    }

    // 초대 링크(stepupcrew.com/c/...)나 크루 알림으로 들어왔으면 그 크루 화면을 연다
    val pendingCrew by InviteLinks.pendingCrew.collectAsState()
    LaunchedEffect(pendingCrew) {
        val crewId = pendingCrew ?: return@LaunchedEffect
        // 크루 명함형(2026-09-28) — 크루의 첫 화면은 상세(게시판 · 같이 달리기는 상세 안에서)
        navController.navigate(com.stepup.android.ui.screens.community.crew.CrewRoutes.detail(crewId))
        // 크루장의 가입 신청 알림(crew/<id>/requests)은 상세 위에 신청 목록까지 연다 — 뒤로 가면 크루 상세
        if (InviteLinks.pendingCrewRequests) {
            navController.navigate(com.stepup.android.ui.screens.community.crew.CrewRoutes.requests(crewId))
        }
        InviteLinks.consume()
    }

    // 글 · 번개 · 대기실 알림(post/<id> · flash/<id> · room/<크루>/<방>, 서버 0087 · 0088)으로 들어왔으면 그 자리를 연다.
    // 글은 글 상세(댓글 포함 — 볼 수 없는 글이면 상세가 알린다), 번개는 번개 상세, 대기실은 함께 뛰기 목록에서 방을 고른 것과 같은 길
    val pendingPush by InviteLinks.pendingPush.collectAsState()
    LaunchedEffect(pendingPush) {
        when (val target = pendingPush ?: return@LaunchedEffect) {
            // 같은 화면에 다른 글 · 다른 방이 열려 있으면 걷고 연다(같은 것이면 그대로 — 점검 2026-11-17 #6)
            is InviteLinks.PushTarget.Post -> navController.openReplacingSame(
                Routes.storyDetail(target.postId), Routes.STORY_DETAIL, mapOf("postId" to target.postId),
            )
            is InviteLinks.PushTarget.Flash -> navController.openReplacingSame(
                Routes.flashDetail(target.postId), Routes.FLASH_DETAIL, mapOf("postId" to target.postId),
            )
            // 대기실은 열리자마자 그 방에 들어간다 — 이 폰이 이미 그 방에 있을 때만 바로 열고, 아니면 그 크루의 열린 대기실 목록
            // (보기만 — 방을 골라 눌러야 들어간다). 링크 하나로 남의 방에 들어가 내 대기실에서 나오지 않게(2026-11-22 보안 점검)
            is InviteLinks.PushTarget.Room -> {
                val party = AppServices.crewRepository.party.value
                if (InviteLinks.opensRoomDirectly(target, party.crewId, party.partyId)) {
                    navController.openReplacingSame(
                        Routes.room(target.crewId, target.partyId), Routes.LOBBY,
                        mapOf("crewId" to target.crewId, "party" to target.partyId),
                    )
                } else {
                    navController.openReplacingSame(Routes.crewRooms(target.crewId), Routes.CREW_ROOMS, mapOf("crewId" to target.crewId))
                }
            }
            // 아이템 도착(ITEM_GRANTED) · 보상 이벤트 시작(REWARD_EVENT) — 그 탭으로(0106)
            InviteLinks.PushTarget.Bag -> navController.switchTab(Screen.Bag)
            InviteLinks.PushTarget.RunTab -> navController.switchTab(Screen.Run)
            // 거래소 매물을 돌려받음(MARKET_RECLAIMED) — 신발 탭, 업데이트 보상(UPDATE_REWARD) — 신발 뽑기(0112)
            InviteLinks.PushTarget.Shoes -> navController.switchTab(Screen.Customize)
            InviteLinks.PushTarget.Draw -> navController.switchTab(Screen.Draw)
        }
        InviteLinks.consumePush()
    }

    val backStack by navController.currentBackStackEntryAsState()
    val currentRoute = backStack?.destination?.route
    val chrome = AppChromePolicy.destination(currentRoute)
    // 러닝 탭(앱의 첫 화면) · 시작 흐름 · 크루 대기실이 화면에 있는 동안 위치를 미리 잡아 둔다 — 러닝을 누를 때 GPS 가 이미 잡혀 있게
    com.stepup.android.ui.components.RunLocationWarmup(enabled = AppChromePolicy.warmsLocation(currentRoute))
    // 뽑기 요청 · 상자 열기 · 결과 · 확인은 화면을 다 쓴다 — 그동안만 공통 머리 · 하단 탭을 걷는다
    val immersive = AppChromePolicy.immersiveAt(currentRoute)
    val showBar = chrome?.showBottomBar == true && !immersive
    val balanceFlow = remember { AppServices.rewardRepository.balance.map<Double, Double?> { it } }
    val balance by balanceFlow.collectAsState(initial = null)
    var wardrobeSetting by rememberSaveable {
        mutableStateOf(com.stepup.android.ui.components.RunnerSetting.Wardrobe)
    }
    // 홈 바탕 사진(HomePhotos.all 의 순번)
    var homePhoto by rememberSaveable {
        mutableIntStateOf(com.stepup.android.ui.components.HomePhotos.initial())
    }
    var profileSetting by rememberSaveable {
        mutableStateOf(com.stepup.android.ui.components.ProfileBackgrounds.settings.random())
    }
    // S2 날씨 풍경 — 설정에서 켠 사람만. 홈에 올 때 날씨를 (30분에 한 번까지) 묻고 맞는 풍경을 고른다.
    val weatherOn by AppServices.userPrefs.weatherBackground.collectAsState(initial = false)
    val weather by com.stepup.android.data.weather.WeatherBackground.scene.collectAsState()
    val weatherPick = weather.takeIf { weatherOn }
    LaunchedEffect(weatherOn, currentRoute) {
        if (!weatherOn) com.stepup.android.data.weather.WeatherBackground.clear()
        else if (currentRoute == Screen.Run.route) com.stepup.android.data.weather.WeatherBackground.refresh()
    }
    LaunchedEffect(weatherPick) {
        weatherPick?.let { homePhoto = com.stepup.android.ui.components.HomePhotos.forWeather(it, homePhoto) }
    }
    var previousRoute by remember { mutableStateOf<String?>(null) }
    // 러닝 탭을 떠날 때 돌아와서 보일 사진을 미리 골라 뒤에서 풀어 둔다 — 돌아오는 순간 큰 사진(780×1200)을
    // 화면 스레드에서 풀면 탭 넘김 첫 프레임이 끊긴다
    var upcomingPhoto by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(currentRoute) {
        if (currentRoute != null) {
            val tabs = listOf(Screen.Customize.route, Screen.Draw.route, Screen.Community.route, Screen.Profile.route)
            if (currentRoute == Screen.Run.route && previousRoute in tabs) {
                // 미리 풀기가 아직 안 끝났으면 그 사진을 기다리지 않고(화면 스레드가 멈춘다) 지금 사진을 그대로 둔다
                val ready = upcomingPhoto?.takeIf {
                    (weatherPick == null || com.stepup.android.ui.components.HomePhotos.all[it].suits(weatherPick)) &&
                        com.stepup.android.ui.components.RasterCache.isReady(com.stepup.android.ui.components.HomePhotos.all[it].res)
                }
                if (ready != null) {
                    homePhoto = ready
                } else if (weatherPick != null && !com.stepup.android.ui.components.HomePhotos.all[homePhoto].suits(weatherPick)) {
                    homePhoto = com.stepup.android.ui.components.HomePhotos.shuffle(homePhoto, weatherPick)
                }
                upcomingPhoto = null
            } else if (previousRoute == Screen.Run.route && currentRoute in tabs) {
                val next = com.stepup.android.ui.components.HomePhotos.shuffle(homePhoto, weatherPick)
                upcomingPhoto = next
                com.stepup.android.ui.components.RasterCache.prewarm(com.stepup.android.ui.components.HomePhotos.all[next].res)
            }
            previousRoute = currentRoute
        }
    }
    // 자주 여는 탭의 큰 그림(내 정보 패스 사진 · 뽑기 상자)은 첫 화면이 뜬 뒤 뒤에서 미리 풀어 둔다
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(1_500)
        com.stepup.android.ui.components.RasterCache.prewarm(
            Res.drawable.home_banner_blue_night,
            Res.drawable.draw_box_closed_free,
            Res.drawable.draw_box_closed_premium,
        )
    }
    val wardrobeScene = wardrobeSetting.takeIf {
        it in com.stepup.android.ui.components.WardrobeBackgrounds.settings
    } ?: com.stepup.android.ui.components.RunnerSetting.Wardrobe
    // 배경음은 스댕이 방에서만 튼다(배치표 2026-11-26 — PupScreen). 예전 장면 환경음(강 · 테라스)은 뺐다

    Box(Modifier.fillMaxSize()) {
    // UI 최종 통합안(2026-10-25) — 화면 바닥은 다크 #070B14 · 라이트 #F2F2F7 한 장(번지는 빛 · 사진 무대 없이). 사진은 화면 안 카드에만.
    // 뽑기 탭만 자기 무대(상자 위 빛)를 둔다
    if (currentRoute == Routes.MYSTERY_BOX) {
        com.stepup.android.ui.screens.gacha.DrawBackdrop(Modifier.fillMaxSize())
    } else {
        com.stepup.android.ui.components.StepUpBackground(
            Modifier.testTag(
                when (currentRoute) {
                    Screen.Customize.route -> "shoes-backdrop"
                    Screen.Community.route -> "community-backdrop"
                    Screen.Profile.route -> "profile-backdrop"
                    in com.stepup.android.ui.screens.coaching.CoachingRoutes.ALL -> "coaching-backdrop"
                    else -> "app-backdrop"
                },
            ),
        )
    }
    val unreadNotifications by AppServices.notificationRepository.unreadCount
        .collectAsStateWithLifecycle(initialValue = 0)
    Scaffold(
        containerColor = Color.Transparent,
        topBar = {
            // 뽑기의 결과 확인 · 상자 열기 · 결과 동안(immersive)도 로고 · 잔액 머리는 둔다 — 하단 탭만 걷는다(신발 뽑기 디자인 04–08 · 19)
            // UI 최종 통합안(2026-10-25) — 머리는 탭마다: 러닝 = 로고 · SUP · 알림, 신발 = 로고 · SUP, 내 정보 = 로고 · 설정 톱니,
            // 커뮤니티(함께 뛰기)는 화면이 자기 머리(원 버튼 · 큰 제목)를 그린다. 뽑기는 예전 그대로(로고 · SUP · 알림)
            if (chrome?.header == AppChromePolicy.Header.Main && currentRoute != Screen.Community.route) {
                val profile = currentRoute == Screen.Profile.route
                MainHeader(
                    balance = balance,
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    modifier = Modifier.statusBarsPadding().padding(start = 20.dp, end = 8.dp),
                    balanceModifier = Modifier.guideTarget(GuideTour.Targets.HOME_TOKEN),
                    // 알림함은 내 정보 아래 화면이다
                    unread = unreadNotifications,
                    onOpenNotifications = if (currentRoute == Screen.Customize.route) null else {
                        { navController.navigate(Routes.NOTIFICATIONS) { launchSingleTop = true } }
                    },
                    showBalance = !profile,
                    trailing = if (profile) {
                        {
                            com.stepup.android.ui.components.CircleIconButton(
                                androidx.compose.material.icons.Icons.Outlined.Settings,
                                org.jetbrains.compose.resources.stringResource(Res.string.profile_tab_settings),
                                onClick = { navController.navigate(Routes.SETTINGS) { launchSingleTop = true } },
                                modifier = Modifier.testTag("header-settings"),
                            )
                        }
                    } else null,
                )
            } else if (currentRoute == Screen.Community.route) {
                androidx.compose.foundation.layout.Spacer(Modifier.statusBarsPadding())
            }
        },
        bottomBar = {
            AnimatedVisibility(
                visible = showBar,
                enter = slideInVertically { it } + fadeIn(),
                exit = slideOutVertically { it } + fadeOut(),
            ) {
                VoltNavBar(navController, currentRoute)
            }
        },
    ) { innerPadding ->
        NavHost(
            navController = navController,
            startDestination = initialRoute,
            modifier = Modifier.padding(innerPadding).consumeWindowInsets(innerPadding),
            enterTransition = { fadeIn(tween(motion.duration(180))) + slideInHorizontally(tween(motion.duration(220))) { if (motion.reduced) 0 else it / 18 } },
            exitTransition = { fadeOut(tween(motion.duration(140))) },
            popEnterTransition = { fadeIn(tween(motion.duration(180))) },
            popExitTransition = { fadeOut(tween(motion.duration(140))) + slideOutHorizontally(tween(motion.duration(220))) { if (motion.reduced) 0 else it / 18 } },
        ) {
            composable(Screen.Run.route) {
                HomeScreen(
                    onStartRun = {
                        // 달리던 러닝이 있으면 그 러닝으로. 아니면 시작 메뉴(시안 U01)에서 고른다
                        if (com.stepup.android.core.AppServices.runActive().value) {
                            navController.navigate(Routes.RUN_NOW)
                        } else {
                            navController.navigate(Routes.RUN_MENU)
                        }
                    },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    onOpenNews = { navController.navigate(Routes.NEWS) },
                    onOpenCustomize = { navController.switchTab(Screen.Customize) },
                    // 기록 보기 · 코스 찾기(2026-09-29 메인 시안) — 기존 내 러닝 기록 · 코스 목록
                    onOpenRecords = { navController.navigate(Routes.RECORDS) { launchSingleTop = true } },
                    onOpenCourses = { navController.navigate(Routes.COURSES) { launchSingleTop = true } },
                    onOpenShoe = { id -> navController.navigate(Routes.sneaker(id)) },
                    onOpenItems = { navController.switchTab(Screen.Bag) },
                    onOpenPup = if (com.stepup.android.ui.screens.pup.PupFeature.shown(AppServices.pup.state.collectAsStateWithLifecycle().value, AppServices.pup.economy.collectAsStateWithLifecycle().value)) ({ navController.navigate(Routes.PUP) }) else null,
                )
            }
            composable(Routes.MYSTERY_BOX) {
                // 신발 뽑기(2026-09-28 전달본 "신발 뽑기 디자인" 26장) — 모두 무료. 수 · 연결 상태 · 결과는 서버(draw_status · draw_free ·
                // premium_draw)가 정한다. 하단 가운데 뽑기 탭의 첫 화면이라 공통 머리(로고 · 잔액) · 하단 탭 아래에 무료 · 상급 글자 탭을 둔다.
                val drawVm: com.stepup.android.ui.screens.gacha.DrawViewModel =
                    androidx.lifecycle.viewmodel.compose.viewModel(factory = com.stepup.android.ui.screens.gacha.DrawViewModel.Factory)
                val drawState by drawVm.state.collectAsStateWithLifecycle()
                val drawFlow by drawVm.flow.collectAsStateWithLifecycle()
                val drawPending by drawVm.pending.collectAsStateWithLifecycle()
                val drawNotice by drawVm.notice.collectAsStateWithLifecycle()
                // 결과 확인 중 · 상자 열기 · 결과 · 지연 확인 동안은 하단 탭을 걷는다(로고 · 잔액 머리는 그대로) — 메인으로 돌아오거나
                // 탭을 떠나면 하단 탭이 돌아온다
                val drawImmersive = drawFlow != com.stepup.android.ui.screens.gacha.DrawFlow.Home
                DisposableEffect(drawImmersive) {
                    AppChromePolicy.immersive = drawImmersive
                    onDispose { AppChromePolicy.immersive = false }
                }
                // 상자 현황(경제 4판, 서버 0116 box_status) — 메인의 "상자 받는 곳" 줄. 로그인 전 · 예전 서버면 null(줄이 없다)
                val boxStatus by AppServices.shoeRules.boxes.collectAsStateWithLifecycle()
                val boxScope = rememberCoroutineScope()
                // 지갑 페이지에서 연결하고 오거나 러닝을 마치고 오면 수가 바뀌어 있다 — 돌아올 때마다 다시 읽는다(상자 현황도)
                androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
                    drawVm.refresh()
                    if (AppServices.economyApi.isConfigured) {
                        boxScope.launch { runCatching { AppServices.shoeRules.refreshBoxes() } }
                    }
                    onPauseOrDispose { }
                }
                // 21 — 신발 탭(내 신발)으로. 받은 신발이 있으면 그 신발을 고른 채로(착용은 바꾸지 않는다)
                val openShoes: (Long?) -> Unit = { shoeId ->
                    navController.switchTab(Screen.Customize)
                    if (shoeId != null) {
                        runCatching { navController.getBackStackEntry(Screen.Customize.route) }.getOrNull()
                            ?.savedStateHandle?.set(RECEIVED_SHOE_KEY, shoeId)
                    }
                }
                val drawScope = rememberCoroutineScope()
                // 2026-10-26 — 뽑기는 신발 탭 안의 글자 탭(내 신발 · 보관함 · 뽑기). 뽑기 흐름(상자 열기 · 결과) 동안은 걷는다
                Column(Modifier.fillMaxSize()) {
                if (!drawImmersive) {
                    com.stepup.android.ui.components.S2ShoesSections(
                        com.stepup.android.ui.components.ShoeSection.DRAW,
                        onSelect = { picked ->
                            if (picked != com.stepup.android.ui.components.ShoeSection.DRAW) {
                                navController.switchTab(Screen.Customize)
                                runCatching { navController.getBackStackEntry(Screen.Customize.route) }.getOrNull()
                                    ?.savedStateHandle?.set(SHOE_SECTION_KEY, picked.name)
                            }
                        },
                    )
                }
                // 뽑기 결과의 "재료로 쓰면 ○○ +N%" — 그 신발을 골라 둔 강화 화면으로(결과는 닫는다)
                androidx.compose.runtime.CompositionLocalProvider(
                    com.stepup.android.ui.screens.gacha.LocalOpenForgeWith provides { target: Long, material: Long ->
                        drawVm.closeResult()
                        navController.navigate(Routes.sneakerUpgrade(target, material)) { launchSingleTop = true }
                    },
                ) {
                com.stepup.android.ui.screens.gacha.MysteryBoxScreen(
                    modifier = Modifier.weight(1f),
                    boxes = boxStatus,
                    state = drawState,
                    flow = drawFlow,
                    pending = drawPending,
                    notice = drawNotice,
                    actions = remember(drawVm) {
                        com.stepup.android.ui.screens.gacha.DrawActions(
                            // 불러오기 실패 시트의 "내 신발로 돌아가기" — 신발 탭으로(뽑기는 이제 하단 탭이라 뒤로 쌓이지 않는다)
                            onBack = { navController.switchTab(Screen.Customize) },
                            onDraw = drawVm::draw,
                            onDrawMany = drawVm::drawMany,
                            // 상급 뽑기의 지갑 연결은 웹 지갑 페이지에서 한다(서명 · 2단계 인증). 주소가 없으면 지갑 화면으로.
                            // 돌아와서 서버의 연결 여부가 바뀐 것을 읽었을 때만 연결 완료(08)를 보인다
                            onConnectWallet = {
                                drawVm.watchWalletLink()
                                walletPicker = true
                            },
                            onRetry = drawVm::refresh,
                            onCheckPending = drawVm::checkPending,
                            onLeaveFlow = drawVm::leaveFlow,
                            onFinishOpening = drawVm::finishOpening,
                            onCloseResult = drawVm::closeResult,
                            onOpenShoes = { shoeId ->
                                drawVm.closeResult()
                                openShoes(shoeId)
                            },
                            // 17 "러닝 시작" — 기존 자유 러닝 시작(러닝 중이면 그 러닝으로)
                            onStartRun = {
                                if (!com.stepup.android.core.AppServices.runActive().value) {
                                    com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                                    com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                                }
                                navController.navigate(Routes.RUN_NOW)
                            },
                            onNoticeDone = drawVm::consumeNotice,
                            // 상자를 산 뒤(서버 확인) — 뽑기 칸의 남은 수를 다시 읽는다
                            onBoxesBought = drawVm::refresh,
                            // 22 로그인 전 — 로그인 화면으로. 서버 설정이 없는 빌드는 로그인할 수 없어 누를 수 없는 버튼(null)
                            onSignIn = if (!AppServices.economyApi.isConfigured) null else ({
                                drawScope.launch {
                                    try {
                                        com.stepup.android.ui.components.returnToSignIn()
                                    } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) {
                                        showToast(Res.string.feed_save_failed)
                                    }
                                }
                            }),
                        )
                    },
                )
                }
                }
            }
            composable(Screen.Customize.route) { entry ->
                // 뽑기 결과의 "내 신발 보기"(21) — 받은 신발을 고른 채로 연다. 한 번 고르면 비운다
                val receivedShoe by entry.savedStateHandle.getStateFlow<Long?>(RECEIVED_SHOE_KEY, null)
                    .collectAsStateWithLifecycle()
                val openSection by entry.savedStateHandle.getStateFlow<String?>(SHOE_SECTION_KEY, null)
                    .collectAsStateWithLifecycle()
                CustomizeScreen(
                    focusShoeId = receivedShoe,
                    onFocusShoeShown = { entry.savedStateHandle[RECEIVED_SHOE_KEY] = null },
                    openSection = openSection?.let { name ->
                        com.stepup.android.ui.components.ShoeSection.entries.firstOrNull { it.name == name }
                    },
                    onOpenSectionShown = { entry.savedStateHandle[SHOE_SECTION_KEY] = null },
                    onBack = { navController.switchTab(Screen.Run) },
                    onChangeBackground = {
                        wardrobeSetting = com.stepup.android.ui.components.WardrobeBackgrounds.next(wardrobeScene)
                    },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    onOpenMarket = { navController.navigate(Routes.RUNNER_MARKET) },
                    onOpenVault = { navController.navigate(Routes.ITEMS) },
                    onOpenDex = { navController.navigate(Routes.SNEAKER_DEX) },
                    onOpenMarketModel = { key -> navController.navigate(Routes.marketModel(key)) },
                    onOpenSneaker = { id -> navController.navigate(Routes.sneaker(id)) },
                    onOpenDraw = { navController.switchTab(Screen.Draw) },
                )
            }
            composable(Routes.RUNNER_MARKET) {
                RunnerMarketScreen(
                    onBack = { navController.popBackStack() },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    onOpenModel = { key -> navController.navigate(Routes.marketModel(key)) },
                    onOpenVault = { navController.navigate(Routes.ITEMS) },
                )
            }
            composable(Screen.Community.route) {
                CommunityScreen(
                    onOpenLobby = { crewId -> navController.navigate(Routes.crewRun(crewId)) { launchSingleTop = true } },
                    onOpenNotifications = { navController.navigate(Routes.NOTIFICATIONS) },
                    onOpenRanking = { navController.navigate(Routes.RANKING) },
                    onOpenCrew = { crewId -> navController.navigate(Routes.crewBoard(crewId)) },
                    onCreateCrew = { resume ->
                        navController.navigate(
                            com.stepup.android.ui.screens.community.crew.CrewRoutes.draft(com.stepup.android.domain.CrewDraftMode.CREATE, resume = resume),
                        )
                    },
                    onWritePost = { crewId -> navController.navigate(Routes.postCompose(crewId)) },
                    onOpenFlash = { postId -> navController.navigate(Routes.flashDetail(postId)) },
                    onOpenMap = { navController.navigate(Routes.MAP) },
                    onOpenStory = { postId -> navController.navigate(Routes.storyDetail(postId)) },
                    onOpenStoryMap = { place ->
                        com.stepup.android.ui.screens.community.stories.StoryMapSeed.place = place
                        navController.navigate(Routes.STORY_MAP)
                    },
                    onWriteStory = { resume -> navController.navigate(Routes.storyCompose(resume = resume)) },
                    onOpenStoryLocation = { navController.navigate(Routes.STORY_LOCATION) },
                    onOpenStoryRegion = { navController.navigate(Routes.STORY_REGION) },
                    crewActions = com.stepup.android.ui.screens.community.crew.crewListActions(navController),
                    onOpenChat = { crewId -> navController.openChatRoom(crewId) },
                    // 모집 중(2026-10-26 함께 뛰기 한 탭) — 고른 크루 대기실 · 새 크루 대기실 · 번개러닝 모집 글
                    onOpenRoom = { crewId, id -> navController.navigate(Routes.room(crewId, id)) { launchSingleTop = true } },
                    onCreateCrewRoom = { crewId -> navController.navigate(Routes.crewRoomNew(crewId)) { launchSingleTop = true } },
                    onCreateFlash = { navController.navigate(Routes.postCompose("", flash = true)) { launchSingleTop = true } },
                    // 번개러닝 목록의 "들어가기" · "번개러닝 열기"(2026-12-01) — 그 번개의 대기실
                    onOpenFlashLobby = { postId -> navController.navigate(Routes.flashLobby(postId)) { launchSingleTop = true } },
                    // 크루 탭(2026-12-01 리디자인) — 크루가 없으면 크루 찾기, 있으면 내 크루의 예정 러닝
                    crewContent = {
                        val crewNav = com.stepup.android.ui.screens.community.crew.crewListActions(navController)
                        com.stepup.android.ui.screens.community.CrewTabV3(
                            onOpenCrew = crewNav.onOpenCrew,
                            onOpenCrewHome = { id -> navController.openCrewHome(id) },
                            onCreateCrew = {
                                navController.navigate(
                                    com.stepup.android.ui.screens.community.crew.CrewRoutes.draft(com.stepup.android.domain.CrewDraftMode.CREATE),
                                )
                            },
                            onOpenRun = { id -> navController.navigate(Routes.crewRoomNew(id)) { launchSingleTop = true } },
                            onOpenRoom = { id, party, preview -> navController.openCrewRoom(id, party, preview) },
                        )
                    },
                )
            }
            composable(
                route = Routes.STORY_DETAIL,
                arguments = listOf(navArgument("postId") { type = NavType.LongType }),
            ) {
                com.stepup.android.ui.screens.community.stories.StoryDetailScreen(
                    onBack = { navController.popBackStack() },
                    onOpenPlace = { place ->
                        com.stepup.android.ui.screens.community.stories.StoryMapSeed.place = place
                        navController.navigate(Routes.STORY_MAP)
                    },
                    onEdit = { postId -> navController.navigate(Routes.storyCompose(edit = postId)) },
                )
            }
            composable(
                route = Routes.STORY_COMPOSE,
                arguments = listOf(
                    navArgument("edit") { type = NavType.LongType; defaultValue = 0L },
                    navArgument("resume") { type = NavType.BoolType; defaultValue = false },
                ),
            ) {
                com.stepup.android.ui.screens.community.stories.StoryComposeScreen(
                    onBack = { navController.popBackStack() },
                    // 올린 뒤에는 목록으로 — 고친 글이면 그 글의 상세로 돌아간다
                    onDone = { navController.popBackStack() },
                    // 쓰던 글은 저장된 뒤다. 돌아오면(뒤로) 글쓰기가 그대로 있고, 새로 열면 "작성하던 글이 있어요"로 이어 쓴다
                    onStartRun = {
                        if (com.stepup.android.core.AppServices.runActive().value) {
                            navController.navigate(Routes.RUN_NOW)
                        } else {
                            navController.navigate(Routes.RUN_MENU)
                        }
                    },
                    onOpenRecords = { navController.navigate(Routes.RECORDS) },
                )
            }
            composable(Routes.STORY_MAP) { entry ->
                // 목록과 같은 뷰모델 — 범위 · 장소 필터를 함께 쓴다(커뮤니티 탭이 뒤에 있을 때)
                val owner = remember(entry) {
                    runCatching { navController.getBackStackEntry(Screen.Community.route) }.getOrNull() ?: entry
                }
                val stories: com.stepup.android.ui.screens.community.stories.StoriesViewModel =
                    androidx.lifecycle.viewmodel.compose.viewModel(
                        viewModelStoreOwner = owner,
                        factory = com.stepup.android.ui.screens.community.stories.StoriesViewModel.Factory,
                    )
                com.stepup.android.ui.screens.community.stories.StoryMapScreen(
                    viewModel = stories,
                    onBack = { navController.popBackStack() },
                    onOpenPost = { postId -> navController.navigate(Routes.storyDetail(postId)) },
                    onPlaceFeed = {
                        if (!navController.popBackStack(Screen.Community.route, inclusive = false)) navController.popBackStack()
                    },
                )
            }
            composable(Routes.STORY_LOCATION) {
                com.stepup.android.ui.screens.community.stories.StoryLocationScreen(
                    onBack = { navController.popBackStack() },
                    onChooseRegion = { navController.navigate(Routes.STORY_REGION) },
                )
            }
            composable(Routes.STORY_REGION) {
                com.stepup.android.ui.screens.community.stories.StoryRegionScreen(
                    onBack = { navController.popBackStack() },
                    // 고르면 목록으로 곧장 — 위치 안내 화면을 거쳐 왔어도 그 화면까지 닫는다
                    onChosen = {
                        if (!navController.popBackStack(Screen.Community.route, inclusive = false)) navController.popBackStack()
                    },
                )
            }
            composable(Routes.MAP) {
                MapScreen(
                    onBack = { navController.popBackStack() },
                    onOpenFlash = { postId -> navController.navigate(Routes.flashDetail(postId)) },
                    onOpenCourses = { navController.navigate(Routes.COURSES) },
                )
            }
            composable(Routes.ITEMS) {
                ItemsScreen(
                    onBack = { navController.popBackStack() },
                    onOpenSneaker = { id -> navController.navigate(Routes.sneaker(id)) },
                    onOpenDex = { navController.navigate(Routes.SNEAKER_DEX) },
                    onOpenDraw = { navController.switchTab(Screen.Draw) },
                    onOpenMarketModel = { key -> navController.navigate(Routes.marketModel(key)) },
                )
            }
            composable(
                route = Routes.MARKET_MODEL,
                arguments = listOf(
                    navArgument("faction") { type = NavType.StringType },
                    navArgument("rarity") { type = NavType.StringType },
                    navArgument("variant") { type = NavType.IntType },
                    navArgument("sell") {
                        type = NavType.LongType
                        defaultValue = 0L
                    },
                    navArgument("model") {
                        type = NavType.IntType
                        defaultValue = 0
                    },
                ),
            ) { entry ->
                MarketModelScreen(
                    faction = entry.savedStateHandle.get<String>("faction").orEmpty(),
                    rarity = entry.savedStateHandle.get<String>("rarity").orEmpty(),
                    variant = entry.savedStateHandle.get<Int>("variant") ?: 0,
                    modelId = entry.savedStateHandle.get<Int>("model")?.takeIf { it > 0 },
                    sellLocalId = entry.savedStateHandle.get<Long>("sell") ?: 0L,
                    onBack = { navController.popBackStack() },
                )
            }
            composable(Routes.NEWS) {
                NewsScreen(
                    onBack = { navController.popBackStack() },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                )
            }
            composable(Routes.EVENTS) {
                EventsScreen(
                    onBack = { navController.popBackStack() },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    onStartRun = {
                        com.stepup.android.domain.RunPlans.clear()
                        navController.navigate(Routes.RUN_NOW)
                    },
                    onOpenHistory = { navController.navigate(Routes.CHALLENGE_HISTORY) },
                )
            }
            composable(Screen.Bag.route) {
                com.stepup.android.ui.screens.items.BagScreen(
                    // 13차 S-357 — 러닝 아이템 시트의 "러닝 시작": 자유 러닝 시작(출발 전 신발 확인에서 아이템을 고른다)
                    onStartRun = {
                        if (!com.stepup.android.core.AppServices.runActive().value) {
                            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                            com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                        }
                        navController.navigate(Routes.RUN_NOW)
                    },
                    // 13차 S-439 — 신은 신발이 없으면 "신발 고르기" → 신발 탭
                    onOpenShoes = { navController.switchTab(Screen.Customize) },
                )
            }
            composable(Screen.Profile.route) { entry ->
                val nicknameSaved by entry.savedStateHandle.getStateFlow(Routes.NICKNAME_SAVED, false).collectAsState()
                ProfileScreen(
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    onOpenAnalytics = { navController.navigate(Routes.RECORDS) },
                    onOpenRun = { id -> navController.navigate(Routes.runRecord(id)) },
                    onOpenProfileEdit = { navController.navigate(Routes.PROFILE_EDIT) },
                    onOpenAchievements = { navController.navigate(Routes.ACHIEVEMENTS) },
                    onOpenPup = if (com.stepup.android.ui.screens.pup.PupFeature.shown(AppServices.pup.state.collectAsStateWithLifecycle().value, AppServices.pup.economy.collectAsStateWithLifecycle().value)) ({ navController.navigate(Routes.PUP) }) else null,
                    nicknameSaved = nicknameSaved,
                    onNicknameNoticeShown = { entry.savedStateHandle[Routes.NICKNAME_SAVED] = false },
                )
            }
            // 프로필 수정 — 닉네임을 실제로 저장한 뒤에만 내 정보에 "닉네임을 저장했어요"
            composable(Routes.PROFILE_EDIT) {
                com.stepup.android.ui.screens.profile.ProfileEditScreen(
                    onBack = { navController.popBackStack() },
                    onSaved = {
                        navController.previousBackStackEntry?.savedStateHandle?.set(Routes.NICKNAME_SAVED, true)
                        navController.popBackStack()
                    },
                )
            }
            // 설정 첫 목록 — 세 그룹(러닝과 알림 · 앱 사용 · 계정과 도움말)과 예전 목록에만 있던 길(더 보기 · 앱 정보)
            composable(Routes.SETTINGS) {
                com.stepup.android.ui.screens.settings.SettingsHomeScreen(
                    onBack = { navController.popBackStack() },
                    onOpenNotificationSettings = { navController.navigate(Routes.SETTINGS_NOTIFICATIONS) },
                    onOpenPrivacy = { navController.navigate(Routes.SETTINGS_PRIVACY) },
                    onOpenLanguage = { navController.navigate(Routes.SETTINGS_LANGUAGE) },
                    onOpenTheme = { navController.navigate(Routes.SETTINGS_THEME) },
                    onOpenExperience = { navController.navigate(Routes.SETTINGS_EXPERIENCE) },
                    onOpenConnected = { navController.navigate(Routes.SETTINGS_CONNECTED) },
                    onOpenSupport = { navController.navigate(Routes.SETTINGS_SUPPORT) },
                    onOpenUpdates = { navController.navigate(Routes.UPDATE_HISTORY) },
                    onOpenInvite = { navController.navigate(Routes.INVITE) },
                    onOpenBetaCodes = { navController.navigate(Routes.BETA_CODES) },
                )
            }

            composable(
                route = Routes.RUN_ROUTE,
                arguments = listOf(
                    navArgument("start") {
                        type = NavType.BoolType
                        defaultValue = false
                    },
                ),
            ) { entry ->
                RunScreen(
                    onBack = { navController.popBackStack() },
                    onOpenCourses = { navController.navigate(Routes.COURSES) },
                    // "처음 화면으로" — 러닝 탭 첫 화면(HOME, 러닝 전체 리메이크 2026-10-02)
                    onHome = {
                        if (!navController.popBackStack(Screen.Run.route, inclusive = false)) navController.switchTab(Screen.Run)
                    },
                    onGoals = {
                        if (!navController.popBackStack(Routes.RUN_GOALS, inclusive = false)) navController.popBackStack()
                    },
                    // 같은 방법 다시 하기 — 같은 계획으로 새 러닝(3-2-1부터)
                    onRepeat = { plan ->
                        com.stepup.android.domain.RunPlans.set(plan)
                        navController.navigate(Routes.RUN_NOW) { popUpTo(Routes.RUN_ROUTE) { inclusive = true } }
                    },
                    autoStart = entry.savedStateHandle.get<Boolean>("start") ?: false,
                    // 권한 안내의 "홈으로 돌아가기"(시안 14 · 15) — 러닝 탭 첫 화면
                    onLeaveToHome = {
                        if (!navController.popBackStack(Screen.Run.route, inclusive = false)) navController.switchTab(Screen.Run)
                    },
                    // 결과의 "내 러닝 기록 보기" · 기록 삭제 뒤(H01) — 결과는 닫고 기록으로
                    onOpenRecords = {
                        // 기록에서 시작한 러닝이면 그 기록으로 돌아간다(그 위의 메뉴 · 결과는 걷는다)
                        if (!navController.popBackStack(Routes.RECORDS, inclusive = false)) {
                            navController.navigate(Routes.RECORDS) {
                                popUpTo(Routes.RUN_ROUTE) { inclusive = true }
                                launchSingleTop = true
                            }
                        }
                    },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    // CR21 — 크루에 기록을 공유한 뒤 그 러닝의 크루 채팅방(결과는 뒤에 남는다)
                    onOpenCrewChat = { crewId -> navController.openChatRoom(crewId) },
                )
            }
            composable(Routes.RUN_MENU) {
                val savedExperience by AppServices.userPrefs.runExperience.collectAsState(initial = null)
                val menuScope = rememberCoroutineScope()
                // 새로 시작하는 러닝은 예전 챌린지 · 계획과 묶지 않는다
                val startFresh = { plan: com.stepup.android.domain.RunPlan ->
                    com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                    com.stepup.android.domain.RunPlans.set(plan)
                    // 권한 안내 콜백이 겹쳐도 러닝 화면을 두 번 쌓지 않는다
                    navController.navigate(Routes.RUN_NOW) { launchSingleTop = true }
                }
                com.stepup.android.ui.screens.walk.RunStartMenuScreen(
                    onBack = { navController.popBackStack() },
                    // 자유 러닝 — 이 메뉴 위에서 필요한 권한 안내(시안 13~19)를 마친 뒤에만 불린다.
                    // 코스 안내 없이 — 예전에 고른 코스가 남아 있으면 자유 러닝이 코스 러닝(코스 안내 · 이탈 알림 · 완주 글)으로
                    // 바뀌었다(2026-10-17 점검). 코스로 달리려면 추천 코스 · 코스 허브에서 다시 고른다
                    onFreeRun = {
                        menuScope.launch {
                            try {
                                AppServices.courseRepository.clearSelection()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                            }
                            startFresh(com.stepup.android.domain.RunPlan.Free)
                        }
                    },
                    onGoals = { navController.navigate(Routes.RUN_GOALS) },
                    onDiet = {
                        // 러닝 경험을 이미 골랐으면 러닝 방법으로 바로, 아니면 입력부터
                        navController.navigate(if (savedExperience != null) Routes.RUN_DIET_PLAN else Routes.RUN_DIET)
                    },
                    // 권한 안내의 "홈으로 돌아가기"(시안 14 · 15)
                    onHome = {
                        if (!navController.popBackStack(Screen.Run.route, inclusive = false)) navController.switchTab(Screen.Run)
                    },
                    // 내 러닝 기록(시안 U01 → H01)
                    onRecords = {
                        // 기록 → 메뉴로 들어왔으면 그 기록으로 돌아간다(기록 · 메뉴가 번갈아 쌓이지 않게)
                        if (!navController.popBackStack(Routes.RECORDS, inclusive = false)) {
                            navController.navigate(Routes.RECORDS) { launchSingleTop = true }
                        }
                    },
                    // 추천 코스(U04)
                    onCourse = { navController.navigate(Routes.RUN_COURSE) { launchSingleTop = true } },
                    // AI 코칭(2026-10-16) — 내 러닝 기록 아래 링크 한 줄. 러닝을 시작하지 않는다
                    onCoaching = {
                        navController.navigate(com.stepup.android.ui.screens.coaching.CoachingRoutes.home()) { launchSingleTop = true }
                    },
                    // 리더보드(2026-10-17) — AI 코칭 아래 링크 한 줄. 러닝을 시작하지 않는다
                    onLeaderboard = { navController.navigate(Routes.RANKING) { launchSingleTop = true } },
                    // 크루 달리기 — 달리던 러닝이 있으면 그 러닝, 들어가 있던 대기실이 있으면 그 대기실, 아니면 크루 입구
                    onCrew = {
                        val party = AppServices.crewRepository.party.value
                        val partyCrew = party.crewId
                        when {
                            com.stepup.android.core.AppServices.runActive().value -> navController.backToRun()
                            (party.phase == com.stepup.android.data.repo.PartyPhase.LOBBY ||
                                party.phase == com.stepup.android.data.repo.PartyPhase.COUNTDOWN) && !partyCrew.isNullOrBlank() ->
                                navController.navigate(Routes.crewRun(partyCrew)) { launchSingleTop = true }
                            // 크루 러닝 · 번개러닝은 함께 뛰기 탭 한 곳에서(2026-10-26) — 그 탭의 "모집 중" 칸으로
                            else -> {
                                com.stepup.android.ui.screens.community.TogetherFocus.requested = true
                                navController.switchTab(Screen.Community)
                            }
                        }
                    },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    // 러닝 시작 위 카드(2026-12-01 start-01 ~ 04) — 함께 뛰기 › 크루 · 번개러닝과 같은 길
                    onOpenCrewRoom = { id, party, preview -> navController.openCrewRoom(id, party, preview) },
                    onOpenCrewRun = { id -> navController.navigate(Routes.crewRoomNew(id)) { launchSingleTop = true } },
                    onFindCrew = {
                        com.stepup.android.ui.screens.community.TogetherFocus.requested = true
                        navController.switchTab(Screen.Community)
                    },
                    onOpenCrew = { id -> com.stepup.android.ui.screens.community.crew.crewListActions(navController).onOpenCrew(id) },
                    onOpenFlashLobby = { postId -> navController.navigate(Routes.flashLobby(postId)) { launchSingleTop = true } },
                    onComposeFlash = { navController.navigate(Routes.postCompose("", flash = true)) { launchSingleTop = true } },
                )
            }
            composable(Routes.RUN_CREW) {
                val crewScope = rememberCoroutineScope()
                com.stepup.android.ui.screens.walk.CrewRunEntryScreen(
                    onBack = { navController.popBackStack() },
                    // 크루 러닝 시작 — 열린 대기실 목록(들어가 있던 방이 있으면 그 방). 목록은 보기만 한다
                    onEnterLobby = { crewId -> navController.navigate(Routes.crewRun(crewId)) { launchSingleTop = true } },
                    // 크루 레벨 보기 — 내 크루 홈의 레벨 화면 · 크루 러닝 기록 — 내 러닝 기록
                    onLevels = { crewId ->
                        navController.navigate(com.stepup.android.ui.screens.community.home.CrewHomeRoutes.level(crewId)) { launchSingleTop = true }
                    },
                    onHistory = { navController.navigate(Routes.RECORDS) { launchSingleTop = true } },
                    // 크루장 — 크루 관리(가입 신청 · 멤버 · 크루 소개 · 해산)
                    onManage = { crewId ->
                        navController.navigate(com.stepup.android.ui.screens.community.crew.CrewRoutes.manage(crewId)) { launchSingleTop = true }
                    },
                    onFindCrew = { navController.switchTab(Screen.Community) },
                    onCreateCrew = { navController.navigate(Routes.CREW_CREATE) },
                    // 자유 러닝으로 시작 — 추천 코스의 "자유 러닝으로 시작"처럼 고른 코스를 풀고 시작한다(코스 러닝으로 바뀌지 않게)
                    onFreeRun = {
                        crewScope.launch {
                            try {
                                AppServices.courseRepository.clearSelection()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                            }
                            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                            com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                            navController.navigate(Routes.RUN_NOW) {
                                popUpTo(Routes.RUN_CREW) { inclusive = true }
                                launchSingleTop = true
                            }
                        }
                    },
                    onSignIn = {
                        crewScope.launch {
                            try {
                                com.stepup.android.ui.components.returnToSignIn()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                showToast(Res.string.feed_save_failed)
                            }
                        }
                    },
                )
            }
            composable(Routes.RUN_COURSE) {
                val courseScope = rememberCoroutineScope()
                val startFresh = {
                    com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                    com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                    navController.navigate(Routes.RUN_NOW) {
                        popUpTo(Routes.RUN_COURSE) { inclusive = true }
                        launchSingleTop = true
                    }
                }
                // 달리던 러닝이 있으면(러닝 화면에서 뒤로 와 메뉴로 들어온 경우) 코스 · 계획을 바꾸지 않고 그 러닝으로 돌아간다
                val backToRun = {
                    val active = com.stepup.android.core.AppServices.runActive().value
                    if (active) navController.backToRun()
                    active
                }
                com.stepup.android.ui.screens.walk.CourseRecommendScreen(
                    onBack = { navController.popBackStack() },
                    // 이 코스로 시작 — 그 코스를 골라 두고 러닝(권한 안내 → 3-2-1)으로
                    onStart = { course ->
                        if (!backToRun()) courseScope.launch {
                            val repo = AppServices.courseRepository
                            val id = repo.localIdFor(course.id) ?: return@launch
                            repo.select(id)
                            startFresh()
                        }
                    },
                    onFreeRun = {
                        if (!backToRun()) courseScope.launch {
                            // 자유 러닝은 코스 안내 없이
                            AppServices.courseRepository.clearSelection()
                            startFresh()
                        }
                    },
                )
            }
            composable(Routes.RUN_GOALS) {
                com.stepup.android.ui.screens.walk.RunGoalsScreen(
                    onBack = { navController.popBackStack() },
                    onStart = { goal ->
                        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                        com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Goal(goal))
                        navController.navigate(Routes.RUN_NOW)
                    },
                    onHistory = { navController.navigate(Routes.RUN_GOAL_HISTORY) },
                )
            }
            composable(Routes.RUN_DIET) {
                com.stepup.android.ui.screens.walk.DietInputScreen(
                    onBack = { navController.popBackStack() },
                    onNext = {
                        navController.navigate(Routes.RUN_DIET_PLAN) { popUpTo(Routes.RUN_DIET) { inclusive = true } }
                    },
                )
            }
            composable(Routes.RUN_DIET_EDIT) {
                com.stepup.android.ui.screens.walk.DietInputScreen(
                    onBack = { navController.popBackStack() },
                    onNext = { navController.popBackStack() },
                    editing = true,
                )
            }
            composable(Routes.RUN_DIET_PLAN) {
                com.stepup.android.ui.screens.walk.DietPlanScreen(
                    onBack = { navController.popBackStack() },
                    onEdit = { navController.navigate(Routes.RUN_DIET_EDIT) },
                    onStart = { experience ->
                        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                        com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Diet(experience))
                        navController.navigate(Routes.RUN_NOW)
                    },
                )
            }
            composable(Routes.RUN_GOAL_HISTORY) {
                com.stepup.android.ui.screens.walk.RunGoalHistoryScreen(
                    onBack = { navController.popBackStack() },
                    // 새로운 도전 시작 — 챌린지 목록(U02)
                    onNewChallenge = {
                        if (!navController.popBackStack(Routes.RUN_GOALS, inclusive = false)) navController.navigate(Routes.RUN_GOALS)
                    },
                    onOpenRecord = { id -> navController.navigate(Routes.runRecord(id)) },
                )
            }
            composable(Routes.COURSES) {
                CourseHubScreen(
                    onBack = { navController.popBackStack() },
                    // 이 코스로 달리기(K09) — 달리던 러닝이 있으면 그 러닝으로, 아니면 고른 코스로 새 러닝(권한 안내 → 3-2-1)
                    onRunCourse = {
                        if (com.stepup.android.core.AppServices.runActive().value) {
                            navController.backToRun()
                        } else {
                            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                            com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                            navController.navigate(Routes.RUN_NOW) {
                                popUpTo(Routes.COURSES) { inclusive = true }
                                launchSingleTop = true
                            }
                        }
                    },
                )
            }
            composable(Routes.WALLET) {
                val walletScope = rememberCoroutineScope()
                WalletScreen(
                    onBack = { navController.popBackStack() },
                    onOpenChain = { navController.navigate(Routes.CHAIN_ACTIVITY) { launchSingleTop = true } },
                    // 연결 상태 → 뽑기 탭(자동으로 뽑지 않는다)
                    onOpenDraw = { navController.switchTab(Screen.Draw) },
                    // 연결하기 · 지갑 페이지 — 기존 웹 지갑 페이지. 주소를 만들지 못하면(연결) 여기서 알린다
                    onOpenWalletPage = {
                        walletScope.openWalletPage {
                            showToast(com.stepup.android.ui.components.stringNow(Res.string.wallet_web_offline))
                        }
                    },
                    onConnectWallet = { walletPicker = true },
                )
            }
            composable(Routes.CHAIN_ACTIVITY) {
                com.stepup.android.ui.screens.rewards.ChainActivityScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.NOTIFICATIONS) {
                NotificationsScreen(
                    onOpenChallenges = { navController.navigate(Routes.EVENTS) },
                    onBack = { navController.popBackStack() },
                    onOpenSettings = { navController.navigate(Routes.SETTINGS_NOTIFICATIONS) },
                    onOpenLobby = { crewId -> navController.navigate(Routes.crewRun(crewId)) { launchSingleTop = true } },
                    onOpenCrew = { crewId -> navController.navigate(com.stepup.android.ui.screens.community.crew.CrewRoutes.detail(crewId)) },
                    // 댓글은 게시판 위에 창으로 뜬다. 어느 댓글인지는 저장소에
                    // 남겨 두고 커뮤니티 탭으로 보내면, 게시판이 그 창을 연다.
                    onOpenComment = { target ->
                        AppServices.communityRepository.focusComment(target)
                        navController.switchTab(Screen.Community)
                    },
                    onOpenWallet = { navController.navigate(Routes.WALLET) },
                    // 받은 신발은 보유 목록(신발 탭)에서 — 알림의 모델 이름으로 한 켤레를 골라 열지 않는다
                    onOpenShoes = { navController.switchTab(Screen.Customize) },
                    onOpenCommunity = { navController.switchTab(Screen.Community) },
                    onOpenNotice = { id -> navController.navigate(Routes.notice(id)) },
                    onSignIn = {
                        scope.launch {
                            try {
                                com.stepup.android.ui.components.returnToSignIn()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                showToast(Res.string.feed_save_failed)
                            }
                        }
                    },
                )
            }
            composable(
                route = Routes.NOTICE,
                arguments = listOf(navArgument("id") { type = NavType.LongType }),
            ) { entry ->
                com.stepup.android.ui.screens.notifications.NoticeDetailScreen(
                    id = entry.savedStateHandle.get<Long>("id") ?: 0L,
                    onBack = { navController.popBackStack() },
                    onAction = { action ->
                        when (action) {
                            // 신발 뽑기(무료 · 상급)로 옮겨 갈 뿐 기회를 쓰지 않는다
                            com.stepup.android.data.repo.NoticeAction.DRAW -> navController.switchTab(Screen.Draw)
                            com.stepup.android.data.repo.NoticeAction.RUN_HISTORY -> navController.navigate(Routes.RECORDS)
                            com.stepup.android.data.repo.NoticeAction.NOTIFICATION_SETTINGS ->
                                navController.navigate(Routes.SETTINGS_NOTIFICATIONS)
                            com.stepup.android.data.repo.NoticeAction.PRIVACY_SETTINGS -> navController.navigate(Routes.SETTINGS_PRIVACY)
                        }
                    },
                )
            }
            composable(Routes.ACHIEVEMENTS) {
                AchievementsScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.UPDATE_HISTORY) {
                com.stepup.android.ui.screens.settings.UpdateHistoryScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.PUP) {
                com.stepup.android.ui.screens.pup.PupHost(navController.pupNav())
            }
            composable(Routes.PUP_INTRO) {
                com.stepup.android.ui.screens.pup.PupIntroFlow(navController.pupNav())
            }
            composable(Routes.PUP_ALBUM) {
                com.stepup.android.ui.screens.pup.PupAlbumMoreScreen(
                    onBack = { navController.popBackStack() },
                    onFriends = { navController.navigate(com.stepup.android.ui.screens.pup.PUP_FRIENDS_ROUTE) { launchSingleTop = true } },
                )
            }
            composable(com.stepup.android.ui.screens.pup.PUP_FRIENDS_ROUTE) {
                com.stepup.android.ui.screens.pup.PupFriendsScreen(onBack = { navController.popBackStack() })
            }
            // 내 러닝 기록 — 목록(기간 · 스크롤은 상세 · 통계에 다녀와도 그대로) → 통계 · 지난 러닝 상세 → 경로 확대
            composable(Routes.RECORDS) {
                com.stepup.android.ui.screens.records.RecordsScreen(
                    onBack = { navController.popBackStack() },
                    onOpenStats = { month -> navController.navigate(Routes.recordStats(month)) },
                    onOpenRun = { id -> navController.navigate(Routes.runRecord(id)) },
                    // 러닝 시작하기(H01 · H07) — 달리던 러닝이 있으면 그 러닝으로, 아니면 러닝 방법 고르기(U01)
                    onStartRun = { startRunFromRecords(navController) },
                )
            }
            composable(
                route = Routes.RECORD_STATS,
                arguments = listOf(navArgument("month") { type = NavType.StringType; nullable = true; defaultValue = null }),
            ) { entry ->
                val month = entry.savedStateHandle.get<String>("month")
                    ?.let { runCatching { kotlinx.datetime.YearMonth.parse(it) }.getOrNull() } ?: com.stepup.android.domain.yearMonthNow()
                com.stepup.android.ui.screens.records.RecordStatsScreen(
                    start = month,
                    onBack = { navController.popBackStack() },
                    onOpenStepStats = { navController.navigate(Routes.ANALYTICS) },
                    // 통계 없음(H15)의 러닝 시작 · 고른 날짜의 기록(H05 → H11 · H13)
                    onStartRun = { startRunFromRecords(navController) },
                    onOpenRun = { id -> navController.navigate(Routes.runRecord(id)) },
                )
            }
            composable(
                route = Routes.RUN_RECORD,
                arguments = listOf(navArgument("id") { type = NavType.LongType }),
            ) { entry ->
                val id = entry.savedStateHandle.get<Long>("id") ?: 0L
                com.stepup.android.ui.screens.records.RunRecordScreen(
                    id = id,
                    onBack = { navController.popBackStack() },
                    onOpenMap = { navController.navigate(Routes.runRecordMap(id)) },
                    // 실제로 지운 뒤에만 — 목록은 저장소를 보고 있어 합계 · 줄이 바로 바뀐다
                    onDeleted = { navController.popBackStack() },
                )
            }
            composable(
                route = Routes.RUN_RECORD_MAP,
                arguments = listOf(navArgument("id") { type = NavType.LongType }),
            ) { entry ->
                com.stepup.android.ui.screens.records.RunRouteMapScreen(
                    id = entry.savedStateHandle.get<Long>("id") ?: 0L,
                    onBack = { navController.popBackStack() },
                )
            }
            composable(Routes.ANALYTICS) {
                AnalyticsScreen(
                    onBack = { navController.popBackStack() },
                    onOpenHistoryMap = { navController.navigate(Routes.HISTORY_MAP) },
                )
            }
            composable(Routes.HISTORY_MAP) {
                HistoryMapScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.SETTINGS_NOTIFICATIONS) {
                NotificationSettingsScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.SETTINGS_PRIVACY) {
                PrivacyScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.SETTINGS_SUPPORT) {
                SupportScreen(
                    onBack = { navController.popBackStack() },
                    // 앱 사용 안내 — 한 장짜리 다시 보기(시작·로그인·첫 사용 v1 시안 20). 뒤로 가면 여기로 돌아온다
                    onOpenGuide = { navController.navigate(Routes.SETTINGS_GUIDE) { launchSingleTop = true } },
                )
            }
            composable(Routes.SETTINGS_GUIDE) {
                // 가이드를 "안 봄"으로 되돌리지 않는다 — 첫 안내가 다시 뜨지 않는다
                com.stepup.android.ui.screens.onboarding.GuideReplayScreen(
                    onBack = { navController.popBackStack() },
                    onRunHome = { navController.switchTab(Screen.Run) },
                )
            }
            composable(Routes.SETTINGS_CONNECTED) {
                ConnectedAccountsScreen(
                    onBack = { navController.popBackStack() },
                    onConnectWallet = { walletPicker = true },
                )
            }
            composable(Routes.SETTINGS_EXPERIENCE) {
                com.stepup.android.ui.screens.settings.ExperienceSettingsScreen { navController.popBackStack() }
            }
            composable(Routes.CHALLENGE_HISTORY) {
                com.stepup.android.ui.screens.events.ChallengeHistoryScreen(
                    onBack = { navController.popBackStack() },
                    // 챌린지 화면에서 왔으면 그리로 돌아간다(둘이 번갈아 쌓이지 않게)
                    onOpenChallenges = {
                        if (!navController.popBackStack(Routes.EVENTS, inclusive = false)) navController.navigate(Routes.EVENTS)
                    },
                )
            }
            composable(Routes.INVITE) {
                com.stepup.android.ui.screens.invite.InviteScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.BETA_CODES) {
                com.stepup.android.ui.screens.access.BetaCodesScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.SETTINGS_THEME) {
                ThemeScreen(onBack = { navController.popBackStack() })
            }
            composable(Routes.SETTINGS_LANGUAGE) {
                LanguageScreen(onBack = { navController.popBackStack() })
            }
            composable(
                route = Routes.SNEAKER,
                arguments = listOf(navArgument("id") { type = NavType.LongType }),
            ) { entry ->
                SneakerDetailScreen(
                    sneakerId = entry.savedStateHandle.get<Long>("id") ?: 0L,
                    onBack = { navController.popBackStack() },
                    onSell = { key, localId -> navController.navigate(Routes.marketModel(key, localId)) },
                    // 보유 신발 상세 v1 — 조회 실패(14) · 없는 신발(15)에서 "보유 신발로 돌아가기": 신발 탭의 최신 목록으로
                    onOpenOwned = {
                        if (!navController.popBackStack(Screen.Customize.route, inclusive = false)) {
                            navController.popBackStack()
                            navController.switchTab(Screen.Customize)
                        }
                    },
                    onUpgrade = { id -> navController.navigate(Routes.sneakerUpgrade(id)) },
                    onOpenMarket = { navController.navigate(Routes.RUNNER_MARKET) { launchSingleTop = true } },
                )
            }
            composable(
                route = Routes.SNEAKER_UPGRADE,
                arguments = listOf(
                    navArgument("id") { type = NavType.LongType },
                    navArgument("material") { type = NavType.LongType; defaultValue = 0L },
                ),
            ) { entry ->
                com.stepup.android.ui.screens.items.ShoeUpgradeScreen(
                    sneakerId = entry.savedStateHandle.get<Long>("id") ?: 0L,
                    material = entry.savedStateHandle.get<Long>("material") ?: 0L,
                    onBack = { navController.popBackStack() },
                    // UP09 · UP18 보유 신발 보기 — 신발 탭의 최신 목록으로
                    onOpenOwned = {
                        if (!navController.popBackStack(Screen.Customize.route, inclusive = false)) {
                            navController.popBackStack()
                            navController.switchTab(Screen.Customize)
                        }
                    },
                )
            }
            // 열린 대기실(02) — 고르면 그 방, "새 대기실 만들기"는 러닝 만들기(03)
            composable(
                route = Routes.CREW_ROOMS,
                arguments = listOf(navArgument("crewId") { type = NavType.StringType }),
            ) { entry ->
                val crewId = entry.savedStateHandle.get<String>("crewId").orEmpty()
                com.stepup.android.ui.screens.walk.CrewRoomsScreen(
                    crewId = crewId,
                    onBack = { navController.popBackStack() },
                    onOpenRoom = { id -> navController.navigate(Routes.room(crewId, id)) { launchSingleTop = true } },
                    onCreate = { navController.navigate(Routes.crewRoomNew(crewId)) { launchSingleTop = true } },
                )
            }
            // 러닝 만들기(03 · 06) — 서버가 방 번호를 준 뒤에만 그 대기실로(만들기 화면은 걷는다 — 뒤로 가면 목록)
            composable(
                route = Routes.CREW_ROOM_NEW,
                arguments = listOf(navArgument("crewId") { type = NavType.StringType }),
            ) { entry ->
                val crewId = entry.savedStateHandle.get<String>("crewId").orEmpty()
                com.stepup.android.ui.screens.walk.CrewRoomCreateScreen(
                    crewId = crewId,
                    onBack = { navController.popBackStack() },
                    onCreated = { id ->
                        navController.navigate(Routes.room(crewId, id)) { popUpTo(Routes.CREW_ROOM_NEW) { inclusive = true } }
                    },
                    // 열기에서 크루를 바꿔 열었으면 그 크루의 방으로 — 처음 크루 번호로 가면 이름이 틀리고, 다시 그릴 때 그 방에서
                    // 나왔다 다시 들어가 준비 · 진행자를 잃었다(혼자면 방이 닫혔다)
                    onCreatedIn = { crew, id ->
                        navController.navigate(Routes.room(crew, id)) { popUpTo(Routes.CREW_ROOM_NEW) { inclusive = true } }
                    },
                )
            }
            composable(
                route = Routes.LOBBY,
                arguments = listOf(
                    navArgument("crewId") { type = NavType.StringType },
                    navArgument("party") {
                        type = NavType.LongType
                        defaultValue = -1L
                    },
                ),
            ) { entry ->
                val lobbyScope = rememberCoroutineScope()
                PartyLobbyScreen(
                    crewId = entry.savedStateHandle.get<String>("crewId").orEmpty(),
                    partyId = entry.savedStateHandle.get<Long>("party")?.takeIf { it > 0 },
                    onBack = { navController.popBackStack() },
                    // 놓친 출발(meet-16)의 "혼자 달리기" — 고른 코스를 풀고 자유 러닝(크루 달리기 입구의 자유 러닝과 같다)
                    onSoloRun = {
                        lobbyScope.launch {
                            try {
                                AppServices.courseRepository.clearSelection()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                            }
                            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                            com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                            navController.navigate(Routes.RUN_NOW) {
                                popUpTo(Routes.LOBBY) { inclusive = true }
                                launchSingleTop = true
                            }
                        }
                    },
                    // 놓친 출발 · 취소된 방의 "크루 홈으로" — 대기실은 걷는다
                    onCrewHome = { id ->
                        navController.popBackStack(Routes.LOBBY, inclusive = true)
                        navController.openCrewHome(id)
                    },
                    // 고른 방에 더 있을 수 없다 — 같은 크루의 열린 대기실 목록(대기실은 걷는다)
                    onOtherRooms = { crewId ->
                        navController.navigate(Routes.crewRooms(crewId)) {
                            popUpTo(Routes.LOBBY) { inclusive = true }
                            launchSingleTop = true
                        }
                    },
                    onRunStarted = {
                        // 모임 러닝은 챌린지 상세에서 시작한 러닝이 아니다
                        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                        com.stepup.android.domain.RunPlans.clear()
                        // 대기실은 걷는다 — 결과에서 뒤로 가면 대기실이 다시 열려(party_open) 새 방이 생기지 않게
                        navController.navigate(Routes.RUN) { popUpTo(Routes.LOBBY) { inclusive = true } }
                    },
                    // CR20 — 크루에게 알리기를 보낸 뒤 그 크루의 채팅방(대기실은 뒤에 남는다)
                    onOpenChat = { crewId -> navController.openChatRoom(crewId) },
                )
            }
            composable(Routes.SNEAKER_DEX) {
                SneakerDexScreen(
                    onBack = { navController.popBackStack() },
                    onOpenSneaker = { id -> navController.navigate(Routes.sneaker(id)) },
                )
            }
            // 리더보드(2026-10-17 전달본) — 크루 순위 · 개인 러닝 순위 · 주간 포인트. 러닝 시작 메뉴(U01)의 링크 한 줄에서 연다
            // 크루 순위(2026-12-01 시안 ranking-01) — 트랙 장면 · 순위 목록. 개인 순위는 예전 리더보드 화면(개인 판부터)
            composable(Routes.RANKING) {
                com.stepup.android.ui.screens.leaderboard.CrewRankScreen(
                    onBack = { navController.popBackStack() },
                    onPersonal = { navController.navigate(Routes.RANKING_PERSONAL) { launchSingleTop = true } },
                )
            }
            composable(Routes.RANKING_PERSONAL) {
                com.stepup.android.ui.screens.leaderboard.LeaderboardScreen(
                    onBack = { navController.popBackStack() },
                    initial = com.stepup.android.ui.screens.leaderboard.LeaderBoardKind.PERSONAL,
                )
            }
            // 예전 "모임 만들기" 길 — 크루 명함형의 만들기(1 / 3 · 크루 소개)를 연다
            composable(Routes.CREW_CREATE) { entry ->
                com.stepup.android.ui.screens.community.crew.CrewDraftRoute(navController, Routes.CREW_CREATE, entry)
            }
            // 크루 명함형(확정 2번) — 상세 · 가입 신청 · 멤버 · 주간 목표 · 만들기 · 관리
            crewGraph(
                navController,
                communityRoute = Screen.Community.route,
                boardRoute = { crewId -> Routes.crewBoard(crewId) },
                lobbyRoute = { crewId -> Routes.crewRun(crewId) },
            )
            // 내 크루 홈(확정 4번, 2026-09-29) — 가입한 크루의 홈 · 소개 · 레벨 · 크루원 · 모임 · 참석 · 주간 기록
            crewHomeGraph(
                navController,
                communityRoute = Screen.Community.route,
                boardRoute = { crewId -> Routes.crewBoard(crewId) },
                lobbyRoute = { crewId -> Routes.crewRun(crewId) },
            )
            // AI 코칭(2026-10-16 인계 16장) — 오늘 · 분석 · 변화 · 훈련 · 동의 · 목표 · 계획 · 설정. 러닝을 스스로 시작하지 않는다
            coachingGraph(
                navController,
                onGoRun = { startRunFromRecords(navController) },
                // 02 "이 훈련으로 시작" — 기존 자유 러닝 시작(달리던 러닝이 있으면 그 러닝으로)
                onStartFreeRun = {
                    if (com.stepup.android.core.AppServices.runActive().value) {
                        navController.backToRun()
                    } else {
                        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                        com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                        navController.navigate(Routes.RUN_NOW)
                    }
                },
                onOpenRecord = { id -> navController.navigate(Routes.runRecord(id)) },
            )
            // 크루 채팅(2026-09-29) — 크루마다 크루원 전용 방 하나. 크루원 목록의 "나"는 내 정보 탭
            chatGraph(
                navController,
                communityRoute = Screen.Community.route,
                onMyProfile = { navController.switchTab(Screen.Profile) },
            )
            composable(
                route = Routes.CREW_BOARD,
                arguments = listOf(navArgument("crewId") { type = NavType.StringType }),
            ) { entry ->
                CrewBoardScreen(
                    crewId = entry.savedStateHandle.get<String>("crewId").orEmpty(),
                    onBack = { navController.popBackStack() },
                    onOpenLobby = { crewId -> navController.navigate(Routes.crewRun(crewId)) { launchSingleTop = true } },
                    onWritePost = { crewId -> navController.navigate(Routes.postCompose(crewId)) },
                    onOpenFlash = { postId -> navController.navigate(Routes.flashDetail(postId)) },
                )
            }
            composable(
                route = Routes.FLASH_DETAIL,
                arguments = listOf(navArgument("postId") { type = NavType.LongType }),
            ) { entry ->
                val postId = entry.savedStateHandle.get<Long>("postId") ?: 0L
                FlashRunDetailScreen(
                    postId = postId,
                    onBack = { navController.popBackStack() },
                    onOpenLobby = { navController.navigate(Routes.flashLobby(postId)) },
                )
            }
            composable(
                route = Routes.FLASH_LOBBY,
                arguments = listOf(navArgument("postId") { type = NavType.LongType }),
            ) { entry ->
                PartyLobbyScreen(
                    flashPostId = entry.savedStateHandle.get<Long>("postId") ?: 0L,
                    onBack = { navController.popBackStack() },
                    onRunStarted = {
                        // 모임 러닝은 챌린지 상세에서 시작한 러닝이 아니다
                        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                        com.stepup.android.domain.RunPlans.clear()
                        // 대기실은 걷는다 — 결과에서 뒤로 가면 대기실이 다시 열려(party_open) 새 방이 생기지 않게
                        navController.navigate(Routes.RUN) { popUpTo(Routes.FLASH_LOBBY) { inclusive = true } }
                    },
                )
            }
            composable(
                route = Routes.POST_COMPOSE,
                arguments = listOf(
                    navArgument("crewId") { type = NavType.StringType },
                    navArgument("flash") { type = NavType.BoolType; defaultValue = false },
                ),
            ) { entry ->
                val raw = entry.savedStateHandle.get<String>("crewId").orEmpty()
                val crewId = if (raw == Routes.NO_CREW) "" else raw
                PostComposeScreen(
                    crewId = crewId,
                    startFlash = entry.savedStateHandle.get<Boolean>("flash") == true,
                    crewName = AppServices.crewRepository.crewOf(crewId)?.name.orEmpty(),
                    onBack = { navController.popBackStack() },
                )
            }
        }
    }

    // 알림에서 눌러 들어온 댓글 창. 어느 탭에 있든 여기서 연다.
    FocusedCommentSheetHost()

    // 모임(크루 · 번개) 러닝 출발 — 대기실이 아니라 여기서 맡는다(2026-11-03). 준비를 마친 사람이 채팅 등 다른 화면에 있어도
    // 진행자가 출발하면 같이 러닝이 켜지고 러닝 화면으로 간다(대기실이 뒤에 있으면 그 위 화면까지 걷는다)
    com.stepup.android.ui.screens.community.PartyRunStartHost(
        onLobby = currentRoute == Routes.LOBBY || currentRoute == Routes.FLASH_LOBBY,
        onRunStarted = {
            // 모임 러닝은 챌린지 상세에서 시작한 러닝이 아니다
            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
            com.stepup.android.domain.RunPlans.clear()
            // 대기실은 걷는다 — 결과에서 뒤로 가면 대기실이 다시 열려(party_open) 새 방이 생기지 않게
            val lobby = listOf(Routes.LOBBY, Routes.FLASH_LOBBY)
                .firstOrNull { route -> runCatching { navController.getBackStackEntry(route) }.isSuccess }
            navController.navigate(Routes.RUN) {
                launchSingleTop = true
                if (lobby != null) popUpTo(lobby) { inclusive = true }
            }
        },
    )

    // 업데이트 소식(2026-11-26 v12 S-337) — 업데이트한 뒤 처음 러닝 홈에서 한 번(판마다). 첫 사용 안내 · 멈춘 러닝 · 가야 할 화면이 먼저
    com.stepup.android.ui.screens.settings.UpdateNewsHost(
        allowed = currentRoute == Screen.Run.route && !(startTour && !firstGuideClosed) && pendingRun == null &&
            pendingCrew == null && pendingChat == null && pendingPush == null,
        onOpenHistory = { navController.navigate(Routes.UPDATE_HISTORY) { launchSingleTop = true } },
    )

    // 러너 레벨이 올랐다(서버 0121) — 탭 첫 화면에서만 한 번. 첫 사용 안내 · 멈춘 러닝 되살리기가 먼저고, 달리는 동안은 가리지 않는다
    com.stepup.android.ui.screens.profile.RunnerLevelNoticeHost(
        allowed = currentRoute in setOf(Screen.Run.route, Screen.Customize.route, Screen.Community.route, Screen.Bag.route, Screen.Profile.route) &&
            !(startTour && !firstGuideClosed) && pendingRun == null,
    )

    // 첫 사용 안내(시안 02) — 러닝 홈에서만, 먼저 처리할 목적지(초대 링크 · 로그인 뒤 다시 열 초대)나 멈춘 러닝이 없을 때.
    // 목적지가 있으면 그 화면을 먼저 보이고 안내는 다음에 러닝 홈에 올 때로 미룬다. 사람이 고른 뒤에만 "봤음"을 적는다.
    val destinationPending = pendingCrew != null || pendingChat != null || pendingPush != null || reopenInvite?.let { it.requestedAt < scaffoldOpenedAt } == true
    if (com.stepup.android.domain.FirstGuideRules.shouldShow(
            pending = startTour && !firstGuideClosed,
            onHome = currentRoute == Screen.Run.route,
            destinationPending = destinationPending,
            recoveryPending = pendingRun != null && currentOwner != null,
        )
    ) {
        com.stepup.android.ui.screens.onboarding.FirstGuideSheet(onAction = { action ->
            if (!firstGuideClosed) {
                firstGuideClosed = true
                if (com.stepup.android.domain.FirstGuideRules.savesSeen(action)) {
                    scope.launch { AppServices.userPrefs.setGuideSeen() }
                }
                // 러닝 시작 — 러닝 방법 고르기(12)로. 운동 기록은 아직 시작하지 않는다
                if (com.stepup.android.domain.FirstGuideRules.opensRunMenu(action)) {
                    navController.navigate(Routes.RUN_MENU) { launchSingleTop = true }
                }
            }
        })
    }
    }
}

/**
 * 기록 · 통계의 "러닝 시작하기"(H01 · H07 · H15 → U01) — 달리던 러닝이 있으면 그 러닝으로 돌아가고,
 * 아니면 러닝 방법 고르기(시작 메뉴). 러닝을 바로 시작하지는 않는다.
 */
private fun startRunFromRecords(navController: NavHostController) {
    if (com.stepup.android.core.AppServices.runActive().value) {
        navController.backToRun()
    } else if (!navController.popBackStack(Routes.RUN_MENU, inclusive = false)) {
        // 메뉴 → 기록으로 들어왔으면 그 메뉴로 돌아간다(메뉴 · 기록이 번갈아 쌓이지 않게)
        navController.navigate(Routes.RUN_MENU) { launchSingleTop = true }
    }
}

/** 달리던 러닝 화면으로 — 이미 쌓여 있으면 그 위를 걷고 돌아가고, 없을 때만 새로 연다(러닝 화면을 두 번 쌓지 않는다) */
private fun NavHostController.backToRun() {
    if (!popBackStack(Routes.RUN_ROUTE, inclusive = false)) navigate(Routes.RUN_NOW) { launchSingleTop = true }
}

/** 탭 전환 — 백스택을 쌓지 않고 각 탭의 상태를 보존한다. */
/** 스댕이 화면에서 나가는 길(하러 가기 · 리드줄 · 앨범) — 기획서 6장 「하러 가기」 */
private fun NavHostController.pupNav() = com.stepup.android.ui.screens.pup.PupNav(
    back = { popBackStack() },
    intro = { navigate(Routes.PUP_INTRO) { launchSingleTop = true } },
    introDone = { navigate(Routes.PUP) { popUpTo(Routes.PUP) { inclusive = true }; launchSingleTop = true } },
    album = { navigate(Routes.PUP_ALBUM) { launchSingleTop = true } },
    run = { navigate(Routes.RUN_MENU) { launchSingleTop = true } },
    together = {
        com.stepup.android.ui.screens.community.TogetherFocus.requested = true
        switchTab(Screen.Community)
    },
    homeSteps = { switchTab(Screen.Run) },
    shoes = { switchTab(Screen.Customize) },
)

private fun NavHostController.switchTab(screen: Screen) {
    navigate(screen.route) {
        popUpTo(graph.findStartDestination().id) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}


/** 뽑기 결과에서 신발 탭으로 넘기는 받은 신발 번호(신발 탭 항목의 SavedStateHandle) */
private const val RECEIVED_SHOE_KEY = "draw_received_shoe"

/** 뽑기 화면의 글자 탭에서 신발 탭으로 넘기는 칸 이름(내 신발 · 보관함) */
private const val SHOE_SECTION_KEY = "shoes_open_section"





/** 하단 탭 아이콘 — 가는 선 아이콘(통합안). 커뮤니티만 고르면 채운 모양(시안) */

/** 앱이 죽어 멈춘 러닝 — 이어 달리거나 여기서 끝내고 저장한다. 버리는 선택은 두지 않는다(뛴 기록을 잃지 않게). */
@Composable
private fun RunRecoveryDialog(
    checkpoint: com.stepup.android.service.RunCheckpoint,
    /** 다른 계정의 러닝이면 자세한 기록을 보이지 않고, 이어 달리기 없이 원래 계정 이름으로 저장만 한다 */
    sameAccount: Boolean,
    onResume: () -> Unit,
    onFinish: () -> Unit,
    /** 라이트에서 시작한 러닝 — 이어 달리기 없이 라이트 기록에 저장만 한다(프로 화면에 라이트 러닝을 그리지 않는다) */
    lite: Boolean = false,
) {
    val state = checkpoint.state
    val started = com.stepup.android.domain.PatternFormatter("HH:mm", androidx.compose.ui.text.intl.Locale.current.language)
        .format(kotlin.time.Instant.fromEpochMilliseconds(state.startedAt).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()))
    val minutes = state.elapsedSec / 60
    com.stepup.android.ui.components.DialogPanel(
        title = org.jetbrains.compose.resources.stringResource(Res.string.run_recover_title),
        onDismiss = {},
        actions = {
            if (sameAccount && !lite) {
                com.stepup.android.ui.components.VoltButton(
                    org.jetbrains.compose.resources.stringResource(Res.string.run_recover_resume), onResume,
                    Modifier.fillMaxWidth().testTag("run-recover-resume"),
                )
                com.stepup.android.ui.components.GhostButton(
                    org.jetbrains.compose.resources.stringResource(Res.string.run_recover_finish), onFinish,
                    Modifier.fillMaxWidth().testTag("run-recover-finish"),
                )
            } else {
                com.stepup.android.ui.components.VoltButton(
                    org.jetbrains.compose.resources.stringResource(Res.string.run_recover_finish), onFinish,
                    Modifier.fillMaxWidth().testTag("run-recover-finish"),
                )
            }
        },
    ) {
        androidx.compose.material3.Text(
            when {
                !sameAccount -> org.jetbrains.compose.resources.stringResource(Res.string.run_recover_other_account)
                lite -> org.jetbrains.compose.resources.stringResource(Res.string.lsh_recover_lite_body)
                else -> org.jetbrains.compose.resources.stringResource(Res.string.run_recover_body, started, "${com.stepup.android.domain.formatGrouped((state.steps).toLong())}", minutes)
            },
            style = androidx.compose.material3.MaterialTheme.typography.bodyLarge,
            color = com.stepup.android.ui.theme.Silver,
        )
    }
}

/**
 * 웹 지갑 페이지(인증 · 서명 · 연결) — 상급 뽑기의 지갑 연결과 연결된 계정의 WEB3 지갑이 함께 쓴다.
 * 로그인이 필요하면 알리고, 주소를 만들지 못하면(연결) 지갑 화면으로 간다.
 */
private fun kotlinx.coroutines.CoroutineScope.openWalletPage(onOffline: () -> Unit) {
    launch {
        when (val link = com.stepup.android.ui.screens.rewards.openWalletPageLink()) {
            is com.stepup.android.ui.screens.rewards.WalletPageLink.Open ->
                com.stepup.android.core.ExternalIntents.openUrl(link.url)
            com.stepup.android.ui.screens.rewards.WalletPageLink.SignIn -> showToast(com.stepup.android.ui.components.stringNow(Res.string.wallet_web_sign_in))
            com.stepup.android.ui.screens.rewards.WalletPageLink.Offline -> onOffline()
        }
    }
}

/** 하단 탭 — 같은 탭을 다시 누르면 그 탭의 첫 화면으로(첫 화면이 백스택에 없으면 탭 전환) */
@Composable
private fun VoltNavBar(navController: NavHostController, currentRoute: String?) {
    val parent = parentTabOf(currentRoute)
    StepUpTabBar(selectedTab = parent, bottomTabs = bottomTabs, onSelect = { screen ->
        if (parent == screen) {
            if (currentRoute != screen.route && !navController.popBackStack(screen.route, inclusive = false)) {
                navController.switchTab(screen)
            }
        } else {
            navController.switchTab(screen)
        }
    })
}
