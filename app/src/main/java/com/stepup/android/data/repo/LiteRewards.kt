package com.stepup.android.data.repo

import android.app.Activity
import android.content.Context
import com.stepup.android.ads.LiteAdsImpl
import com.stepup.android.ads.LiteBillingImpl
import com.stepup.android.ads.LiteMoney
import com.stepup.android.ads.PlusBuyOutcome
import com.stepup.android.ads.PlusPurchase
import com.stepup.android.ads.RewardedOutcome
import com.stepup.android.data.remote.LiteApi
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.domain.RecordingOwner
import com.stepup.android.domain.lite.LiteAdFinish
import com.stepup.android.domain.lite.LiteAdKind
import com.stepup.android.domain.lite.LiteAdRefusal
import com.stepup.android.domain.lite.LitePlusRefusal
import com.stepup.android.domain.lite.LiteAdResult
import com.stepup.android.domain.lite.LiteAdStart
import com.stepup.android.domain.lite.LiteNoadsAnswer
import com.stepup.android.domain.lite.LitePlusVerified
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.delay

/** 광고(플러스면 광고 없이)로 받기의 끝 — 화면은 이것만 보고 한 줄을 띄운다 */
sealed interface LiteRewardOutcome {
    /** 서버가 주었다 */
    data class Done(val result: LiteAdResult) : LiteRewardOutcome

    /** 지금 볼 수 있는 광고가 없다(채울 광고 없음 · 불러오지 못함) */
    data object NoFill : LiteRewardOutcome

    /** 광고를 끝까지 보지 않았다 */
    data object ClosedEarly : LiteRewardOutcome

    /** 오늘 받을 수 있는 만큼 다 받았다 */
    data object Limit : LiteRewardOutcome

    /** 오늘 포인트 안전 상한을 이미 채웠다 — 받아도 0 */
    data object Cap : LiteRewardOutcome

    /** 이 러닝은 지금 받을 수 없다(이미 2배 · 오늘 러닝이 아님 · 더할 포인트 없음) */
    data object NotNow : LiteRewardOutcome

    /** 광고는 봤고 서버 확인(SSV)을 기다린다 — 확인되면 서버가 넣는다 */
    data object Pending : LiteRewardOutcome

    /** 끊김 · 읽지 못함 · 로그인 없음 — 다시 하면 된다 */
    data object Failed : LiteRewardOutcome

    /** 이 판에는 광고가 없거나 서버가 2판이 아니다 */
    data object Unavailable : LiteRewardOutcome
}

/**
 * 광고 · 플러스로 받기(서버 0144 lite_ad_start → 보상형 광고 → lite_ad_finish). 받을지 · 얼마인지는 모두 서버가 정한다 —
 * 서버가 답하기 전에는 받았다고 하지 않는다.
 *
 * 1. 시작(lite_ad_start) — 플러스면 서버가 바로 준다(광고 없음). 아니면 표(ticket)를 받는다.
 * 2. 보상형 광고를 띄운다([showAd] — 사용자 id · 표가 AdMob 서버 확인에 실린다).
 * 3. 끝까지 봤으면 lite_ad_finish. 서버 확인을 기다리는 중이면 [pollEveryMs] 마다 [polls] 번까지 다시 묻고, 그래도 아니면 [LiteRewardOutcome.Pending].
 * 받았으면 [afterApplied](lite_me · 러닝 다시 읽기).
 */
