package com.stepup.android.data.repo

import com.stepup.android.data.local.inTransaction
import com.stepup.android.data.local.AppDatabase
import com.stepup.android.data.local.BoostEntity
import com.stepup.android.data.local.RewardEntity
import com.stepup.android.data.local.SneakerEntity
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.data.remote.EconomyApi
import com.stepup.android.data.remote.LedgerEntryRow
import com.stepup.android.data.remote.MarketApi
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.remote.ServerSneakerRow
import com.stepup.android.data.remote.SessionHolder
import com.stepup.android.data.remote.TokenResult
import com.stepup.android.domain.KST
import com.stepup.android.domain.epochMillis
import com.stepup.android.domain.todayIn
import kotlinx.datetime.LocalDate
import com.stepup.android.data.remote.toIsoInstant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** 마지막으로 서버와 맞춘 결과 — 화면이 "서버 값인지"를 말할 때 쓴다 */
enum class EconomySyncState { UNKNOWN, SYNCED, SIGNED_OUT, OFFLINE }

/**
 * 폰의 잔고 · 신발 · 부스터 · 에너지를 서버 값으로 맞춘다 (A안: 서버가 정본).
 *
 * 폰의 표(rewards · sneakers · boosts)는 서버의 사본이다. 맞출 때마다 **통째로** 갈아
 * 끼운다 — 조금씩 더하면 한 번 어긋난 것이 계속 남는다. 서버에서 모두 받아 온 뒤에만
 * 갈아 끼우므로, 중간에 끊겨도 반쯤 비는 일은 없다.
 *
 * 폰에만 있던 옛 신발은 로그인한 계정으로 처음 맞출 때 한 번 서버에 올린다(IMPORT).
 * 서버는 그 값을 믿지 않고 일반 1레벨로 친다 — 기념으로 남는다.
 */
