package com.stepup.android

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.BodyProfile
import com.stepup.android.domain.RunMode
import com.stepup.android.domain.lite.Edition
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.screens.setup.EditionChooser
import com.stepup.android.ui.screens.setup.S2SetupFlow
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * S2 첫 설정 = 판 고르기(2026-12-02 시안 7-3 — PRO · LITE, 키 · 몸무게 · 목표는 묻지 않는다).
 * LITE 는 이 판에서 잠겨 있어 고를 수 없다. 저장한 값은 이 기기에만 있고, 검사가 끝나면 되돌린다.
 */
@RunWith(AndroidJUnit4::class)
class S2SetupTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @After fun reset() = runBlocking {
        ServiceLocator.userPrefs.setBodyProfile(BodyProfile())
        ServiceLocator.userPrefs.setEdition(Edition.PRO)
    }

    @Test fun setupPicksProAndKeepsBodyAndOldMode() {
        val body = BodyProfile(heightCm = 170, weightKg = 65.0, goalWeightKg = 60.0, goalWeeks = 12)
        runBlocking {
            ServiceLocator.userPrefs.setBodyProfile(body)
            ServiceLocator.userPrefs.setRunMode(RunMode.RUNNER)
            ServiceLocator.userPrefs.setReducedMotion(true)
        }
        var done = false
        compose.setContent { StepUpTheme(ThemeMode.DARK) { ExperienceProvider { S2SetupFlow(onDone = { done = true }) } } }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("edition-pro").fetchSemanticsNodes().isNotEmpty() }
        // 몸 정보 · 예전 모드 단계 · 뒤로는 없다
        compose.onNodeWithTag("setup-height").assertDoesNotExist()
        compose.onNodeWithTag("setup-goal").assertDoesNotExist()
        compose.onNodeWithTag("mode-runner").assertDoesNotExist()
        compose.onNodeWithTag("setup-back").assertDoesNotExist()
        compose.onNodeWithTag("edition-pro").assertIsSelected()
        compose.onNodeWithTag("edition-lite").assertIsNotSelected()
        capture("setup-1-edition.png")
        compose.onNodeWithTag("setup-primary").performClick()
        compose.waitUntil(5_000) { done }

        // 예전에 저장한 몸 정보 · 모드는 그대로(지우지 않고 쓰지 않는다)
        assertEquals(body, runBlocking { ServiceLocator.userPrefs.bodyProfile.first() })
        assertEquals(RunMode.RUNNER, runBlocking { ServiceLocator.userPrefs.runMode.first() })
        assertEquals(Edition.PRO, runBlocking { ServiceLocator.userPrefs.edition.first() })
        assertTrue(runBlocking { ServiceLocator.userPrefs.s2SetupSeen.first() })
    }

    @Test fun liteIsLockedAndCannotBePicked() {
        assertFalse(EditionChooser.liteOpen)
        var done = false
        compose.setContent { StepUpTheme(ThemeMode.DARK) { ExperienceProvider { S2SetupFlow(onDone = { done = true }) } } }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("edition-lite").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("edition-lite-locked", useUnmergedTree = true).assertExists()
        compose.onNodeWithTag("edition-lite").performScrollTo().performClick()
        // 고르지 않고 "곧 열려요"만
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("edition-lite-soon").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("edition-lite").assertIsNotSelected()
        compose.onNodeWithTag("edition-pro").assertIsSelected()
        compose.onNodeWithTag("setup-primary").performClick()
        compose.waitUntil(5_000) { done }
        assertEquals(Edition.PRO, runBlocking { ServiceLocator.userPrefs.edition.first() })
        assertTrue(runBlocking { ServiceLocator.userPrefs.s2SetupSeen.first() })
    }

    private fun capture(name: String) {
        compose.waitForIdle()
        val directory = File(compose.activity.getExternalFilesDir(null), "form-checks").apply { mkdirs() }
        captureDisplay(File(directory, name))
    }
}
