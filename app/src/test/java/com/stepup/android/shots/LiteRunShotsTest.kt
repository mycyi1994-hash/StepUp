package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.lite.run.LiteFlashCardContent
import com.stepup.android.ui.lite.run.LiteFlashCreateContent
import com.stepup.android.ui.lite.run.LiteFlashItem
import com.stepup.android.ui.lite.run.LiteFlashListContent
import com.stepup.android.ui.lite.run.LiteFlashListUi
import com.stepup.android.ui.lite.run.LiteFlashLobbyContent
import com.stepup.android.ui.lite.run.LiteLiveUi
import com.stepup.android.ui.lite.run.LiteLobbyMember
import com.stepup.android.ui.lite.run.LiteLobbyUi
import com.stepup.android.ui.lite.run.LitePoints
import com.stepup.android.ui.lite.run.LiteResultUi
import com.stepup.android.ui.lite.run.LiteRunLiveContent
import com.stepup.android.ui.lite.run.LiteRunResultContent
import com.stepup.android.ui.lite.run.LiteRunner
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
 * 라이트 러닝(2026-12-01 라이트 시안 03 ~ 12) — 3 · 2 · 1 · 달리는 중 · 일시정지 · 끝 · 번개 목록 · 열기 · 대기실 · 번개 달리는 중 · 번개 끝.
 * 지도는 타일 없이 옅은 바탕 + 경로 선으로 그린다(검사는 오프라인). `-Pshots=1` 로만 돈다 — build/shots/lite*.png
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class LiteRunShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    private fun render(dark: Boolean, content: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(StepUpUi.colors.background).testTag("shot-root")) { content() }
                }
            }
        }
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(4) {
            Thread.sleep(400)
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

    /** 타일 없는 지도 — 옅은 바탕 위 파란 경로 */
    private val fakeMap: @Composable BoxScope.() -> Unit = {
        val blue = StepUpUi.colors.primary
        Box(Modifier.fillMaxSize().background(if (StepUpUi.colors.dark) Color(0xFF1A2233) else Color(0xFFE9ECE4)))
        androidx.compose.foundation.Canvas(Modifier.fillMaxSize()) {
            val path = Path().apply {
                moveTo(size.width * .17f, size.height * .8f)
                cubicTo(size.width * .3f, size.height * .65f, size.width * .36f, size.height * .45f, size.width * .53f, size.height * .42f)
                cubicTo(size.width * .7f, size.height * .38f, size.width * .78f, size.height * .27f, size.width * .83f, size.height * .19f)
            }
            drawPath(path, blue, style = Stroke(6.dp.toPx(), cap = StrokeCap.Round))
            drawCircle(Color.White, 9.dp.toPx(), Offset(size.width * .83f, size.height * .19f))
            drawCircle(blue, 6.dp.toPx(), Offset(size.width * .83f, size.height * .19f))
        }
    }

    private val solo = LiteLiveUi(paused = false, elapsedSec = 18 * 60 + 42, km = 3.04, steps = 3_412)

    private val runners = listOf(
        LiteRunner("me", "나", true, 3.04, 5.0),
        LiteRunner("minji", "민지", false, 3.70, 5.0),
        LiteRunner("junho", "준호", false, 2.70, 3.0),
        LiteRunner("seoyeon", "서연", false, 2.66, 7.0),
    )

    private fun live(ui: LiteLiveUi) = @Composable {
        LiteRunLiveContent(ui, fakeMap, onPause = {}, onResume = {}, onEnd = {}, onRetrySave = {})
    }

    @Test fun l03_countdown() = shot("lite03_321") {
        // 프로와 같은 출발 연출(2026-12-02) — 숫자 3 에서 스댕이가 뛰는 중
        com.stepup.android.ui.screens.walk.FreeRunStartStage(clock = { 210 }, revealSince = { null }, reduced = false)
    }
    @Test fun l04_running() = shot("lite04_달리는중", content = live(solo))
    @Test fun l04_runningDark() = shot("lite04_달리는중", dark = true, content = live(solo))
    @Test fun l05_paused() = shot("lite05_일시정지", content = live(solo.copy(paused = true)))
    @Test fun l04_notice() = shot("lite04b_위치꺼짐", content = live(solo.copy(notice = "휴대폰 위치가 꺼져 있어요", noticeWarn = true)))

    private fun result(ui: LiteResultUi) = @Composable { LiteRunResultContent(ui, fakeMap.takeIf { !ui.flash }, onShare = {}, onDone = {}) }

    private val soloResult = LiteResultUi(
        flash = false, title = "오늘도 잘 달렸어요", points = LitePoints.Earned(52), km = 5.20, elapsedSec = 32 * 60 + 14, steps = 6_120,
    )

    @Test fun l06_result() = shot("lite06_러닝끝", content = result(soloResult))
    @Test fun l06_resultChecking() = shot("lite06b_러닝끝_확인중", content = result(soloResult.copy(points = LitePoints.Checking)))
    @Test fun l06_resultLevelUp() = shot("lite06c_러닝끝_레벨업", content = result(soloResult.copy(levelUp = 2)))
    @Test fun l06_resultVoid() = shot(
        "lite06d_러닝끝_무효",
        content = result(soloResult.copy(points = LitePoints.None, note = "가짜 위치가 잡힌 러닝이에요")),
    )
    @Test fun l06_resultDark() = shot("lite06_러닝끝", dark = true, content = result(soloResult))

    private val now = 1_790_000_000_000L
    private val rooms = listOf(
        LiteFlashItem(1, "저녁 번개", 3, now + 160_000, joined = false, mine = false),
        LiteFlashItem(2, "퇴근길 한 바퀴", 5, now + 492_000, joined = false, mine = false),
        LiteFlashItem(3, "밤 산책 러닝", 2, now + 845_000, joined = false, mine = false),
    )

    @Test fun l08_list() = shot("lite08_번개열린방") {
        LiteFlashListContent(LiteFlashListUi.Ready(rooms), onBack = {}, onPick = {}, onOpen = {}, onRetry = {}, nowMs = now)
    }
    @Test fun l08_empty() = shot("lite08b_번개없음") {
        LiteFlashListContent(LiteFlashListUi.Ready(emptyList()), onBack = {}, onPick = {}, onOpen = {}, onRetry = {}, nowMs = now)
    }
    @Test fun l09_create() = shot("lite09_번개열기") {
        LiteFlashListContent(LiteFlashListUi.Ready(rooms), onBack = {}, onPick = {}, onOpen = {}, onRetry = {}, nowMs = now)
        LiteFlashCreateContent(lead = 10, onLead = {}, busy = false, problem = null, onOpen = {}, onDismiss = {})
    }

    private val lobby = LiteLobbyUi(
        title = "저녁 번개", leftMs = 160_000,
        members = listOf(
            LiteLobbyMember("minji", "민지", false, 5, true),
            LiteLobbyMember("junho", "준호", false, 3, true),
            LiteLobbyMember("seoyeon", "서연", false, 7, false),
            LiteLobbyMember("me", "나", true, 5, false),
        ),
        myGoal = 5, myReady = false,
    )

    @Test fun l10_lobby() = shot("lite10_번개대기실") {
        LiteFlashLobbyContent(lobby, onBack = {}, onGoal = {}, onReady = {}, onCancelReady = {}, onReconnect = {})
    }
    @Test fun l10_lobbyReady() = shot("lite10b_번개대기실_준비") {
        LiteFlashLobbyContent(
            lobby.copy(myReady = true, members = lobby.members.map { if (it.me) it.copy(ready = true) else it }),
            onBack = {}, onGoal = {}, onReady = {}, onCancelReady = {}, onReconnect = {},
        )
    }

    @Test fun l11_flashRunning() = shot(
        "lite11_번개달리는중",
        content = live(solo.copy(flash = true, flashCount = 4, goalKm = 5.0, runners = runners)),
    )

    @Test fun l12_flashResult() = shot("lite12_번개끝") {
        LiteRunResultContent(
            LiteResultUi(
                flash = true, title = "5km 도착", points = LitePoints.Earned(50), km = 5.0, elapsedSec = 30 * 60 + 41, steps = 5_602,
                faces = listOf("me" to true, "minji" to false, "junho" to false, "seoyeon" to false), together = 4,
            ),
            map = null, onShare = {}, onDone = {},
        )
    }

    @Test fun l02_card() = shot("lite02_번개카드") {
        Column(Modifier.padding(16.dp)) {
            LiteFlashCardContent(gathered = 3, onOpen = {})
        }
    }
}
