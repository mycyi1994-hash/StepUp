package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.Faction
import com.stepup.android.domain.ForgeBar
import com.stepup.android.domain.ForgeStats
import com.stepup.android.domain.ForgeXp
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.ServerStats
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatPoints
import com.stepup.android.domain.XpCatalog
import com.stepup.android.domain.XpCrit
import com.stepup.android.domain.XpMaterial
import com.stepup.android.domain.XpResult
import com.stepup.android.domain.XpResultMaterial
import com.stepup.android.domain.XpTarget
import com.stepup.android.ui.screens.items.ShoeUpgradeContent
import com.stepup.android.ui.screens.items.ShoeUpgradeState
import com.stepup.android.ui.screens.items.UpgradeActions
import com.stepup.android.ui.screens.items.UpgradePhase
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 강화 결과(경험치 — 레벨업 · 경험치만) 화면 캡처(2026-12-02 "하단부 막대가 겹쳐 보인다 · 카드 글이 그림과 겹친다").
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/FORGE_DONE_<언어>_*.png — 보통 글씨(393) · 1.3배(360) · 2배(360).
 */
abstract class ForgeResultShotsBase(private val lang: String) {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val sizes = listOf(
        ShotSize(393, 852, 1f, "393"),
        ShotSize(360, 780, 1.3f, "360f130"),
        ShotSize(360, 780, 2f, "360f200"),
    )

    /** 재료 칸까지 한 장에 — 긴 화면 */
    private val tall = ShotSize(393, 1500, 1f, "393tall")

    private fun shoe(id: Long, rarity: Rarity, model: Int?, level: Int, number: Int, maxLevel: Int = 26) = Sneaker(
        id = id, faction = Faction.FIRE, rarity = rarity, variant = 0, level = level, mintNumber = number,
        luck = 1.0, comfort = 1.0, durability = 100, equipped = false, acquiredAt = 1_790_000_000_000L,
        server = ServerStats(
            origin = "FREE", efficiencyBps = 3800, comfortBps = 2600, durabilityPts = 100.0, maxLevel = maxLevel,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 300, durabilityMax = 300, durabilityBase = 280, efficiencyBaseBps = 3800, comfortBaseBps = 2600,
            repairCostPerUnit = 0.12, points = StatPoints(), forgeXp = 1_200, forgeNeed = 9_000,
        ),
        modelId = model, factionId = "NONE",
    )

    private val target = shoe(9_601, Rarity.EPIC, 1203, level = 12, number = 7_536)
    private val m1 = shoe(9_611, Rarity.COMMON, null, level = 1, number = 211, maxLevel = 20)
    private val m2 = shoe(9_612, Rarity.RARE, 1112, level = 1, number = 212, maxLevel = 20)

    private fun item(s: Sneaker, value: Int) = XpMaterial(
        shoe = s, stars = 2, durabilityPct = 100.0, own = value, inherit = 0, repairPart = 0, value = value,
        tenths = ForgeXp.tenths(value, 9_000) ?: 0, block = null, precious = emptyList(),
    )

    private val m3 = shoe(9_613, Rarity.COMMON, null, level = 1, number = 213, maxLevel = 20)
    private val m4 = shoe(9_614, Rarity.RARE, 1105, level = 1, number = 214, maxLevel = 20)
    private val m5 = shoe(9_615, Rarity.COMMON, null, level = 1, number = 215, maxLevel = 20)

    private val before = ForgeBar(12, 7_800, 9_000, 867)
    private val catalog = XpCatalog(
        XpTarget(target.id, Rarity.EPIC, 26, before),
        listOf(item(m1, 1_007), item(m2, 4_400), item(m3, 1_007), item(m4, 3_100), item(m5, 1_007)), XpCrit(.1, 2.0), 10, ForgeXp.RULE_VERSION,
    )
    private val stats = ForgeStats(level = 12, maxLevel = 26, efficiencyBps = 3800, comfortBps = 2600)

    private val levelResult = XpResult(
        targetId = target.id, levelBefore = 12, levelAfter = 13, levels = 1, gain = 6_407,
        after = ForgeBar(13, 5_207, 9_860, 528), overflow = 0,
        materials = listOf(XpResultMaterial(m1.id, 1_007, 0, crit = true, value = 2_014), XpResultMaterial(m2.id, 4_400, 0, false, 4_400)),
        crits = 1, levelBoxes = emptyList(),
    )
    private val xpResult = XpResult(
        targetId = target.id, levelBefore = 12, levelAfter = 12, levels = 0, gain = 1_007,
        after = ForgeBar(12, 8_807, 9_000, 978), overflow = 0,
        materials = listOf(XpResultMaterial(m1.id, 1_007, 0, crit = false, value = 1_007)), crits = 0, levelBoxes = emptyList(),
    )

    // 다섯 켤레 — 한 줄에 셋 · 다음 줄 둘은 가운데, 대성공 둘은 금빛 칸(2026-12-02)
    private val manyResult = XpResult(
        targetId = target.id, levelBefore = 12, levelAfter = 14, levels = 2, gain = 13_635,
        after = ForgeBar(14, 2_800, 10_700, 261), overflow = 0,
        materials = listOf(
            XpResultMaterial(m1.id, 1_007, 0, crit = true, value = 2_014), XpResultMaterial(m2.id, 4_400, 0, false, 4_400),
            XpResultMaterial(m3.id, 1_007, 0, false, 1_007), XpResultMaterial(m4.id, 3_100, 0, crit = true, value = 6_200),
            XpResultMaterial(m5.id, 1_007, 0, false, 1_007),
        ),
        crits = 2, levelBoxes = emptyList(),
    )

    @Composable
    private fun Done(result: XpResult) {
        ShoeUpgradeContent(
            ShoeUpgradeState(targetId = target.id, shoe = target, xp = catalog, phase = UpgradePhase.XpDone(result, before, stats)),
            UpgradeActions(),
        )
    }

    @Test fun level_normal() = compose.shot("FORGE_DONE_${lang}_level", false, sizes[0]) { Done(levelResult) }
    @Test fun level_large() = compose.shot("FORGE_DONE_${lang}_level", false, sizes[1]) { Done(levelResult) }
    @Test fun level_huge() = compose.shot("FORGE_DONE_${lang}_level", false, sizes[2]) { Done(levelResult) }
    @Test fun level_dark() = compose.shot("FORGE_DONE_${lang}_level", true, sizes[0]) { Done(levelResult) }
    @Test fun many_normal() = compose.shot("FORGE_DONE_${lang}_many", false, tall) { Done(manyResult) }
    @Test fun many_dark() = compose.shot("FORGE_DONE_${lang}_many", true, tall) { Done(manyResult) }
    @Test fun xp_normal() = compose.shot("FORGE_DONE_${lang}_xp", false, sizes[0]) { Done(xpResult) }
    @Test fun xp_large() = compose.shot("FORGE_DONE_${lang}_xp", false, sizes[1]) { Done(xpResult) }
    @Test fun xp_huge() = compose.shot("FORGE_DONE_${lang}_xp", false, sizes[2]) { Done(xpResult) }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class ForgeResultShotsKoTest : ForgeResultShotsBase("ko")

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "en-rUS-w393dp-h852dp-xxhdpi")
class ForgeResultShotsEnTest : ForgeResultShotsBase("en")
