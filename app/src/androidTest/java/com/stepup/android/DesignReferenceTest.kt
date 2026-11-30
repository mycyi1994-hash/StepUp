package com.stepup.android

import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.rule.GrantPermissionRule
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.TrackPoint
import com.stepup.android.ui.MainScaffold
import com.stepup.android.ui.Routes
import com.stepup.android.ui.Screen
import com.stepup.android.ui.BOTTOM_NAV_TAG
import com.stepup.android.ui.guide.GuideTour
import com.stepup.android.ui.screens.login.LoginContent
import androidx.compose.ui.test.*
import com.stepup.android.service.WalkSessionService
import com.stepup.android.service.WalkSessionState
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.theme.Night
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Locale

/**
 * Character-free native captures with the real shared header/navigation.
 * Ten approved destinations plus paused/no-GPS running, market and news.
 * Route coordinates and running numbers below are display fixtures only;
 * they never start GPS, write a run or confirm a reward. Not pixel-golden tests:
 * home scenery intentionally varies and map tiles depend on availability.
 */
@RunWith(AndroidJUnit4::class)
class DesignReferenceTest {
    @get:Rule(order = 0) val permissions: GrantPermissionRule = GrantPermissionRule.grant(
        android.Manifest.permission.ACTIVITY_RECOGNITION,
        android.Manifest.permission.ACCESS_FINE_LOCATION,
        android.Manifest.permission.ACCESS_COARSE_LOCATION,
        android.Manifest.permission.POST_NOTIFICATIONS,
    )
    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    private val findings = mutableListOf<JSONObject>()

    @Before fun prepare() {
        runBlocking { seed() }
    }

    private suspend fun seed() {
        ServiceLocator.userPrefs.setReducedMotion(true)
        ServiceLocator.userPrefs.setSounds(false)
        ServiceLocator.userPrefs.setHaptics(false)
        ServiceLocator.userPrefs.setLoginMethod("guest")
        ServiceLocator.userPrefs.setGuideSeen()
        GuideTour.stop()
        WalkSessionService.showStateForTest(WalkSessionState())
        ServiceLocator.userPrefs.ensureRunnerUid()
        ServiceLocator.sneakerRepository.ensureStarter()
        // 크루·글은 서버에만 있다. 서버 없이 도는 검사라 같은 모양의 자료를 채운다.
        TestData.seedCommunity()
        ServiceLocator.courseRepository.ensureSeeded()
        // 러닝 장면(계획이 자유)은 자유 러닝 화면으로 찍는다 — 앞 테스트가 남긴 코스 · 코스 만들기 · 챌린지를 비운다
        ServiceLocator.courseRepository.clearSelection()
        ServiceLocator.courseRepository.cancelRecording()
        com.stepup.android.ui.screens.events.ChallengeRunFocus.clear()
    }

    @After fun restore() {
        WalkSessionService.showStateForTest(WalkSessionState())
        GuideTour.stop()
    }

    private companion object {
        const val CAPTURE_DENSITY = 1.8f
    }

    private enum class Scene {
        HOME, SHOES, DRAW, RUN_ACTIVE, RUN_FINISH, COMMUNITY, PROFILE, CHALLENGE, LOGIN, FIRST_GUIDE,
        RUN_PAUSED, RUN_NO_GPS, MARKET, NEWS,
        POST_COMPOSE, CREW_CREATE, FLASH_DETAIL, EXPERIENCE, NOTIFICATIONS, PRIVACY, SUPPORT,
        CONNECTED, THEME, LANGUAGE,
        ANALYTICS, HISTORY_MAP, WALLET, ACHIEVEMENTS, INBOX,
        COURSES, EXPLORE_MAP, RANKING,
        // 디자이너 전달본(2026-09-27) — 시작 메뉴 · 러닝 챌린지 · 목표 러닝 · 지난 도전
        RUN_MENU, RUN_GOALS, RUN_GOAL_TIME, RUN_GOAL_KM, RUN_GOAL_HISTORY,
        // 다이어트 모드 — 입력 · 러닝 방법 · 걷기 구간(멈춤) · 루틴 완료
        RUN_DIET_INPUT, RUN_DIET_PLAN, RUN_DIET_ACTIVE, RUN_DIET_DONE,
        // 위치 신호 약함 — 자유 러닝은 L04 시트 대신 지도 위 노란 띠(run-gps-weak)
        RUN_GPS_LOST,
    }

