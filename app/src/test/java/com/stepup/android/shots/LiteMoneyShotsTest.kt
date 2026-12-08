package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import com.stepup.android.ads.PlusOffer
import com.stepup.android.domain.lite.LiteAdKind
import com.stepup.android.domain.lite.LiteEconomyV2
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.ui.lite.LiteHomeContent
import com.stepup.android.ui.lite.LiteNoadsCard
import com.stepup.android.ui.lite.LiteNoadsTile
import com.stepup.android.ui.lite.LitePlusContent
import com.stepup.android.ui.lite.LitePlusOffer
import com.stepup.android.ui.lite.LitePointsContent
import com.stepup.android.ui.lite.LiteRunMoney
import com.stepup.android.ui.lite.LiteRunMoneyBlock
import com.stepup.android.ui.lite.LiteShoeContent
import com.stepup.android.ui.lite.LiteStaminaCard
import com.stepup.android.ui.lite.LiteTab
import com.stepup.android.ui.lite.LiteTabBar
import com.stepup.android.ui.lite.run.LiteFlashCard
import com.stepup.android.ui.lite.run.LitePoints
import com.stepup.android.ui.lite.run.LiteResultUi
import com.stepup.android.ui.lite.run.LiteRunResultContent
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * LITE 경제 2판(서버 0144) — 오늘 체력 카드 · 러닝 결과의 더 받기 · 플러스 · 광고 없는 하루 · 신발 값. `-Pshots=1` 로만 돈다.
 * 결과는 build/shots/LITEV2_*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class LiteMoneyShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()
    private val now = 1_765_000_000_000L

    private val me = LiteMe.parse(
        """{"joined":true,"points":1240,"total_m":42300,"runs":18,"today_points":4,"today_cap":60,
            "shoe":{"id":"s1","model":"BASIC","level":3,"max_level":20,"steps_in_level":3600,"steps_per_level":10000,"cap":60},
            "economy":"V2",
            "stamina":{"base_sec":600,"recovered_sec":0,"used_sec":520,"left_sec":80,"recover_sec":600,"recovers_left":5,"doubles_left":3},
            "rate":{"per_1000":1.126,"slot_points":1.8},"day_cap":60,
            "plus":{"active":false},"noads_until":null,"noads_price":50,"ad_verify":"CLIENT",
            "pending":{"run_id":"r2","uncounted_sec":130,"uncounted_steps":300}}""",
    )!!
    private val economy: LiteEconomyV2 = me.economy!!
    private val plus = economy.copy(plus = economy.plus.copy(active = true, untilMs = now + 20L * 24 * 3_600_000))

    private fun shot(name: String, dark: Boolean = false, content: @Composable () -> Unit) =
        compose.shot("LITEV2_$name", dark, size, content)

    @Composable
    private fun Tabbed(tab: LiteTab, content: @Composable () -> Unit) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f)) { content() }
            LiteTabBar(tab, onSelect = {})
        }
    }

    @Composable
    private fun Home(e: LiteEconomyV2) = Tabbed(LiteTab.RUN) {
        LiteHomeContent(
            points = 1_240, steps = 4_120, goal = 6_000, onStart = {}, flashCard = { LiteFlashCard {} },
            stamina = { LiteStaminaCard(e, working = false, onRecover = {}, nowMs = now) },
        )
    }

    @Test fun homeLow() = shot("01_home_low") { Home(economy) }

    @Test fun homeLowDark() = shot("01_home_low", dark = true) { Home(economy) }

    @Test fun homeFull() = shot("01b_home_full") {
        Home(economy.copy(stamina = economy.stamina.copy(usedSec = 120, leftSec = 480), pending = null))
    }

    @Test fun homePlus() = shot("01c_home_plus") { Home(plus) }

    private val result = LiteResultUi(flash = false, title = "오늘도 잘 달렸어요", points = LitePoints.Earned(3), km = 1.92, elapsedSec = 610, steps = 2_120)

    private val money = LiteRunMoney(
        countedSec = 480, uncountedSec = 130, canRecover = true, canDouble = true, doubleBonus = 2, recoverMinutes = 10, plus = false,
    )

    @Composable
    private fun Result(m: LiteRunMoney, working: LiteAdKind? = null) = LiteRunResultContent(
        result, null, onShare = {}, onDone = {},
        money = { LiteRunMoneyBlock(m, working, onRecover = {}, onDouble = {}) },
        moneyHeight = 160.dp,
    )

    @Test fun resultBoth() = shot("02_result_both") { Result(money) }

    @Test fun resultBothDark() = shot("02_result_both", dark = true) { Result(money) }

    @Test fun resultDouble() = shot("02b_result_double") { Result(money.copy(uncountedSec = 0, canRecover = false)) }

    @Test fun resultPlus() = shot("02c_result_plus") { Result(money.copy(plus = true)) }

    @Test fun resultWorking() = shot("02d_result_working") { Result(money, working = LiteAdKind.RECOVER) }

    @Test fun plusOffer() = shot("03_plus_offer") {
        LitePlusContent(economy, LitePlusOffer.Ready(PlusOffer("lite_plus_monthly", "t", "₩4,900")), working = false, nowMs = now)
    }

    @Test fun plusActive() = shot("03b_plus_active") { LitePlusContent(plus, LitePlusOffer.None, working = false, nowMs = now) }

    @Test fun plusStoreOnly() = shot("03c_plus_store_only") { LitePlusContent(economy, LitePlusOffer.None, working = false, nowMs = now) }

    @Test fun points() = shot("04_points") {
        Tabbed(LiteTab.ME) { LitePointsContent(points = 1_240, noads = LiteNoadsTile.of(economy, now)) }
    }

    @Test fun pointsNoadsOn() = shot("04b_points_noads_on") {
        Tabbed(LiteTab.ME) { LitePointsContent(points = 1_190, noads = LiteNoadsTile.of(economy.copy(noadsUntilMs = now + 3_600_000), now)) }
    }

    @Test fun noadsAsk() = shot("04c_noads_ask") {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { LiteNoadsCard(50, onConfirm = {}, onDismiss = {}) }
    }

    @Test fun shoe() = shot("05_shoe") { LiteShoeContent(me) }
}