class LiteRewards(
    private val start: suspend (LiteAdKind, String?) -> LiteCall<LiteAdStart>,
    private val finish: suspend (ticket: String, LiteAdKind) -> LiteCall<LiteAdFinish>,
    /** 보상형 광고 한 편 — (사용자 id, 표) */
    private val showAd: suspend (userId: String, ticket: String) -> RewardedOutcome,
    /** 로그인한 사용자 id(auth uid) — 없으면 받지 않는다 */
    private val userId: suspend () -> String?,
    private val afterApplied: suspend (LiteAdResult) -> Unit = {},
    private val pause: suspend (Long) -> Unit = { delay(it) },
    private val pollEveryMs: Long = POLL_MS,
    private val polls: Int = POLLS,
) {
    /** [kind] 를 받는다 — 2배권은 [runId](오늘 내 러닝) */
    suspend fun claim(kind: LiteAdKind, runId: String? = null): LiteRewardOutcome {
        val uid = runCatching { userId() }.getOrNull()?.takeIf { it.isNotBlank() } ?: return LiteRewardOutcome.Failed
        val ticket = when (val s = start(kind, runId)) {
            is LiteCall.Ok -> when (val v = s.value) {
                is LiteAdStart.Applied -> return done(v.result)
                is LiteAdStart.Refused -> return refused(v.reason)
                is LiteAdStart.Ticket -> v.ticket
            }
            LiteCall.Missing -> return LiteRewardOutcome.Unavailable
            LiteCall.SignIn, LiteCall.Failed -> return LiteRewardOutcome.Failed
        }
        when (val shown = runCatching { showAd(uid, ticket) }.getOrElse { RewardedOutcome.Failed(-1) }) {
            RewardedOutcome.Earned -> Unit
            RewardedOutcome.Dismissed -> return LiteRewardOutcome.ClosedEarly
            is RewardedOutcome.Failed -> return LiteRewardOutcome.NoFill
            RewardedOutcome.Unavailable -> return LiteRewardOutcome.Unavailable
        }
        // 끝까지 봤다 — 서버가 표를 채울 때까지(서버 확인을 기다리면 몇 번 더)
        var asked = 0
        while (true) {
            when (val f = finish(ticket, kind)) {
                is LiteCall.Ok -> when (val v = f.value) {
                    is LiteAdFinish.Applied -> return done(v.result)
                    is LiteAdFinish.Refused -> return refused(v.reason)
                    LiteAdFinish.Pending -> Unit
                }
                LiteCall.Missing -> return LiteRewardOutcome.Unavailable
                // 광고는 봤다 — 끊겼으면 다시 묻는다(같은 표는 한 번만 들어간다)
                LiteCall.SignIn, LiteCall.Failed -> Unit
            }
            if (asked >= polls) return LiteRewardOutcome.Pending
            asked++
            pause(pollEveryMs)
        }
    }

    private suspend fun done(result: LiteAdResult): LiteRewardOutcome {
        runCatching { afterApplied(result) }
        return LiteRewardOutcome.Done(result)
    }

    private fun refused(reason: String): LiteRewardOutcome = when (reason) {
        LiteAdRefusal.LIMIT -> LiteRewardOutcome.Limit
        LiteAdRefusal.CAP -> LiteRewardOutcome.Cap
        LiteAdRefusal.V1 -> LiteRewardOutcome.Unavailable
        LiteAdRefusal.ALREADY, LiteAdRefusal.NOT_TODAY, LiteAdRefusal.NOTHING, LiteAdRefusal.NO_RUN -> LiteRewardOutcome.NotNow
        else -> LiteRewardOutcome.Failed
    }

    companion object {
        const val POLL_MS = 2_000L
        const val POLLS = 5

        /**
         * 앱에서 — 이 화면(Activity)에 광고를 띄우고, 받으면 라이트 숫자를 다시 읽는다. [runId] 는 이 화면이 보는 러닝(결과 · 기록 상세) —
         * 체력 회복은 서버가 오늘 러닝의 덮지 못한 몫을 채우므로 그 러닝도 다시 읽는다
         */
        fun forActivity(activity: Activity, runId: String? = null): LiteRewards {
            val api = LiteMoneyApi.api
            return LiteRewards(
                start = { kind, run -> api.adStart(kind, run) },
                finish = { ticket, kind -> api.adFinish(ticket, kind) },
                showAd = { uid, ticket -> LiteAdsImpl.showRewarded(activity, uid, ticket) },
                userId = { LiteMoneyApi.userId() },
                afterApplied = { result -> LiteMoneyApi.afterApplied(result, runId) },
            )
        }
    }
}

