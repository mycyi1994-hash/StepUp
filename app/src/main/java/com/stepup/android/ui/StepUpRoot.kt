package com.stepup.android.ui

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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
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
import com.stepup.android.R
import com.stepup.android.BuildConfig
import com.stepup.android.core.InviteLinks
import com.stepup.android.core.ServiceLocator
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
import com.stepup.android.ui.screens.login.LoginScreen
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

sealed class Screen(val route: String, val labelRes: Int, val icon: ImageVector) {
    /**
     * 러닝 — 첫 화면. 오늘 번 포인트 · 내 캐릭터 · 러닝 시작.
     *
     * 길(route)은 "home" 그대로 둔다. 알림·가이드 투어·다른 화면에서 넘어오는
     * 이동이 모두 이 이름을 쓴다.
     */
    data object Run : Screen("home", R.string.tab_run, Icons.AutoMirrored.Filled.DirectionsRun)

    /** 신발 — 내 신발 · 신발 보관함(신발 화면 확정안 2026-09-28). 러너 마켓 · 도감은 보관함 아래 작은 줄로 들어간다. */
    data object Customize : Screen("customize", R.string.tab_customize, StepUpIcons.Shoe)

    /**
     * 뽑기 — 하단 가운데 탭. 신발 뽑기(무료 · 상급 글자 탭)를 연다.
     * 길은 예전 하위 화면의 "mystery-box" 그대로라 알림 · 지갑 · 공지에서 오는 이동이 같은 자리로 온다.
     */
    data object Draw : Screen(Routes.MYSTERY_BOX, R.string.tab_draw, StepUpIcons.DrawBox)

    data object Community : Screen("community", R.string.tab_community, Icons.Filled.Groups)

    /**
     * 아이템 — 가방(러닝 부스터 · 보상 2배권 · 에너지 드링크 · 초기화권 둘, 서버 0106). 길은 "bag" — "items" 는 예전 신발 보관함 ·
     * 거래소 길이라 그대로 둔다(알림 · 다른 화면이 그 이름으로 간다)
     */
    data object Bag : Screen(Routes.BAG, R.string.tab_items, Icons.Outlined.Inventory2)

    /** 내 정보 — 프로필 · 기록 · 포인트 · 설정 */
    data object Profile : Screen("profile", R.string.tab_me, Icons.Filled.Person)
}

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
internal fun parentTabOf(route: String?): Screen? = AppChromePolicy.destination(route)?.parent


object Routes {
    /** 러닝 안의 소식 — 대회 · 러닝·건강 */
    const val NEWS = "news"

    /** 러닝 안의 챌린지 */
    const val EVENTS = "events"

    /** 꾸미기 안의 신발 보관함 · 거래소 · 스토어 */
    const val ITEMS = "items"

    /** 하단 아이템 탭 — 가방(0106). 운영자 지급 푸시(ITEM_GRANTED)가 이 길로 연다 */
    const val BAG = "bag"
    const val MYSTERY_BOX = "mystery-box"

    /** 꾸미기 안의 러너 마켓 — 의상 / 신발 */
    const val RUNNER_MARKET = "runner-market"

    const val RUN = "run"

    /** 러닝 화면 — start=true 면 들어오자마자 달리기를 시작한다 */
    const val RUN_ROUTE = "run?start={start}"
    const val RUN_NOW = "run?start=true"

    /** 러닝 시작 메뉴(시안 U01) · 러닝 챌린지(U02) · 지난 도전(C03) */
    const val RUN_MENU = "run-start"
    const val RUN_GOALS = "run-goals"
    const val RUN_GOAL_HISTORY = "run-goals/history"

    /** 추천 코스(시안 U04 · K01~K03) — 내 위치에서 가까운 저장 · 게시판 코스 */
    const val RUN_COURSE = "run-course"
    /** 크루 달리기 입구(시안 U01 → 크루 · CR14 · CR19) */
    const val RUN_CREW = "run-crew"

    /** 다이어트 모드 — 입력(U05) · 러닝 방법(U06) · 몸 정보·경험 수정(D06) */
    const val RUN_DIET = "run-diet"
    const val RUN_DIET_PLAN = "run-diet/plan"
    const val RUN_DIET_EDIT = "run-diet/edit"
    const val WALLET = "wallet"
    /** 내 정보 › 지갑 › 체인 기록 */
    const val CHAIN_ACTIVITY = "wallet/chain"
    const val NOTIFICATIONS = "notifications"

    /** 앱 공지 상세(알림·공지 v1) — 알림 화면의 "공지"에서. 바깥 소식(NEWS)과 다른 것이다 */
    const val NOTICE = "notice/{id}"
    const val ACHIEVEMENTS = "achievements"

    /** 이번 주 챌린지(서버 0144) — 러닝 시작의 챌린지 줄에서 */
    const val CHALLENGES = "challenges"

    /** 업데이트 내역(2026-11-26 v12 S-339) — 설정 맨 아래 줄 · 업데이트 소식 창 「전체 보기」 */
    const val UPDATE_HISTORY = "settings/updates"

    /** 스댕이 키우기 미리보기(2026-11-26 v12 시제품 — 기획 전, 테스트 판에만) — 러닝 홈 · 내 정보의 한 줄에서 */
    const val PUP = "pup"
    /** 스댕이 첫 만남 · 이름 · 선물 고르기 · 새 시즌(기획서 0140, P-03 ~ P-06 · P-23) */
    const val PUP_INTRO = "pup/intro"
    /** 스댕이 앨범(P-21) */
    const val PUP_ALBUM = "pup/album"
    /** 예전 기록 · 분석(걸음 통계 · 기록 지도) — 러닝 통계의 "걸음 통계와 기록 지도"에서 */
    const val ANALYTICS = "analytics"

    /** 프로필 수정(2026-09-28 전달본) — 내 정보의 "프로필 수정". 사진 · 닉네임, 하단 탭 없이 */
    const val PROFILE_EDIT = "profile/edit"