    private enum class Group { PRIMARY, SECONDARY, RECORDS, EXPLORE }

    @Test fun referenceViewports() = captureViewports(Group.PRIMARY)

    @Test fun secondaryViewports() = captureViewports(Group.SECONDARY)

    @Test fun recordViewports() = captureViewports(Group.RECORDS)

    @Test fun exploreViewports() = captureViewports(Group.EXPLORE)

    private fun captureViewports(group: Group) {
        ServiceLocator.stepRepository.startTracking()
        ServiceLocator.stepRepository.simulateSteps((12840 - ServiceLocator.stepRepository.todaySteps.value).coerceAtLeast(0))

        var width by mutableIntStateOf(390)
        var height by mutableIntStateOf(844)
        var large by mutableStateOf(false)
        var scene by mutableStateOf(Scene.HOME)
        compose.setContent {
            val base = LocalContext.current
            val config = Configuration(LocalConfiguration.current).apply {
                setLocales(LocaleList(Locale.forLanguageTag("ko")))
                fontScale = if (large) 1.6f else 1f
                screenWidthDp = width
                screenHeightDp = height
            }
            val localized = remember(width, height, large) { base.createConfigurationContext(config) }
            CompositionLocalProvider(
                LocalActivityResultRegistryOwner provides compose.activity,
                LocalOnBackPressedDispatcherOwner provides compose.activity,
                LocalContext provides localized,
                LocalConfiguration provides config,
                // 430×932dp 도 에뮬레이터 창(pixel_2) 안에 온전히 들어가도록 밀도를 1.8 로
                // 고정한다. 창보다 크면 캡처가 잘린다. 레이아웃은 dp 기준이라 같다.
                LocalDensity provides Density(CAPTURE_DENSITY, config.fontScale),
            ) {
                StepUpTheme(ThemeMode.DARK) {
                    ExperienceProvider {
                        Box(
                            Modifier
                                .requiredSize(width.dp, height.dp)
                                .background(Night)
                                .testTag("capture"),
                        ) {
                            key(scene, width, height, large) { Render(scene) }
                        }
                    }
                }
            }
        }

        val viewports = listOf(
            Triple(360, 760, false),
            Triple(390, 844, false),
            Triple(430, 932, false),
            Triple(390, 844, true),
        )
        val layoutFailures = mutableListOf<String>()
        val selected = Scene.entries.filter {
            when (group) {
                Group.PRIMARY -> it.ordinal <= Scene.NEWS.ordinal
                Group.SECONDARY -> it.ordinal in Scene.POST_COMPOSE.ordinal..Scene.LANGUAGE.ordinal
                Group.RECORDS -> it.ordinal in Scene.ANALYTICS.ordinal..Scene.INBOX.ordinal
                Group.EXPLORE -> it.ordinal >= Scene.COURSES.ordinal
            }
        }
        val prefix = when (group) {
            Group.PRIMARY -> "ref"
            Group.SECONDARY -> "secondary"
            Group.RECORDS -> "record"
            Group.EXPLORE -> "explore"
        }
        for ((w, h, enlarged) in viewports.filter { group == Group.PRIMARY || it.first != 430 }) {
            for (s in selected) {
                prepareScene(s)
                compose.runOnIdle { width = w; height = h; large = enlarged; scene = s }
                compose.waitForIdle()
                val name = "$prefix-$w-${if (enlarged) "large" else "normal"}-${s.ordinal.toString().padStart(2, '0')}-${s.name.lowercase()}"
                try {
                    awaitScene(s)
                } catch (failure: Throwable) {
                    runCatching { capture("$name-failed") }
                    // 어느 장면에서 멈췄는지 실패 요약(android_test_failures.py)에 남긴다
                    throw AssertionError("scene $name: ${failure.message}", failure)
                }
                try {
                    assertReviewedLayout(s, enlarged)
                } catch (failure: AssertionError) {
                    // Retain every scene for diagnosis; report all layout failures at the end.
                    layoutFailures += "$name: ${failure.message}"
                }
                audit(name)
                capture(name)
                if (s == Scene.POST_COMPOSE) {
                    // 번개러닝 — 만나는 곳 칸과 [−][값][+] 줄(달릴 거리 · 출발까지 · 정원). 제목 · 장소가 비면 올리기는 눌리지 않는다
                    // 크루 밖 글쓰기는 분류 탭 없이 번개러닝으로 열린다(2026-11-07)
                    compose.onNode(hasScrollAction()).performScrollToNode(hasTestTag("post-capacity-value"))
                    compose.onNodeWithTag("post-capacity-value", useUnmergedTree = true).assertIsDisplayed()
                    compose.onNodeWithTag("post-submit").assertIsDisplayed().assertIsNotEnabled()
                    capture("$name-meetup-fields")
                }
                if (s == Scene.FLASH_DETAIL) {
                    compose.onNode(hasScrollAction()).performScrollToNode(hasTestTag("flash-chat"))
                    compose.onNodeWithTag("flash-chat").assertIsDisplayed()
                    compose.onNodeWithTag("flash-primary").assertIsDisplayed()
                    capture("$name-chat")
                }
                if (s == Scene.ANALYTICS) {
                    compose.clickOrExplain(androidx.compose.ui.test.hasText(korean(R.string.analytics_tab_quarter)), "analytics quarter tab") { it.performClick() }
                    compose.onNode(hasText(korean(R.string.analytics_tab_quarter)) and isSelected()).assertExists()
                    capture("$name-quarter")
                }
                if (s == Scene.HISTORY_MAP) {
                    compose.onNodeWithText(korean(R.string.history_period_all)).performClick()
                    capture("$name-all")
                }
                if (s == Scene.COURSES) {
                    // 글자 탭(코스 선택 · 코스 만들기 · 코스 게시판) — 같은 글의 화면 제목과 가르려고 누를 수 있는 것만
                    compose.clickOrExplain(hasText(korean(R.string.courses_make)) and hasClickAction(), "courses make tab") { it.performClick() }
                    capture("$name-make")
                    compose.onNode(hasText(korean(R.string.courses_board)) and hasClickAction()).performClick()
                    capture("$name-board")
                }
                if (s == Scene.EXPLORE_MAP) {
                    compose.onNodeWithText(korean(R.string.map_seg_territory)).performClick()
                    capture("$name-territory")
                }
                // 확인 창 · 키패드 조작은 한 크기(390 기본 글자)에서만 — 장면마다 되풀이하면 느린 에뮬레이터가 멈춘 적이 있다
                val interact = w == 390 && !enlarged
                if (s == Scene.RUN_GOAL_TIME && interact) {
                    // 멈춘 러닝(표시용 값)에서 종료 확인 → 저장 없이 끝내기 확인 → 돌아가기. 서비스를 켜지 않는다
                    compose.onNodeWithTag("run-finish").performClick()
                    compose.onNodeWithTag("run-end-dialog").assertIsDisplayed()
                    capture("$name-end")
                    compose.onNodeWithTag("run-end-discard").performClick()
                    compose.onNodeWithTag("run-discard-dialog").assertIsDisplayed()
                    capture("$name-discard")
                    compose.onNodeWithTag("run-discard-back").performClick()
                    compose.onNodeWithTag("run-end-dialog").assertIsDisplayed()
                    androidx.test.platform.app.InstrumentationRegistry.getInstrumentation()
                        .sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                    compose.waitForIdle()
                    compose.onNodeWithTag("run-end-dialog").assertDoesNotExist()
                }
                if (s == Scene.RUN_DIET_INPUT && interact) {
                    // 키를 적었다가 지우면 칸 아래 안내(D02) · 다음 버튼은 누를 수 없다. 키 칸에 적으면 휴대폰 숫자 자판(D01)
                    // (빈 칸을 지우는 것은 바뀐 것이 없어 안내가 뜨지 않는다)
                    compose.onNodeWithTag("diet-height").performTextInput("1")
                    compose.waitForIdle()
                    compose.onNodeWithTag("diet-height").performTextClearance()
                    compose.waitForIdle()
                    compose.onAllNodesWithTag("diet-input-error").onFirst().assertExists()
                    capture("$name-errors")
                    compose.onNodeWithTag("diet-height").performTextInput("170")
                    compose.waitForIdle()
                    compose.onNodeWithTag("diet-height").assert(hasText("170"))
                    capture("$name-keypad")
                    compose.onNodeWithTag("diet-input-done").performClick()
                    compose.waitForIdle()
                    // 적던 중 나가려 하면 한 번 묻는다(D03)
                    androidx.test.platform.app.InstrumentationRegistry.getInstrumentation()
                        .sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                    compose.waitForIdle()
                    compose.onNodeWithTag("diet-leave-dialog").assertIsDisplayed()
                    capture("$name-leave")
                    compose.onNodeWithTag("diet-leave-stay").performClick()
                }
                if (s == Scene.RUN_GOAL_HISTORY && interact) {
                    compose.onNodeWithText(korean(R.string.goal_10min), substring = true).performClick()
                    capture("$name-open")
                }
                if (s == Scene.RANKING) {
                    // 리더보드(2026-10-17) — 크루 판에서 시작해 개인 · 포인트 판으로(CI 기기는 로그인 전이라 각 판은 로그인 안내 · 준비 중)
                    compose.onNodeWithTag("lb-board-1").performClick()
                    compose.waitForIdle()
                    capture("$name-personal")
                    // 주간 포인트 판은 서버가 순위를 줄 때만 있다(2026-10-26 — 없으면 판째 숨는다)
                    if (compose.onAllNodesWithTag("lb-board-2").fetchSemanticsNodes().isNotEmpty()) {
                        compose.onNodeWithTag("lb-board-2").performClick()
                        compose.waitForIdle()
                        capture("$name-points")
                    }
                }
            }
        }
        val directory = File(compose.activity.getExternalFilesDir(null), "experience-qa").apply { mkdirs() }
        File(directory, "$prefix-audit.jsonl").writeText(findings.joinToString("\n") { it.toString() })
        File(directory, "$prefix-layout-checks.txt").writeText(
            if (layoutFailures.isEmpty()) "PASS: reviewed layout checks" else layoutFailures.joinToString("\n"),
        )
        assertTrue(layoutFailures.joinToString("\n"), layoutFailures.isEmpty())
    }

