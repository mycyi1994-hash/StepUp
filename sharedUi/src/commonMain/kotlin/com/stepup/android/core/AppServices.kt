package com.stepup.android.core

import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.repo.BoostRepository
import com.stepup.android.data.repo.EconomySync
import com.stepup.android.data.repo.RewardRepository
import com.stepup.android.data.repo.SneakerRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * 공용 화면이 쓰는 저장소(안드로이드 ServiceLocator 의 화면 쪽 자리, 2026-11-03 iOS C3). 앱이 켜질 때 한 번 채운다 —
 * iOS 는 IosApp, 안드로이드가 같은 화면을 쓰게 되면 ServiceLocator 가 같은 저장소를 넣는다. 이름은 안드로이드 ServiceLocator 와 같다.
 */
object AppServices {
    lateinit var userPrefs: UserPrefs
    lateinit var rewardRepository: RewardRepository
    lateinit var sneakerRepository: SneakerRepository
    lateinit var boostRepository: BoostRepository
    lateinit var economySync: EconomySync
    lateinit var stepRepository: com.stepup.android.data.repo.StepRepository
    lateinit var avatarRepository: com.stepup.android.data.repo.AvatarRepository
    lateinit var notificationRepository: com.stepup.android.data.repo.NotificationRepository
    lateinit var database: com.stepup.android.data.local.AppDatabase
    lateinit var crewRepository: com.stepup.android.data.repo.CrewRepository
    lateinit var communityRepository: com.stepup.android.data.repo.CommunityRepository
    lateinit var crewHome: com.stepup.android.data.repo.CrewHomeRepository
    lateinit var crewRun: com.stepup.android.data.repo.CrewRunRepository
    lateinit var profileEditor: com.stepup.android.data.repo.ProfileEditor
    lateinit var runRecordsRepository: com.stepup.android.data.repo.RunRecordsRepository
    lateinit var placeSearch: com.stepup.android.data.repo.PlaceSearch
    lateinit var announcementRepository: com.stepup.android.data.repo.AnnouncementRepository
    lateinit var rankingRepository: com.stepup.android.data.repo.RankingRepository
    lateinit var leaderboards: com.stepup.android.data.repo.LeaderboardSource
    lateinit var courseRepository: com.stepup.android.data.repo.CourseRepository
    lateinit var eventRepository: com.stepup.android.data.repo.EventRepository
    lateinit var marketRepository: com.stepup.android.data.repo.MarketRepository
    lateinit var runningFeedRepository: com.stepup.android.data.repo.RunningFeedRepository
    lateinit var coachingRepository: com.stepup.android.data.repo.CoachingRepository
    /** 크루 명함 · 채팅 — 사진은 화면 그림(ImageBitmap)으로 받는다(안드로이드는 Bitmap 을 감싼다) */
    lateinit var crewCards: com.stepup.android.data.repo.CrewCardRepository<*>
    lateinit var crewChat: com.stepup.android.data.repo.CrewChatRepository<androidx.compose.ui.graphics.ImageBitmap>
    /** 크루 대표 사진(화면 그림) — 없거나 못 받으면 null */
    var crewImage: suspend (crewId: String, version: Int) -> androidx.compose.ui.graphics.ImageBitmap? = { _, _ -> null }

    /** 이 폰이 지금 러닝 중인가(안드로이드 com.stepup.android.core.AppServices.run.state.isActive · iOS 러닝 세션) */
    var runActive: () -> kotlinx.coroutines.flow.StateFlow<Boolean> = { kotlinx.coroutines.flow.MutableStateFlow(false) }

    /** 러닝 한 번(안드로이드 WalkSessionService · iOS 러닝 세션) */
    var run: RunSessionControl = NoRunSession

    /** 모임(크루 · 번개) 러닝을 켠다 — 켜졌으면 true(안드로이드 WalkSessionService.start · iOS 러닝 세션) */
    /** 뽑기 화면의 기억(결과를 아직 모르는 요청 · 본 기회 수) — 안드로이드 설정 파일 stepup_draw · iOS UserDefaults */
    var drawMemory: com.stepup.android.ui.screens.gacha.DrawMemory = com.stepup.android.ui.screens.gacha.InMemoryDrawMemory()
    /** 뽑기 서버(검사는 흉내 낸 서버로 바꾼다) */
    var drawSource: () -> com.stepup.android.ui.screens.gacha.DrawSource = { com.stepup.android.ui.screens.gacha.ServerDrawSource() }
    lateinit var territoryApi: com.stepup.android.data.remote.TerritoryApi
    lateinit var inviteApi: com.stepup.android.data.remote.InviteApi
    lateinit var accessApi: com.stepup.android.data.remote.AccessApi
    var startGroupRun: (party: com.stepup.android.data.repo.PartyState, title: String) -> Boolean = { party, title ->
        run.start(party.partySize, com.stepup.android.service.StartGroup.of(party, title))
        true
    }

