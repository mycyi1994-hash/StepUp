package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.Faction
import com.stepup.android.domain.LuckEffect
import com.stepup.android.domain.LuckOdds
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.ServerStats
import com.stepup.android.domain.ShoeV5
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.domain.StatV5State
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.S2ShoesSections
import com.stepup.android.ui.components.ShoeSection
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.customize.MyShoesContent
import com.stepup.android.ui.screens.items.LuckOddsContent
import com.stepup.android.ui.screens.items.OwnedLoad
import com.stepup.android.ui.screens.items.ShoeDetailContent
import com.stepup.android.ui.screens.items.ShoeDetailState
import com.stepup.android.ui.screens.items.ShoeRenameContent
import com.stepup.android.ui.screens.items.SneakerDexContent
import com.stepup.android.ui.screens.walk.ShoePickV3
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 신발 탭 3판(2026-12-01 — docs/redesign/shoes-2026-12-01) 가운데 01 내 신발 · 02 상세 · 09 이름 · 10 행운 · 12 신발 바꾸기 · 13 도감.
 * 상태 없는 화면을 바로 그린다. `-Pshots=1` 로만 돈다. 결과는 build/shots/SHOES_A_*.png(시안과 맞대어 본다).
 * 숫자는 화면 확인용 견본이다(앱은 서버 값만 쓴다).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ShoesV3AShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() {
        Shots.require()
        StatV5Live.set(v5)
    }

    @After fun tearDown() = StatV5Live.set(null)

    private val size = ShotSizes.first()

    private fun shoe(id: Long, rarity: Rarity, level: Int, model: Int, now: Int, max: Int, equipped: Boolean = false, eff: Int = 600, comfort: Int = 300) = Sneaker(
        id = id, faction = Faction.FIRE, rarity = rarity, variant = 0, level = level, mintNumber = 5_000 + id.toInt() % 100,
        luck = 1.0, comfort = 1.0, durability = now * 100 / max, equipped = equipped, acquiredAt = 1_790_000_000_000L - id * 1_000,
        server = ServerStats(
            origin = "FREE", efficiencyBps = eff, comfortBps = comfort, durabilityPts = now * 100.0 / max, maxLevel = 20,
            status = "OWNED", chainState = "APP", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = now, durabilityMax = max, durabilityBase = max, repairCostPerUnit = 0.12,
            forgeXp = 380, forgeNeed = 1_000,
        ),
        modelId = model, factionId = "NONE",
    )

    private val worn = shoe(1, Rarity.COMMON, 1, 1112, 145, 150, equipped = true, eff = 500, comfort = 470)
    private val shoes = listOf(
        worn,
        shoe(2, Rarity.RARE, 2, 1107, 130, 160, eff = 900),
        shoe(3, Rarity.EPIC, 3, 1201, 95, 210, eff = 1_400, comfort = 580),
        shoe(4, Rarity.RARE, 1, 1110, 155, 160, eff = 700),
        shoe(5, Rarity.LEGENDARY, 4, 1301, 40, 300, eff = 2_200),
        shoe(6, Rarity.RARE, 1, 1115, 120, 160),
    )

    private val v5 = StatV5State(
        rule = "V5",
        shoes = shoes.associate { s ->
            s.id to ShoeV5(
                id = s.id, luck = 12.0 + s.id * 9, luckBase = 10, luckMax = 60.0, pointsLuck = 0, comfortPct = 2.0 + s.id,
                comfortBasePct = 2.0, efficiencyMult = 1.0, durabilityMult = 1.0, energyMult = 1.0, damaged = false, b = .5, tauPoints = 8.0,
            )
        },
    )

    @Composable
    private fun Mine() = Column(Modifier.fillMaxSize()) {
        S2ShoesSections(ShoeSection.MINE, onSelect = {})
        MyShoesContent(OwnedLoad.Ready(shoes), null, {}, {}, {}, {}, Modifier.weight(1f), onOpenDex = {})
    }

    @Composable
    private fun Detail(target: Sneaker = shoes[1]) =
        ShoeDetailContent(state = ShoeDetailState.Ready(target, worn))

    @Composable
    private fun OverDetail(sheet: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
        Box(Modifier.fillMaxSize()) {
            Detail()
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = {}, modifier = Modifier.align(Alignment.BottomCenter), content = sheet)
        }
    }

    private val odds = LuckOdds(
        luck = 42.0, start = .12, find = .08, reward = .15, tiers = listOf(.7, .25, .05),
        loot = mapOf("S" to listOf("XP300" to .6, "BOX" to .4), "M" to listOf("XP600" to 1.0), "L" to listOf("XP3100" to 1.0)),
        damageMult = 1.0, findDailyCap = 6, effects = listOf(LuckEffect("CRIT", .05, 3.0)),
    )

    @Test fun mine_light() = compose.shot("SHOES_A_01_mine", false, size) { Mine() }
    @Test fun mine_dark() = compose.shot("SHOES_A_01_mine", true, size) { Mine() }
    @Test fun mine_v4() {
        StatV5Live.set(null)
        compose.shot("SHOES_A_01b_mine_v4", false, size) { Mine() }
    }

    @Test fun detail_light() = compose.shot("SHOES_A_02_detail", false, size) { Detail() }
    @Test fun detail_dark() = compose.shot("SHOES_A_02_detail", true, size) { Detail() }
    @Test fun detail_worn() = compose.shot("SHOES_A_02b_detail_worn", false, size) { Detail(worn) }

    @Test fun rename_light() = compose.shot("SHOES_A_09_rename", false, size) { Rename() }
    @Test fun rename_dark() = compose.shot("SHOES_A_09_rename", true, size) { Rename() }

    @Composable
    private fun Rename() = OverDetail {
        ShoeRenameContent(shoes[1], original = "스플릿 힐 로드 러너", draft = "출근길 러너", hasNickname = true, onDraft = {}, onSave = {}, onReset = {})
    }

    @Test fun luck_light() = compose.shot("SHOES_A_10_luck", false, size) { OverDetail { LuckOddsContent(odds, true) {} } }
    @Test fun luck_dark() = compose.shot("SHOES_A_10_luck", true, size) { OverDetail { LuckOddsContent(odds, true) {} } }

    @Test fun pick_light() = compose.shot("SHOES_A_12_pick", false, size) { Pick() }
    @Test fun pick_dark() = compose.shot("SHOES_A_12_pick", true, size) { Pick() }

    @Composable
    private fun Pick() = Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
        RunSheetPanel(onClose = {}, modifier = Modifier.align(Alignment.BottomCenter)) {
            ShoePickV3(shoes, current = worn.id, wearing = false, failed = false, onPick = {}, onBack = {})
        }
    }

    @Test fun dex_light() = compose.shot("SHOES_A_13_dex", false, size) { SneakerDexContent(shoes) }
    @Test fun dex_dark() = compose.shot("SHOES_A_13_dex", true, size) { SneakerDexContent(shoes) }
}
