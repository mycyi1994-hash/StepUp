package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.ui.lite.DistanceCard
import com.stepup.android.ui.screens.profile.RecordCard
import com.stepup.android.ui.screens.profile.RunRecordState
import com.stepup.android.ui.screens.walk.FreeRunStartStage
import com.stepup.android.ui.screens.walk.START_PUP_IDLE
import com.stepup.android.ui.screens.walk.START_PUP_TOUCH
import com.airbnb.lottie.LottieCompositionFactory
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 2026-12-02 — 스댕이 출발 연출(안 C — 3 · 2 · 1 · 0 풍선 → StepUP! → 펼침)의 장면과 내 정보 거리 카드(프로 · 라이트)의 긴 숫자 · 큰 글씨.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/스댕이출발_* · 거리카드_*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class PupCountKmShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() {
        Shots.require()
        // 앱은 신발 점검 동안 미리 읽는다(prewarmRunStartWordmark) — 캡처도 미리 읽어 첫 장면부터 스댕이가 보이게
        val context = compose.activity
        listOf(START_PUP_IDLE, START_PUP_TOUCH).forEach { LottieCompositionFactory.fromAssetSync(context, it) }
    }

    private val phone = ShotSize(393, 852, 1f, "393")

    private fun stage(name: String, clock: Long, reveal: Long? = null, reduced: Boolean = false, dark: Boolean = false) =
        compose.shot("스댕이출발_$name", dark, phone) {
            Box(Modifier.fillMaxSize()) {
                // 펼침이 드러내는 아래 화면 — 옅은 지도 바탕
                Box(Modifier.fillMaxSize().background(Color(0xFFE9ECE4)))
                FreeRunStartStage(clock = { clock }, revealSince = { reveal }, reduced = reduced)
            }
        }

    // 안 C(2026-12-02) — 밤 트랙 출발선 · 숫자 풍선 · StepUP! 꽃가루 · 지도가 덮으며 달려 나감
    @Test fun c01() = stage("01_숫자3", 700)
    @Test fun c02() = stage("02_숫자2_콩", 1_160)
    @Test fun c03() = stage("03_숫자1", 2_700)
    @Test fun c04() = stage("04_숫자0_웅크림", 3_170)
    @Test fun c05() = stage("05_StepUP_폴짝", 3_420)
    @Test fun c06() = stage("06_StepUP_내려앉음", 3_700)
    @Test fun c07() = stage("07_펼침_달려나감", 3_760 + 200, reveal = 200)
    @Test fun c07b() = stage("07b_펼침_덮는중", 3_760 + 400, reveal = 400)
    @Test fun c08() = stage("08_모션감소_숫자", 1_500, reduced = true)
    @Test fun c09() = stage("09_모션감소_StepUP", 3_600, reduced = true)
    @Test fun c10() = stage("10_어두운테마_숫자3", 700, dark = true)
}

/** 내 정보 거리 카드 — 0.0 · 42.3 · 1,234.5 km 세 장을 한 그림에(긴 창). 결과는 build/shots/거리카드_*.png */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h1500dp-xxhdpi")
class KmCardShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val values = listOf(0.0, 42_300.0, 1_234_500.0)

    private fun cards(name: String, width: Int, font: Float, card: @Composable (Double) -> Unit) =
        compose.shot("거리카드_$name", false, ShotSize(width, 1500, font, "${width}dp_글씨${(font * 100).toInt()}")) {
            Column(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                values.forEach { card(it) }
            }
        }

    private fun pro(width: Int, font: Float) = cards("프로", width, font) { m ->
        RecordCard(RunRecordState.Ready(m, if (m > 0) 18 else 0), weekMeters = if (m > 0) 8_240.0 else 0.0, onRetry = {})
    }

    private fun lite(width: Int, font: Float) = cards("라이트", width, font) { m ->
        DistanceCard(LiteMe(joined = true, points = 1_240, totalMeters = m, runs = 18, todayPoints = 12, todayCap = 65, shoe = null))
    }

    @Test fun p360() = pro(360, 1f)
    @Test fun p360f13() = pro(360, 1.3f)
    @Test fun p360f2() = pro(360, 2f)
    @Test fun p393() = pro(393, 1f)
    @Test fun p393f2() = pro(393, 2f)
    @Test fun l360() = lite(360, 1f)
    @Test fun l360f13() = lite(360, 1.3f)
    @Test fun l360f2() = lite(360, 2f)
    @Test fun l393() = lite(393, 1f)
    @Test fun l393f2() = lite(393, 2f)
}