    private fun prepareScene(s: Scene) {
        GuideTour.stop()
        val now = System.currentTimeMillis()
        val fixtureTrack = listOf(
            GeoPoint(37.5280, 126.9320), GeoPoint(37.5290, 126.9340),
            GeoPoint(37.5295, 126.9370), GeoPoint(37.5302, 126.9390),
        ).mapIndexed { index, point -> TrackPoint(point.lat, point.lng, now - 1_458_000 + index * 120_000L) }
        WalkSessionService.showStateForTest(when (s) {
            Scene.RUN_ACTIVE, Scene.RUN_PAUSED, Scene.RUN_NO_GPS -> WalkSessionState(
                isActive = true, isPaused = s == Scene.RUN_PAUSED,
                steps = 4_200, elapsedSec = 1_458, startedAt = now - 1_458_000,
                gpsFix = s != Scene.RUN_NO_GPS,
                track = if (s == Scene.RUN_NO_GPS) emptyList() else fixtureTrack,
            )
            // 끝난 자유 러닝 — lastRewardPoints 는 결과 화면을 여는 값일 뿐, 자유 러닝 결과에는 보이지 않는다
            Scene.RUN_FINISH -> WalkSessionState(
                lastRewardPoints = 4.0, lastSessionSteps = 4_200, lastRewardedSteps = 4_200,
                lastElapsedSec = 1_458, lastGpsKm = 3.2, lastStartedAt = now,
                track = fixtureTrack,
            )
            // 목표 러닝 — 10분 중 6분 24초, 1km 중 0.52km(걸음 거리). 표시용 값일 뿐이다
            Scene.RUN_GOAL_TIME -> WalkSessionState(
                isActive = true, isPaused = true, steps = 1_080, elapsedSec = 384, startedAt = now - 384_000,
                gpsFix = true, track = fixtureTrack,
            )
            Scene.RUN_GOAL_KM -> WalkSessionState(
                isActive = true, steps = 682, elapsedSec = 252, startedAt = now - 252_000,
                gpsFix = true, track = fixtureTrack,
            )
            // 다이어트 — 4분 32초(첫 걷기 구간), 15분(루틴 완료 · 멈춤). 표시용 값일 뿐이다
            Scene.RUN_DIET_ACTIVE -> WalkSessionState(
                isActive = true, isPaused = true, steps = 520, elapsedSec = 272, startedAt = now - 272_000,
                gpsFix = true, track = fixtureTrack,
            )
            // 자유 러닝 중 위치 신호가 끊김(L04 상황) — 시트는 열지 않고 지도 위 띠로 알린다
            Scene.RUN_GPS_LOST -> WalkSessionState(
                isActive = true, steps = 2_300, elapsedSec = 812, startedAt = now - 812_000,
                gpsFix = true, gpsLost = true, track = fixtureTrack,
            )
            Scene.RUN_DIET_DONE -> WalkSessionState(
                isActive = true, isPaused = true, steps = 1_500, elapsedSec = 900, startedAt = now - 900_000,
                gpsFix = true, track = fixtureTrack,
            )
            else -> WalkSessionState()
        })
        com.stepup.android.domain.RunPlans.set(when (s) {
            Scene.RUN_GOAL_TIME -> com.stepup.android.domain.RunPlan.Goal(com.stepup.android.domain.RunGoal.TEN_MIN)
            Scene.RUN_GOAL_KM -> com.stepup.android.domain.RunPlan.Goal(com.stepup.android.domain.RunGoal.ONE_KM)
            Scene.RUN_DIET_ACTIVE, Scene.RUN_DIET_DONE ->
                com.stepup.android.domain.RunPlan.Diet(com.stepup.android.domain.RunExperience.FIRST)
            else -> com.stepup.android.domain.RunPlan.Free
        })
        if (s == Scene.RUN_DIET_INPUT) runBlocking {
            // 빈 입력에서 시작한다 — 저장된 몸 정보를 지운다(표시용)
            ServiceLocator.userPrefs.setBodyProfile(com.stepup.android.domain.BodyProfile())
            ServiceLocator.userPrefs.setRunExperience(null)
        }
        if (s == Scene.RUN_DIET_PLAN) runBlocking {
            ServiceLocator.userPrefs.setRunExperience(com.stepup.android.domain.RunExperience.FIRST)
        }
        if (s == Scene.RUN_GOAL_HISTORY) runBlocking {
            ServiceLocator.userPrefs.clearGoalAttempts()
            ServiceLocator.userPrefs.addGoalAttempt(
                com.stepup.android.domain.GoalAttempt(now - 3_600_000, com.stepup.android.domain.RunGoal.TEN_MIN, true, 600, 1.28),
            )
            ServiceLocator.userPrefs.addGoalAttempt(
                com.stepup.android.domain.GoalAttempt(now - 90_000_000, com.stepup.android.domain.RunGoal.ONE_KM, true, 492, 1.0),
            )
        }
    }

