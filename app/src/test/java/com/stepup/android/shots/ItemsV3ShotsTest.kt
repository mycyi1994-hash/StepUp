package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.R
import com.stepup.android.domain.BagItem
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.Faction
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.items.BagBodyV3
import com.stepup.android.ui.screens.items.BagCard
import com.stepup.android.ui.screens.items.BagDetailContent
import com.stepup.android.ui.screens.items.BagFilter
import com.stepup.android.ui.screens.items.BagUseContent
import com.stepup.android.ui.screens.items.BagUsedScreen
import com.stepup.android.ui.screens.items.BoxOpenScene
import com.stepup.android.ui.screens.items.BoxPhase
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 아이템 탭 3판(2026-12-01) — 탭 · 자세히 · 가진 것 없음 · 내구도 쓰기 · 다 찼어요 · 상자 열기 · 받은 신발 · 빈 가방을 상태 없는 화면으로 찍는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/ITEMS_*.png(시안 docs/redesign/together-2026-12-01 의 items-01 ~ 08 과 맞대어 본다).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ItemsV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()

    private val shoe = Sneaker(
        id = 9_401, faction = Faction.FIRE, rarity = Rarity.RARE, variant = 0, level = 6, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 22, equipped = true, acquiredAt = 1_790_000_000_000L,
        server = com.stepup.android.domain.ServerStats(
            origin = "FREE", efficiencyBps = 900, comfortBps = 300, durabilityPts = 22.0, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 66, durabilityMax = 300, durabilityBase = 280, repairCostPerUnit = 0.12,
        ),
        modelId = 1112, factionId = "NONE",
    )

    private fun cards(empty: Boolean): List<BagCard> {
        val qty = if (empty) mapOf() else mapOf(
            ItemKind.RUN_BOOSTER to 2, ItemKind.REWARD_DOUBLE to 1, ItemKind.ENERGY_DRINK to 1, ItemKind.DURABILITY_RESET to 1,
        )
        return ItemKind.entries.map { kind ->
            val value = when (kind) {
                ItemKind.RUN_BOOSTER -> 1.5
                ItemKind.REWARD_DOUBLE -> 2.0
                ItemKind.ENERGY_DRINK -> .5
                else -> null
            }
            BagCard.Item(BagItem(kind, value, qty[kind] ?: 0))
        } + BagCard.Box(DrawKind.FREE, if (empty) 0 else 3, canOpen = !empty)
    }

    @Composable
    private fun Tab(empty: Boolean = false, filter: BagFilter = BagFilter.ALL) {
        BagBodyV3(
            cards = cards(empty), total = if (empty) 0 else 8, filter = filter, onFilter = {}, onCard = {}, onAction = {},
            onOpenShoes = {},
        )
    }

    @Composable
    private fun WithSheet(empty: Boolean = false, sheet: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
        Box(Modifier.fillMaxSize()) {
            Tab(empty)
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = null, modifier = Modifier.align(Alignment.BottomCenter), content = sheet)
        }
    }

    @Test fun tab_light() = compose.shot("ITEMS_01_tab", false, size) { Tab() }
    @Test fun tab_dark() = compose.shot("ITEMS_01_tab", true, size) { Tab() }
    @Test fun tab_run_filter() = compose.shot("ITEMS_01b_tab_run", false, size) { Tab(filter = BagFilter.RUN) }

    @Test fun detail_light() = compose.shot("ITEMS_02_detail", false, size) { DetailBooster() }
    @Test fun detail_dark() = compose.shot("ITEMS_02_detail", true, size) { DetailBooster() }

    @Composable
    private fun DetailBooster() = WithSheet {
        BagDetailContent(
            kind = ItemKind.RUN_BOOSTER, qty = 2, value = 1.5,
            rows = listOf(
                stringResource(R.string.iv3_row_run) to stringResource(R.string.iv3_row_run_value),
                stringResource(R.string.iv3_row_where) to stringResource(R.string.iv3_row_where_value),
                stringResource(R.string.iv3_row_have) to stringResource(R.string.v13_bag_n, 2),
            ),
            action = null,
        )
    }

    @Test fun detail_zero() = compose.shot("ITEMS_03_detail_zero", false, size) {
        WithSheet {
            BagDetailContent(
                kind = ItemKind.ENERGY_RESET, qty = 0, value = null,
                rows = listOf(stringResource(R.string.iv3_row_energy) to "2.1 / 10"),
                action = {
                    PrimaryButton(
                        stringResource(R.string.iv3_none), {}, androidx.compose.ui.Modifier.fillMaxWidth(),
                        state = ButtonState.Disabled, arrow = false,
                    )
                },
            )
        }
    }

    @Test fun use_light() = compose.shot("ITEMS_04_use", false, size) { UseDurability() }
    @Test fun use_dark() = compose.shot("ITEMS_04_use", true, size) { UseDurability() }

    @Composable
    private fun UseDurability() = WithSheet {
        BagUseContent(
            kind = ItemKind.DURABILITY_RESET, shoe = shoe, shoeName = "스태빌리티 로드 러너",
            label = stringResource(R.string.iv3_durability), valueText = "22%", fraction = .22f, from = "22%", to = "100%",
            message = null, using = false, canUse = true, onClose = {}, onUse = {},
        )
    }

    @Test fun used_light() = compose.shot("ITEMS_05_used", false, size) { Used() }
    @Test fun used_dark() = compose.shot("ITEMS_05_used", true, size) { Used() }

    @Composable
    private fun Used() = BagUsedScreen(
        headline = stringResource(R.string.iv3_used_durability), big = "100%", sub = "스태빌리티 로드 러너",
        shoe = shoe, kind = ItemKind.DURABILITY_RESET, onOk = {},
    )

    @Test fun box_open() = compose.shot("ITEMS_06_box_open", false, size) {
        BoxOpenScene(DrawKind.FREE, 3, BoxPhase.Ready, {}, {}, {}, {})
    }

    @Test fun box_result() = compose.shot("ITEMS_07_box_result", false, size) {
        BoxOpenScene(DrawKind.FREE, 2, BoxPhase.Result(shoe, "스태빌리티 로드 러너", canMore = true), {}, {}, {}, {})
    }

    @Test fun empty_light() = compose.shot("ITEMS_08_empty", false, size) { Tab(empty = true) }
    @Test fun empty_dark() = compose.shot("ITEMS_08_empty", true, size) { Tab(empty = true) }
}
