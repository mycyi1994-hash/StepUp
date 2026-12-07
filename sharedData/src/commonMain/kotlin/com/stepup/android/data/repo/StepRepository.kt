package com.stepup.android.data.repo

import com.stepup.android.data.local.DailyStepsEntity
import com.stepup.android.data.local.StepDao
import com.stepup.android.data.local.WalkSessionDao
import com.stepup.android.data.local.WalkSessionEntity
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.domain.RunIntegrity
import com.stepup.android.domain.DayClock
import com.stepup.android.domain.StreakRules
import com.stepup.android.domain.epochMillis
import com.stepup.android.domain.todayIn
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/** 걸음 수 추적, 일별 기록 저장, 목표 달성 판정을 담당한다. */
class StepRepository(
    private val stepDao: StepDao,
    private val walkSessionDao: WalkSessionDao,
    private val prefs: UserPrefs,
    private val tracker: DailyStepSource,
    private val rewardRepository: RewardRepository,
    /**
     * 목표를 서버에도 적는다(목표 보너스를 서버가 이 값으로 판정) — 서버가 적은 값을 돌려준다(닿지 못했으면 null). 서버가 없으면 null.
     * 서버가 돌려준 값을 폰이 따른다(0118 — 서버가 4,000 ~ 20,000 · 500 단위로 맞춘다)
     */
    private val pushGoal: (suspend (Int) -> Int?)? = null,
    /** 지금 계정의 기록 주인 — 화면에 보일 러닝을 그 계정 것(+ 옛 기록)으로 좁힌다 */
    private val owner: Flow<String> = kotlinx.coroutines.flow.flowOf(com.stepup.android.domain.RecordingOwner.LEGACY),
    /** 하루 목표를 채운 순간 어제 · 오늘 걸음을 서버에 올린다(체인 하루 걸음 기록 — 그날이 끝나기 전에 서버가 알게). 서버가 없으면 null */
    private val uploadSteps: (suspend () -> Unit)? = null,
    /** 러닝이 도는 중인가 — 그동안은 러닝이 걸음을 정산한다(안드로이드 WalkSessionService · iOS 러닝 세션) */
    private val runActive: () -> Boolean = { false },
    /**
     * 하루 전체 걸음으로 목표 달성 · 연속 · 목표 보너스를 폰에서 정한다 — 서버 경제가 없는 빌드(로컬 개발)만. 서버 경제에서는 목표가
     * "러닝 걸음" 목표라 서버가 러닝을 기록할 때 보너스를 준다(0118) — 폰 만보기 걸음으로 청구하지 않는다.
     */
    private val localGoal: Boolean = true,
    /** 오늘의 보상(서버 0118) — 서버가 센 목표 연속을 화면에 보인다. 서버 경제가 없으면 비어 있다 */
    private val serverDaily: Flow<com.stepup.android.domain.DailyRewards?> = kotlinx.coroutines.flow.flowOf(null),
    /** 하루 에너지의 정본이 서버다(서버 경제) — 서버 값을 받기 전에는 [energyKnown] 이 null 이다 */
    private val serverEnergy: Boolean = false,
) {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    @OptIn(kotlin.concurrent.atomics.ExperimentalAtomicApi::class)
    private val trackingStarted = kotlin.concurrent.atomics.AtomicBoolean(false)

    /**
     * 화면에 보이는 오늘 걸음 — 센서 값이 어제 잰 것이면(자정이 지나고 아직 첫 걸음 전) 0(점검 2026-11-17 #24).
     * 걸음 세기 · 저장 · 적립은 이 값이 아니라 센서 값([rawTodaySteps] · [startTracking])을 그대로 쓴다.
     */
    val todaySteps: StateFlow<Int> = combine(tracker.reading, DayClock.ticker()) { reading, today -> reading.shownOn(today) }
        .stateIn(scope, SharingStarted.WhileSubscribed(5_000), tracker.reading.value.shownOn(com.stepup.android.domain.todayIn().toEpochDays()))

    /** 센서가 낸 오늘 걸음 그대로 — 러닝 정산의 기준점 맞추기처럼 예전 값이 필요한 곳 */
    val rawTodaySteps: StateFlow<Int> = tracker.todaySteps
    val dailyGoal: Flow<Int> = prefs.dailyGoal

    /**
     * 화면에 보이는 연속 달성 일수 — 마지막으로 목표를 채운 날이 어제보다 앞이면(그 사이를 보호막이 덮지 않았으면) 끊겼으므로 0.
     * 저장된 값은 목표를 채운 날에만 바뀌어, 하루를 놓쳐도 다음에 채울 때까지 옛 값이 보였다(2026-10-17 점검).
     * 날짜 · 보호막은 [onSteps] 가 이어 셀 때와 같은 규칙이다(StreakRules).
     */
    val streak: Flow<Int> = combine(prefs.streakRecord.distinctUntilChanged(), DayClock.ticker(), serverDaily) { record, today, daily ->
        Triple(record, today, daily)
    }
        // 날짜가 바뀌면 다시 본다 — 저장값이 바뀔 때만 보면 자정이 지나 어제를 놓친 것이 첫 걸음 전까지 안 보였다(점검 2026-11-17 #24)
        .map { (record, today, daily) ->
            // 서버가 오늘의 보상을 주면 서버가 센 러닝 목표 연속(한국 날짜가 오늘인 상태일 때) — 폰은 서버 경제에서 연속을 세지 않는다
            daily?.streakNow(com.stepup.android.domain.DailyRewards.gameDay(com.stepup.android.domain.epochMillis()))?.let { return@map it }
            val (stored, lastMet) = record
            val shielded = StreakRules.needsShield(lastMet, today) && rewardRepository.streakShieldCovered(today - 1)
            StreakRules.shown(stored, lastMet, today, shielded)
        }

    /** 가장 길었던 연속 달성 일수 — 업적(연속 목표 달성)은 지금 이어진 값이 아니라 이 값으로 연다 */
    val bestStreak: Flow<Int> = prefs.bestStreak
    val energy: Flow<Double> = prefs.energy

    /**
     * 화면에 보일 오늘 남은 에너지 — 서버 경제에서 서버가 준 하루 에너지를 아직 받지 못했으면(새 계정의 첫 동기화 전) null.
     * 그때 [energy] 는 폰 기본값 10(6,000보)이라 새 계정(Lv1 5.5 = 3,300보, 0121)에 실제보다 큰 숫자를 보였다(2026-11-22 경제 점검).
     * 화면은 null 이면 숫자 대신 "에너지 확인 중"을 보인다. 적립 셈([energy])은 그대로다
     */
    val energyKnown: Flow<Double?> =
        if (!serverEnergy) energy.map<Double, Double?> { it }
        else combine(energy, prefs.serverEnergyKnown) { left, known -> left.takeIf { known } }

    val stepSensorAvailable: Boolean get() = tracker.isAvailable

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun recentSessions(limit: Int = 20): Flow<List<WalkSessionEntity>> =
        owner.flatMapLatest { walkSessionDao.observeRecentFor(it, limit) }

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeRunTotals(): Flow<com.stepup.android.data.local.RunTotals> =
        owner.flatMapLatest { walkSessionDao.observeRunTotalsFor(it) }

    /** 지금 계정의 가장 긴 러닝 거리(m) */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeLongestMeters(): Flow<Double> = owner.flatMapLatest { walkSessionDao.observeLongestMetersFor(it) }

    /** 지금 계정의 가장 최근 러닝 */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeLatestSession(): Flow<WalkSessionEntity?> = owner.flatMapLatest { walkSessionDao.observeLatestFor(it) }

    fun observeVerifiedSessions(): Flow<List<WalkSessionEntity>> = walkSessionDao.observeVerifiedSessions()

    /** 세션 누적 운동 시간(초) — 프로필 '총 운동 시간' 표기용 */
    fun observeTotalDurationSec(): Flow<Long> = observeDurationSince(0L)

    /** [fromMillis] 이후에 시작한 러닝 세션의 운동 시간 합(초) */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeDurationSince(fromMillis: Long): Flow<Long> =
        owner.flatMapLatest { walkSessionDao.observeDurationSinceFor(it, fromMillis) }

    /** 지금 계정이 [fromMillis] 이후 달린 러닝 수 · 거리(무효 제외) */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeRunTotalsSince(fromMillis: Long): Flow<com.stepup.android.data.local.RunTotals> =
        owner.flatMapLatest { walkSessionDao.observeRunTotalsSinceFor(it, fromMillis) }

    /** 지금 계정의 러닝 중 서버에 올려 보상을 확인받는 중인 수(걸음 있는 것) */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observePendingUploadCount(): Flow<Int> = owner.flatMapLatest { walkSessionDao.observePendingUploadCountFor(it) }

    /** 지금 계정의 러닝 수 */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun observeSessionCount(): Flow<Int> = owner.flatMapLatest { walkSessionDao.observeSessionCountFor(it) }

    /** ACTIVITY_RECOGNITION 권한 허용 후 호출. 중복 호출해도 안전하다. */
    fun startTracking() {
        tracker.start()
        @OptIn(kotlin.concurrent.atomics.ExperimentalAtomicApi::class)
        if (!trackingStarted.compareAndSet(false, true)) return
        scope.launch {
            tracker.todaySteps.collect { steps ->
                // 한 번의 저장 · 서버 오류로 걸음 집계가 멈추거나 앱이 꺼지지 않게 — 다음 걸음에서 다시 한다
                try {
                    onSteps(steps)
                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                }
            }
        }
    }

    /**
     * 하루 러닝 목표를 바꾼다 — 폰에 먼저 적고 서버에 보낸다. 서버가 적은 값이 다르면(서버가 범위 · 500 단위로 맞췄다) 그 값을 따른다.
     * 적힌 목표를 돌려준다. 연결이 없으면 폰 값 그대로 두고 다음에 서버와 맞출 때(EconomySync) 보낸다.
     * 서버는 오늘 이미 달렸으면 오늘 목표를 그대로 두고 내일부터 바꾼다(box_status goal_next).
     * 보내기 전에 "아직 닿지 않음"을 적고(UserPrefs.markGoalUnsent) 서버가 받으면 지운다 — 동기화는 그 표시가 있을 때만 폰 목표를 보내고,
     * 아니면 서버 목표를 받아 온다(새 폰 · 다시 깐 폰이 고른 목표를 덮지 않게, DailyGoalSync).
     */
    suspend fun setDailyGoal(goal: Int): Int {
        val rule = runCatching { prefs.goalRule() }.getOrDefault(com.stepup.android.domain.GoalRule.FALLBACK)
        val clamped = rule.fit(goal)
        val mark = if (pushGoal != null) runCatching { prefs.markGoalUnsent(clamped) }.getOrNull() else null
        prefs.setDailyGoal(clamped)
        val saved = runCatching { pushGoal?.invoke(clamped) }.getOrNull()
        if (saved != null && saved > 0 && mark != null) runCatching { prefs.clearGoalUnsent(mark) }
        if (saved != null && saved > 0 && saved != clamped) {
            // 서버가 적은 값이 정본이다 — 폰 범위로 다시 깎지 않는다(서버 규칙이 폰이 읽은 규칙보다 새로울 수 있다)
            prefs.setDailyGoalFromServer(saved)
            return saved
        }
        return clamped
    }

    /**
     * 앱이 꺼진 동안 구글 Play 서비스가 기록해 둔 날마다 걸음([com.stepup.android.sensor.StepHistory])을 폰 기록에 채운다 —
     * 이미 적힌 값보다 클 때만(하루 걸음은 줄지 않는다). 오늘 값이면 걸음 센서가 그 값부터 이어 센다. 바뀐 날 수를 돌려준다.
     */
    suspend fun mergeHistory(days: Map<Long, Int>): Int {
        if (days.isEmpty()) return 0
        val goal = runCatching { prefs.dailyGoal.first() }.getOrDefault(0)
        var changed = 0
        val today = com.stepup.android.domain.todayIn().toEpochDays()
        for ((day, steps) in days) {
            if (steps <= 0 || day > today) continue
            val stored = stepDao.byDay(day)
            if (stored != null && stored.steps >= steps) continue
            stepDao.upsert(DailyStepsEntity(day, steps, stored?.goal ?: goal, com.stepup.android.domain.epochMillis()))
            changed++
            if (day == today) tracker.raiseFloor(day, steps)
        }
        return changed
    }

    /** 지난 7일(오늘 포함) 기록 */
    fun observeWeek(): Flow<List<DailyStepsEntity>> {
        val from = todayIn().toEpochDays() - 6
        return stepDao.observeSince(from)
    }

    /**
     * 지난 [days]일(오늘 포함) 기록.
     *
     * 기록이 없는 날은 행 자체가 없다 — 화면이 날짜를 만들어 채운다. 걷지 않은
     * 날까지 0으로 저장해 두면 앱을 안 쓴 날과 0보 걸은 날이 구별되지 않는다.
     */
    fun observeDays(days: Int): Flow<List<DailyStepsEntity>> =
        stepDao.observeSince(todayIn().toEpochDays() - (days - 1).coerceAtLeast(0))

    /** 앱 설치 후 누적 걸음 수 */
    fun observeLifetimeSteps(): Flow<Long> = stepDao.observeTotalSteps()

    /** 이번 달 1일부터의 걸음 수 */
    fun observeMonthSteps(): Flow<Long> {
        val from = todayIn().let { kotlinx.datetime.LocalDate(it.year, it.month, 1) }.toEpochDays()
        return stepDao.observeStepsSince(from)
    }

    /** 에뮬레이터 데모용 걸음 시뮬레이션 */
    fun simulateSteps(count: Int) = tracker.simulateSteps(count)

    private suspend fun onSteps(steps: Int) {
        val today = todayIn().toEpochDays()
        // 프로세스 재시작 직후 StateFlow 초기값(0)이 이미 저장된 오늘 기록을
        // 덮어쓰지 않도록, 저장값보다 작은 값은 무시한다.
        val stored = stepDao.byDay(today)?.steps ?: 0
        if (steps < stored) return
        val goal = prefs.dailyGoal.first()
        stepDao.upsert(DailyStepsEntity(today, steps, goal, epochMillis()))

        if (!localGoal) {
            // 서버 경제: 목표 보너스 · 연속은 서버가 러닝 걸음으로 정한다(러닝을 기록할 때). 하루 전체 걸음이 목표를 넘은 순간에는
            // 체인 하루 걸음 기록(steps_sync — 하루 전체 걸음의 기록)만 그날이 끝나기 전에 올린다, 하루 한 번
            if (steps >= goal && uploadedOnGoalDay != today) {
                uploadedOnGoalDay = today
                uploadSteps?.let { upload -> scope.launch { runCatching { upload() } } }
            }
            accrueBackground(today, steps)
            return
        }
        val lastMet = prefs.lastGoalMetDay()
        if (steps >= goal && lastMet != today) {
            val metYesterday = lastMet == today - 1
            // 어제 하루를 놓쳤어도 그날 스트릭 보호막(구매 아이템)이 켜져 있었으면 이어 간다
            val shielded = !metYesterday && lastMet == today - 2 &&
                rewardRepository.streakShieldCovered(today - 1)
            val newStreak = if (metYesterday || shielded) prefs.streakValue() + 1 else 1
            prefs.setGoalMet(today, newStreak)
            rewardRepository.creditGoalBonus(newStreak, goal)
            uploadSteps?.let { upload -> scope.launch { runCatching { upload() } } }
        }

        accrueBackground(today, steps)
    }

    /**
     * 세션 밖에서 걸은 걸음을 정산한다.
     *
     * 러닝 세션을 켜지 않고 걸은 걸음도 적립되어야 한다. 하루 종일 앱을 열어둘
     * 사람은 없으므로, 세션 중에만 적립하면 실제로 움직인 대부분이 버려진다.
     *
     * 세 가지를 지킨다.
     *  - **이중 지급 방지**: 세션이 도는 동안에는 건너뛰고, 세션이 끝나면 그
     *    세션의 걸음이 기준점에 더해진다. 백그라운드는 항상 "오늘 걸음 −
     *    기준점"만 본다.
     *  - **원장 도배 방지**: [BACKGROUND_BATCH_STEPS] 이상 쌓였을 때만 정산한다.
     *    센서 이벤트마다 적립하면 지갑 원장이 읽을 수 없게 된다.
     *  - **케이던스 검증**: 하루 평균 분당 걸음이 사람 범위를 벗어나면 폰을
     *    흔든 것이므로 기준점만 올리고 지급하지 않는다.
     */
    private suspend fun accrueBackground(today: Long, todaySteps: Int) {
        // 러닝 세션이 도는 중이면 그쪽이 정산한다 — 같은 걸음을 두 번 세지 않는다
        if (runActive()) return

        val accounted = prefs.accountedStepsToday(today)
        val pending = todaySteps - accounted
        if (pending < BACKGROUND_BATCH_STEPS) return

        // 케이던스는 **이번 배치 구간**으로 본다. 하루 전체 걸음을 하루 전체 시간으로
        // 나누면 어떤 값을 넣어도 240 spm을 못 넘어 검사가 죽은 코드가 된다.
        val now = epochMillis()
        val since = lastBatchAt
        val batchSec = if (since == 0L) 0L else (now - since) / 1000
        // cadenceImplausible()의 초반 60초 유예는 세션 시작용이다. 여기서 쓰면 500보가
        // 몇 초 만에 쌓인 구간이 유예에 걸려 그대로 지급된다. 배치에는 케이던스를 바로 본다.
        val implausible = since != 0L &&
            (batchSec <= 0L || RunIntegrity.cadenceSpm(pending, batchSec) > RunIntegrity.MAX_CADENCE_SPM)
        if (implausible) {
            // 폰을 흔든 구간. 기준점을 올리지 않고 흘려보낸다 — 올려버리면 그
            // 구간이 영영 사라져, 오탐 한 번이 정상 걸음까지 먹는다.
            // 구간 시작 시각도 그대로 둔다. 여기서 옮기면 다음 센서 이벤트(몇 초 뒤)가
            // "500보를 몇 초에" 로 읽혀 그날 백그라운드 적립이 영영 멈춘다.
            return
        }
        lastBatchAt = now

        // 기준점을 먼저 올리고 지급한다. 반대 순서면 그 사이 프로세스가 죽었을 때
        // 같은 걸음을 두 번 지급한다.
        prefs.addAccountedSteps(today, pending)
        rewardRepository.settleBackground(pending)
    }

    /** 하루 전체 걸음이 목표를 넘어 하루 걸음을 올린 날(epochDay) — 서버 경제에서 하루 한 번만 */
    @kotlin.concurrent.Volatile
    private var uploadedOnGoalDay: Long = -1L

    /** 직전 백그라운드 배치를 정산한 시각. 케이던스를 구간으로 재기 위한 기준. */
    @kotlin.concurrent.Volatile
    private var lastBatchAt: Long = 0L

    companion object {
        /** 이만큼 쌓였을 때만 백그라운드 정산을 돌린다 */
        const val BACKGROUND_BATCH_STEPS = 500
    }
}