    /** 편집 화면에서 닉네임을 저장하고 돌아왔다는 표시 — 내 정보 화면의 저장 상태에 한 번 적는다 */
    const val NICKNAME_SAVED = "profile_nickname_saved"

    /** 내 러닝 기록(2026-09-28 전달본) — 내 정보의 "내 러닝 기록 보기". 목록 · 통계 · 지난 러닝 상세 · 경로 확대 */
    const val RECORDS = "records"
    const val RECORD_STATS = "records/stats?month={month}"
    const val RUN_RECORD = "records/run/{id}"
    const val RUN_RECORD_MAP = "records/run/{id}/map"
    /** 설정 첫 목록(설정 v1, 2026-09-28) — 내 정보 첫 화면의 "설정"에서 */
    const val SETTINGS = "settings"
    const val SETTINGS_NOTIFICATIONS = "settings/notifications"
    const val SETTINGS_PRIVACY = "settings/privacy"
    const val SETTINGS_SUPPORT = "settings/support"

    /** 사용 안내 다시 보기(시작·로그인·첫 사용 v1 시안 20) — 도움말 · 문의의 "앱 사용 안내"에서 */
    const val SETTINGS_GUIDE = "settings/guide"
    const val SETTINGS_CONNECTED = "settings/connected"
    const val SETTINGS_LANGUAGE = "settings/language"
    const val SETTINGS_EXPERIENCE = "settings/experience"
    const val SETTINGS_THEME = "settings/theme"
    const val INVITE = "invite"
    const val BETA_CODES = "beta_codes"
    const val CHALLENGE_HISTORY = "challenge-history"
    const val SNEAKER = "sneaker/{id}"

    /**
     * 신발 강화(0118 경험치 강화 — 서버에 없으면 예전 재료 3개 강화) — 상세의 강화하기 · 강화 결과 확인이 같은 화면으로. 뒤로는 상세로.
     * material 은 뽑기 결과의 "재료로 쓰면" 줄에서 왔을 때 골라 둘 신발(0 이면 없음)
     */
    const val SNEAKER_UPGRADE = "sneaker/{id}/upgrade?material={material}"
    /** 크루 대기실 — party 는 목록에서 고른(또는 방금 연) 방 번호(0072). 없으면(-1) 예전처럼 크루의 열린 방 하나에 */
    const val LOBBY = "lobby/{crewId}?party={party}"

    /** 크루 러닝 — 같은 크루의 열린 대기실(2026-10-24 장면 02) · 러닝 만들기(03 · 06, 코스 고르기 04 · 05 · 09 포함) */
    const val CREW_ROOMS = "crew-rooms/{crewId}"
    const val CREW_ROOM_NEW = "crew-rooms/{crewId}/new"
    const val RANKING = "ranking"

    /** 개인 러닝 순위(예전 리더보드 화면 — 크루 순위의 "개인 순위") */
    const val RANKING_PERSONAL = "ranking/personal"
    const val CREW_CREATE = "crew/create"
    const val CREW_BOARD = "crew/board/{crewId}"
    /** 글쓰기 — flash 면 번개러닝 모집으로 열린다(함께 뛰기 만들기 → 누구나) */
    const val POST_COMPOSE = "post/compose/{crewId}?flash={flash}"
    const val FLASH_DETAIL = "flash/{postId}"
    const val FLASH_LOBBY = "flash/lobby/{postId}"
    const val COURSES = "courses"

    /** 지도 — 내 주변 번개·코스, 땅따먹기 */
    const val MAP = "map"

    /** 기록 지도 — 달린 길을 모두 겹친 히트맵 */
    const val HISTORY_MAP = "analytics/map"
    const val SNEAKER_DEX = "sneaker/dex"

    /**
     * 거래소의 모델 장부 — 속성 × 등급 × 변형 하나.
     *
     * sell 은 보관함에서 "판매"로 들어왔을 때 그 신발의 로컬 번호다. 값을
     * 들고 오면 판매 등록 창이 그 켤레를 고른 채로 열린다. 등록은 값을 적고
     * 확정해야 끝난다 — 번호를 들고 왔다고 저절로 올라가지 않는다.
     */
    const val MARKET_MODEL = "market/{faction}/{rarity}/{variant}?sell={sell}&model={model}"

    fun sneaker(id: Long) = "sneaker/$id"
    fun sneakerUpgrade(id: Long, material: Long = 0) =
        if (material > 0) "sneaker/$id/upgrade?material=$material" else "sneaker/$id/upgrade"

    /** 거래소의 한 장 — 도감 모델이 있으면 모델 번호로(0107, 같은 등급의 다른 모델과 섞이지 않는다) */
    fun marketModel(key: com.stepup.android.data.remote.ModelKey, sell: Long = 0) =
        "market/${key.faction}/${key.rarity}/${key.variant}?sell=$sell&model=${key.modelId ?: 0}"
    fun lobby(crewId: String) = "lobby/$crewId"

    /** 고른 크루 대기실 */
    fun room(crewId: String, partyId: Long) = "lobby/$crewId?party=$partyId"
    fun crewRooms(crewId: String) = "crew-rooms/$crewId"
    fun crewRoomNew(crewId: String) = "crew-rooms/$crewId/new"

    /**
     * 크루 러닝 입구 — 그 크루의 대기실(출발 전 · 카운트다운)에 들어가 있으면 그 방, 아니면 열린 대기실 목록.
     * 들어가는 것은 목록에서 방을 고를 때뿐이다(예전처럼 저절로 아무 방에 넣지 않는다).
     */
    fun crewRun(crewId: String): String {
        val party = ServiceLocator.crewRepository.party.value
        val id = party.partyId
        // 방을 더 묻지 않게 된 방(내보냄 · 닫힘 · 로그인 필요)은 "들어가 있던 대기실"이 아니다 — 목록으로 간다(2026-11-18 점검)
        val inRoom = party.crewId == crewId && party.flashPostId == null && id != null && party.inRoom &&
            (party.phase == com.stepup.android.data.repo.PartyPhase.LOBBY || party.phase == com.stepup.android.data.repo.PartyPhase.COUNTDOWN)
        return if (inRoom && id != null) room(crewId, id) else crewRooms(crewId)
    }
    fun notice(id: Long) = "notice/$id"
    fun recordStats(month: java.time.YearMonth) = "records/stats?month=$month"
    fun runRecord(id: Long) = "records/run/$id"
    fun runRecordMap(id: Long) = "records/run/$id/map"
    fun crewBoard(crewId: String) = "crew/board/$crewId"