class EconomySync(
    private val api: EconomyApi,
    private val market: MarketApi,
    private val db: AppDatabase,
    private val prefs: UserPrefs,
    private val sessions: SessionHolder,
    private val now: () -> Long = { com.stepup.android.domain.epochMillis() },
    /** 동기화 때마다 — 하루 걸음 올리기(체인 하루 걸음 기록, 2026-11-18). 실패해도 동기화는 계속한다 */
    private val afterCheckIn: suspend () -> Unit = {},
    /** 신발마다 강화 경험치 통(서버 0118 my_shoe_xp). 없으면(로컬 빌드) 통을 모르는 채로 — 경험치 줄이 숨는다 */
    private val shoeXp: com.stepup.android.data.remote.ShoeXpApi? = null,
    /**
     * 서버에 적힌 목표(box_status rule · goal · goal_next, 0118) — 못 읽었으면 null. 이 폰에서 바꾼 목표가 닿지 않았을 때가 아니면 서버 목표를
     * 폰에 받아 온다(DailyGoalSync). 없으면 예전처럼 폰 목표를 보낸다
     */
    private val serverGoal: (suspend () -> com.stepup.android.domain.ServerGoal?)? = null,
) {
    private val lock = Mutex()
    private var bootstrapped: String? = null
    // 목표를 서버와 맞춘 계정(앱이 켜진 동안 한 번 — 아직 닿지 않은 목표가 있으면 동기화 때마다 다시 보낸다)
    private var goalSynced: String? = null
    private var checkedIn: String? = null
    // 서버 이름을 받아 와 본 계정(이름이 없을 때만 묻는다)
    private var nicknamePulled: String? = null

    private val _state = MutableStateFlow(EconomySyncState.UNKNOWN)
    val state: StateFlow<EconomySyncState> = _state

    /**
     * 러닝을 올리다 서버가 다시 로그인을 요구했다 — 동기화와 같은 "로그인 필요" 상태로 알린다(러닝 결과의 "다시 로그인").
     * 다음 동기화가 성공하면 그 결과로 바뀐다.
     */
    fun markSignedOut() {
        _state.value = EconomySyncState.SIGNED_OUT
    }

    /**
     * 기기 검사만 쓴다 — 로그인 전인 CI 에뮬레이터에서 로그인한 사람의 화면(러닝 완료의 정산 대기 등)을 그려 보려고
     * 상태 표시만 바꾼다. 서버 · 원장에는 아무것도 하지 않는다. 앱 코드에서는 부르지 않는다.
     */
    @androidx.annotation.VisibleForTesting
    fun showStateForTest(value: EconomySyncState) {
        _state.value = value
    }

    /**
     * 마지막으로 성공한 동기화가 **시작된** 시각. 이보다 뒤에 서버가 확인한 적립은 아직 폰의 원장에
     * 없을 수 있다(러닝 결과 화면이 서버가 돌려준 잔고를 쓸지 정하는 데 쓴다). 끝난 시각이 아니라
     * 시작 시각인 것은, 받아 오는 도중에 확인된 적립은 받아 온 원장에 없을 수 있어서다.
     */
    private val _syncedFrom = MutableStateFlow(0L)
    val syncedFrom: StateFlow<Long> = _syncedFrom

    suspend fun refresh(): ServerResult<Unit> = lock.withLock {
        val startedAt = now()
        val result = refreshLocked()
        if (result is ServerResult.Ok) _syncedFrom.value = startedAt
        _state.value = when (result) {
            is ServerResult.Ok -> EconomySyncState.SYNCED
            is ServerResult.SignInRequired -> EconomySyncState.SIGNED_OUT
            else -> EconomySyncState.OFFLINE
        }
        result
    }

    private suspend fun refreshLocked(): ServerResult<Unit> {
        if (!api.isConfigured) return ServerResult.Retry("서버 주소가 설정되지 않았습니다")
        val userId = when (val t = sessions.accessToken()) {
            is TokenResult.Ok -> t.userId ?: return ServerResult.SignInRequired("로그인이 필요합니다")
            is TokenResult.Unavailable -> return ServerResult.Retry(t.reason)
            is TokenResult.SignInRequired -> return ServerResult.SignInRequired(t.reason)
        }

        // 다른 계정으로 다시 로그인했다 — 앞 계정의 사본(잔고 · 신발 · 부스터 · 받은 도전 · 알림)을 먼저 지운다.
        // 안 지우면 새 계정이 앞 계정의 잔고를 보고, 앞 계정이 받은 도전을 "이미 받음"으로 못 받는다.
        val owner = prefs.economyOwner()
        if (owner != null && owner != userId) {
            clearCopy()
            db.notificationDao().clear()
            // 앞 계정의 프로필 이름을 새 계정 서버 이름으로 올리지 않게
            prefs.setNickname("")
            prefs.setNicknameSynced(null)
            // 앞 계정에서 바꾸다 못 보낸 목표를 새 계정에 보내지 않게 — 새 계정은 서버 목표를 받아 온다
            prefs.clearGoalUnsent()
        }
        if (owner != userId) prefs.setEconomyOwner(userId)

        if (bootstrapped != userId) {
            api.bootstrap().failure()?.let { return it }
            bootstrapped = userId
        }
        // 하루 목표를 서버와 맞춘다 — 목표 보너스를 서버가 이 값으로 판정한다(0030 · 0118). 실패해도 동기화는 계속한다
        if (goalSynced != userId || com.stepup.android.domain.DailyGoalSync.unsentFor(prefs.goalUnsentMark(), userId)) {
            if (syncGoal(userId)) goalSynced = userId
        }
        // 앱 출석 — 계정 · 한국 날짜에 한 번 부른다(서버도 하루 한 번만 받는다). 실패해도 동기화는 계속한다
        val checkIn = "$userId:${todayIn(KST)}"
        if (checkedIn != checkIn && api.checkIn() is ServerResult.Ok) checkedIn = checkIn
        // 하루 걸음(어제 · 오늘) — 서버가 그날 목표 달성 여부를 체인에 남긴다(0078 DAILY_STEPS). 바뀐 날만 보낸다
        try {
            afterCheckIn()
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
        }
        // 폰에서 바꾼 프로필 이름을 서버에도(0084) — 예전 앱은 폰에만 적어 크루장 이름이 그대로였다. 실패해도 동기화는 계속한다
        syncNickname(userId)
        importLegacy(userId)?.let { return it }

        val economy = when (val r = api.economy()) { is ServerResult.Ok -> r.value; else -> return r.cast() }
        val sneakers = when (val r = api.sneakers()) { is ServerResult.Ok -> r.value; else -> return r.cast() }
        // 신발 목록 다음에 강화 경험치 통(0118) — 서버에 함수가 없으면 비운다(줄이 숨는다), 못 받았으면 지난 값(레벨이 같을 때만)
        val xp = shoeXp?.takeIf { it.isConfigured }?.let {
            try {
                it.mine()
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                com.stepup.android.data.remote.ShoeXpResult.Failed
            }
        } ?: com.stepup.android.data.remote.ShoeXpResult.Missing
        val grants = when (val r = api.drawGrants()) { is ServerResult.Ok -> r.value; else -> return r.cast() }
        val boosts = when (val r = api.boosts((now() - BOOST_KEEP_MILLIS).toIsoInstant())) {
            is ServerResult.Ok -> r.value
            else -> return r.cast()
        }
        val ledger = mutableListOf<LedgerEntryRow>()
        var after = 0L
        var complete = false
        for (pageNo in 0 until MAX_LEDGER_PAGES) {
            val page = when (val r = api.ledgerPage(after, LEDGER_PAGE)) { is ServerResult.Ok -> r.value; else -> return r.cast() }
            ledger += page
            if (page.size < LEDGER_PAGE) {
                complete = true
                break
            }
            after = page.last().id
        }

        // 받아 오는 사이에 다른 계정으로 바뀌었으면 쓰지 않는다 — 두 계정의 잔고 · 신발이 섞이지 않게.
        // 새 계정은 로그인하면서 다시 맞춘다.
        // 저장된 세션만 본다 — 출입증을 다시 받으면(네트워크) 느린 연결에서 다 받아 온 사본을 버렸다(2026-10-17 점검)
        // 서버 0110 의 값 — 함수가 아직 없거나 못 받으면 없이 간다(예전처럼): 획득일은 폰이 처음 본 때, 강화 수는 지난 값 그대로
        val acquired = (api.sneakerDates() as? ServerResult.Ok)?.value.orEmpty()
        val forgeSuccesses = (api.forgeSuccesses() as? ServerResult.Ok)?.value
        val stillSame = sessions.currentUserId() == userId
        if (!stillSame) return ServerResult.Retry("계정이 바뀌어 다시 맞춥니다")
        // 러너 레벨 — 계정의 누적 거리(서버). 못 받으면 지난 값을 두고 동기화는 계속한다
        (api.lifetimeKm(userId) as? ServerResult.Ok)?.let { prefs.setAccountLifetimeKm(it.value) }

        val previous = db.sneakerDao().allNow().associateBy { it.serverId }
        db.inTransaction {
            db.sneakerDao().deleteAll()
            db.sneakerDao().insertAll(sneakers.map { row ->
                val (forgeXp, forgeNeed) = forgeXpOf(xp, row.id, row.level, previous[row.id])
                row.toEntity(acquiredAt(acquired[row.id], previous[row.id]?.acquiredAt, now()))
                    .copy(forgeXp = forgeXp, forgeNeed = forgeNeed)
            })
            db.rewardDao().deleteAll()
            db.rewardDao().insertAll(ledgerRows(ledger, economy.balance, complete))
            db.boostDao().deleteAll()
            db.boostDao().insertAll(boosts.map {
                BoostEntity(type = it.kind, activatedAt = it.startsAt.toMillis(), expiresAt = it.endsAt.toMillis())
            })
        }
        val left = { kind: String -> grants.filter { it.kind == kind }.sumOf { (it.granted - it.used).coerceAtLeast(0) } }
        prefs.setServerEconomy(
            today = runCatching { LocalDate.parse(economy.gameDay) }.getOrElse { todayIn(KST) }.toEpochDays(),
            energyLeft = economy.energyLeft,
            energyMax = economy.energyMax,
            freeDraws = left("FREE"),
            bonusDraws = left("BONUS"),
            // 업적 "신발 N회 뽑기" — 서버가 처리한 뽑기만 오르는 값
            drawGrantsUsed = grants.sumOf { it.used.coerceAtLeast(0) },
            // 업적 "강화 N회 성공" — 강화(0054)는 원장에 줄을 남기지 않는다
            forgeSuccesses = forgeSuccesses,
        )
        return ServerResult.Ok(Unit)
    }

    /**
     * 하루 목표 맞추기(DailyGoalSync) — 이 폰에서 바꾼 목표가 아직 서버에 닿지 않았으면 보내고, 아니면 서버 목표(내일부터 바뀔 목표가 있으면
     * 그것)를 폰에 받아 온다. 예전엔 동기화마다 폰 목표를 보내 새 폰 · 다시 깐 폰(기본 6,000) · 옛 값의 둘째 폰이 고른 목표를 덮었다.
     * 예전 서버(rule 없음)는 예전처럼 보낸다. 끝났으면 true — 서버를 못 읽었거나 보내지 못했으면 false(다음 동기화에서 다시)
     */
    private suspend fun syncGoal(userId: String): Boolean {
        val mark = prefs.goalUnsentMark()
        val unsent = com.stepup.android.domain.DailyGoalSync.unsentFor(mark, userId)
        val server = when {
            unsent -> null
            serverGoal == null -> com.stepup.android.domain.ServerGoal.NO_RULE
            else -> try {
                serverGoal.invoke()
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                null
            }
        }
        val goal = prefs.dailyGoal.first()
        return when (val action = com.stepup.android.domain.DailyGoalSync.action(unsent, server, goal)) {
            com.stepup.android.domain.GoalSyncAction.Push -> {
                val stored = (api.setDailyGoal(goal) as? ServerResult.Ok)?.value ?: return false
                // 닿았다 — 그 사이 또 바꾸지 않았으면 표시를 지운다
                if (mark != null) prefs.clearGoalUnsent(mark)
                // 서버가 맞춰 적은 값(0118 — 4,000 ~ 20,000 · 500 단위)을 돌려주면 폰도 그 값으로. 그 사이 목표를 또 바꿨으면 건드리지 않는다
                if (stored > 0 && stored != goal && prefs.dailyGoal.first() == goal) prefs.setDailyGoal(stored)
                true
            }
            is com.stepup.android.domain.GoalSyncAction.Adopt -> {
                // 받아 오는 사이 이 폰에서 목표를 바꿨으면 건드리지 않는다 — 바꾼 목표는 바꾼 곳이 보낸다
                if (prefs.dailyGoal.first() == goal && prefs.goalUnsentMark() == null && sessions.currentUserId() == userId) {
                    prefs.setDailyGoalFromServer(action.goal)
                }
                true
            }
            com.stepup.android.domain.GoalSyncAction.Keep -> true
            com.stepup.android.domain.GoalSyncAction.Wait -> false
        }
    }

    /** 계정을 지웠을 때 — 그 계정의 사본(신발 · 원장 · 부스터 · 에너지 · 뽑기 횟수)을 폰에서 지운다 */
    /**
     * 프로필 이름을 저장한 뒤 — 서버 이름도 바꾼다. 연결이 없거나 로그인 전이면 다음 동기화가 한다.
     * 이 폰의 사본이 다른 계정 것이면(계정을 바꾼 직후) 올리지 않는다.
     */
    suspend fun pushNickname() {
        if (!api.isConfigured) return
        val userId = (sessions.accessToken() as? TokenResult.Ok)?.userId ?: return
        val owner = prefs.economyOwner()
        if (owner != null && owner != userId) return
        syncNickname(userId)
    }

    private suspend fun syncNickname(userId: String) {
        val name = prefs.nickname.first().trim()
        if (name.isEmpty()) {
            pullNickname(userId)
            return
        }
        val mark = "$userId:$name"
        if (prefs.nicknameSynced() == mark) return
        if (api.setDisplayName(name) is ServerResult.Ok) prefs.setNicknameSynced(mark)
    }

    /**
     * 이 폰에 이름이 없으면(새로 로그인) 서버 이름을 받아 온다 — 내 정보와 크루 화면의 이름이 같게.
     * 받아 온 이름은 올린 것으로 적어 다시 올리지 않는다. 계정마다 한 번만 묻고, 실패해도 동기화는 계속한다.
     */
    private suspend fun pullNickname(userId: String) {
        if (nicknamePulled == userId) return
        val r = try {
            api.displayName(userId)
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            return
        }
        if (r !is ServerResult.Ok) return
        nicknamePulled = userId
        val server = r.value.trim()
        if (server.isEmpty() || server == "러너") return
        // 받아 오는 사이에 이름을 적었거나 계정이 바뀌었으면 건드리지 않는다
        if (prefs.nickname.first().isNotBlank() || sessions.currentUserId() != userId) return
        prefs.setNickname(server)
        val saved = prefs.nickname.first().trim()
        if (saved.isNotEmpty()) prefs.setNicknameSynced("$userId:$saved")
    }

    suspend fun clearLocal() = lock.withLock {
        clearCopy()
        // 알림에도 그 계정의 적립 · 구매 금액이 남는다 — 다음에 로그인하는 계정에 보이지 않게
        db.notificationDao().clear()
        // 이 계정에서 바꾸다 못 보낸 목표를 다음 계정에 보내지 않게
        prefs.clearGoalUnsent()
        prefs.setEconomyOwner(null)
        _state.value = EconomySyncState.SIGNED_OUT
    }

    private suspend fun clearCopy() {
        // 앞 계정이 방금 올린 러닝의 잔고도 버린다 — 다음 계정의 결과 화면에 보이지 않게
        RecordedBalances.clear()
        db.inTransaction {
            db.sneakerDao().deleteAll()
            db.rewardDao().deleteAll()
            db.boostDao().deleteAll()
            db.claimedEventDao().deleteAll()
        }
        prefs.clearServerEconomy()
        bootstrapped = null
        goalSynced = null
    }

    /**
     * 폰에만 있던 옛 신발(서버 번호가 없는 것)을 이 계정으로 한 번 올린다.
     * 서버 상한을 넘거나 거절된 신발은 올리지 못한 채 끝난다 — 적립 효과가 없는 기념품이라
     * 다시 시도하지 않는다. 연결이 끊겼을 때만 다음에 다시 한다.
     */
    private suspend fun importLegacy(userId: String): ServerResult<Unit>? {
        if (prefs.legacyEconomyImported(userId)) return null
        for (local in db.sneakerDao().allNow()) {
            if (local.serverId != 0L || local.origin.isNotBlank()) continue
            // 로그인 전에 받은 기본 첫 신발은 올리지 않는다 — 서버가 첫 신발을 따로 준다
            if (local.isDefaultStarter()) continue
            when (val r = market.import(
                localId = local.id, faction = local.factionId, rarity = local.rarity, variant = local.variant,
                level = local.level, luck = local.luck, comfort = local.comfort, durability = local.durability,
            )) {
                is ServerResult.Retry -> return r.cast()
                is ServerResult.SignInRequired -> return r.cast()
                else -> Unit
            }
        }
        prefs.setLegacyEconomyImported(userId)
        return null
    }

    /**
     * 서버 원장 줄을 폰 원장으로. 원장을 끝까지 받았으면 줄의 합이 곧 잔고다 — 그 사이에 새 줄이
     * 생겼어도 받아 온 줄이 더 최신이다. 너무 길어 다 못 받았을 때만 맨 앞에 나머지 합을 한 줄로 둔다.
     */
    private fun ledgerRows(rows: List<LedgerEntryRow>, balance: Double, complete: Boolean): List<RewardEntity> {
        val mirrored = rows.map {
            RewardEntity(timestamp = it.occurredAt.toMillis(), type = it.kind, amount = it.amount, description = it.description)
        }
        if (complete) return mirrored
        val gap = balance - mirrored.sumOf { it.amount }
        if (kotlin.math.abs(gap) < 0.00005) return mirrored
        val first = mirrored.minOfOrNull { it.timestamp } ?: now()
        return listOf(RewardEntity(timestamp = first - 1, type = CARRIED_OVER, amount = gap, description = "이전 기록 합계")) + mirrored
    }

    private fun ServerSneakerRow.toEntity(acquiredAt: Long) = SneakerEntity(
        id = id,
        factionId = faction,
        rarity = rarity,
        variant = variant,
        level = level,
        mintNumber = mintNumber.toInt(),
        luck = 1.0,
        comfort = 1.0 + comfortBps / 10_000.0,
        durability = durability.toInt(),
        equipped = equipped,
        acquiredAt = acquiredAt,
        serverId = id,
        origin = origin,
        efficiencyBps = efficiencyBps,
        comfortBps = comfortBps,
        durabilityPts = durability,
        maxLevel = maxLevel,
        status = status,
        chainState = chainState,
        canWithdraw = canWithdraw,
        serverUpgradeCost = upgradeCost,
        repairCostPerPoint = repairCostPerPoint,
        genesisNo = genesisNo ?: 0,
        modelId = modelId ?: 0,
        tokenId = tokenId ?: 0,
        durabilityNow = durabilityNow,
        durabilityMax = durabilityMax,
        durabilityBase = durabilityBase,
        efficiencyBaseBps = efficiencyBaseBps,
        comfortBaseBps = comfortBaseBps,
        pointsTotal = pointsTotal,
        pointsFree = pointsFree,
        pointsEfficiency = pointsEfficiency,
        pointsComfort = pointsComfort,
        pointsDurability = pointsDurability,
        pointsRespec = pointsRespec,
        repairCostPerUnit = repairCostPerUnit,
        kmRun = kmRun,
        lockKm = lockKm,
    )

    companion object {
        /** 받아 온 원장이 잔고의 일부뿐일 때 앞에 두는 줄의 종류 */
        const val CARRIED_OVER = "CARRIED_OVER"
        private const val LEDGER_PAGE = 1000
        private const val MAX_LEDGER_PAGES = 20
        private const val BOOST_KEEP_MILLIS = 2 * 24 * 60 * 60 * 1000L

        /**
         * 신발의 획득일 — 서버가 알려 준 날(0110 my_sneaker_dates: 만든 때 · 거래소에서 산 때)이 먼저. 로그아웃 · 재설치 · 다른 폰에서도
         * 같은 날이다. 서버 값이 없으면(서버에 0110 전) 예전처럼 이 폰이 처음 본 때, 그것도 없으면 지금.
         */
        fun acquiredAt(server: Long?, previous: Long?, now: Long): Long =
            server?.takeIf { it > 0 } ?: previous ?: now

        /**
         * 이 켤레의 강화 경험치 통(점수 · 통 크기) — 서버 0118 my_shoe_xp 가 정본. 받았는데 이 켤레가 없으면(목록과 사이에 생긴 신발) 모른다(null),
         * 서버에 함수가 없으면 모른다. 연결이 끊겨 못 받았으면 지난 값을 레벨이 같을 때만 남긴다(레벨이 바뀌면 통이 달라 모른다).
         */
        fun forgeXpOf(
            result: com.stepup.android.data.remote.ShoeXpResult,
            serverId: Long,
            level: Int,
            previous: SneakerEntity?,
        ): Pair<Int?, Int?> = when (result) {
            is com.stepup.android.data.remote.ShoeXpResult.Ok -> result.byShoe[serverId]?.let { it.xp to it.need } ?: (null to null)
            com.stepup.android.data.remote.ShoeXpResult.Missing -> null to null
            com.stepup.android.data.remote.ShoeXpResult.Failed ->
                if (previous != null && previous.level == level) previous.forgeXp to previous.forgeNeed else null to null
        }
    }
}

private fun <T> ServerResult<T>.failure(): ServerResult<Unit>? = when (this) {
    is ServerResult.Ok -> null
    is ServerResult.Rejected -> this
    is ServerResult.Retry -> this
    is ServerResult.SignInRequired -> this
}

@Suppress("UNCHECKED_CAST")
private fun <T> ServerResult<*>.cast(): ServerResult<T> = this as ServerResult<T>

private fun String.toMillis(): Long =
    com.stepup.android.data.remote.isoOffsetMillis(this) ?: epochMillis()

/** 로그인 전 폰이 준 기본 첫 신발(바람 · 일반 · 1번 · 1레벨) */
private fun SneakerEntity.isDefaultStarter(): Boolean =
    factionId == "WIND" && rarity == "COMMON" && variant == 0 && level <= 1 && mintNumber == 1
