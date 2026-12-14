package com.stepup.android.ui.screens.profile

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.settings.V3IconTile
import com.stepup.android.ui.screens.settings.V3Number
import com.stepup.android.ui.screens.settings.V3Tint
import com.stepup.android.ui.screens.settings.v3Card
import com.stepup.android.ui.screens.settings.v3Edge
import com.stepup.android.ui.screens.settings.v3Face
import kotlin.math.roundToInt
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Redeem
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material.icons.filled.TrendingUp
import androidx.compose.material.icons.filled.Whatshot
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.repo.CommunityRepository
import com.stepup.android.data.local.RewardDao
import com.stepup.android.data.local.RewardType
import com.stepup.android.data.local.WalkSessionDao
import com.stepup.android.data.repo.CrewRepository
import com.stepup.android.data.repo.SneakerRepository
import com.stepup.android.data.repo.StepRepository
import com.stepup.android.domain.Achievement
import com.stepup.android.domain.AchievementBook
import com.stepup.android.domain.AchievementCategory
import com.stepup.android.domain.AchievementGrade
import com.stepup.android.domain.AchievementMetrics
import com.stepup.android.ui.components.BarMeter
import com.stepup.android.ui.components.DetailPage
import com.stepup.android.ui.components.GlowCard
import com.stepup.android.ui.components.PillChip
import com.stepup.android.ui.theme.CarbonHigh
import com.stepup.android.ui.theme.Edge
import com.stepup.android.ui.theme.Silver
import com.stepup.android.ui.theme.Slate
import com.stepup.android.ui.theme.Snow
import com.stepup.android.ui.theme.Volt
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.repo.BoardSyncState
import com.stepup.android.data.repo.CrewSyncState
import com.stepup.android.domain.RecordingOwner
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.stateIn

/**
 * 업적 100종 — 실데이터로 잠금 해제를 판정한다.
 * 걸음·거리·세션은 기록 테이블, 뽑기는 원장 · 서버 뽑기 기회 · 신발, 강화·파티·이벤트는 SUP 원장,
 * 도감·레벨은 스니커즈 인벤토리, 글 수는 커뮤니티에서 온다.
 */