    /** crewId가 비어 있으면 전체 게시판에 쓰는 글 */
    fun postCompose(crewId: String, flash: Boolean = false) = "post/compose/${crewId.ifBlank { NO_CREW }}?flash=$flash"

    fun flashDetail(postId: Long) = "flash/$postId"

    // ── 동네 이야기(목록형 커뮤니티, 2026-09-27) ──
    /** 글 상세 — 댓글 · 반응 · 내 글 관리 · 신고 */
    const val STORY_DETAIL = "story/{postId}"

    /** 글쓰기 · 고치기 — edit 가 0 이면 새 글, resume 이면 쓰다 만 글을 이어 쓴다 */
    const val STORY_COMPOSE = "story/compose?edit={edit}&resume={resume}"

    /** 내 주변 지도 — 장소와 장소마다 글 수 */
    const val STORY_MAP = "story/map"

    /** 내 주변 — 내 위치 사용 · 지역 직접 선택 */
    const val STORY_LOCATION = "story/location"

    /** 지역 직접 선택 */
    const val STORY_REGION = "story/region"

    fun storyDetail(postId: Long) = "story/$postId"
    fun storyCompose(edit: Long = 0L, resume: Boolean = false) = "story/compose?edit=$edit&resume=$resume"

    fun flashLobby(postId: Long) = "flash/lobby/$postId"

    const val NO_CREW = "_"
}

