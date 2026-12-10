package com.stepup.android.shots

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.activity.ComponentActivity
import com.stepup.android.data.remote.StepBox
import com.stepup.android.domain.BoxStatus
import com.stepup.android.domain.DailyRewards
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.DrawOdds
import com.stepup.android.domain.DrawStatus
import com.stepup.android.domain.Faction
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.RecentReward
import com.stepup.android.domain.RecentRewardKind
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.WalletApp
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.gacha.BoxShopContent
import com.stepup.android.ui.screens.gacha.BoxSourcesContent
import com.stepup.android.ui.screens.gacha.BoxStep
import com.stepup.android.ui.screens.gacha.ChanceHistoryContent
import com.stepup.android.ui.screens.gacha.DrawActions
import com.stepup.android.ui.screens.gacha.DrawFlow
import com.stepup.android.ui.screens.gacha.DrawHome
import com.stepup.android.ui.screens.gacha.DrawBatchResultContent
import com.stepup.android.ui.screens.gacha.DrawResultContent
import com.stepup.android.ui.screens.gacha.DrawSheetPanel
import com.stepup.android.ui.screens.gacha.DrawnShoe
import com.stepup.android.ui.screens.gacha.RulesContent
import com.stepup.android.ui.screens.rewards.WalletPickContent
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.LocalDate

