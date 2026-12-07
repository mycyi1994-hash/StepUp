package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.lite.Edition
import com.stepup.android.ui.screens.setup.EditionChooserContent
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * 첫 설정 판 고르기(2026-12-02 시안 7-3) — PRO 고름 · LITE 잠김. `-Pshots=1` 로만 돈다. 결과는 build/shots/EDITION_*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class EditionChooserShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    @androidx.compose.runtime.Composable
    private fun chooser(notice: String? = null) =
        EditionChooserContent(
            selected = Edition.PRO, liteOpen = false, changeLaterShown = true,
            onPick = {}, onStart = {}, notice = notice,
        )

    @Test fun dark() = compose.shot("EDITION_chooser", dark = true, ShotSizes[0]) { chooser() }

    @Test fun light() = compose.shot("EDITION_chooser", dark = false, ShotSizes[0]) { chooser() }

    @Test fun darkLarge() = compose.shot("EDITION_chooser", dark = true, ShotSizes[1]) { chooser() }

    @Test fun liteSoon() = compose.shot("EDITION_lite_soon", dark = true, ShotSizes[0]) { chooser("LITE는 곧 열려요") }
}