@Composable
fun StepUpRoot() {
    var ready by rememberSaveable { mutableStateOf(false) }
    // 로그인/가이드는 DataStore 값이 로드될 때까지 null — 스플래시가 그 시간을 가려준다.
    val loginMethod by ServiceLocator.userPrefs.loginMethod
        .collectAsState(initial = null)
    val guideSeen by ServiceLocator.userPrefs.guideSeen
        .collectAsState(initial = null)
    val setupSeen by ServiceLocator.userPrefs.s2SetupSeen
        .collectAsState(initial = null)
    // 이 폰이 보이는 판(PRO · LITE, 2026-12-01) — LITE 는 테스트 판에만(스토어 판은 늘 PRO)
    val edition by ServiceLocator.userPrefs.edition
        .collectAsState(initial = null)
    val lite = edition == com.stepup.android.domain.lite.Edition.LITE

    // 로그인 표시와 실제 세션이 어긋나면 로그인 화면을 다시 띄운다.
    //
    // 표시만 보고 통과시키면, 세션을 잃은 사람이 로그인돼 있다고 믿으면서
    // 아무것도 서버에 안 올라가는 상태로 계속 뛰게 된다. 조용히 기록을
    // 잃는 것보다 한 번 더 로그인하는 편이 낫다.
    var sessionChecked by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(loginMethod) {
        if (loginMethod?.isNotEmpty() == true && !ServiceLocator.sessionHolder.isSignedIn()) {
            // Google 로 로그인했던 사람이다 — 로그인 화면이 "다시 로그인해 주세요"(시작·로그인·첫 사용 v1 시안 09)로 알린다
            if (loginMethod == "google") ServiceLocator.userPrefs.setSignInAgain(true)
            ServiceLocator.userPrefs.setLoginMethod("")
        }
        sessionChecked = true
    }

    // 접속 코드 문(0079) — 로그인 · 계정이 바뀔 때와 앱으로 돌아올 때마다 다시 묻는다. 막힌 사람은 코드 입력 화면만 본다
    val accessContext = androidx.compose.ui.platform.LocalContext.current
    val access by com.stepup.android.core.AccessGate.state.collectAsState()
    val accessChecked by com.stepup.android.core.AccessGate.checked.collectAsState()
    val accessFailed by com.stepup.android.core.AccessGate.failed.collectAsState()
    LaunchedEffect(loginMethod, sessionChecked) {
        if (loginMethod != null && sessionChecked) com.stepup.android.core.AccessGate.refresh(accessContext)
    }
    // 첫 답을 8초 넘게 못 받으면(세션이 끊김 · 느린 연결) 더 기다리지 않는다 — 불러오는 중에 갇히지 않게
    var accessWaitOver by remember(loginMethod) { mutableStateOf(false) }
    LaunchedEffect(loginMethod, accessChecked) {
        accessWaitOver = false
        if (!accessChecked) {
            kotlinx.coroutines.delay(8_000)
            accessWaitOver = true
        }
    }
    val accessScope = rememberCoroutineScope()
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        val job = accessScope.launch { com.stepup.android.core.AccessGate.refresh(accessContext) }
        onPauseOrDispose { job.cancel() }
    }

    // 강제 업데이트(서버 0120) — 서버가 이 판을 더는 받지 않으면 업데이트 화면만. 달리는 중 · 저장하는 중에는 러닝 화면을 가리지 않는다
    // (러닝은 이 폰에 남고 업데이트한 뒤 올라간다) — 러닝이 끝나면 그때 보인다
    val updateFlow = remember {
        runCatching { ServiceLocator.server.updateRequired }.getOrNull() ?: kotlinx.coroutines.flow.MutableStateFlow(false)
    }
    val updateRequired by updateFlow.collectAsState()
    val runBusyFlow = remember {
        com.stepup.android.service.WalkSessionService.state
            .map { it.isActive || it.saveStatus == com.stepup.android.service.RunSaveStatus.SAVING }
            .distinctUntilChanged()
    }
    val runBusy by runBusyFlow.collectAsState(initial = false)

    Box(Modifier.fillMaxSize()) {
        NightCanvas(Modifier.fillMaxSize())

        val blocked = access?.blocked == true
        // 로그인 직후 이 계정의 첫 답을 기다리는 동안 — 코드 창이 번쩍 떴다 사라지지 않게 불러오는 중을 보인다(못 받으면 아는 값대로)
        val accessWaiting = loginMethod == "google" && !accessChecked && !accessFailed && !accessWaitOver && access?.mode != "OPEN"
        val stage = when {
            !ready || loginMethod == null || guideSeen == null || setupSeen == null || edition == null || !sessionChecked -> 0
            updateRequired && !runBusy -> 6
            loginMethod!!.isEmpty() -> 1
            accessWaiting -> 5
            blocked -> 4
            // LITE 셸(2026-12-01) — PRO 첫 설정 · 안내 없이 라이트 메인으로
            lite -> 7
            // S2 첫 설정은 새로 온 사람(가이드를 아직 안 본 사람)에게만 — 기존 사용자를 다시 붙잡지 않는다
            guideSeen == false && setupSeen == false -> 3
            else -> 2
        }
        // 앱 진입은 불투명도 180ms(시작·로그인·첫 사용 v1) — 동작 줄이기에서는 바로 바뀐다
        Crossfade(stage, animationSpec = tween(LocalMotion.current.duration(180)), label = "entryStage") { visible ->
        when (visible) {
            0 ->
                SplashScreen(onReady = { ready = true })

            // 로그인 전 — 판이 LITE 면 라이트 시작 화면(같은 구글 로그인 · 같은 접속 코드 문), "PRO 계정으로 들어가기"는 판만 바꾼다
            1 -> LoginScreen(
                onDone = {},
                lite = lite,
                onOpenPro = { accessScope.launch { ServiceLocator.userPrefs.setEdition(com.stepup.android.domain.lite.Edition.PRO) } },
            )

            7 -> com.stepup.android.ui.lite.LiteRoot()

            5 -> com.stepup.android.ui.screens.splash.LaunchScene(com.stepup.android.ui.screens.splash.LaunchStage.Loading)

            6 -> com.stepup.android.ui.screens.splash.UpdateRequiredScreen()

            3 -> com.stepup.android.ui.screens.setup.S2SetupFlow(onDone = {})

            4 -> com.stepup.android.ui.screens.access.AccessCodeScreen(
                status = access ?: com.stepup.android.data.remote.AccessStatusRow(),
                signedIn = loginMethod == "google",
                onGranted = { accessScope.launch { com.stepup.android.core.AccessGate.refresh(accessContext) } },
                checkFailed = accessFailed,
                onSignOut = {
                    // 다른 계정으로 — 설정의 로그아웃과 같은 정리(앞 계정의 사본 · 접속 권한 · 로그인을 이 폰에서 지운다)
                    accessScope.launch {
                        kotlinx.coroutines.withContext(kotlinx.coroutines.NonCancellable) {
                            com.stepup.android.ui.screens.settings.forgetAccountOnPhone(accessContext)
                        }
                    }
                },
            )

            else -> MainScaffold(startTour = guideSeen == false)
        }
        }
        // 크루 출발 연출 — 대기실에서 러닝 화면으로 길이 바뀌어도 3 · 2 · 1 · 0 · StepUP! · 펼침이 끊기지 않게 맨 위에 둔다
        // 라이트 셸(7)도 — 라이트 번개의 출발이 같은 연출을 쓴다
        if (stage == 2 || stage == 7) com.stepup.android.ui.screens.walk.CrewLaunchOverlay()
        // 로그아웃하면 앞 계정의 라이트 값을 비운다
        if (com.stepup.android.domain.lite.LiteFeature.AVAILABLE) com.stepup.android.ui.lite.LiteAccountWatch(loginMethod)
        // 테스트 APK 새 버전 알림 — 스플래시가 끝난 뒤에만(debug 빌드 · 테스트 중이 아닐 때)
        if (stage != 0) com.stepup.android.ui.components.TestUpdatePrompt()
    }
}

