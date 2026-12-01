package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.R
import com.stepup.android.domain.CrewRunMath
import com.stepup.android.domain.Faction
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.RunGoal
import com.stepup.android.domain.RunnerLevelNotice
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.RouteMarkers
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.profile.RunnerLevelNoticeSheet
import com.stepup.android.ui.screens.review.ReviewPlace
import com.stepup.android.ui.screens.review.ReviewPromptDialog
import com.stepup.android.ui.screens.walk.CrewAloneSheet
import com.stepup.android.ui.screens.walk.CrewResultCard
import com.stepup.android.ui.screens.walk.DeleteSheetContent
import com.stepup.android.ui.screens.walk.FreeDistance
import com.stepup.android.ui.screens.walk.FreeFinishSheetContent
import com.stepup.android.ui.screens.walk.FreeLiveMode
import com.stepup.android.ui.screens.walk.FreeRunLive
import com.stepup.android.ui.screens.walk.FreeRunNumbers
import com.stepup.android.ui.screens.walk.RunV3Result
import com.stepup.android.ui.screens.walk.RunV3ResultKind
import com.stepup.android.ui.screens.walk.RunV3ResultUi
import com.stepup.android.ui.screens.walk.RunV3Together
import com.stepup.android.ui.screens.walk.formatPacePrime
import com.stepup.android.ui.screens.walk.FreeRunRoute
import com.stepup.android.ui.screens.walk.FreeRunRouteOutline
import com.stepup.android.ui.screens.walk.ResultReward
import com.stepup.android.ui.screens.walk.ResultRewardCard
import com.stepup.android.ui.screens.walk.ResultShoeCard
import com.stepup.android.ui.screens.walk.RunResultContent
import com.stepup.android.ui.screens.walk.RunResultUi
import com.stepup.android.ui.screens.walk.RunShareSheet
import com.stepup.android.ui.components.RunStat
import com.stepup.android.ui.screens.walk.Settle
import com.stepup.android.ui.screens.walk.challengeTitle
import com.stepup.android.ui.screens.walk.crewResultReward
import com.stepup.android.ui.screens.walk.formatDuration
import com.stepup.android.ui.screens.walk.formatPace
import com.stepup.android.ui.screens.walk.CrewRewardBreakdown
import com.stepup.android.ui.screens.walk.CrewRewardRow
import com.stepup.android.ui.screens.walk.shoeWornResultText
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
 * 러닝이 끝난 뒤 사용자가 보는 창(origin/main 그대로) — 결과 · 시트 · 창. 시트 · 창은 따로 뜨는 창이라 모든 창을 한 장에 겹쳐 그린다.
 * `-Pshots=1` 로만 돈다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class AfterRunShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    // ── 값 ──
    /** 2026-11-30 (월) 07:12 KST */
    private val startedAt = 1_796_076_720_000L
    private val elapsed = 1_900L // 31:40
    private val km = 5.12
    private val paceSec = (elapsed / km).toLong() // 371 = 6'11"

    private val shoe = Sneaker(
        id = 9_401, faction = Faction.FIRE, rarity = Rarity.RARE, variant = 0, level = 6, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 62, equipped = true, acquiredAt = 1_790_000_000_000L,
        server = com.stepup.android.domain.ServerStats(
            origin = "FREE", efficiencyBps = 900, comfortBps = 300, durabilityPts = 62.0, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 186, durabilityMax = 300, durabilityBase = 280, repairCostPerUnit = 0.12,
        ),
        modelId = 1112, factionId = "NONE",
    )

    /** 반포 한강공원 둘레 왕복 약 5km */
    private val track: List<GeoPoint> = buildList {
        val lat0 = 37.5095
        val lng0 = 126.9935
        val n = 60
        for (i in 0..n) {
            val f = i / n.toDouble()
            add(GeoPoint(lat0 + 0.0040 * f + 0.0007 * kotlin.math.sin(f * 9), lng0 + 0.0270 * f))
        }
        for (i in n downTo 0) {
            val f = i / n.toDouble()
            add(GeoPoint(lat0 - 0.0009 + 0.0040 * f + 0.0005 * kotlin.math.sin(f * 7), lng0 + 0.0270 * f))
        }
    }

    private val freeNumbers = FreeRunNumbers(
        time = formatDurationPlain(elapsed), paceSec = paceSec, distance = FreeDistance.Km(km),
        speedKmh = km / (elapsed / 3600.0), durability = 62, average = true,
    )

    private fun formatDurationPlain(sec: Long) = "%d:%02d".format(sec / 60, sec % 60)

    private val resultMap: @Composable BoxScope.() -> Unit = {
        LiveRouteMap(
            points = track, modifier = Modifier.fillMaxSize().testTag("run-result-map"),
            routeColor = FreeRunRoute, routeOutline = FreeRunRouteOutline, markers = RouteMarkers.Pin,
        )
    }

    // ── 그리기 · 찍기 ──

    private fun render(dark: Boolean, heightDp: Int = 852, content: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, heightDp.dp).background(t.screen).testTag("shot-root")) { content() }
                }
            }
        }
        settle()
    }

    /** 지도 타일은 실제 시간으로 받아 온다 — 실제로 기다렸다가 다시 그린다 */
    private fun settle() {
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(6) {
            Thread.sleep(1_000)
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            compose.mainClock.advanceTimeBy(500)
            compose.waitForIdle()
        }
    }

    /** 결과 화면을 맨 아래까지 넘긴 뒤 한 장 더 */
    private fun scrolled(name: String, dark: Boolean = false, content: @Composable () -> Unit) {
        render(dark, content = content)
        compose.onNodeWithTag("run-result-scroll").performTouchInput { swipeUp(startY = bottom - 10f, endY = top + 10f) }
        settle()
        compose.onNodeWithTag("run-result-scroll").performTouchInput { swipeUp(startY = bottom - 10f, endY = top + 10f) }
        settle()
        save(name, dark)
    }

    /** 모든 창(활동 · 시트 · 창)을 쌓인 차례대로 한 장에 그린다 — captureToImage 는 Robolectric 에서 멈춘다 */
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
        println("SHOT ${f.absolutePath} windows=${ordered.size} ${ordered.map { "${it.first.javaClass.simpleName}:${it.first.width}x${it.first.height}" }}")
    }

    private fun shot(name: String, dark: Boolean = false, content: @Composable () -> Unit) {
        render(dark, content = content)
        save(name, dark)
    }

    // ── 화면 ──

    @Composable
    private fun FreeResult(penalty: Boolean = false) {
        val worn = shoe.copy(durability = 0, server = shoe.server!!.copy(durabilityPts = 0.0, durabilityNow = 0))
        RunV3Result(
            ui = RunV3ResultUi(
                kind = RunV3ResultKind.Solo, title = stringResource(R.string.run_result_title), pill = stringResource(R.string.rv3_chip_solo),
                distance = "%.2f".format(km), time = formatDurationPlain(elapsed), pace = formatPacePrime(paceSec), steps = "5,380",
                alerts = if (penalty) listOf(stringResource(R.string.run_overspeed_result) to "run-result-overspeed",
                    shoeWornResultText() to "run-result-shoe-worn") else emptyList(),
            ),
            reward = ResultReward(stringResource(R.string.result_reward), "+40.07", Settle.DONE),
            map = resultMap, onDone = {}, onRecords = {}, onDelete = {}, onShare = {}, shareLabel = stringResource(R.string.run_share_record),
            shoe = if (penalty) worn else shoe, shoePercent = if (penalty) 0 else 42, onShoeRepair = {},
        )
    }

    @Composable
    private fun SheetOver(under: @Composable () -> Unit, showClose: Boolean = true, body: @Composable ColumnScope.() -> Unit) {
        under()
        RunSheet(onDismiss = {}, showClose = showClose, content = body)
    }

    @Test fun s01_finishConfirm() = shot("01_종료확인") {
        SheetOver({
            FreeRunLive(
                mode = FreeLiveMode.Live, numbers = freeNumbers.copy(average = false), map = resultMap, onPrimary = {}, onSecondary = {},
                paused = true, gpsOk = true, place = "반포 한강공원", shoe = shoe, steps = 5_380,
            )
        }, showClose = false) {
            FreeFinishSheetContent(
                time = formatDuration(elapsed), distance = FreeDistance.Km(km),
                onSave = {}, onContinue = {}, onDiscard = {},
            )
        }
    }

    @Test fun s02_freeResult() {
        shot("02_자유러닝결과") { FreeResult() }
    }

    @Test fun s02_freeResultDark() {
        shot("02_자유러닝결과", dark = true) { FreeResult() }
    }

    @Test fun s03_freeResultWorn() = shot("03_자유러닝결과_신발닳음_과속") { FreeResult(penalty = true) }

    /** 852dp 에서 맨 아래까지 넘긴 모습 — 신발 칸 · 닳은 신발 줄이 닿는지 */
    @Test fun s03c_freeResultWornBottom() = scrolled("03c_자유러닝결과_신발닳음_과속_아래") { FreeResult(penalty = true) }

    /** 같은 화면을 높은 창(1200dp)에 — 852dp 에서 잘린 아래가 무엇인지 */
    @Config(qualifiers = "ko-rKR-w393dp-h1200dp-xxhdpi")
    @Test fun s03b_freeResultWornTall() {
        render(false, heightDp = 1200) { FreeResult(penalty = true) }
        save("03b_자유러닝결과_신발닳음_과속_1200dp높이", false)
    }

    private fun more(dark: Boolean) {
        render(dark, content = { FreeResult() })
        compose.onNodeWithTag("run-result-more").performClick()
        settle()
        save("04_더보기시트", dark)
    }

    @Test fun s04_more() = more(false)

    @Test fun s04_moreDark() = more(true)

    @Test fun s05_share() = shot("05_공유시트") {
        FreeResult()
        RunShareSheet(km = km, elapsedSec = elapsed, startedAt = startedAt, steps = 5_380, track = track, shoe = shoe, onDismiss = {})
    }

    @Test fun s06_delete() = shot("06_삭제확인") {
        SheetOver({ FreeResult() }) {
            val subject = stringResource(
                R.string.run_delete_subject, "12월 1일", "%.2f".format(km),
                stringResource(R.string.run_min_sec, (elapsed / 60).toInt(), (elapsed % 60).toInt()),
            )
            DeleteSheetContent(subject = subject, onDelete = {}, onCancel = {})
        }
    }

    @Composable
    private fun crewBreakdown(): CrewRewardBreakdown {
        val m = CrewRunMath
        return CrewRewardBreakdown(
            rows = listOf(
                CrewRewardRow(stringResource(R.string.crew_reward_row_shoe), m.sup(38.40)),
                CrewRewardRow(stringResource(R.string.crew_reward_row_together, 4), "+" + m.sup(11.52)),
                CrewRewardRow(stringResource(R.string.crew_reward_row_level, 3), "+" + m.sup(4.61)),
            ),
            sentence = stringResource(R.string.crew_reward_more_coming),
        )
    }

    @Composable
    private fun CrewV3(reward: ResultReward, crewLinesOn: Boolean = true) {
        val b = if (crewLinesOn) crewBreakdown() else CrewRewardBreakdown()
        RunV3Result(
            ui = RunV3ResultUi(
                kind = RunV3ResultKind.Crew, title = stringResource(R.string.rv3_result_crew),
                crewLine = stringResource(R.string.run_crew_started_room_n, "퇴근런 크루", 4), pill = stringResource(R.string.rv3_meet),
                distance = "3.20", time = "21:05", pace = formatPacePrime(395), steps = "3,488",
                notes = listOf(stringResource(R.string.crew_result_level_up, 4) to "run-result-level-up"),
            ),
            reward = reward, rows = b.rows, sentence = b.sentence.takeIf { reward.settle == Settle.DONE },
            map = resultMap, onDone = {}, onRecords = {}, onDelete = {},
            onShare = {}, shareLabel = stringResource(R.string.run_crew_share), sharePrimary = true,
        )
    }

    @Composable
    private fun CrewDone(crewLinesOn: Boolean = true) =
        CrewV3(ResultReward(stringResource(R.string.result_reward), "+54.53", Settle.DONE), crewLinesOn)

    @Test fun s07_crewConfirmed() = shot("07_크루러닝결과") { CrewDone() }

    @Test fun s07b_crewPending() = shot("07b_크루러닝결과_정산전") {
        CrewV3(crewResultReward(
            ResultReward(stringResource(R.string.result_estimated_reward), "+40.20", Settle.PENDING),
            label = stringResource(R.string.result_reward),
        ))
    }

    @Test fun s07c_crewBottom() = scrolled("07c_크루러닝결과_아래") { CrewDone() }

    @Test fun s07d_crewMore() {
        render(false, content = { CrewDone() })
        compose.onNodeWithTag("run-result-more").performClick()
        settle()
        save("07d_크루러닝_더보기시트", false)
    }

    @Test fun s07e_crewAlone() = shot("07e_크루러닝_혼자남아종료") {
        CrewDone()
        CrewAloneSheet(distance = "%.2f".format(km), time = formatDuration(elapsed), onClose = {})
    }

    // ── 챌린지 결과(else 갈래) ──
    private val chKm = 3.04
    private val chSec = 1_128L // 18:48

    @Composable
    private fun ChallengeResult(reward: ResultReward, flash: Boolean = false) {
        val baseStats = listOf(
            RunStat(stringResource(R.string.run_label_time), formatDuration(chSec), tag = "run-result-time"),
            RunStat(stringResource(R.string.run_label_pace), formatPace((chSec / chKm).toLong()), "/km", tag = "run-result-pace"),
            RunStat(stringResource(R.string.run_label_speed), "%.1f".format(chKm / (chSec / 3600.0)), "km/h", tag = "run-result-speed"),
        )
        val date = java.text.SimpleDateFormat(stringResource(R.string.result_date_pattern), java.util.Locale.KOREA)
            .format(java.util.Date(startedAt))
        val ui = RunResultUi(
            title = if (flash) "반포 번개러닝" else stringResource(R.string.run_result_title),
            subtitle = null,
            pill = stringResource(if (flash) R.string.run_crew_line else R.string.run_saved_pill),
            date = date,
            heroAbove = if (flash) null else stringResource(R.string.run_result_challenge_line, challengeTitle(RunGoal.THREE_KM), "%.2f km".format(chKm)),
            heroValue = "%.2f".format(chKm), heroUnit = "km",
            heroLine = null,
            stats = baseStats,
            message = null,
        )
        val t = runTone()
        RunResultContent(
            ui = ui, onBack = {}, onDelete = {}, onShare = {}, onRecords = {}, onHome = {},
            map = { LiveRouteMap(points = track.take(70), modifier = Modifier.fillMaxSize().testTag("run-result-map"), routeColor = t.cyan) },
            cards = {
                if (flash) CrewResultCard(5)
                ResultShoeCard(shoe, 62)
                ResultRewardCard(reward, onReason = {}, onHistory = {})
            },
        )
    }

    @Composable
    private fun doneReward() = ResultReward(stringResource(R.string.result_reward), "+31.08", Settle.DONE)

    @Test fun s08_challenge() = shot("08_챌린지결과") { ChallengeResult(doneReward()) }

    @Test fun s08_challengeBottom() = scrolled("08_챌린지결과_아래") { ChallengeResult(doneReward()) }

    @Test fun s08b_flash() = shot("08b_번개러닝결과") { ChallengeResult(doneReward(), flash = true) }

    @Test fun s08c_challengePending() = shot("08c_챌린지결과_정산대기") {
        ChallengeResult(ResultReward(stringResource(R.string.result_estimated_reward), "+30.40", Settle.PENDING))
    }

    @Test fun s08b_flashBottom() = scrolled("08b_번개러닝결과_아래") { ChallengeResult(doneReward(), flash = true) }

    @Test fun s08c_challengePendingBottom() = scrolled("08c_챌린지결과_정산대기_아래") {
        ChallengeResult(ResultReward(stringResource(R.string.result_estimated_reward), "+30.40", Settle.PENDING))
    }

    @Test fun s09_review() = shot("09_리뷰요청") {
        ChallengeResult(doneReward())
        ReviewPromptDialog(ReviewPlace.RESULT) {}
    }

    @Composable
    private fun voidReward(): ResultReward {
        val why = stringResource(R.string.run_void_default)
        return ResultReward(stringResource(R.string.result_reward), "0", Settle.VOID, listOf(why), reason = why)
    }

    @Test fun s10_voidReason() = shot("10_무효사유") {
        ChallengeResult(voidReward())
        RunSheet(onDismiss = {}) {
            RunSheetText(stringResource(R.string.run_void_sheet_title), body = stringResource(R.string.run_void_default))
            Spacer(Modifier.height(20.dp))
            RunButton(stringResource(R.string.run_close), {})
        }
    }

    @Test fun s10b_voidResult() = scrolled("10b_챌린지결과_지급제외_아래") {
        ChallengeResult(voidReward())
    }

    /** 크루 결과 — 보상 없음(무효) */
    @Test fun s07g_crewVoid() = shot("07g_크루러닝결과_보상없음") { CrewV3(voidReward()) }

    @Composable
    private fun FlashV3() {
        RunV3Result(
            ui = RunV3ResultUi(
                kind = RunV3ResultKind.Flash, title = stringResource(R.string.rv3_result_flash), pill = stringResource(R.string.post_cat_flash),
                distance = "5.00", time = "31:40", pace = formatPacePrime(380), steps = "5,412",
                together = listOf(
                    RunV3Together("me", "도윤", me = true, km = 5.0, goalKm = 5.0, live = false),
                    RunV3Together("u-junho", "준호", me = false, km = 3.0, goalKm = 3.0, live = true),
                    RunV3Together("u-sora", "소라", me = false, km = 4.8, goalKm = 7.0, live = true),
                    RunV3Together("u-jiyeon", "지연", me = false, km = 8.4, goalKm = 10.0, live = true),
                ),
            ),
            reward = ResultReward(stringResource(R.string.result_reward), "+54.53", Settle.DONE),
            map = resultMap, onDone = {}, onRecords = {}, onDelete = {}, onShare = {}, shareLabel = stringResource(R.string.run_share_record),
        )
    }

    @Test fun s13_flashV3() = shot("13_번개러닝결과") { FlashV3() }

    @Test fun s13_flashV3Dark() = shot("13_번개러닝결과", dark = true) { FlashV3() }

    @Test fun s13b_flashV3Bottom() = scrolled("13b_번개러닝결과_아래") { FlashV3() }

    @Test fun s14_crewDark() = shot("07_크루러닝결과", dark = true) { CrewDone() }

    @Test fun s11_runnerLevelUp() = shot("11_러너레벨업") {
        androidx.compose.foundation.layout.Column(Modifier.fillMaxSize()) {
            com.stepup.android.ui.components.MainHeader(1_284.5, {}, Modifier.padding(horizontal = 20.dp), onOpenNotifications = {})
            Box(Modifier.weight(1f)) {
                com.stepup.android.ui.screens.home.HomeContent(
                    loaded = true, todaySteps = 7_412, goal = 8_000, hasPermission = true, firstHome = false, running = false,
                    largeText = false, earned = 54.5, km = km, weekRuns = 3, onStartRun = {}, onRequestPermission = {},
                    onOpenDetails = {}, photoIndex = 2, gps = com.stepup.android.ui.screens.home.GpsReadiness.READY, shoe = shoe,
                )
            }
        }
        RunnerLevelNoticeSheet(
            RunnerLevelNotice.LevelUp(
                from = 6, to = 7, energyFrom = 30, energyTo = 32, freeBoxes = 1, giftBoxes = 0, badge = null,
                snapshot = com.stepup.android.domain.RunnerSeen(7, 1, 0, 32),
            ),
            onClose = {},
        )
    }
}