    private fun awaitScene(s: Scene) {
        if (s == Scene.COMMUNITY) {
            // 함께 뛰기(UI 최종 통합안)의 첫 세그먼트는 번개러닝 — 이 기준 장면은 그 화면을 찍는다
            compose.openCommunityMeetups()
        }
        val readyTag = when (s) {
            Scene.HOME -> "home-start-run"
            // 신발 화면 확정안(2026-09-28) — 내 신발: 등급 프레임 무대 · 능력치 막대 · 보유 목록(상세 보기 링크 없음)
            Scene.SHOES -> "shoe-owned-row"
            // 신발 뽑기 v2 — 하단 가운데 뽑기 탭의 두 칸, 칸마다 버튼 하나(로그인 전 기기에서는 누를 수 없다)
            Scene.DRAW -> "draw-free-action"
            // 자유 러닝(2026-10-14 v2) — 지도 가득 화면. 결과도 저장된 경로(점 2개 이상)를 지도 가득 그린다
            Scene.RUN_ACTIVE, Scene.RUN_PAUSED, Scene.RUN_NO_GPS -> "run-live-map"
            Scene.RUN_FINISH -> "run-result-map"
            // 함께 뛰기 › 모집 중(2026-10-26) — 크루 러닝 · 번개러닝 한 목록과 아래 "함께 뛰기 만들기"
            Scene.COMMUNITY -> "together-create"
            // 내 정보(2026-10-26) — 사진 틀 거리 카드가 위, 설정 줄은 넘겨서 닿는다
            Scene.PROFILE -> "profile-record-card"
            Scene.CHALLENGE -> "challenge-primary-action"
            Scene.LOGIN -> "login-google"
            // 시작·로그인·첫 사용 v1 — 첫 안내는 한 장짜리 시트(시안 02)
            Scene.FIRST_GUIDE -> "first-guide-sheet"
            Scene.POST_COMPOSE -> "post-submit"
            // 크루 명함형 만들기 1 / 3 · 크루 소개(예전 "모임 만들기" 길)
            Scene.CREW_CREATE -> "crew-draft-primary"
            Scene.FLASH_DETAIL -> "flash-primary"
            Scene.ANALYTICS -> "bottom-nav"
            Scene.HISTORY_MAP -> "bottom-nav"
            Scene.WALLET -> "bottom-nav"
            Scene.ACHIEVEMENTS -> "bottom-nav"
            Scene.INBOX -> "bottom-nav"
            // 코스(K09~K18)는 러닝 화면처럼 하단 탭이 없다
            Scene.COURSES -> "courses-title"
            Scene.EXPLORE_MAP -> "bottom-nav"
            // 리더보드는 하단 탭 없는 남색 전면 화면(2026-10-17)
            Scene.RANKING -> "lb-board-0"
            Scene.RUN_MENU -> "run-menu-free"
            Scene.RUN_GOALS -> "run-goal-10min"
            Scene.RUN_GOAL_TIME, Scene.RUN_GOAL_KM -> "run-hero-value"
            Scene.RUN_GOAL_HISTORY -> "run-goal-history"
            Scene.RUN_DIET_INPUT -> "diet-input-next"
            Scene.RUN_DIET_PLAN -> "diet-plan-start"
            Scene.RUN_DIET_ACTIVE, Scene.RUN_DIET_DONE -> "run-hero-value"
            // 자유 러닝은 위치 신호가 끊겨도 L04 시트(run-gps-lost)를 열지 않고 지도 위 띠(run-gps-weak)로 알린다
            Scene.RUN_GPS_LOST -> "run-gps-weak"
            else -> "bottom-nav"
        }
        // Clickable cards merge child text for accessibility; readiness may target that child.
        compose.waitUntil(10_000) { compose.onAllNodesWithTag(readyTag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        if (s == Scene.HOME) {
            // 러닝 홈(2026-09-29 전달본 02)은 오늘의 걸음을 큰 수로 쓴다("12,840 걸음")
            compose.waitUntil(5_000) { compose.onAllNodesWithText("12,840", substring = true).fetchSemanticsNodes().isNotEmpty() }
        }
        when (s) {
            Scene.RUN_ACTIVE, Scene.RUN_PAUSED, Scene.RUN_NO_GPS, Scene.RUN_FINISH, Scene.LOGIN, Scene.POST_COMPOSE, Scene.CREW_CREATE,
            // 러닝 시작 메뉴는 13차(S-361)부터 하단 탭이 보인다 — else 가지
            Scene.RUN_GOALS, Scene.RUN_GOAL_TIME, Scene.RUN_GOAL_KM, Scene.RUN_GOAL_HISTORY,
            Scene.RUN_DIET_INPUT, Scene.RUN_DIET_PLAN, Scene.RUN_DIET_ACTIVE, Scene.RUN_DIET_DONE, Scene.RUN_GPS_LOST, Scene.COURSES,
            // 리더보드(2026-10-17)는 하단 탭 없는 남색 전면 화면
            Scene.RANKING ->
                compose.onNodeWithTag(BOTTOM_NAV_TAG).assertDoesNotExist()
            else -> compose.onNodeWithTag(BOTTOM_NAV_TAG).assertExists()
        }
        // 처음 보는 신발은 신고 있는 켤레다 — 이름 아래 줄에 "착용 중". 상세 보기 글 링크는 없다
        if (s == Scene.SHOES) {
            compose.onNodeWithTag("shoe-card-tag", useUnmergedTree = true)
                .assertTextContains(korean(R.string.my_shoes_wearing), substring = true)
            compose.onAllNodesWithTag("shoe-detail").assertCountEquals(0)
            compose.onNodeWithTag("shoes-section-draw").assertExists()
        }
        // 자유 러닝 중 지도 위 — 문제가 없으면 "러닝 중" 칩, 멈추면 일시정지 띠. 위치를 찾는 중에도 글 · 띠가 없다(2026-10-17 지도 앱처럼)
        if (s == Scene.RUN_ACTIVE) compose.onNodeWithTag("run-status", useUnmergedTree = true).assertExists()
        if (s == Scene.RUN_PAUSED) compose.onNodeWithTag("run-paused-band", useUnmergedTree = true).assertExists()
        if (s == Scene.RUN_NO_GPS) {
            compose.onNodeWithTag("run-map-waiting", useUnmergedTree = true).assertExists()
            compose.onAllNodesWithTag("run-gps-searching", useUnmergedTree = true).assertCountEquals(0)
            compose.onNodeWithTag("run-status", useUnmergedTree = true).assertExists()
        }
        if (s == Scene.RUN_GPS_LOST) compose.onAllNodesWithTag("run-gps-lost").assertCountEquals(0)
        if (s == Scene.RUN_FINISH) {
            // 자유 러닝 결과(08) — 기록 저장만 알린다. 예상 보상 · 정산 대기 · SUP 글은 두지 않는다(보상 상태와 상관없이 같은 모습)
            compose.onNodeWithTag("run-result-saved", useUnmergedTree = true).assertExists()
            compose.onNodeWithTag("run-result-done").assertExists()
            // 거리는 GPS 로 잰 값(lastGpsKm)만 — 걸음으로 셈한 거리가 아니다
            compose.onNodeWithTag("run-result-distance", useUnmergedTree = true).assertTextEquals("%.2f".format(3.2))
            listOf(
                "run-result-reward", "run-result-reward-card", "run-result-reward-label", "run-result-reward-note",
                "run-result-settle-pending", "run-result-settle-done", "run-result-settle-void", "run-result-settle-rejected",
                "run-result-void-reason", "run-result-shoe", "run-result-note", "run-result-basis", "run-result-message",
                "run-result-scroll",
            ).forEach { tag ->
                assertTrue("free run result must not show $tag",
                    compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
            }
            assertTrue("free run result must not mention SUP",
                compose.onAllNodesWithText("SUP", substring = true, useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
            assertTrue("free run result must not read SUP aloud",
                compose.onAllNodesWithContentDescription("SUP", substring = true, useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
        }
    }

    private fun korean(id: Int): String {
        val config = Configuration(compose.activity.resources.configuration).apply {
            setLocales(LocaleList(Locale.KOREAN))
        }
        return compose.activity.createConfigurationContext(config).getString(id)
    }

    /** Guard the visible regressions from the independent visual review. */
    private fun assertReviewedLayout(scene: Scene, enlarged: Boolean) {
        if (scene == Scene.HOME) {
            // 네 목적지 — 러닝 / 신발 / 커뮤니티 / 내 정보(2026-10-26 시안, 뽑기는 신발 탭 안)
            compose.onNodeWithTag("nav-draw-action").assertDoesNotExist()
            val nodes = listOf(Screen.Run, Screen.Customize, Screen.Community, Screen.Profile).map {
                compose.onNodeWithTag("nav-label-${it.route}", useUnmergedTree = true).fetchSemanticsNode()
            }
            compose.runOnIdle {
                nodes.forEach { node ->
                    val layouts = mutableListOf<TextLayoutResult>()
                    node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
                    assertTrue("Navigation label must fit without shrinking or orphan syllables",
                        layouts.isNotEmpty() && layouts.all { it.lineCount == 1 && !it.didOverflowWidth })
                }
            }
        }
        if (scene == Scene.RUN_ACTIVE && !enlarged) {
            // 자유 러닝 중(2026-10-14 v2) — 아래 기록 판의 러닝 시간은 고정 버튼보다 위에 온전히 보인다.
            // 시간 칸은 화면 낭독용으로 묶여 있어(시간 + 값 한 번에 읽기) 묶이기 전 노드에서 찾는다
            val hero = compose.onNodeWithTag("run-hero-value", useUnmergedTree = true).getUnclippedBoundsInRoot()
            val action = compose.onNodeWithTag("run-primary-action").getUnclippedBoundsInRoot()
            assertTrue("Run time must be above the pinned action: time=${hero.bottom}, action=${action.top}", hero.bottom <= action.top)
        }
        if (scene == Scene.PROFILE) {
            // 내 정보(2026-10-26) — 거리 카드 · 최근 러닝 아래라 낮은 화면에서는 넘겨서 닿는다
            compose.onNodeWithTag("profile-records").performScrollTo().assertIsDisplayed()
        }
        if (scene == Scene.COMMUNITY) {
            // 모집 중의 주 버튼은 목록이 길어도 늘 아래에 보인다
            compose.onNodeWithTag("together-create").assertIsDisplayed()
        }
    }

    @Composable private fun Render(s: Scene) {
        when (s) {
            Scene.HOME -> MainScaffold()
            Scene.SHOES -> MainScaffold(initialTab = Screen.Customize)
            Scene.DRAW -> MainScaffold(initialRoute = Routes.MYSTERY_BOX)
            Scene.RUN_ACTIVE, Scene.RUN_PAUSED, Scene.RUN_NO_GPS, Scene.RUN_FINISH -> MainScaffold(initialRoute = Routes.RUN)
            Scene.COMMUNITY -> MainScaffold(initialTab = Screen.Community)
            Scene.PROFILE -> MainScaffold(initialTab = Screen.Profile)
            Scene.CHALLENGE -> MainScaffold(initialRoute = Routes.EVENTS)
            Scene.LOGIN -> LoginContent(phase = com.stepup.android.ui.screens.login.LoginPhase.Idle, notice = null, onSignIn = {})
            Scene.FIRST_GUIDE -> MainScaffold(startTour = true)
            Scene.MARKET -> MainScaffold(initialRoute = Routes.RUNNER_MARKET)
            Scene.NEWS -> MainScaffold(initialRoute = Routes.NEWS)
            Scene.POST_COMPOSE -> MainScaffold(initialRoute = Routes.postCompose(""))
            Scene.CREW_CREATE -> MainScaffold(initialRoute = Routes.CREW_CREATE)
            Scene.FLASH_DETAIL -> MainScaffold(initialRoute = Routes.flashDetail(101L))
            Scene.EXPERIENCE -> MainScaffold(initialRoute = Routes.SETTINGS_EXPERIENCE)
            Scene.NOTIFICATIONS -> MainScaffold(initialRoute = Routes.SETTINGS_NOTIFICATIONS)
            Scene.PRIVACY -> MainScaffold(initialRoute = Routes.SETTINGS_PRIVACY)
            Scene.SUPPORT -> MainScaffold(initialRoute = Routes.SETTINGS_SUPPORT)
            Scene.CONNECTED -> MainScaffold(initialRoute = Routes.SETTINGS_CONNECTED)
            Scene.THEME -> MainScaffold(initialRoute = Routes.SETTINGS_THEME)
            Scene.LANGUAGE -> MainScaffold(initialRoute = Routes.SETTINGS_LANGUAGE)
            Scene.ANALYTICS -> MainScaffold(initialRoute = Routes.ANALYTICS)
            Scene.HISTORY_MAP -> MainScaffold(initialRoute = Routes.HISTORY_MAP)
            Scene.WALLET -> MainScaffold(initialRoute = Routes.WALLET)
            Scene.ACHIEVEMENTS -> MainScaffold(initialRoute = Routes.ACHIEVEMENTS)
            Scene.INBOX -> MainScaffold(initialRoute = Routes.NOTIFICATIONS)
            Scene.COURSES -> MainScaffold(initialRoute = Routes.COURSES)
            Scene.EXPLORE_MAP -> MainScaffold(initialRoute = Routes.MAP)
            Scene.RANKING -> MainScaffold(initialRoute = Routes.RANKING)
            Scene.RUN_MENU -> MainScaffold(initialRoute = Routes.RUN_MENU)
            Scene.RUN_GOALS -> MainScaffold(initialRoute = Routes.RUN_GOALS)
            Scene.RUN_GOAL_TIME, Scene.RUN_GOAL_KM -> MainScaffold(initialRoute = Routes.RUN)
            Scene.RUN_GOAL_HISTORY -> MainScaffold(initialRoute = Routes.RUN_GOAL_HISTORY)
            Scene.RUN_DIET_INPUT -> MainScaffold(initialRoute = Routes.RUN_DIET)
            Scene.RUN_DIET_PLAN -> MainScaffold(initialRoute = Routes.RUN_DIET_PLAN)
            Scene.RUN_DIET_ACTIVE, Scene.RUN_DIET_DONE, Scene.RUN_GPS_LOST -> MainScaffold(initialRoute = Routes.RUN)
        }
    }

    private fun capture(name: String) {
        val bitmap = compose.onNodeWithTag("capture").captureToImage().asAndroidBitmap()
        assertTrue(bitmap.width > 300 && bitmap.height > 500)
        val directory = File(compose.activity.getExternalFilesDir(null), "experience-qa").apply { mkdirs() }
        File(directory, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** 잘리거나 넘친 글자를 기록한다 — 캡처만으로는 놓치는 것 */
    private fun audit(scene: String) {
        val nodes = compose.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult), useUnmergedTree = true)
            .fetchSemanticsNodes().filter { it.boundsInRoot.width > 1f && it.boundsInRoot.height > 1f }
        compose.runOnIdle {
            nodes.forEach { node ->
                val layouts = mutableListOf<TextLayoutResult>()
                node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
                layouts.forEach { result ->
                    if (result.hasVisualOverflow) {
                        findings += JSONObject().put("scene", scene)
                            .put("kind", if (result.layoutInput.overflow == TextOverflow.Ellipsis) "ellipsis" else "overflow")
                            .put("text", result.layoutInput.text.text)
                    }
                }
            }
        }
    }
}
