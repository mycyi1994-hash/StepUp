package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ApplicationProvider
import com.stepup.android.ui.screens.pup.anim.LocalPupDress
import com.stepup.android.ui.screens.pup.anim.PupFxLottie
import com.stepup.android.ui.screens.pup.anim.PupLottie
import com.stepup.android.ui.screens.pup.anim.PupLottieLoader
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * 스댕이 로티(0140 확장판 — anim/PupLottie): 1 · 2단계 기본 · 2단계 모자 · 3단계(받기 전 → 2단계 대체) · 모션 줄이기 정지 그림 · 효과 로티.
 * 그림이 한 곳(anim/img)에서 채워지는지도 본다. `-Pshots=1` 로만 — build/shots/pup_lottie.png
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class PupLottieShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() = Shots.require()

    @Test fun lottie() {
        val ctx = ApplicationProvider.getApplicationContext<android.content.Context>()
        listOf("lottie/lv1/idle_loop.json", "lottie/lv2/eat.json").forEach { f ->
            val comp = PupLottieLoader.load(ctx, f, 2)
            assertNotNull(f, comp)
            assertTrue(f, comp!!.images.values.all { it.bitmap != null })
        }
        val dressed = PupLottieLoader.load(ctx, "lottie/lv2/idle_loop.json", 2, listOf("hat"))!!
        assertTrue(dressed.images.keys.any { it == "dress_hat" } && dressed.images.getValue("dress_hat").bitmap != null)
        assertNotNull(PupLottieLoader.loadFx(ctx, "fx_kibble_pour"))

        val markers = mutableListOf<String>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                Column(Modifier.requiredSize(393.dp, 852.dp).background(Color(0xFFF2F2F7))) {
                    Row {
                        PupLottie(1, "idle_loop", Modifier.size(130.dp), loop = true)
                        PupLottie(2, "idle_loop", Modifier.size(130.dp), loop = true)
                        CompositionLocalProvider(LocalPupDress provides listOf("hat")) {
                            PupLottie(2, "idle_loop", Modifier.size(130.dp), loop = true)
                        }
                    }
                    Row {
                        PupLottie(3, "bark", Modifier.size(130.dp), loop = true)
                        PupLottie(2, "eat", Modifier.size(130.dp), reducedMotion = true)
                        CompositionLocalProvider(LocalPupDress provides listOf("crown", "scarf")) {
                            PupLottie(2, "idle_loop", Modifier.size(130.dp), loop = true)
                        }
                    }
                    Row {
                        PupLottie(1, "levelup", Modifier.size(130.dp), onMarker = { markers += it })
                        PupFxLottie("fx_kibble_pour", Modifier.size(130.dp), onMarker = { markers += it })
                        Box(Modifier.size(130.dp))
                    }
                }
            }
        }
        compose.waitForIdle()
        repeat(8) {
            Thread.sleep(200)
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            compose.mainClock.advanceTimeBy(500)
            compose.waitForIdle()
        }
        val activity = (compose as AndroidComposeTestRule<*, *>).activity
        val v = activity.window.decorView
        val img = Bitmap.createBitmap(v.width.coerceAtLeast(1), v.height.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        v.draw(Canvas(img))
        val f = File(Shots.dir, "pup_lottie.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath} markers=$markers")
        assertTrue(markers.toString(), "sfx:PupLevelUp.1:0" in markers && "sfx:PupKibble:0" in markers)
    }
}
