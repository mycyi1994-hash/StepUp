package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.domain.BagItem
import com.stepup.android.domain.Faction
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.walk.FreeDistance
import com.stepup.android.ui.screens.walk.FreeLiveMode
import com.stepup.android.ui.screens.walk.FreeRunLive
import com.stepup.android.ui.screens.walk.FreeRunNumbers
import com.stepup.android.ui.screens.walk.FreeRunShoeCheckContent
import com.stepup.android.ui.screens.walk.FreeRunStartStage
import com.stepup.android.ui.screens.walk.RunCountdown
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.TimeZone

/**
 * 혼자 러닝 출발(2026-12-01 solo-02 ~ 06) — 출발 전 신발 확인 시트(아이템 0 · 1 · 2개 고름) · 출발 확인 창(아이템 0 · 1 · 2 · 3) ·
 * 3·2·1 연출 한가운데. 시트 · 창은 따로 뜨는 창이라 모든 창을 한 장에 겹쳐 그린다. `-Pshots=1` 로만 돈다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class SoloStartShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    private val shoe = Sneaker(
        id = 9_401, faction = Faction.FIRE, rarity = Rarity.COMMON, variant = 0, level = 1, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 75, equipped = true, acquiredAt = 1_790_000_000_000L,
        server = com.stepup.android.domain.ServerStats(
            origin = "FREE", efficiencyBps = 500, comfortBps = 300, durabilityPts = 75.0, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 225, durabilityMax = 300, durabilityBase = 300, repairCostPerUnit = 0.12,
        ),
        modelId = 1112, factionId = "NONE",
    )
    private val other = shoe.copy(id = 9_402, equipped = false, modelId = 1201)

    private fun bag(drink: Int = 0) = listOf(
        BagItem(ItemKind.RUN_BOOSTER, 1.5, 2),
        BagItem(ItemKind.REWARD_DOUBLE, 2.0, 1),
        BagItem(ItemKind.ENERGY_DRINK, 0.5, drink),
    )

    private val idle = FreeRunNumbers(time = "00:00", paceSec = null, distance = FreeDistance.Km(0.0), speedKmh = null, durability = 75)

    // ── 그리기 · 찍기(AfterRunShotsTest 와 같은 방식) ──

    private fun render(dark: Boolean, content: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(t.screen).testTag("shot-root")) { content() }
                }
            }
        }
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(4) {
            Thread.sleep(500)
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            compose.mainClock.advanceTimeBy(500)
            compose.waitForIdle()
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun save(name: String, dark: Boolean) {
        val activity = (compose as AndroidComposeTestRule<*, *>).activity
        val base = activity.window.decorView
        val w = base.width.coerceAtLeast(1)
        val h = base.height.coerceAtLeast(1)
        val img = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(img)
        val wmg = Class.forName("android.view.WindowManagerGlobal")
        val inst = wmg.getMethod("getInstance").invoke(null)
        val views = (wmg.getDeclaredField("mViews").apply { isAccessible = true }.get(inst) as List<View>).toList()
        val params = (wmg.getDeclaredField("mParams").apply { isAccessible = true }.get(inst) as List<WindowManager.LayoutParams>).toList()
        val roots = views.indices.map { views[it] to params.getOrNull(it) }.filter { (v, _) -> v.isAttachedToWindow && v.width > 0 }
        val ordered = listOf(base to null) + roots.filter { it.first !== base }
        for ((v, p) in ordered) {
            if (p != null && (p.flags and WindowManager.LayoutParams.FLAG_DIM_BEHIND) != 0) {
                canvas.drawColor(android.graphics.Color.argb((p.dimAmount * 255).toInt(), 0, 0, 0))
            }
            val x = if (v.width < w) (w - v.width) / 2f else 0f
            val y = when {
                v.height >= h -> 0f
                p != null && (p.gravity and android.view.Gravity.VERTICAL_GRAVITY_MASK) == android.view.Gravity.BOTTOM -> (h - v.height).toFloat()
                else -> (h - v.height) / 2f
            }
            canvas.save()
            canvas.translate(x, y)
            v.draw(canvas)
            canvas.restore()
        }
        val f = File(Shots.dir, "${name}_${if (dark) "dark" else "light"}.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath} windows=${ordered.size}")
    }

    private fun shot(name: String, dark: Boolean = false, content: @Composable () -> Unit) {
        render(dark, content)
        save(name, dark)
    }

    @Composable
    private fun Sheet(picked: Set<ItemKind>, items: List<BagItem> = bag(), confirm: Boolean = false) {
        FreeRunLive(
            mode = FreeLiveMode.Idle, numbers = idle, map = { Box(Modifier.fillMaxSize().background(Color(0xFFE6EAF0))) },
            onPrimary = {}, onSecondary = {}, gpsOk = true, shoe = shoe,
        )
        RunSheet(onDismiss = {}, closeTag = "run-shoe-check-close") {
            FreeRunShoeCheckContent(
                shoe = shoe, onStart = {}, onCancel = {}, shoes = listOf(shoe, other),
                runItems = items, pickedItems = picked, onPickItem = {}, onRepair = {}, confirmOpen = confirm,
            )
        }
    }

    @Test fun s01_sheet() = shot("solo01_출발전확인_아이템없음") { Sheet(emptySet()) }
    @Test fun s01_sheetDark() = shot("solo01_출발전확인_아이템없음", dark = true) { Sheet(emptySet()) }
    @Test fun s02_sheetOne() = shot("solo02_출발전확인_아이템1") { Sheet(setOf(ItemKind.RUN_BOOSTER)) }
    @Test fun s03_sheetTwo() = shot("solo03_출발전확인_아이템2") {
        Sheet(setOf(ItemKind.RUN_BOOSTER, ItemKind.ENERGY_DRINK), bag(drink = 1))
    }
    @Test fun s03_sheetTwoDark() = shot("solo03_출발전확인_아이템2", dark = true) {
        Sheet(setOf(ItemKind.RUN_BOOSTER, ItemKind.ENERGY_DRINK), bag(drink = 1))
    }

    @Test fun s04_confirmNone() = shot("solo04_출발확인_없음") { Sheet(emptySet(), confirm = true) }
    @Test fun s05_confirmOne() = shot("solo05_출발확인_1") { Sheet(setOf(ItemKind.RUN_BOOSTER), confirm = true) }
    @Test fun s06_confirmTwo() = shot("solo06_출발확인_2") {
        Sheet(setOf(ItemKind.RUN_BOOSTER, ItemKind.ENERGY_DRINK), bag(drink = 1), confirm = true)
    }
    @Test fun s06_confirmTwoDark() = shot("solo06_출발확인_2", dark = true) {
        Sheet(setOf(ItemKind.RUN_BOOSTER, ItemKind.ENERGY_DRINK), bag(drink = 1), confirm = true)
    }
    // 셋은 규칙상(적립 배수 하나) 실제로는 둘까지지만 창은 셋도 그린다 — 시안 solo-06
    @Test fun s07_confirmThree() = shot("solo07_출발확인_3") {
        Sheet(setOf(ItemKind.RUN_BOOSTER, ItemKind.REWARD_DOUBLE, ItemKind.ENERGY_DRINK), bag(drink = 1), confirm = true)
    }

    @Test fun s08_countdownFree() = shot("solo08_자유러닝_321_한가운데") {
        FreeRunStartStage(clock = { 1_400 }, revealSince = { null }, reduced = false)
    }
    @Test fun s09_countdownChallenge() = shot("solo09_챌린지_321") {
        RunCountdown(courseName = null, locationAllowed = false, onDone = {}, title = "10분 챌린지")
    }
}
