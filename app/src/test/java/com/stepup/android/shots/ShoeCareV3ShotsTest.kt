package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import com.stepup.android.data.remote.QuoteRow
import com.stepup.android.domain.Faction
import com.stepup.android.domain.ForgeBar
import com.stepup.android.domain.ForgeMaterialBlock
import com.stepup.android.domain.ForgeXp
import com.stepup.android.domain.PointsPreview
import com.stepup.android.domain.PointsSplit
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.ServerStats
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.ShoeV5
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatPoints
import com.stepup.android.domain.XpCatalog
import com.stepup.android.domain.XpCrit
import com.stepup.android.domain.XpMaterial
import com.stepup.android.domain.XpSelection
import com.stepup.android.domain.XpTarget
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.items.PointStat
import com.stepup.android.ui.screens.items.PointsActions
import com.stepup.android.ui.screens.items.PointsBody
import com.stepup.android.ui.screens.items.RepairBody
import com.stepup.android.ui.screens.items.RepairPhase
import com.stepup.android.ui.screens.items.ShoeUpgradeContent
import com.stepup.android.ui.screens.items.ShoeUpgradeState
import com.stepup.android.ui.screens.items.UpgradeActions
import com.stepup.android.ui.screens.items.UpgradePhase
import com.stepup.android.ui.screens.items.V5Basis
import com.stepup.android.ui.screens.items.V5Phase
import com.stepup.android.ui.screens.items.V5PointsBody
import com.stepup.android.ui.screens.items.XpBottleContent
import com.stepup.android.ui.screens.items.add
import com.stepup.android.ui.screens.items.pointsBasisOf
import com.stepup.android.ui.screens.items.repairQuoteOf
import com.stepup.android.ui.screens.items.startPoints
import com.stepup.android.ui.screens.market.MarketBoard
import com.stepup.android.ui.screens.market.MarketBoardScreen
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 신발 탭 3판 C(2026-12-01) — 포인트 나누기(4판 · 5판) · 수리 · 강화(경험치) · 경험치 병 · 거래소를 상태 없는 화면으로 찍는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/SHOE_C_*.png(시안 docs/redesign/shoes-2026-12-01 의 06 · 07 · 08 · 11 · 18 과 맞대어 본다).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ShoeCareV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()

    private fun shoe(
        id: Long, rarity: Rarity, model: Int?, level: Int, points: StatPoints = StatPoints(), now: Int = 300, max: Int = 300,
        perUnit: Double = 0.12, xp: Int? = null, need: Int? = null, equipped: Boolean = false,
    ) = Sneaker(
        id = id, faction = Faction.FIRE, rarity = rarity, variant = 0, level = level, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 100 * now / max, equipped = equipped, acquiredAt = 1_790_000_000_000L,
        server = ServerStats(
            origin = "FREE", efficiencyBps = 3800, comfortBps = 2600, durabilityPts = 100.0 * now / max, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = now, durabilityMax = max, durabilityBase = 280, efficiencyBaseBps = 3800, comfortBaseBps = 2600,
            repairCostPerUnit = perUnit, points = points, forgeXp = xp, forgeNeed = need,
        ),
        modelId = model, factionId = "NONE",
    )

    private val pointsShoe = shoe(9_501, Rarity.RARE, 1112, level = 4, points = StatPoints(total = 6, free = 6))

    @Composable
    private fun WithSheet(content: @Composable ColumnScope.() -> Unit) {
        Box(Modifier.fillMaxSize()) {
            Box(
                Modifier.fillMaxWidth().padding(16.dp).padding(top = 60.dp).height(320.dp).clip(RoundedCornerShape(28.dp))
                    .background(Color(0xFF2453E6)),
            )
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = {}, modifier = Modifier.align(Alignment.BottomCenter)) {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
            }
        }
    }

    @Composable
    private fun PointsV4() {
        val basis = requireNotNull(pointsBasisOf(pointsShoe, ShoeRules.FALLBACK))
        var phase = startPoints(basis)
        repeat(4) { phase = phase.add(PointStat.EFFICIENCY) }
        repeat(2) { phase = phase.add(PointStat.DURABILITY) }
        val preview = PointsPreview(
            source = PointsPreview.Source.MINE, runs = 9, days = 6, avgMin = 28, total = 6, free = 6, respec = false,
            now = PointsSplit(0, 0, 0), wornRuns = 0, energyOutDays = 0,
            perPoint = PointsPreview.PerPoint(0.2, 0.1, 0.2), comfortCapped = false,
            recommend = PointsSplit(3, 1, 2), recommendAll = null,
        )
        WithSheet { PointsBody(pointsShoe, phase, PointsActions(), null, preview) }
    }

    @Test fun points_light() = compose.shot("SHOE_C_06_points", false, size) { PointsV4() }
    @Test fun points_dark() = compose.shot("SHOE_C_06_points", true, size) { PointsV4() }

    @Composable
    private fun PointsV5() {
        val v5 = ShoeV5(
            id = pointsShoe.id, luck = 42.0, luckBase = 30, luckMax = 70.0, pointsLuck = 0, comfortPct = 5.1, comfortBasePct = 4.0,
            efficiencyMult = 1.18, durabilityMult = 1.0, energyMult = 1.0, damaged = false, b = .6, tauPoints = 8.0,
        )
        val basis = requireNotNull(V5Basis.of(pointsShoe, v5))
        val draft = basis.saved.copy(efficiency = 4, durability = 2)
        WithSheet { V5PointsBody(pointsShoe, basis, draft, V5Phase.Editing, null, {}, {}, {}, {}, {}, {}, {}) }
    }

    @Test fun points_v5_light() = compose.shot("SHOE_C_06b_points_v5", false, size) { PointsV5() }

    private val wornShoe = shoe(9_502, Rarity.RARE, 1107, level = 6, now = 78, max = 300, perUnit = 0.12)

    @Composable
    private fun Repair(free: Boolean) {
        val s = if (free) shoe(9_502, Rarity.RARE, 1107, level = 6, now = 78, max = 300, perUnit = 0.0) else wornShoe
        val quote = requireNotNull(repairQuoteOf(s))
        WithSheet {
            RepairBody(s, RepairPhase.Confirm(quote, 48.2), {}, {}, {}, null, {}, unsentRuns = false, rules = ShoeRules.FALLBACK.copy(fromServer = true))
        }
    }

    @Test fun repair_light() = compose.shot("SHOE_C_07_repair", false, size) { Repair(false) }
    @Test fun repair_dark() = compose.shot("SHOE_C_07_repair", true, size) { Repair(false) }
    @Test fun repair_free_light() = compose.shot("SHOE_C_07b_repair_free", false, size) { Repair(true) }

    private fun xpItem(s: Sneaker, value: Int, block: ForgeMaterialBlock? = null) = XpMaterial(
        shoe = s, stars = 2, durabilityPct = 100.0, own = value, inherit = 0, repairPart = 0, value = value,
        tenths = ForgeXp.tenths(value, 2880) ?: 0, block = block, precious = emptyList(),
    )

    @Composable
    private fun Forge() {
        val target = shoe(9_510, Rarity.RARE, 1101, level = 2, xp = 1_740, need = 2_880)
        val items = listOf(
            xpItem(shoe(9_511, Rarity.RARE, 1112, level = 1), 500),
            xpItem(shoe(9_512, Rarity.RARE, 1110, level = 1), 500),
            xpItem(shoe(9_513, Rarity.RARE, 1108, level = 1), 500),
            xpItem(shoe(9_514, Rarity.RARE, 1104, level = 1, equipped = true), 500, ForgeMaterialBlock.EQUIPPED),
        )
        val catalog = XpCatalog(XpTarget(target.id, Rarity.RARE, 20, ForgeBar(2, 1_740, 2_880, 604)), items, XpCrit(.1, 2.0), 10, ForgeXp.RULE_VERSION)
        ShoeUpgradeContent(
            ShoeUpgradeState(
                targetId = target.id, shoe = target, xp = catalog, phase = UpgradePhase.Editing,
                xpSelection = XpSelection(listOf(9_511L, 9_512L), 10),
            ),
            UpgradeActions(),
        )
    }

    @Test fun forge_light() = compose.shot("SHOE_C_08_forge", false, size) { Forge() }
    @Test fun forge_dark() = compose.shot("SHOE_C_08_forge", true, size) { Forge() }

    @Composable
    private fun Bottle() {
        val targets = listOf(
            shoe(9_521, Rarity.RARE, 1101, level = 2, xp = 1_786, need = 2_880),
            shoe(9_522, Rarity.EPIC, 1203, level = 3, xp = 3_600, need = 9_000),
            shoe(9_523, Rarity.RARE, 1112, level = 1, xp = 144, need = 2_880),
            shoe(9_524, Rarity.RARE, 1110, level = 1, xp = 518, need = 2_880),
        )
        XpBottleContent(12_400, targets, selected = 9_521L, busy = false, message = null, onSelect = {}, onPour = {}, onBack = {})
    }

    @Test fun bottle_light() = compose.shot("SHOE_C_11_bottle", false, size) { Bottle() }
    @Test fun bottle_dark() = compose.shot("SHOE_C_11_bottle", true, size) { Bottle() }

    @Composable
    private fun Market() {
        fun q(rarity: String, model: Int, last: Double?) = QuoteRow("NONE", rarity, 0, model, supply = 10, listed = 0, lastPrice = last)
        MarketBoardScreen(
            board = MarketBoard(
                loading = false, tradable = 48.2,
                quotes = listOf(q("RARE", 1101, 84.2), q("EPIC", 1203, 420.0), q("RARE", 1108, 96.5), q("RARE", 1110, 12.8), q("RARE", 1112, null)),
            ),
            message = null, onBack = {}, onOpenModel = {}, onCancelListing = {}, onCancelBid = {}, onRetry = {}, onConsumeMessage = {},
        )
    }

    @Test fun market_light() = compose.shot("SHOE_C_18_market", false, size) { Market() }
    @Test fun market_dark() = compose.shot("SHOE_C_18_market", true, size) { Market() }
}
