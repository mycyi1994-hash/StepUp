package com.stepup.android

import androidx.activity.ComponentActivity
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
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.screens.setup.S2SetupFlow
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** S2 첫 설정(모드 하나 — 키 · 몸무게 · 목표는 묻지 않는다). 저장한 값은 이 기기에만 있고, 검사가 끝나면 지운다. */
@RunWith(AndroidJUnit4::class)
class S2SetupTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @After fun reset() = runBlocking {
        ServiceLocator.userPrefs.setBodyProfile(BodyProfile())
        ServiceLocator.userPrefs.setRunMode(RunMode.LITE)
    }

    @Test fun setupAsksOnlyModeAndKeepsBody() {
        val body = BodyProfile(heightCm = 170, weightKg = 65.0, goalWeightKg = 60.0, goalWeeks = 12)
        runBlocking {
            ServiceLocator.userPrefs.setBodyProfile(body)
            ServiceLocator.userPrefs.setRunMode(RunMode.LITE)
            ServiceLocator.userPrefs.setReducedMotion(true)
        }
        var done = false
        compose.setContent { StepUpTheme(ThemeMode.DARK) { ExperienceProvider { S2SetupFlow(onDone = { done = true }) } } }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("mode-runner").fetchSemanticsNodes().isNotEmpty() }
        // 몸 정보 단계 · 단계 번호 · 뒤로는 없다
        compose.onNodeWithTag("setup-height").assertDoesNotExist()
        compose.onNodeWithTag("setup-goal").assertDoesNotExist()
        compose.onNodeWithTag("setup-progress").assertDoesNotExist()
        compose.onNodeWithTag("setup-back").assertDoesNotExist()
        compose.onNodeWithTag("mode-lite").assertIsSelected()
        compose.onNodeWithTag("mode-runner").performScrollTo().performClick().assertIsSelected()
        capture("setup-1-mode.png")
        compose.onNodeWithTag("setup-primary").performClick()
        compose.waitUntil(5_000) { done }

        // 예전에 저장한 몸 정보는 그대로
        assertEquals(body, runBlocking { ServiceLocator.userPrefs.bodyProfile.first() })
        assertEquals(RunMode.RUNNER, runBlocking { ServiceLocator.userPrefs.runMode.first() })
        assertTrue(runBlocking { ServiceLocator.userPrefs.s2SetupSeen.first() })
    }

    @Test fun skippingSavesNothingButSeen() {
        runBlocking {
            ServiceLocator.userPrefs.setBodyProfile(BodyProfile())
            ServiceLocator.userPrefs.setRunMode(RunMode.LITE)
        }
        var done = false
        compose.setContent { StepUpTheme(ThemeMode.DARK) { ExperienceProvider { S2SetupFlow(onDone = { done = true }) } } }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("mode-runner").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("mode-runner").performScrollTo().performClick()
        compose.onNodeWithTag("setup-secondary").performClick()
        compose.waitUntil(5_000) { done }
        assertEquals(BodyProfile(), runBlocking { ServiceLocator.userPrefs.bodyProfile.first() })
        assertEquals(RunMode.LITE, runBlocking { ServiceLocator.userPrefs.runMode.first() })
        assertTrue(runBlocking { ServiceLocator.userPrefs.s2SetupSeen.first() })
    }

    private fun capture(name: String) {
        compose.waitForIdle()
        val directory = File(compose.activity.getExternalFilesDir(null), "form-checks").apply { mkdirs() }
        captureDisplay(File(directory, name))
    }
}
