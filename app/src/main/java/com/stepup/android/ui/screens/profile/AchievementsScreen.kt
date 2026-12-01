package com.stepup.android.ui.screens.profile

import androidx.compose.foundation.Canvas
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
import com.stepup.android.domain.RewardEconomy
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

    private val activity = combine(
        stepRepository.observeLifetimeSteps(),
        // 연속 달성은 가장 길었던 값으로 연다 — 지금 이어진 값은 하루를 놓치면 0 이 된다. 러닝 목표 연속은 서버가 센다(0118),
        // 이 폰이 예전에 하루 전체 걸음으로 센 값은 연 티어가 다시 잠기지 않게만 남긴다
        stepRepository.bestStreak,
        serverStreakBest,
        rewardDao.observeEarnedTotal(),
    ) { steps, localStreak, serverStreak, earned ->
        AchievementMetrics(
            steps = steps,
            km = steps * RewardEconomy.STRIDE_METERS / 1000.0,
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
        val current = combine(metrics, walkSessionDao.observeSessionCountFor(who)) { m, sessions -> m.copy(sessions = sessions) }
        val trusted = combine(prefs.economyOwnerFlow.distinctUntilChanged(), crewsLoaded, postsLoaded) { economyOwner, crews, posts ->
            AchievementBook.trusted(economyMine = RecordingOwner.userId(who) == economyOwner, crewsLoaded = crews, postsLoaded = posts)
        }
        combine(current, trusted, prefs.achievementBest(who).distinctUntilChanged()) { m, trust, best ->
            val raised = AchievementBook.raised(m, best, trust)
            if (raised.isNotEmpty()) prefs.raiseAchievementBest(who, raised)
            val book = AchievementBook.build(m, AchievementBook.mergeBest(best, raised))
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

@Composable
fun AchievementsScreen(
    onBack: () -> Unit = {},
    viewModel: AchievementsViewModel = viewModel(factory = AchievementsViewModel.Factory),
) {
    val achievements by viewModel.achievements.collectAsStateWithLifecycle()
    val unlockedCount = achievements.count { it.unlocked }
    var filter by rememberSaveable { mutableStateOf<String?>(null) }

    val visible = if (filter == null) {
        achievements
    } else {
        achievements.filter { it.grade.name == filter }
    }

    DetailPage(title = stringResource(R.string.ach_all_title), onBack = onBack) {
        // 전체 진행 바
        item {
            GlowCard(contentPadding = PaddingValues(16.dp), spacing = 9.dp) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        text = stringResource(R.string.ach_total_progress),
                        style = MaterialTheme.typography.bodyMedium,
                        color = Silver,
                    )
                    Text(
                        text = "$unlockedCount / ${achievements.size}",
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Bold,
                        color = Volt,
                    )
                }
                BarMeter(
                    fraction = if (achievements.isEmpty()) {
                        0f
                    } else {
                        unlockedCount.toFloat() / achievements.size
                    },
                    height = 8.dp,
                )
            }
        }

        // 등급 필터
        item {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    PillChip(
                        text = stringResource(R.string.post_cat_all),
                        selected = filter == null,
                        onClick = { filter = null },
                    )
                }
                items(AchievementGrade.entries.size) { i ->
                    val grade = AchievementGrade.entries[i]
                    PillChip(
                        text = grade.label(),
                        selected = filter == grade.name,
                        onClick = { filter = if (filter == grade.name) null else grade.name },
                        badge = achievements.count { it.grade == grade && it.unlocked },
                    )
                }
            }
        }

        items(visible.size) { index ->
            AchievementTile(achievement = visible[index])
        }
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

@Composable
private fun AchievementCategory.label(): String = stringResource(
    when (this) {
        AchievementCategory.STEPS -> R.string.ach_cat_steps
        AchievementCategory.DISTANCE -> R.string.ach_cat_distance
        AchievementCategory.SESSIONS -> R.string.ach_cat_sessions
        AchievementCategory.STREAK -> R.string.ach_cat_streak
        AchievementCategory.SUP -> R.string.ach_cat_sup
        // 두 판 모두 뽑기(2026-11-04) — 세는 것은 서버가 처리한 모든 뽑기(무료 · 상급)다
        AchievementCategory.MINT -> R.string.ach_cat_draw_store
        AchievementCategory.COLLECTION -> R.string.ach_cat_collection
        AchievementCategory.UPGRADE -> R.string.ach_cat_upgrade
        AchievementCategory.PARTY -> R.string.ach_cat_party
        AchievementCategory.EVENT -> R.string.ach_cat_event
        AchievementCategory.CREW -> R.string.ach_cat_crew
        AchievementCategory.POST -> R.string.ach_cat_post
        AchievementCategory.LEVEL -> R.string.ach_cat_level
    }
)