/** 광고 없는 하루를 산 결과 */
sealed interface LiteNoadsOutcome {
    data class Bought(val untilMs: Long?) : LiteNoadsOutcome

    /** 포인트가 모자라다 */
    data object Short : LiteNoadsOutcome

    /** 이미 오늘 광고가 꺼져 있다 */
    data object Already : LiteNoadsOutcome

    data object Failed : LiteNoadsOutcome
    data object Unavailable : LiteNoadsOutcome
}

/** 플러스 구독을 산 · 되살린 결과 */
sealed interface LitePlusOutcome {
    /** 서버가 확인했다 — 플러스가 켜졌다 */
    data class Active(val untilMs: Long?) : LitePlusOutcome

    data object Cancelled : LitePlusOutcome

    /** 다른 StepUp 계정으로 산(또는 그 계정에 묶인) 구독 — 이 계정에 켜지 않는다 */
    data object OtherAccount : LitePlusOutcome

    /** Play 가 이 구매를 모른다 · 플러스 상품이 아니다 */
    data object NotFound : LitePlusOutcome

    /** 결제는 됐지만 서버 확인을 아직 못 했다 — 다음에 라이트를 열면 다시 확인한다 */
    data object Checking : LitePlusOutcome

    data object Failed : LitePlusOutcome

    /** Play 에서 받은 앱이 아니거나 이 판에 결제가 없다 */
    data object Unavailable : LitePlusOutcome
}

/**
 * 광고 없는 하루 · 플러스 구독(서버 0144 · 엣지 함수 play-billing). 결제 · 확인 순서는 여기 한 곳에.
 */