@Composable
internal fun MainScaffold(
    startTour: Boolean = false,
    initialTab: Screen = Screen.Run,
    initialRoute: String = initialTab.route,
) {
    // 내가 붙인 신발 이름(2026-10-17) — 신발 이름을 쓰는 모든 화면이 같은 값을 본다
    val nicknames by ServiceLocator.userPrefs.shoeNicknames.collectAsState(initial = emptyMap())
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
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    // 첫 사용 안내(시작·로그인·첫 사용 v1 시안 02)는 한 장짜리 시트다 — 아래 FirstGuideSheet. 예전 스포트라이트 투어는 시작하지 않는다.
    // 고른 뒤에는 이 화면에서 다시 열지 않는다("봤음"을 적기 전에 다시 그려져도)
    var firstGuideClosed by rememberSaveable { mutableStateOf(false) }
    // Browsing the app never prompts for run permissions. Start passive tracking only when already allowed.
    LaunchedEffect(Unit) {
        if (StepPermissions.hasActivityRecognition(context)) {
            ServiceLocator.stepRepository.startTracking()
            // 앱이 꺼진 동안의 걸음(구글 Play 서비스 기록)을 오늘 · 지난 날에 채운다 — 걸음 기록을 처음 켜는 것도 여기
            com.stepup.android.sensor.DailyStepsWorker.schedule(context)
            launch(kotlinx.coroutines.Dispatchers.IO) { runCatching { com.stepup.android.sensor.DailyStepsWorker.sync(context.applicationContext) } }
        }
    }

    val navController = rememberNavController()

    // 앱이 죽어 멈춘 러닝이 있으면 묻는다. 저장하던 중에 죽었으면 묻지 않고 다시 저장한다.
    // 걸음 권한이 없으면 러닝 서비스를 띄울 수 없으므로(안드로이드 14 건강 서비스) 권한이 있을 때만.
    LaunchedEffect(Unit) { com.stepup.android.service.WalkSessionService.checkRecovery() }
    val pendingRun by com.stepup.android.service.WalkSessionService.recovery.collectAsState()
    // 지금 로그인한 계정 — 다른 계정(또는 로그인 전)에서 멈춘 러닝은 이어 달리지 않고 저장만 한다
    var currentOwner by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(pendingRun) {
        currentOwner = runCatching { ServiceLocator.sessionHolder.recordingOwner() }.getOrNull()
    }
    // WEB3 지갑 고르기(2026-10-18) — 앱의 "지갑 연결" 버튼은 모두 이 창을 연다(MetaMask · OKX, GIWA 준비 중 — Rabby 는 2026-12-10 뺐다)
    var walletPicker by rememberSaveable { mutableStateOf(false) }
    // 스토어 판(WEB3 = false)에는 지갑 연결이 없다 — 여는 버튼도 숨기지만, 혹시 남은 길이 있어도 창을 열지 않는다
    if (walletPicker && com.stepup.android.BuildConfig.WALLET_LINK) {
        com.stepup.android.ui.screens.rewards.WalletConnectSheet(
            onDismiss = { walletPicker = false },
            // 연결 완료에서 선물을 받았으면 "상급 뽑기 하러 가기" — 신발 › 뽑기 › 상급 칸
            onOpenDraw = {
                walletPicker = false
                com.stepup.android.ui.screens.gacha.DrawTabFocus.premium.value = true
                navController.switchTab(Screen.Draw)
            },
        )
    }

    pendingRun?.takeIf { currentOwner != null }?.let { checkpoint ->
        if (StepPermissions.hasActivityRecognition(context)) {
            if (checkpoint.phase == com.stepup.android.service.RunCheckpointPhase.SETTLING) {
                LaunchedEffect(checkpoint.state.startedAt) {
                    com.stepup.android.service.WalkSessionService.recover(context, finish = true)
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
                        com.stepup.android.service.WalkSessionService.recover(context, finish = false)
                        navController.navigate(Routes.RUN)
                    },
                    onFinish = {
                        com.stepup.android.service.WalkSessionService.recover(context, finish = true)
                        if (!liteLeft) navController.navigate(Routes.RUN)
                    },
                )
            }
        }
    }

    // 로그인이 필요해 멈췄던 초대 — 로그인하고 새로 열린 앱 화면이면 알림함에서 그 초대를 다시 보인다(자동 수락 없음)
    val scaffoldOpenedAt = remember { android.os.SystemClock.elapsedRealtime() }
    val reopenInvite by ServiceLocator.notificationRepository.inviteAfterSignIn.collectAsState()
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
                val party = com.stepup.android.core.ServiceLocator.crewRepository.party.value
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
            // 긴급 퀘스트(QUEST_OPEN · QUEST_START, 0146) — 함께 뛰기 › 번개러닝 맨 위 카드. 출발한 퀘스트면 아래 출발 맡은 곳이 러닝을 켠다
            InviteLinks.PushTarget.Quest -> {
                com.stepup.android.ui.screens.community.TogetherFocus.requested = true
                navController.switchTab(Screen.Community)
            }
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
    val balanceFlow = remember { ServiceLocator.rewardRepository.balance.map<Double, Double?> { it } }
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
    val weatherOn by ServiceLocator.userPrefs.weatherBackground.collectAsState(initial = false)
    val weather by com.stepup.android.data.weather.WeatherBackground.scene.collectAsState()
    val weatherPick = weather.takeIf { weatherOn }
    LaunchedEffect(weatherOn, currentRoute) {
        if (!weatherOn) com.stepup.android.data.weather.WeatherBackground.clear()
        else if (currentRoute == Screen.Run.route) com.stepup.android.data.weather.WeatherBackground.refresh(context)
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
                        com.stepup.android.ui.components.RasterCache.isReady(context.resources, com.stepup.android.ui.components.HomePhotos.all[it].res)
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
                com.stepup.android.ui.components.RasterCache.prewarm(context.resources, com.stepup.android.ui.components.HomePhotos.all[next].res)
            }
            previousRoute = currentRoute
        }
    }
    // 자주 여는 탭의 큰 그림(내 정보 패스 사진 · 뽑기 상자)은 첫 화면이 뜬 뒤 뒤에서 미리 풀어 둔다
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(1_500)
        com.stepup.android.ui.components.RasterCache.prewarm(
            context.resources,
            com.stepup.android.R.drawable.home_banner_blue_night,
            com.stepup.android.R.drawable.draw_box_closed_free,
            com.stepup.android.R.drawable.draw_box_closed_premium,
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
    val unreadNotifications by ServiceLocator.notificationRepository.unreadCount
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
                                androidx.compose.ui.res.stringResource(R.string.profile_tab_settings),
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
                        if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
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
                    onOpenPup = if (com.stepup.android.ui.screens.pup.PupFeature.shown(ServiceLocator.pup.state.collectAsStateWithLifecycle().value, ServiceLocator.pup.economy.collectAsStateWithLifecycle().value)) ({ navController.navigate(Routes.PUP) }) else null,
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
                val boxStatus by ServiceLocator.shoeRules.boxes.collectAsStateWithLifecycle()
                val boxScope = rememberCoroutineScope()
                // 지갑 페이지에서 연결하고 오거나 러닝을 마치고 오면 수가 바뀌어 있다 — 돌아올 때마다 다시 읽는다(상자 현황도)
                androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
                    drawVm.refresh()
                    if (ServiceLocator.economyApi.isConfigured) {
                        boxScope.launch { runCatching { ServiceLocator.shoeRules.refreshBoxes() } }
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
                            // 연결 완료는 지갑 고르기 창이 보인다(받은 선물 · 상급 뽑기 하러 가기) — 뽑기 화면이 한 번 더 띄우지 않게
                            // 예전의 연결 확인(watchWalletLink → 08 시트)은 부르지 않는다. 수는 화면에 돌아올 때 다시 읽는다
                            onConnectWallet = { walletPicker = true },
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
                                if (!com.stepup.android.service.WalkSessionService.state.value.isActive) {
                                    com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
                                    com.stepup.android.domain.RunPlans.set(com.stepup.android.domain.RunPlan.Free)
                                }
                                navController.navigate(Routes.RUN_NOW)
                            },
                            onNoticeDone = drawVm::consumeNotice,
                            // 상자를 산 뒤(서버 확인) — 뽑기 칸의 남은 수를 다시 읽는다
                            onBoxesBought = drawVm::refresh,
                            // 22 로그인 전 — 로그인 화면으로. 서버 설정이 없는 빌드는 로그인할 수 없어 누를 수 없는 버튼(null)
                            onSignIn = if (!ServiceLocator.economyApi.isConfigured) null else ({
                                drawScope.launch {
                                    try {
                                        com.stepup.android.ui.components.returnToSignIn(context)
                                    } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) {
                                        android.widget.Toast.makeText(context, R.string.feed_save_failed, android.widget.Toast.LENGTH_SHORT).show()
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
                        if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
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
                    faction = entry.arguments?.getString("faction").orEmpty(),
                    rarity = entry.arguments?.getString("rarity").orEmpty(),
                    variant = entry.arguments?.getInt("variant") ?: 0,
                    modelId = entry.arguments?.getInt("model")?.takeIf { it > 0 },
                    sellLocalId = entry.arguments?.getLong("sell") ?: 0L,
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
                        if (!com.stepup.android.service.WalkSessionService.state.value.isActive) {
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
                    onOpenPup = if (com.stepup.android.ui.screens.pup.PupFeature.shown(ServiceLocator.pup.state.collectAsStateWithLifecycle().value, ServiceLocator.pup.economy.collectAsStateWithLifecycle().value)) ({ navController.navigate(Routes.PUP) }) else null,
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
                    autoStart = entry.arguments?.getBoolean("start") ?: false,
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
                val savedExperience by com.stepup.android.core.ServiceLocator.userPrefs.runExperience.collectAsState(initial = null)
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
                                com.stepup.android.core.ServiceLocator.courseRepository.clearSelection()
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                            }
                            startFresh(com.stepup.android.domain.RunPlan.Free)
                        }
                    },
                    onGoals = { navController.navigate(Routes.RUN_GOALS) },
                    onChallenges = { code ->
                        com.stepup.android.ui.screens.challenge.ChallengeFocus.code = code
                        navController.navigate(Routes.CHALLENGES) { launchSingleTop = true }
                    },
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
                        val party = com.stepup.android.core.ServiceLocator.crewRepository.party.value
                        val partyCrew = party.crewId
                        when {
                            com.stepup.android.service.WalkSessionService.state.value.isActive -> navController.backToRun()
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
                                com.stepup.android.core.ServiceLocator.courseRepository.clearSelection()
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
                                com.stepup.android.ui.components.returnToSignIn(context)
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                android.widget.Toast.makeText(context, R.string.feed_save_failed, android.widget.Toast.LENGTH_SHORT).show()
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
                    val active = com.stepup.android.service.WalkSessionService.state.value.isActive
                    if (active) navController.backToRun()
                    active
                }
                com.stepup.android.ui.screens.walk.CourseRecommendScreen(
                    onBack = { navController.popBackStack() },
                    // 이 코스로 시작 — 그 코스를 골라 두고 러닝(권한 안내 → 3-2-1)으로
                    onStart = { course ->
                        if (!backToRun()) courseScope.launch {
                            val repo = com.stepup.android.core.ServiceLocator.courseRepository
                            val id = repo.localIdFor(course.id) ?: return@launch
                            repo.select(id)
                            startFresh()
                        }
                    },
                    onFreeRun = {
                        if (!backToRun()) courseScope.launch {
                            // 자유 러닝은 코스 안내 없이
                            com.stepup.android.core.ServiceLocator.courseRepository.clearSelection()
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
                        if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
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
                        walletScope.openWalletPage(context) {
                            android.widget.Toast.makeText(context, context.getString(R.string.wallet_web_offline), android.widget.Toast.LENGTH_SHORT).show()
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
                        ServiceLocator.communityRepository.focusComment(target)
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
                                com.stepup.android.ui.components.returnToSignIn(context)
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                android.widget.Toast.makeText(context, R.string.feed_save_failed, android.widget.Toast.LENGTH_SHORT).show()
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
                    id = entry.arguments?.getLong("id") ?: 0L,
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
            composable(Routes.CHALLENGES) {
                com.stepup.android.ui.screens.challenge.ChallengesScreen(
                    onBack = { navController.popBackStack() },
                    // 지금 달리기 · 혼자 러닝 시작 — 러닝 시작 화면으로 돌아가 혼자 러닝(권한 안내 → 출발 전 확인)을 그대로 연다
                    onStartSolo = {
                        com.stepup.android.ui.screens.walk.RunMenuIntent.solo = true
                        if (!navController.popBackStack(Routes.RUN_MENU, inclusive = false)) {
                            navController.navigate(Routes.RUN_MENU) { launchSingleTop = true }
                        }
                    },
                )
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
                val month = entry.arguments?.getString("month")
                    ?.let { runCatching { java.time.YearMonth.parse(it) }.getOrNull() } ?: java.time.YearMonth.now()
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
                val id = entry.arguments?.getLong("id") ?: 0L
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
                    id = entry.arguments?.getLong("id") ?: 0L,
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
                    sneakerId = entry.arguments?.getLong("id") ?: 0L,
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
                    sneakerId = entry.arguments?.getLong("id") ?: 0L,
                    material = entry.arguments?.getLong("material") ?: 0L,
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
                val crewId = entry.arguments?.getString("crewId").orEmpty()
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
                val crewId = entry.arguments?.getString("crewId").orEmpty()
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
                    crewId = entry.arguments?.getString("crewId").orEmpty(),
                    partyId = entry.arguments?.getLong("party")?.takeIf { it > 0 },
                    onBack = { navController.popBackStack() },
                    // 놓친 출발(meet-16)의 "혼자 달리기" — 고른 코스를 풀고 자유 러닝(크루 달리기 입구의 자유 러닝과 같다)
                    onSoloRun = {
                        lobbyScope.launch {
                            try {
                                com.stepup.android.core.ServiceLocator.courseRepository.clearSelection()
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
                    if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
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
                    crewId = entry.arguments?.getString("crewId").orEmpty(),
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
                val postId = entry.arguments?.getLong("postId") ?: 0L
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
                    flashPostId = entry.arguments?.getLong("postId") ?: 0L,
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
                val raw = entry.arguments?.getString("crewId").orEmpty()
                val crewId = if (raw == Routes.NO_CREW) "" else raw
                PostComposeScreen(
                    crewId = crewId,
                    startFlash = entry.arguments?.getBoolean("flash") == true,
                    crewName = ServiceLocator.crewRepository.crewOf(crewId)?.name.orEmpty(),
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

    // 긴급 퀘스트 출발(0146) — 참여한 퀘스트의 모집이 끝나는 분 00초에 어느 화면에 있든 혼자 러닝을 켜고 러닝 화면으로
    com.stepup.android.ui.screens.walk.UrgentQuestStartHost(
        onRunStarted = {
            com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
            com.stepup.android.domain.RunPlans.clear()
            navController.navigate(Routes.RUN) { launchSingleTop = true }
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

    // 새 업적(2026-12-11 업적 시안 04) — 탭 첫 화면에서 한 번. 러닝 중 · 러너 레벨 알림이 떠 있으면 미룬다
    com.stepup.android.ui.screens.profile.AchievementNewHost(
        allowed = currentRoute in setOf(Screen.Run.route, Screen.Customize.route, Screen.Community.route, Screen.Bag.route, Screen.Profile.route) &&
            !(startTour && !firstGuideClosed) && pendingRun == null,
        onOpenAchievements = { navController.navigate(Routes.ACHIEVEMENTS) { launchSingleTop = true } },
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
                    scope.launch { ServiceLocator.userPrefs.setGuideSeen() }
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
    if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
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

/** 하단 탭 줄의 testTag — 화면 검사가 화면 안의 같은 이름 탭과 구분하는 데 쓴다. */
const val BOTTOM_NAV_TAG = "bottom-nav"

/** 뽑기 결과에서 신발 탭으로 넘기는 받은 신발 번호(신발 탭 항목의 SavedStateHandle) */
private const val RECEIVED_SHOE_KEY = "draw_received_shoe"

/** 뽑기 화면의 글자 탭에서 신발 탭으로 넘기는 칸 이름(내 신발 · 보관함) */
private const val SHOE_SECTION_KEY = "shoes_open_section"

@Composable
private fun VoltNavBar(navController: NavHostController, currentRoute: String?) {
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth()) {
    val density = androidx.compose.ui.platform.LocalDensity.current
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val labelStyle = com.stepup.android.ui.components.StepUpUi.type.tabLabel.copy(textAlign = TextAlign.Center)
    val labels = bottomTabs.map { stringResource(it.labelRes) }
    val measureStyle = labelStyle
    // Allocate spare space to long localized labels without defeating system font scaling.
    val preferredWidths = labels.map { label ->
        val measured = measurer.measure(text = label, style = measureStyle, softWrap = false)
        (with(density) { measured.size.width.toDp().value } + 10f)
            .coerceAtLeast(StepUpDesign.TouchTarget.value)
    }
    val equalWidth = maxWidth.value / labels.size
    val minimumWidth = StepUpDesign.TouchTarget.value
    val widths = if (preferredWidths.all { it <= equalWidth }) labels.map { equalWidth } else {
        val spare = maxWidth.value - preferredWidths.sum()
        if (spare >= 0f) preferredWidths.map { it + spare / labels.size } else {
            val needs = preferredWidths.map { (it - minimumWidth).coerceAtLeast(0f) }
            val available = (maxWidth.value - minimumWidth * labels.size).coerceAtLeast(0f)
            val totalNeed = needs.sum().coerceAtLeast(1f)
            needs.map { minimumWidth + available * it / totalNeed }
        }
    }
    val labelHeightPx = bottomTabs.mapIndexed { index, screen ->
        val labelWidth = with(density) { (widths[index].dp - 8.dp).roundToPx().coerceAtLeast(1) }
        measurer.measure(
            text = stringResource(screen.labelRes), style = measureStyle,
            constraints = androidx.compose.ui.unit.Constraints(maxWidth = labelWidth),
        ).size.height
    }.maxOrNull() ?: 0
    val labelHeight = with(density) { labelHeightPx.toDp() }
    // UI 최종 통합안(2026-10-25) — 반투명 탭바(다크 #070B14 82% · 라이트 #FAFAFC 92%) + 위 0.5dp 선, 선택만 블루. 파란 타일 없음
    val ui = com.stepup.android.ui.components.StepUpUi.colors
    Column(
        Modifier
            .fillMaxWidth()
            .background(ui.tabBar),
    ) {
        // 흰 테두리(2026-11-07) — 다크는 위 선을 흰 12% · 1dp 로(라이트는 예전 0.5dp 구분선 그대로)
        val rimTop = ui.dark && com.stepup.android.ui.components.StepUpUi.RimOn
        Box(
            Modifier.fillMaxWidth().height(if (rimTop) 1.dp else 0.5.dp)
                .background(if (rimTop) Color(0x1FFFFFFF) else ui.separator),
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                // 프로필 화면 안에도 "프로필" 탭이 있다. 검사가 하단 탭만 집도록 이름을 단다.
                .testTag(BOTTOM_NAV_TAG)
                .navigationBarsPadding()
                // 탭 줄(아이콘 26 · 글자 10.5) — 그 아래로 시스템 안전 영역만큼 더 내려간다
                .heightIn(min = 58.dp)
                .padding(top = 6.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val parent = parentTabOf(currentRoute)
            bottomTabs.forEachIndexed { index, screen ->
                NavTab(
                    screen = screen,
                    slotWeight = widths[index],
                    labelHeight = labelHeight,
                    labelStyle = labelStyle,
                    selected = parent == screen,
                    onClick = {
                        if (parent == screen) {
                            // 같은 탭의 하위 화면에 있으면 그 탭의 첫 화면으로 돌아간다.
                            // 첫 화면이 백스택에 없으면(다른 길로 들어왔으면) 탭 전환으로 간다.
                            if (currentRoute != screen.route &&
                                !navController.popBackStack(screen.route, inclusive = false)
                            ) {
                                navController.switchTab(screen)
                            }
                        } else {
                            navController.switchTab(screen)
                        }
                    },
                )
            }
        }
    }
    }
}

@Composable
private fun RowScope.NavTab(
    screen: Screen, labelHeight: androidx.compose.ui.unit.Dp,
    slotWeight: Float,
    labelStyle: androidx.compose.ui.text.TextStyle,
    selected: Boolean, onClick: () -> Unit,
) {
    // UI 최종 통합안 — 고른 탭만 블루(표면 위 파란 글자), 나머지는 보조 글자색. 아이콘은 가는 선, 커뮤니티는 고르면 채운 모양
    val ui = com.stepup.android.ui.components.StepUpUi.colors
    val tint by animateColorAsState(
        targetValue = if (selected) ui.accentText else ui.secondaryLabel,
        label = "navTabTint",
    )
    Column(
        modifier = Modifier.weight(slotWeight)
            // 기능을 설명하기 전에 "그게 이 버튼 안에 있다"부터 보여준다.
            .guideTarget(GuideTour.Targets.tab(screen.route))
            .semantics { this.selected = selected }
            .feedbackClickable(cue = FeedbackCue.Select, role = Role.Tab) { onClick() }
            .heightIn(min = 52.dp)
            .padding(horizontal = 4.dp, vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    ) {
        Icon(
            imageVector = tabIcon(screen, selected),
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(26.dp).testTag("nav-icon-${screen.route}"),
        )
        Text(
            text = stringResource(screen.labelRes),
            modifier = Modifier.fillMaxWidth().heightIn(min = labelHeight).testTag("nav-label-${screen.route}"),
            color = tint,
            style = labelStyle,
            softWrap = true,
        )
    }
}

/** 하단 탭 아이콘 — 가는 선 아이콘(통합안). 커뮤니티만 고르면 채운 모양(시안) */
private fun tabIcon(screen: Screen, selected: Boolean): ImageVector = when (screen) {
    Screen.Run -> com.stepup.android.ui.components.StepUpIcons.TabRun
    Screen.Customize -> com.stepup.android.ui.components.StepUpIcons.TabShoe
    Screen.Draw -> com.stepup.android.ui.components.StepUpIcons.TabDraw
    Screen.Community -> if (selected) Icons.Filled.Groups else com.stepup.android.ui.components.StepUpIcons.TabCommunity
    Screen.Profile -> com.stepup.android.ui.components.StepUpIcons.TabProfile
    // 아이템(가방) — 상자 선 아이콘. 고르면 채운 모양
    Screen.Bag -> if (selected) Icons.Filled.Inventory2 else Icons.Outlined.Inventory2
}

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
    val started = java.time.format.DateTimeFormatter.ofPattern("HH:mm")
        .format(java.time.Instant.ofEpochMilli(state.startedAt).atZone(java.time.ZoneId.systemDefault()))
    val minutes = state.elapsedSec / 60
    com.stepup.android.ui.components.DialogPanel(
        title = androidx.compose.ui.res.stringResource(R.string.run_recover_title),
        onDismiss = {},
        actions = {
            if (sameAccount && !lite) {
                com.stepup.android.ui.components.VoltButton(
                    androidx.compose.ui.res.stringResource(R.string.run_recover_resume), onResume,
                    Modifier.fillMaxWidth().testTag("run-recover-resume"),
                )
                com.stepup.android.ui.components.GhostButton(
                    androidx.compose.ui.res.stringResource(R.string.run_recover_finish), onFinish,
                    Modifier.fillMaxWidth().testTag("run-recover-finish"),
                )
            } else {
                com.stepup.android.ui.components.VoltButton(
                    androidx.compose.ui.res.stringResource(R.string.run_recover_finish), onFinish,
                    Modifier.fillMaxWidth().testTag("run-recover-finish"),
                )
            }
        },
    ) {
        androidx.compose.material3.Text(
            when {
                !sameAccount -> androidx.compose.ui.res.stringResource(R.string.run_recover_other_account)
                lite -> androidx.compose.ui.res.stringResource(R.string.lsh_recover_lite_body)
                else -> androidx.compose.ui.res.stringResource(R.string.run_recover_body, started, "%,d".format(state.steps), minutes)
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
private fun kotlinx.coroutines.CoroutineScope.openWalletPage(context: android.content.Context, onOffline: () -> Unit) {
    launch {
        when (val link = com.stepup.android.ui.screens.rewards.openWalletPageLink()) {
            is com.stepup.android.ui.screens.rewards.WalletPageLink.Open ->
                com.stepup.android.core.ExternalIntents.openUrl(context, link.url)
            com.stepup.android.ui.screens.rewards.WalletPageLink.SignIn -> android.widget.Toast.makeText(
                context, context.getString(R.string.wallet_web_sign_in), android.widget.Toast.LENGTH_SHORT).show()
            com.stepup.android.ui.screens.rewards.WalletPageLink.Offline -> onOffline()
        }
    }
}