/** 임계값을 넣은 목표 설명 */
@Composable
private fun Achievement.goalText(): String {
    val n = "%,d".format(threshold.toLong())
    return when (category) {
        AchievementCategory.STEPS -> stringResource(R.string.ach_goal_steps, n)
        AchievementCategory.DISTANCE -> stringResource(R.string.ach_goal_distance, n)
        AchievementCategory.SESSIONS -> stringResource(R.string.ach_goal_sessions, n)
        AchievementCategory.STREAK -> stringResource(R.string.ach_goal_streak, n)
        AchievementCategory.SUP -> stringResource(R.string.ach_goal_sup, n)
        AchievementCategory.MINT -> stringResource(R.string.ach_goal_draw_all, n)
        AchievementCategory.COLLECTION -> stringResource(R.string.ach_goal_collection, n)
        AchievementCategory.UPGRADE -> stringResource(R.string.ach_goal_upgrade, n)
        AchievementCategory.PARTY -> stringResource(R.string.ach_goal_party, n)
        AchievementCategory.EVENT -> stringResource(R.string.ach_goal_event, n)
        AchievementCategory.CREW -> stringResource(R.string.ach_goal_crew, n)
        AchievementCategory.POST -> stringResource(R.string.ach_goal_post, n)
        AchievementCategory.LEVEL -> stringResource(R.string.ach_goal_level, n)
    }
}

private fun categoryIcon(category: AchievementCategory): ImageVector = when (category) {
    AchievementCategory.STEPS -> Icons.Filled.BarChart
    AchievementCategory.DISTANCE -> Icons.AutoMirrored.Filled.DirectionsWalk
    AchievementCategory.SESSIONS -> Icons.Filled.EmojiEvents
    AchievementCategory.STREAK -> Icons.Filled.Whatshot
    AchievementCategory.SUP -> Icons.Filled.AccountBalanceWallet
    AchievementCategory.MINT -> Icons.Filled.AutoAwesome
    AchievementCategory.COLLECTION -> Icons.Filled.WorkspacePremium
    AchievementCategory.UPGRADE -> Icons.Filled.TrendingUp
    AchievementCategory.PARTY -> Icons.Filled.Bolt
    AchievementCategory.EVENT -> Icons.Filled.Redeem
    AchievementCategory.CREW -> Icons.Filled.Groups
    AchievementCategory.POST -> Icons.Filled.Forum
    AchievementCategory.LEVEL -> Icons.Filled.Shield
}

/** 업적 카드 — 등급색 헥사곤 배지 + "카테고리 로마숫자" + 목표 */
@Composable
private fun AchievementTile(
    achievement: Achievement,
    modifier: Modifier = Modifier,
) {
    val gradeColor = achievement.grade.tint()
    GlowCard(modifier = modifier, contentPadding = PaddingValues(18.dp), spacing = 12.dp, accent = achievement.unlocked) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            HexAchievementBadge(icon = categoryIcon(achievement.category), unlocked = achievement.unlocked,
                color = gradeColor, badgeSize = 60.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text("${achievement.category.label()} ${AchievementBook.roman(achievement.tier)}",
                    style = MaterialTheme.typography.titleMedium, color = Snow)
                Text(achievement.goalText(), style = MaterialTheme.typography.bodyMedium, color = Silver)
                Text(achievement.grade.label(), style = MaterialTheme.typography.labelLarge, color = Silver)
            }
        }
        BarMeter(fraction = achievement.progress, modifier = Modifier.fillMaxWidth(), height = 7.dp,
            color = if (achievement.unlocked) Volt else gradeColor)
    }
}

/** 6각형 배지 — 등급색 스트로크, 잠금 시 Lock */
@Composable
private fun HexAchievementBadge(
    icon: ImageVector,
    unlocked: Boolean,
    color: Color,
    modifier: Modifier = Modifier,
    badgeSize: Dp = 48.dp,
) {
    Box(modifier = modifier.size(badgeSize), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val cx = size.width / 2f
            val cy = size.height / 2f
            val r = min(size.width, size.height) / 2f * 0.94f
            val hex = Path().apply {
                for (i in 0 until 6) {
                    val angle = (-90f + i * 60f) * (PI / 180.0)
                    val x = cx + r * cos(angle).toFloat()
                    val y = cy + r * sin(angle).toFloat()
                    if (i == 0) moveTo(x, y) else lineTo(x, y)
                }
                close()
            }
            drawPath(hex, color = if (unlocked) color.copy(alpha = 0.12f) else CarbonHigh)
            drawPath(
                path = hex,
                color = if (unlocked) color else Edge,
                style = Stroke(width = 1.6.dp.toPx()),
            )
        }
        Icon(
            imageVector = if (unlocked) icon else Icons.Filled.Lock,
            contentDescription = null,
            tint = if (unlocked) color else Slate,
            modifier = Modifier.size(badgeSize * 0.38f),
        )
    }
}