class LitePlusFlow(
    private val noadsBuy: suspend () -> LiteCall<LiteNoadsAnswer>,
    private val verify: suspend (productId: String, token: String) -> LiteCall<LitePlusVerified>,
    private val userId: suspend () -> String?,
    private val refresh: suspend () -> Unit = {},
) {
    suspend fun buyNoads(): LiteNoadsOutcome {
        val outcome = when (val r = noadsBuy()) {
            is LiteCall.Ok -> when (val v = r.value) {
                is LiteNoadsAnswer.Bought -> LiteNoadsOutcome.Bought(v.untilMs)
                is LiteNoadsAnswer.Refused -> when (v.reason) {
                    LiteAdRefusal.SHORT -> LiteNoadsOutcome.Short
                    LiteAdRefusal.ALREADY -> LiteNoadsOutcome.Already
                    LiteAdRefusal.V1 -> LiteNoadsOutcome.Unavailable
                    else -> LiteNoadsOutcome.Failed
                }
            }
            LiteCall.Missing -> LiteNoadsOutcome.Unavailable
            LiteCall.SignIn, LiteCall.Failed -> LiteNoadsOutcome.Failed
        }
        if (outcome is LiteNoadsOutcome.Bought || outcome == LiteNoadsOutcome.Already) runCatching { refresh() }
        return outcome
    }

    /** 플러스 결제 창 → 서버 확인. [buy] 는 (계정 id) → Play 결제 */
    suspend fun buyPlus(buy: suspend (accountId: String) -> PlusBuyOutcome): LitePlusOutcome {
        val uid = runCatching { userId() }.getOrNull()?.takeIf { it.isNotBlank() } ?: return LitePlusOutcome.Failed
        return when (val b = runCatching { buy(uid) }.getOrElse { PlusBuyOutcome.Failed(-1) }) {
            is PlusBuyOutcome.Bought -> confirm(b.purchase)
            is PlusBuyOutcome.AlreadyOwned -> b.purchase?.let { confirm(it) } ?: LitePlusOutcome.Checking
            PlusBuyOutcome.Cancelled -> LitePlusOutcome.Cancelled
            is PlusBuyOutcome.Failed -> LitePlusOutcome.Failed
            PlusBuyOutcome.Unavailable -> LitePlusOutcome.Unavailable
        }
    }

    /** 이 기기의 Play 계정이 가진 구매를 서버에 다시 확인시킨다(되살리기) — 하나라도 켜지면 [LitePlusOutcome.Active] */
    suspend fun restore(owned: List<PlusPurchase>): LitePlusOutcome? {
        var last: LitePlusOutcome? = null
        for (p in owned.filter { it.productId == LiteMoney.PLUS_PRODUCT }) {
            val r = confirm(p)
            if (r is LitePlusOutcome.Active) return r
            last = r
        }
        return last
    }

    private suspend fun confirm(p: PlusPurchase): LitePlusOutcome {
        val outcome = when (val v = verify(p.productId, p.purchaseToken)) {
            is LiteCall.Ok -> {
                val r = v.value
                when {
                    r.ok && r.active -> LitePlusOutcome.Active(r.untilMs)
                    r.reason == LitePlusRefusal.ACCOUNT || r.reason == LitePlusRefusal.TOKEN_TAKEN -> LitePlusOutcome.OtherAccount
                    r.reason == LitePlusRefusal.INVALID || r.reason == LitePlusRefusal.NOT_FOUND || r.reason == LitePlusRefusal.PRODUCT ->
                        LitePlusOutcome.NotFound
                    // 로그인 · Play 연결 · 서버 설정 · 아직 켜지지 않은 구매 — 다음에 라이트를 열 때 다시 확인한다
                    else -> LitePlusOutcome.Checking
                }
            }
            LiteCall.Missing, LiteCall.SignIn, LiteCall.Failed -> LitePlusOutcome.Checking
        }
        runCatching { refresh() }
        return outcome
    }

    companion object {
        val shared: LitePlusFlow by lazy {
            val api = LiteMoneyApi.api
            LitePlusFlow(
                noadsBuy = { api.noadsBuy() },
                verify = { product, token -> api.plusVerify(product, token) },
                userId = { LiteMoneyApi.userId() },
                refresh = { LiteRepository.shared.refresh() },
            )
        }

        private val restoreTried = AtomicBoolean(false)

        /**
         * 라이트에 들어왔을 때 한 번(이 앱이 켜진 동안) — 결제 라이브러리가 있고 서버가 플러스를 모르면, Play 계정의 구매를 다시 확인시킨다
         * (다른 폰에서 샀거나 · 결제 뒤 확인이 끊겼을 때).
         */
        suspend fun restoreOnce(context: Context, plusActive: Boolean) {
            if (plusActive || !LiteBillingImpl.available) return
            if (!restoreTried.compareAndSet(false, true)) return
            val owned = runCatching { LiteBillingImpl.ownedPlus(context.applicationContext) }.getOrDefault(emptyList())
            if (owned.isNotEmpty()) shared.restore(owned)
        }
    }
}

/** 앱의 라이트 돈 길 — ServiceLocator 의 서버 · 로그인 */
internal object LiteMoneyApi {
    val api: LiteApi by lazy { LiteApi(com.stepup.android.core.ServiceLocator.server) }

    suspend fun userId(): String? =
        RecordingOwner.userId(com.stepup.android.core.ServiceLocator.sessionHolder.recordingOwner())

    /** 받은 뒤 — 포인트 · 체력을 다시 읽고, 러닝이면 그 러닝을 다시 읽어 결과 화면의 대답을 고친다 */
    suspend fun afterApplied(result: LiteAdResult, screenRun: String?) {
        LiteRepository.shared.refresh()
        listOfNotNull(result.runId, screenRun).distinct().forEach { runId -> settleRun(runId) }
    }

    /** 러닝 하나를 다시 읽어 결과 화면의 대답 · 폰 DB 의 포인트를 고친다 — 다시 읽은 러닝(못 읽었으면 null) */
    suspend fun settleRun(runId: String): com.stepup.android.domain.lite.LiteRun? {
        val run = (LiteRepository.shared.run(runId) as? LiteCall.Ok)?.value ?: return null
        runCatching { LiteRuns.uploads.settle(run) }
        return run
    }
}