/**
 * 신발 탭 리디자인(2026-12-01) 뽑기 쪽 — 뽑기 메인 · 상자 받는 곳 · 기회 받는 방법 · 결과 · 10회 결과 · 상자 사기 · 기회 내역 · 지갑 연결을
 * 상태 없는 화면으로 찍는다. `-Pshots=1` 로만 돈다. 결과는 build/shots/SHOEB_*.png(시안 docs/redesign/shoes-2026-12-01 의 03 · 04 · 05 · 14 ·
 * 15 · 16 · 17 · 19 와 맞대어 본다). 숫자는 화면 확인용 예시다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ShoesDrawShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()
    private val today: LocalDate = LocalDate.of(2026, 12, 1)

    private val status = DrawStatus(
        dailyLeft = 3, dailyTotal = 3, signupLeft = 3, signupGranted = 10, walletLinked = true, giftOnLink = 0, giftLeft = 9,
        runLeft = 1, genesisLeft = 0, runProgressMeters = 600.0, runStepMeters = 1000, runToday = 1, runDailyCap = 10, chainPaused = false,
    )

    private val boxes = BoxStatus(
        dailyFree = 3, stepsToday = 2_860, runBoxes = listOf(2_000 to true, 4_000 to false), stepsWeek = 12_400, weekTarget = 25_000,
        weekGot = false, streakDays = 7, levelsGot = listOf(5), normalPrice = 40.0, normalLimit = 3, normalBought = 1,
        premiumPrice = 600.0, premiumLimit = 2, premiumBought = 1, freeLeft = 6, giftLeft = 1, balance = 48.2,
    )

    private fun at(day: LocalDate, h: Int, m: Int): Long =
        day.atTime(h, m).atZone(DailyRewards.GAME_ZONE).toInstant().toEpochMilli()

    private val recent = listOf(
        RecentReward(today, RecentRewardKind.RUN_BOX, null, at(today, 7, 58)),
        RecentReward(today.minusDays(1), RecentRewardKind.RUN_BOX, null, at(today.minusDays(1), 19, 40)),
        RecentReward(today.minusDays(1), RecentRewardKind.RUN_BOX, null, at(today.minusDays(1), 18, 2)),
        RecentReward(today.minusDays(3), RecentRewardKind.LEVEL_BOX, null, at(today.minusDays(3), 21, 10)),
        RecentReward(today.minusDays(3), RecentRewardKind.WEEK_BOX, null, at(today.minusDays(3), 8, 4)),
    )

    private val daily = DailyRewards(
        rule = "REWARD_STEPS", day = today, rewardStepsToday = 2_860, goal = 6_000, goalNext = null, goalPaid = null, goalBonus = 15.0,
        streak = 5, streakBest = 9, streakBoxIn = 3, ticks = emptyList(), surge = null, recent = recent, stepsWeek = 12_400,
        weekTarget = 25_000, weekGot = false,
    )

    private fun shoe(id: Long, rarity: Rarity, model: Int?, mint: Int = 5_021) = Sneaker(
        id = id, faction = Faction.FIRE, rarity = rarity, variant = 0, level = 1, mintNumber = mint,
        luck = 1.0, comfort = 1.0, durability = 100, equipped = false, acquiredAt = 1_790_000_000_000L,
        server = com.stepup.android.domain.ServerStats(
            origin = "FREE_DRAW", efficiencyBps = 1_500, comfortBps = 600, durabilityPts = 100.0, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 130, durabilityMax = 130, durabilityBase = 130, repairCostPerUnit = 0.12,
        ),
        modelId = model, factionId = "NONE",
    )

    private val odds = DrawOdds(
        free = listOf(Rarity.COMMON to 790, Rarity.RARE to 200, Rarity.EPIC to 10),
        premium = listOf(Rarity.RARE to 600, Rarity.EPIC to 280, Rarity.LEGENDARY to 90, Rarity.REDLINE to 25, Rarity.FINISH to 5),
    )

    @Composable
    private fun Home(tab: DrawKind = DrawKind.FREE) {
        Box(Modifier.fillMaxSize().background(StepUpUi.colors.background)) {
            DrawHome(
                bottomInset = 0.dp, status = status, loading = false, signedOut = false, pending = null, actions = DrawActions(),
                onSheet = {}, tab = tab, web3 = true, boxes = boxes,
            )
        }
    }

    @Composable
    private fun Sheet(tall: Boolean, title: String, content: @Composable ColumnScope.() -> Unit) {
        Box(Modifier.fillMaxSize()) {
            Home()
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            DrawSheetPanel(title, onClose = {}, maxHeight = size.heightDp.dp, modifier = Modifier.align(Alignment.BottomCenter), tall = tall, content = content)
        }
    }

    @Test fun draw_light() = compose.shot("SHOEB_03_draw", false, size) { Home() }
    @Test fun draw_dark() = compose.shot("SHOEB_03_draw", true, size) { Home() }
    @Test fun draw_premium() = compose.shot("SHOEB_03b_draw_premium", false, size) { Home(DrawKind.PREMIUM) }

    /** 스토어 판 상급 칸 — 지갑 주소를 연결한 적 없고 선물이 0 이면 "지갑 주소 연결하고 10회 받기"(2026-12-10) */
    @Composable
    private fun StoreConnect() {
        Box(Modifier.fillMaxSize().background(StepUpUi.colors.background)) {
            DrawHome(
                bottomInset = 0.dp, status = status.copy(walletLinked = false, giftOnLink = 10, giftLeft = 0, runLeft = 0),
                loading = false, signedOut = false, pending = null, actions = DrawActions(), onSheet = {}, tab = DrawKind.PREMIUM,
                web3 = false, walletLink = true, boxes = boxes,
            )
        }
    }

    @Test fun draw_premium_connect_light() = compose.shot("SHOEB_03d_draw_premium_connect", false, size) { StoreConnect() }
    @Test fun draw_premium_connect_dark() = compose.shot("SHOEB_03d_draw_premium_connect", true, size) { StoreConnect() }

    @Test fun boxes_light() = compose.shot("SHOEB_04_boxes", false, size) { BoxesSheet() }
    @Test fun boxes_dark() = compose.shot("SHOEB_04_boxes", true, size) { BoxesSheet() }

    @Composable
    private fun BoxesSheet() = Sheet(tall = true, title = "상자 받는 곳") {
        BoxSourcesContent(
            boxes, loading = false, failed = false, stepBox = StepBox(on = true, need = 6_000, steps = 4_120, got = false, isNew = false),
            runnerOn = false, daily = daily, onShop = {}, today = today,
        )
    }

    @Test fun odds_light() = compose.shot("SHOEB_05_odds", false, size) { OddsSheet() }
    @Test fun odds_dark() = compose.shot("SHOEB_05_odds", true, size) { OddsSheet() }

    @Composable
    private fun OddsSheet() = Sheet(tall = true, title = "기회 받는 방법") {
        RulesContent(status.copy(walletLinked = false, giftOnLink = 10), odds, web3 = true, premiumShown = true, initialKind = DrawKind.PREMIUM)
    }

    @Test fun result_light() = compose.shot("SHOEB_14_result", false, size) { Result() }
    @Test fun result_dark() = compose.shot("SHOEB_14_result", true, size) { Result() }

    @Composable
    private fun Result(rarity: Rarity = Rarity.RARE, model: Int? = 1109) = DrawResultContent(
        DrawnShoe(DrawKind.FREE, shoe(1, rarity, model), left = 5), canDrawAgain = true, onOpenShoes = {}, onDrawAgain = {},
        onClose = {}, onShare = {}, rules = ShoeRules.FALLBACK, animate = false,
    )

    // 빵빠레 세기 — 등급마다(2026-12-02)
    @Test fun result_common() = compose.shot("SHOEB_14c_result_common", false, size) { Result(Rarity.COMMON, null) }
    @Test fun result_epic() = compose.shot("SHOEB_14e_result_epic", false, size) { Result(Rarity.EPIC, 1203) }
    @Test fun result_legendary() = compose.shot("SHOEB_14l_result_legendary", false, size) { Result(Rarity.LEGENDARY, 1306) }

    @Test fun ten_light() = compose.shot("SHOEB_15_ten", false, size) { Ten() }
    @Test fun ten_dark() = compose.shot("SHOEB_15_ten", true, size) { Ten() }

    @Composable
    private fun Ten() {
        val got = listOf(
            shoe(11, Rarity.EPIC, 1201), shoe(12, Rarity.RARE, 1105), shoe(13, Rarity.RARE, 1113), shoe(14, Rarity.COMMON, null),
            shoe(15, Rarity.COMMON, null), shoe(16, Rarity.COMMON, null), shoe(17, Rarity.COMMON, null), shoe(18, Rarity.COMMON, null),
            shoe(19, Rarity.COMMON, null), shoe(20, Rarity.COMMON, null),
        ).map { DrawnShoe(DrawKind.FREE, it) }
        DrawBatchResultContent(
            DrawFlow.BatchResult(DrawKind.FREE, asked = 10, got = got, left = 0), againCount = 0, onAgain = {}, onOpenShoe = {},
            onClose = {}, onShare = {}, animate = false,
        )
    }

    @Test fun shop_light() = compose.shot("SHOEB_16_shop", false, size) { Shop() }
    @Test fun shop_dark() = compose.shot("SHOEB_16_shop", true, size) { Shop() }

    @Composable
    private fun Shop() = BoxShopContent(boxes, BoxStep.Home(), loading = false, failed = false, onAsk = {}, onReload = {}, onClose = {})

    @Test fun history_light() = compose.shot("SHOEB_17_history", false, size) { History() }
    @Test fun history_dark() = compose.shot("SHOEB_17_history", true, size) { History() }

    @Composable
    private fun History() = ChanceHistoryContent(status, premiumShown = true, web3 = true, recent = recent, onKind = {}, onClose = {}, today = today)

    @Test fun wallet_light() = compose.shot("SHOEB_19_wallet", false, size) { Wallet() }
    @Test fun wallet_dark() = compose.shot("SHOEB_19_wallet", true, size) { Wallet() }

    @Composable
    private fun Wallet() {
        Box(Modifier.fillMaxSize()) {
            Home()
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = {}, modifier = Modifier.align(Alignment.BottomCenter)) {
                WalletPickContent(gift = 10, apps = WalletApp.shown(true), busy = null, enabled = true, onPick = {})
            }
        }
    }
}
