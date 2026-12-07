package com.stepup.android.shots

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteRun
import com.stepup.android.domain.lite.LiteShoe
import com.stepup.android.domain.TrackPoint
import com.stepup.android.ui.lite.LiteHomeContent
import com.stepup.android.ui.lite.LiteMeContent
import com.stepup.android.ui.lite.LiteNoAdsScreen
import com.stepup.android.ui.lite.LitePointsContent
import com.stepup.android.ui.lite.LiteRecordDetailContent
import com.stepup.android.ui.lite.LiteRecordsContent
import com.stepup.android.ui.lite.LiteRunLoad
import com.stepup.android.ui.lite.LiteRunsState
import com.stepup.android.ui.lite.LiteSettingsContent
import com.stepup.android.ui.lite.LiteShoeContent
import com.stepup.android.ui.lite.LiteShopScreen
import com.stepup.android.ui.lite.LiteStartContent
import com.stepup.android.ui.lite.LiteSwitchCard
import com.stepup.android.ui.lite.LiteTab
import com.stepup.android.ui.lite.LiteTabBar
import com.stepup.android.ui.lite.run.LiteFlashCard
import com.stepup.android.ui.screens.login.LoginPhase
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.LocalDate
import java.time.ZoneId

/**
 * LITE 셸(2026-12-01 라이트 시안 01 · 02 · 13 ~ 22) — 상태 없는 화면을 찍어 시안과 맞대어 본다. `-Pshots=1` 로만 돈다.
 * 결과는 build/shots/LITE_*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class LiteShellShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun setUp() = Shots.require()

    private val size = ShotSizes.first()
    private val zone = ZoneId.of("Asia/Seoul")
    private val today = LocalDate.of(2026, 11, 30)

    private val shoe = LiteShoe("s1", "BASIC", level = 2, maxLevel = 20, stepsInLevel = 3_600, stepsPerLevel = 20_000, cap = 65)
    private val me = LiteMe(joined = true, points = 1_240, totalMeters = 42_300.0, runs = 18, todayPoints = 12, todayCap = 65, shoe = shoe)

    private fun at(day: Int, h: Int, m: Int) = today.withDayOfMonth(day).atTime(h, m).atZone(zone).toInstant().toEpochMilli()

    private val runs = listOf(
        LiteRun("r1", at(29, 7, 12), at(29, 7, 44), 1_934, 5_840, 5_200.0, 120, false, "OK"),
        LiteRun("r2", at(29, 19, 30), at(29, 20, 1), 1_841, 5_400, 5_000.0, 100, true, "OK"),
        LiteRun("r3", at(27, 7, 5), at(27, 7, 25), 1_180, 3_900, 3_100.0, 60, false, "OK"),
        LiteRun("r4", at(25, 21, 15), at(25, 21, 56), 2_462, 8_100, 6_810.0, 65, false, "OK"),
    ) + listOf(2, 4, 7, 9, 12, 14, 16, 19, 21, 23).map { d -> LiteRun("m$d", at(d, 7, 0), at(d, 7, 30), 1_800, 4_000, 2_000.0, 40, false, "OK") }

    /** 위도로 곧게 5.2km — 구간 막대가 보이게 1m 에 약 0.37초 */
    private val route = (0..47).map { i -> TrackPoint(37.52 + i * 0.001, 126.93 + i * 0.0004, at(29, 7, 12) + (i * 111.2 * 372).toLong()) }

    private fun shot(name: String, dark: Boolean = false, content: @Composable () -> Unit) =
        compose.shot("LITE_$name", dark, size, content)

    @Composable
    private fun Tabbed(tab: LiteTab, content: @Composable () -> Unit) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f)) { content() }
            LiteTabBar(tab, onSelect = {})
        }
    }

    @Test fun start() = shot("01_start") {
        LiteStartContent(LoginPhase.Idle, null, null, onSignIn = {}, onPro = {})
    }

    @Test fun home() = shot("02_home") {
        Tabbed(LiteTab.RUN) { LiteHomeContent(points = 1_240, steps = 4_120, goal = 6_000, onStart = {}, flashCard = { LiteFlashCard {} }) }
    }

    @Test fun homeDark() = shot("02_home", dark = true) {
        Tabbed(LiteTab.RUN) { LiteHomeContent(points = 1_240, steps = 4_120, goal = 6_000, onStart = {}, flashCard = { LiteFlashCard {} }) }
    }

    @Test fun me() = shot("13_me") {
        Tabbed(LiteTab.ME) { LiteMeContent(name = "CHRIS KRCYI", me = me) }
    }

    @Test fun records() = shot("14_records") {
        Tabbed(LiteTab.ME) { LiteRecordsContent(LiteRunsState.Ready(runs, more = false), today = today, zone = zone) }
    }

    @Test fun detail() = shot("15_detail") {
        LiteRecordDetailContent(LiteRunLoad.Ready(runs.first().copy(route = route)), zone = zone, map = false)
    }

    @Test fun points() = shot("16_points") {
        Tabbed(LiteTab.ME) { LitePointsContent(points = 1_240) }
    }

    @Test fun shoe() = shot("17_shoe") { LiteShoeContent(me) }

    @Test fun shop() = shot("18_shop") { LiteShopScreen(onBack = {}) }

    @Test fun settings() = shot("20_settings") {
        LiteSettingsContent(name = "CHRIS KRCYI", google = true, goal = 6_000, language = "한국어", theme = "기기 설정")
    }

    @Test fun switchPro() = shot("21_switch") {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            LiteSwitchCard(Edition.PRO, running = false, onConfirm = {}, onDismiss = {})
        }
    }

    @Test fun noAds() = shot("22_noads") { LiteNoAdsScreen(onBack = {}) }

    /** PRO 내 정보 맨 아래 "LITE 계정으로 바꾸기" 줄 · 그 확인 창 */
    @Test fun proToLite() = shot("PRO_profile_to_lite") {
        androidx.compose.foundation.lazy.LazyColumn {
            item {
                com.stepup.android.ui.screens.profile.ProfileHome(
                    state = com.stepup.android.ui.screens.profile.ProfileViewModel.UiState(nickname = "CHRIS KRCYI", loaded = true),
                    records = com.stepup.android.ui.screens.profile.RunRecordState.Ready(42_300.0, 18), onRetryRecords = {},
                    onEditProfile = {}, onOpenRecords = {}, onOpenWallet = {}, recent = emptyList(), onSwitchLite = {},
                )
            }
        }
    }

    @Test fun switchLite() = shot("21_switch_to_lite") {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            LiteSwitchCard(Edition.LITE, running = true, onConfirm = {}, onDismiss = {})
        }
    }
}
