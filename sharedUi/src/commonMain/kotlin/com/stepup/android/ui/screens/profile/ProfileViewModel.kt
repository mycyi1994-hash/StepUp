package com.stepup.android.ui.screens.profile

import kotlinx.datetime.atStartOfDayIn
import com.stepup.android.ui.experience.ExperienceEvents
import com.stepup.android.ui.experience.FeedbackCue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.stepup.android.core.AppServices
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.onStart
import com.stepup.android.data.local.DailyStepsEntity
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.repo.RewardRepository
import com.stepup.android.data.repo.SneakerRepository
import com.stepup.android.data.repo.StepRepository
import com.stepup.android.domain.RewardEconomy
import com.stepup.android.domain.RunnerLevels
import com.stepup.android.domain.RunnerProgress
import com.stepup.android.domain.Sneaker
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

class ProfileViewModel(
    private val stepRepository: StepRepository,
    rewardRepository: RewardRepository,
    sneakerRepository: SneakerRepository,
    private val prefs: UserPrefs,
    /** 러너 레벨(서버 0121) — 없으면(앱이 준비되지 않음) 카드를 두지 않는다 */
    private val runnerLevels: com.stepup.android.data.repo.RunnerLevelRepository? = null,
    /** 내 러닝 기록(최근 러닝 줄) — 없으면 줄을 두지 않는다 */
    private val runRecords: com.stepup.android.data.repo.RunRecordsRepository? = null,
) : ViewModel() {

    /**
     * 이번 주 월요일 0시(이 휴대폰 시간대) — 1분마다 보고 바뀌면 다시 낸다.
     * 탭을 오가도 이 뷰모델은 남으므로, 한 번만 정하면 앱을 켜 둔 채 월요일을 넘겼을 때 지난주가 "이번 주"로 남는다.
     */
    private val weekStart: kotlinx.coroutines.flow.Flow<Long> = kotlinx.coroutines.flow.flow {
        while (true) {
            val zone = kotlinx.datetime.TimeZone.currentSystemDefault()
            emit(kotlinx.datetime.com.stepup.android.domain.todayIn(zone).with(kotlinx.datetime.DayOfWeek.MONDAY).atStartOfDayIn(zone).toEpochMilliseconds())
            kotlinx.coroutines.delay(60_000)
        }
    }.distinctUntilChanged()

    /** 러너 레벨 — 서버가 켠 값을 받았을 때만, 아니면 null(카드를 숨긴다) */
    val runnerLevel: StateFlow<com.stepup.android.domain.RunnerLevel?> =
        runnerLevels?.level ?: MutableStateFlow<com.stepup.android.domain.RunnerLevel?>(null)

    /** 내 정보를 열 때 한 번 다시 읽는다(계속 묻지 않는다) — 레벨이 올랐으면 앱 셸이 한 번 알린다 */
    fun refreshRunnerLevel() {
        val repo = runnerLevels ?: return
        viewModelScope.launch { runCatching { repo.refresh() } }
    }

    private val recordAttempt = MutableStateFlow(0)

    /**
     * 지금까지 달린 거리 · 횟수 — 저장된 러닝 세션의 합(걸음으로 어림한 거리가 아니다).
     * 읽는 중 · 실패를 따로 둔다. 실패를 0km 로, 읽기 전을 0회로 보이지 않는다.
     */
    @OptIn(ExperimentalCoroutinesApi::class)
    val records: StateFlow<RunRecordState> = recordAttempt
        .flatMapLatest {
            stepRepository.observeRunTotals()
                .map<com.stepup.android.data.local.RunTotals, RunRecordState> { RunRecordState.Ready(it.meters, it.runs) }
                .onStart { emit(RunRecordState.Loading) }
                .catch { emit(RunRecordState.Failed) }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), RunRecordState.Loading)

    /** 기록을 다시 읽는다 — 카드의 "다시 시도" */
    /** 가장 긴 러닝 거리(m) — 읽기 전 · 못 읽으면 null("—") */
    val longestMeters: StateFlow<Double?> = stepRepository.observeLongestMeters()
        .map<Double, Double?> { it }
        .catch { emit(null) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    /** 가장 최근 러닝(내 정보 "최근 러닝") — 없거나 못 읽으면 null(줄을 두지 않는다) */
    val latest: StateFlow<com.stepup.android.data.local.WalkSessionEntity?> = stepRepository.observeLatestSession()
        .catch { emit(null) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    /** 이번 주(이 휴대폰 시간대의 월요일 0시부터) 달린 거리(m) — 못 읽으면 null(줄을 두지 않는다) */
    @OptIn(ExperimentalCoroutinesApi::class)
    val weekMeters: StateFlow<Double?> = weekStart.flatMapLatest { stepRepository.observeRunTotalsSince(it) }
        .map<com.stepup.android.data.local.RunTotals, Double?> { it.meters }
        .catch { emit(null) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    /** 최근 러닝 셋(내 정보 "최근 러닝") — 읽기 전 · 못 읽으면 null(카드를 두지 않는다) */
    val recent: StateFlow<List<com.stepup.android.data.local.RunRecordRow>?> =
        (runRecords?.rows(com.stepup.android.domain.TimeRange(0L, Long.MAX_VALUE), 3) ?: kotlinx.coroutines.flow.flowOf(null))
            .map<List<com.stepup.android.data.local.RunRecordRow>?, List<com.stepup.android.data.local.RunRecordRow>?> { it }
            .catch { emit(null) }
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    fun retryRecords() {
        recordAttempt.value++
    }

    val demoMode: StateFlow<Boolean> = prefs.demoMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    fun setDemoMode(on: Boolean) {
        viewModelScope.launch { prefs.setDemoMode(on) }
    }

    data class UiState(
        val goal: Int = UserPrefs.DEFAULT_GOAL,
        val sneakerLevel: Int = 1,
        val balance: Double = 0.0,
        val streak: Int = 0,
        val lifetimeSteps: Long = 0,
        /** 이 계정이 지금까지 달린 거리(서버 profiles.lifetime_km) — 폰 걸음이 아니라 계정을 따른다(2026-10-28) */
        val accountKm: Double = 0.0,
        val monthSteps: Long = 0,
        val ownedSneakers: Int = 0,
        val runnerUid: String = "",
        /** 사용자가 정한 닉네임. 비어 있으면 화면이 기본 호칭을 쓴다. */
        val nickname: String = "",
        val avatarId: Int = 0,
        /** 프로필 수정에서 사진 · 기본 이미지를 고른 적이 있는가 — 없으면 머리에 신은 신발 */
        val avatarPicked: Boolean = false,
        val avatarRev: Int = 0,
        val equipped: Sneaker? = null,
        val week: List<DailyStepsEntity> = emptyList(),
        val totalDurationSec: Long = 0,
        val longestSessionSec: Long = 0,
        val avgPaceSecPerKm: Int = 0,
        /** 실제 값이 도착했는가 — 도착 전에는 잔액을 0 으로 보이지 않는다 */
        val loaded: Boolean = false,
    ) {
        /** 러너 레벨 — 계정이 서버에 기록한 누적 거리가 경험치다(로그아웃 · 다른 계정이면 그 계정 값) */
        val runner: RunnerProgress get() = RunnerLevels.of(lifetimeKm)
        /**
         * 신고 있는 신발의 적립 배수. 적립 계산(RewardRepository)과 같은 값을 쓴다 —
         * 예전 레벨 공식(1 + 0.15 × (레벨-1))은 5레벨 신발을 ×1.6 으로 부풀렸다.
         */
        val multiplier: Double get() = equipped?.earningMultiplier ?: 1.0
        /** 신고 있는 신발의 다음 강화 비용 — 희귀도에 따라 다르다 */
        val upgradeCost: Double get() = equipped?.upgradeCost ?: RewardEconomy.upgradeCost(sneakerLevel)
        val lifetimeKm: Double get() = accountKm
        val monthKm: Double get() = monthSteps * RewardEconomy.STRIDE_METERS / 1000
        val monthCalories: Double get() = monthSteps * RewardEconomy.KCAL_PER_STEP
        val lifetimeCalories: Double get() = lifetimeSteps * RewardEconomy.KCAL_PER_STEP
    }

    val uiState: StateFlow<UiState> = combine(
        combine(
            stepRepository.dailyGoal,
            rewardRepository.sneakerLevel,
            rewardRepository.balance,
        ) { goal, level, balance -> Triple(goal, level, balance) },
        combine(
            stepRepository.streak,
            stepRepository.observeLifetimeSteps(),
            stepRepository.observeMonthSteps(),
        ) { streak, lifetime, month -> Triple(streak, lifetime, month) },
        combine(
            sneakerRepository.ownedCount,
            stepRepository.observeWeek(),
            prefs.accountLifetimeKm,
        ) { owned, week, km -> Triple(owned, week, km) },
        combine(
            stepRepository.observeTotalDurationSec(),
            stepRepository.recentSessions(30),
        ) { totalSec, sessions -> totalSec to sessions },
        combine(
            prefs.runnerUid,
            prefs.nickname,
            prefs.avatarChoice,
            prefs.avatarRev,
            sneakerRepository.equipped,
        ) { uid, nick, avatar, rev, equipped -> Ident(uid, nick, avatar ?: 0, avatar != null, rev, equipped) },
    ) { (goal, level, balance), (streak, lifetime, month), (owned, week, accountKm), (totalSec, sessions), ident ->
        // 최근 세션 기반 요약 — 세션 기록이 없으면 0으로 두고 화면에서 "—" 처리
        val sessionSec = sessions.sumOf { it.durationSec }
        val sessionKm = sessions.sumOf { it.distanceMeters } / 1000.0
        UiState(
            goal = goal,
            sneakerLevel = ident.equipped?.level ?: level,
            balance = balance,
            streak = streak,
            lifetimeSteps = lifetime,
            accountKm = accountKm ?: 0.0,
            monthSteps = month,
            ownedSneakers = owned,
            runnerUid = ident.uid,
            nickname = ident.nickname,
            avatarId = ident.avatarId,
            avatarPicked = ident.avatarPicked,
            avatarRev = ident.avatarRev,
            equipped = ident.equipped,
            week = week,
            totalDurationSec = totalSec,
            longestSessionSec = sessions.maxOfOrNull { it.durationSec } ?: 0L,
            avgPaceSecPerKm = if (sessionKm > 0.01) (sessionSec / sessionKm).toInt() else 0,
            loaded = true,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), UiState())

    fun setGoal(goal: Int) {
        viewModelScope.launch { stepRepository.setDailyGoal(goal); ExperienceEvents.emit(FeedbackCue.Success) }
    }

    /** combine 5개 값 묶음 */
    private data class Ident(
        val uid: String,
        val nickname: String,
        val avatarId: Int,
        val avatarPicked: Boolean,
        val avatarRev: Int,
        val equipped: com.stepup.android.domain.Sneaker?,
    )

    companion object {
        val Factory = viewModelFactory {
            initializer {
                ProfileViewModel(
                    AppServices.stepRepository,
                    AppServices.rewardRepository,
                    AppServices.sneakerRepository,
                    AppServices.userPrefs,
                    runCatching { AppServices.runnerLevel }.getOrNull(),
                    runCatching { AppServices.runRecordsRepository }.getOrNull(),
                )
            }
        }
    }
}