class AchievementsViewModel(
    stepRepository: StepRepository,
    sneakerRepository: SneakerRepository,
    crewRepository: CrewRepository,
    private val walkSessionDao: WalkSessionDao,
    rewardDao: RewardDao,
    communityRepository: CommunityRepository,
    /** 지금 계정의 기록 주인(account:… · guest · legacy) — 업적 최고값을 계정마다 둔다 */
    owner: Flow<String>,
    private val prefs: UserPrefs,
    /** 서버가 센 가장 긴 러닝 목표 연속(오늘의 보상 0118 streak_best) — 모르면 null */
    serverStreakBest: Flow<Int?> = kotlinx.coroutines.flow.flowOf(null),
) : ViewModel() {

    // 크루와 글은 서버에만 있다 — 이 화면에서 새로 받아 끝났을 때(Ready)만 그 수를 최고값으로 적는다.
    // 받기 전 · 못 받은 목록은 비었거나(0) 앞 계정 것일 수 있다
    private val crewsLoaded = MutableStateFlow(false)
    private val postsLoaded = MutableStateFlow(false)

    init {
        // 크루와 글은 서버에만 있다. 업적 화면만 먼저 열어도 세어지도록 받아 둔다.
        viewModelScope.launch {
            crewsLoaded.value = crewRepository.refresh() == CrewSyncState.Ready
            postsLoaded.value = communityRepository.refresh() == BoardSyncState.Ready
        }
    }

    // 누적 걸음 · 거리는 아래 [achievements] 에서 계정의 러닝으로 센다(2026-12-09 — 예전엔 이 폰의 하루 걸음 전체라 새 계정에도 열렸다)
    private val activity = combine(
        // 연속 달성은 가장 길었던 값으로 연다 — 지금 이어진 값은 하루를 놓치면 0 이 된다. 러닝 목표 연속은 서버가 센다(0118),
        // 이 폰이 예전에 하루 전체 걸음으로 센 값은 연 티어가 다시 잠기지 않게만 남긴다
        stepRepository.bestStreak,
        serverStreakBest,
        rewardDao.observeEarnedTotal(),
    ) { localStreak, serverStreak, earned ->
        AchievementMetrics(
            streak = AchievementBook.streakCount(localStreak, serverStreak),
            supEarned = earned,
        )
    }

    /**
     * 뽑기 수의 재료 — 서버가 처리한 뽑기만(AchievementBook.drawCount). 지금 뽑기는 모두 무료라 SUP 를 낸 뽑기만 세면 늘 0 이었다(2026-11-04).
     * 원장의 유료 뽑기(SPEND_DRAW) · 서버 draw_grants 에서 쓴 기회 · 거래소에서 산 횟수(즉시 구매 TRADE_BUY + 구매 입찰 ESCROW_LOCK —
     * 입찰이 체결되면 따로 줄이 남지 않아 건 입찰을 모두 산 것으로 친다). 폰에서만 하던 예전 민팅(SPEND_MINT)은 서버 뽑기가 아니라 세지 않는다.
     */
    private val draws = combine(
        rewardDao.observeCountByType("SPEND_DRAW"),
        prefs.drawGrantsUsed,
        rewardDao.observeCountByTypes(listOf(RewardType.TRADE_BUY, RewardType.ESCROW_LOCK)),
    ) { paid, grantsUsed, purchases -> Triple(paid, grantsUsed, purchases) }

    private val economy = combine(
        draws,
        rewardDao.observeCountByType(RewardType.SPEND_UPGRADE),
        prefs.forgeSuccesses,
        rewardDao.observeCountByType(RewardType.EARN_PARTY),
        rewardDao.observeCountByType(RewardType.EARN_EVENT),
    ) { d, ledgerUpgrades, forgeSuccesses, partyRuns, eventClaims ->
        EconomyCounts(d.first, d.second, d.third, AchievementBook.upgradeCount(ledgerUpgrades, forgeSuccesses), partyRuns, eventClaims)
    }

    private val social = combine(
        sneakerRepository.inventory,
        crewRepository.joinedCrewIds,
        communityRepository.myPostCount,
    ) { inventory, crews, posts ->
        Triple(inventory, crews.size, posts)
    }

    private val metrics = combine(
        activity,
        economy,
        social,
    ) { act, eco, (inventory, crewCount, postCount) ->
        act.copy(
            mints = AchievementBook.drawCount(
                paidDraws = eco.paidDraws,
                grantsUsed = eco.grantsUsed,
                drawnShoes = inventory.count { shoe -> shoe.server?.origin?.let { it in AchievementBook.DRAW_ORIGINS } == true },
                purchases = eco.purchases,
            ),
            // 강화(0054)는 원장에 줄을 남기지 않는다 — 서버가 센 성공한 강화 수(0110)와 원장의 예전 SUP 강화 수 중 큰 쪽
            upgrades = eco.upgrades,
            partyRuns = eco.partyRuns,
            eventClaims = eco.eventClaims,
            collectionSlots = inventory.map { it.slotKey }.toSet().size,
            crews = crewCount,
            posts = postCount,
            maxSneakerLevel = inventory.maxOfOrNull { it.level } ?: 0,
        )
    }

    /**
     * 지금 값과 그 계정이 닿은 가장 큰 값 중 큰 쪽으로 연다 — 스트릭이 끊기거나 크루를 나가거나 강화 재료로 신발을 태워도,
     * 연결이 없어 0 을 읽어도 한 번 연 업적은 다시 잠기지 않는다(2026-10-17 점검). 최고값은 믿을 수 있는 값만 올린다.
     */
    @OptIn(ExperimentalCoroutinesApi::class)
    val achievements: StateFlow<List<Achievement>> = owner.distinctUntilChanged().flatMapLatest { who ->
        // 러닝 수도 같은 계정으로 센다 — 계정이 바뀌는 사이 앞 계정의 수를 새 계정에 적지 않게
        // 누적 걸음 · 거리도 그 계정의 러닝으로(무효 빼고) — 이 폰에 쌓인 하루 걸음은 계정과 상관없다
        val current = combine(
            metrics,
            walkSessionDao.observeSessionCountFor(who),
            walkSessionDao.observeRunStepsFor(who),
            walkSessionDao.observeRunTotalsFor(who),
        ) { m, sessions, runSteps, totals -> m.copy(sessions = sessions, steps = runSteps, km = totals.meters / 1000.0) }
        val trusted = combine(prefs.economyOwnerFlow.distinctUntilChanged(), crewsLoaded, postsLoaded) { economyOwner, crews, posts ->
            AchievementBook.trusted(economyMine = RecordingOwner.userId(who) == economyOwner, crewsLoaded = crews, postsLoaded = posts)
        }
        combine(
            current, trusted, prefs.achievementBest(who).distinctUntilChanged(), prefs.achievementDates(who).distinctUntilChanged(),
        ) { m, trust, best, dates ->
            val raised = AchievementBook.raised(m, best, trust)
            if (raised.isNotEmpty()) prefs.raiseAchievementBest(who, raised)
            val book = AchievementBook.build(m, AchievementBook.mergeBest(best, raised))
            // 딴 날 — 이 계정에서 처음 세는 때는 이미 열린 것을 날짜 모름으로(알리지 않는다), 그 뒤로 새로 열린 것은 오늘로 · 새 업적 알림
            val stamps = AchievementBook.stamp(book, dates, java.time.LocalDate.now().toEpochDay())
            if (stamps.isNotEmpty()) prefs.stampAchievements(who, stamps, announce = dates != null)
            // 새로 열린 업적이 있으면 소리 한 번(sfx_achievement) — 이 폰에서 처음 세는 때(최고값이 비었다)는 울리지 않는다
            val opened = raised.any { (id, value) ->
                val before = best[id] ?: 0.0
                com.stepup.android.domain.AchievementCategory.entries.firstOrNull { it.id == id }
                    ?.tiers?.any { it > before && it <= value } == true
            }
            if (opened && best.isNotEmpty()) {
                com.stepup.android.ui.experience.ExperienceEvents.emit(com.stepup.android.ui.experience.FeedbackCue.Achievement)
            }
            book
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    private val ownerNow = owner.distinctUntilChanged().stateIn(viewModelScope, SharingStarted.Eagerly, null)

    /** 업적마다 딴 날(epoch day, 0 = 모름) */
    @OptIn(ExperimentalCoroutinesApi::class)
    val dates: StateFlow<Map<String, Long>> = owner.distinctUntilChanged().flatMapLatest { who ->
        prefs.achievementDates(who).map { it.orEmpty() }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyMap())

    /** 아직 알리지 않은 새 업적 — 딴 차례 */
    @OptIn(ExperimentalCoroutinesApi::class)
    val fresh: StateFlow<List<String>> = owner.distinctUntilChanged().flatMapLatest { who -> prefs.achievementNew(who) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    fun freshSeen() {
        val who = ownerNow.value ?: return
        viewModelScope.launch { prefs.clearAchievementNew(who) }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                AchievementsViewModel(
                    stepRepository = ServiceLocator.stepRepository,
                    sneakerRepository = ServiceLocator.sneakerRepository,
                    crewRepository = ServiceLocator.crewRepository,
                    walkSessionDao = ServiceLocator.database.walkSessionDao(),
                    rewardDao = ServiceLocator.database.rewardDao(),
                    communityRepository = ServiceLocator.communityRepository,
                    owner = ServiceLocator.recordingOwnerFlow(),
                    prefs = ServiceLocator.userPrefs,
                    // 오늘의 보상 상태는 지금 계정 것만 들고 있다(로그아웃 · 계정 바뀜이면 비운다)
                    serverStreakBest = if (ServiceLocator.serverEconomyOn) {
                        ServiceLocator.shoeRules.daily.map { it?.streakBest }
                    } else {
                        kotlinx.coroutines.flow.flowOf(null)
                    },
                )
            }
        }
    }
}

/** 원장 · 경제 사본에서 센 수 — 업적 판정 재료 */
private data class EconomyCounts(
    val paidDraws: Int,
    val grantsUsed: Int,
    val purchases: Int,
    val upgrades: Int,
    val partyRuns: Int,
    val eventClaims: Int,
)

/**
 * 업적(2026-12-11 시안 D안) — 전체(02) · 한 가지(03). 한 가지는 같은 화면 안에서 열고 뒤로 가기로 닫는다.
 * 새 업적 시트의 "업적 보기"로 오면 그 카테고리를 바로 연다([AchievementFocus]).
 */
@Composable
fun AchievementsScreen(
    onBack: () -> Unit = {},
    viewModel: AchievementsViewModel = viewModel(factory = AchievementsViewModel.Factory),
) {
    val achievements by viewModel.achievements.collectAsStateWithLifecycle()
    val dates by viewModel.dates.collectAsStateWithLifecycle()
    var open by rememberSaveable { mutableStateOf(AchievementFocus.take()) }
    val track = open?.let { id -> AchievementBook.tracks(achievements).firstOrNull { it.category.id == id } }
    if (track != null) {
        AchievementTrackPage(track, dates, onBack = { open = null })
    } else {
        AchievementsHome(achievements, onOpen = { open = it.id }, onBack = onBack)
    }
}

// ── 라벨 · 색 · 아이콘 ───────────────────────────────────────

@Composable
fun AchievementGrade.label(): String = stringResource(
    when (this) {
        AchievementGrade.BRONZE -> R.string.ach_grade_bronze
        AchievementGrade.SILVER -> R.string.ach_grade_silver
        AchievementGrade.GOLD -> R.string.ach_grade_gold
        AchievementGrade.PLATINUM -> R.string.ach_grade_platinum
        AchievementGrade.DIAMOND -> R.string.ach_grade_diamond
    }
)

fun AchievementGrade.tint(): Color = when (this) {
    AchievementGrade.BRONZE -> Color(0xFFB4703C)
    AchievementGrade.SILVER -> Color(0xFF8C9BAD)
    AchievementGrade.GOLD -> Color(0xFFD9A400)
    AchievementGrade.PLATINUM -> Color(0xFF2FA898)
    AchievementGrade.DIAMOND -> Color(0xFF8B4DE8)
}