    /** 지금 계정의 기록 주인이 바뀌는 흐름(안드로이드 ServiceLocator.recordingOwnerFlow) */
    var recordingOwnerFlow: () -> kotlinx.coroutines.flow.Flow<String> = { kotlinx.coroutines.flow.flowOf("") }

    lateinit var forgeRepository: com.stepup.android.data.repo.ForgeRepository
    /** 지금의 신발 규칙(경제 4판, 서버 0116) */
    lateinit var shoeRules: com.stepup.android.data.repo.ShoeRulesRepository
    /** 러너 레벨 · 이름 옆 배지 */
    lateinit var runnerLevel: com.stepup.android.data.repo.RunnerLevelRepository
    /** 스댕이(펍) */
    lateinit var pup: com.stepup.android.data.repo.PupRepository
    /** 대격변 5판 신발 갈래 · 포인트 */
    lateinit var statV5: com.stepup.android.data.repo.StatV5Repository
    /** 가방(러닝 아이템) */
    lateinit var itemsRepository: com.stepup.android.data.repo.ItemsRepository
    /** 하루 걸음 올리기(체인 하루 걸음 기록) */
    lateinit var dailyStepsUploader: com.stepup.android.data.repo.DailyStepsUploader
    /** 걸음 상자 받기 */
    var stepBoxClaim: suspend () -> com.stepup.android.data.remote.ServerResult<com.stepup.android.data.remote.StepBox> =
        { com.stepup.android.data.remote.ServerResult.Retry("unavailable") }
    /** 인터넷이 다시 된 횟수(안드로이드 NetworkWatch.back) — 바뀔 때마다 못 읽은 것을 한 번 더 읽는다 */
    var networkBack: kotlinx.coroutines.flow.StateFlow<Int> = kotlinx.coroutines.flow.MutableStateFlow(0)
    /** 신발 다 씀 알림을 띄울 수 있는가(안드로이드 ShoeDurabilityAlerts.canAlert — 알림 권한 · 채널) */
    var shoeAlertsAvailable: () -> Boolean = { true }
    /** 업데이트하러(서버 0120 강제 업데이트) — 안드로이드: 테스트 APK 는 앱 안 새 빌드 받기, 아니면 Google Play 의 이 앱. iOS: App Store */
    var openUpdate: () -> Unit = {}
    /** 처음 설치한 뒤 한 번도 업데이트하지 않았는가(업데이트 소식을 새 설치에는 띄우지 않는다) — 안드로이드 패키지 설치 · 갱신 시각 */
    var freshInstall: () -> Boolean = { false }
    /** 스토어의 이 앱 화면(리뷰 쓰는 곳) — 안드로이드 Play 스토어 · iOS App Store */
    var openStoreReview: () -> Unit = {}
    /** 걸음 기록을 켠 뒤 — 앱이 꺼진 동안의 걸음을 채운다(안드로이드 DailyStepsWorker — 구글 Play 서비스 기록) */
    var onStepTrackingStarted: () -> Unit = {}
    /** 남은 러닝을 서버에 올리기를 다시 건다(안드로이드 SessionUploadWorker.schedule) */
    var sendRuns: () -> Unit = {}


    /** 다시 로그인하러 갈 때 앱이 할 일(달리던 러닝 멈추기 · 로그인 화면으로) */
    var onReturnToSignIn: suspend () -> Unit = {}

    lateinit var sessionHolder: com.stepup.android.data.remote.SessionHolder
    lateinit var server: com.stepup.android.data.remote.StepUpServer
    lateinit var economyApi: com.stepup.android.data.remote.EconomyApi

    /** 계정 지우기 — 서버가 지웠는가. iOS 는 Apple 로그인 토큰 철회를 먼저 한다(App Store 5.1.1(v)) */
    var deleteAccount: suspend () -> com.stepup.android.data.remote.AccountDeletion = { server.deleteAccount() }

    /** 이 폰에서 계정을 잊을 때 앱이 먼저 할 일(달리는 러닝 멈추기 · 앱 파일 지우기 · 로그인 저장 지우기) */
    var onForgetAccount: suspend () -> Unit = {}

    /** 이 폰에서 계정을 다 잊었다 — 앱 뿌리가 로그인 첫 화면으로(안드로이드는 로그인 표시가 지워지면 저절로) */
    var onSignedOut: () -> Unit = {}

    /** 알림 설정을 서버로 보내는 쪽 — iOS 는 푸시를 붙이기 전까지 NoPush */
    var pushRegistrar: PushPreferences = NoPush

    /** 서버 경제인가(서버 주소가 있는 빌드는 언제나) */
    var serverEconomyOn: Boolean = true

    private val economyScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    /** 서버 경제를 뒤에서 한 번 맞춘다(안드로이드 ServiceLocator.refreshEconomyInBackground 와 같다) */
    fun refreshEconomyInBackground() {
        economyScope.launch { runCatching { economySync.refresh() } }
    }
}
