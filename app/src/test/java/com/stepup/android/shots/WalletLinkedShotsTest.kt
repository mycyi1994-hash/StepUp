package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.WalletApp
import com.stepup.android.ui.components.RunSheetPanel
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.rewards.WalletLinkedDone
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** 지갑 주소 연결 완료 화면 — 선물을 받은 첫 연결 · 선물 없는 연결 */
@RunWith(org.robolectric.RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class WalletLinkedShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()

    @Composable
    private fun Sheet(app: WalletApp, address: String, received: Int) {
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize().background(StepUpUi.colors.sheetScrim))
            RunSheetPanel(onClose = {}, modifier = Modifier.align(Alignment.BottomCenter)) {
                WalletLinkedDone(app, address, received, onDraw = if (received > 0) ({}) else null, onDone = {})
            }
        }
    }

    @Test fun gift_light() = compose.shot("WALLET_linked_gift", false, size) { Sheet(WalletApp.METAMASK, "0x1234…abcd", 10) }
    @Test fun gift_dark() = compose.shot("WALLET_linked_gift", true, size) { Sheet(WalletApp.METAMASK, "0x1234…abcd", 10) }
    @Test fun plain_light() = compose.shot("WALLET_linked", false, size) { Sheet(WalletApp.OKX, "0x9f3c…07e2", 0) }
    @Test fun plain_dark() = compose.shot("WALLET_linked", true, size) { Sheet(WalletApp.OKX, "0x9f3c…07e2", 0) }
}
