package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Inventory2
import androidx.compose.material.icons.outlined.Hiking
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.data.local.RecordTotals
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.domain.CrewBoard
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewRoom
import com.stepup.android.domain.Faction
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.LeaderEntry
import com.stepup.android.domain.LeaderLoad
import com.stepup.android.domain.LeaderPeriod
import com.stepup.android.domain.Post
import com.stepup.android.domain.PostCategory
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.RecordPeriod
import com.stepup.android.domain.RoomCourse
import com.stepup.android.domain.RoomMode
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.mondayOf
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.leaderboard.CrewRankContent
import com.stepup.android.ui.screens.records.RecordCrew
import com.stepup.android.ui.screens.records.RecordsContent
import com.stepup.android.ui.screens.records.RecordsLoad
import com.stepup.android.ui.screens.walk.RunStartMenuContent
import com.stepup.android.ui.screens.walk.StartCrew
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
import java.time.LocalDate
import java.time.ZoneId
import java.util.TimeZone

/**
 * 함께 뛰기 리디자인 2차(2026-12-01) — 러닝 탭 메인 · 러닝 시작(넷) · 내 기록 · 크루 순위.
 * 시안 이름(docs/redesign/together-2026-12-01)으로 build/shots/H*.png 에 남긴다. `-Pshots=1` 로만 돈다.
 * 하단 탭은 앱 틀이 그리므로 여기서는 같은 높이의 탭 줄 모양만 둔다(빈 곳 확인용).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class HomeV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    private val zone = ZoneId.of("Asia/Seoul")
    private val now = System.currentTimeMillis()
    private val today = LocalDate.now(zone)

    private val shoe = Sneaker(
        id = 9_401, faction = Faction.FIRE, rarity = Rarity.RARE, variant = 0, level = 1, mintNumber = 1_284,
        luck = 1.0, comfort = 1.0, durability = 75, equipped = true, acquiredAt = 1_790_000_000_000L,
        server = com.stepup.android.domain.ServerStats(
            origin = "FREE", efficiencyBps = 500, comfortBps = 300, durabilityPts = 75.0, maxLevel = 20,
            status = "ACTIVE", chainState = "NONE", canWithdraw = false, upgradeCost = 0.0, repairCostPerPoint = 1.0, genesisNo = 0,
            durabilityNow = 225, durabilityMax = 300, durabilityBase = 280, repairCostPerUnit = 0.12,
        ),
        modelId = 1112, factionId = "NONE",
    )

    private val gongdeok = GeoPoint(37.5436, 126.9516)

    private fun crew(id: String, name: String, bg: Int, members: Int, area: String = "마포구", joined: Boolean = false) = CrewCard(
        id = id, name = name, imageBg = bg, area = area, lat = gongdeok.lat, lng = gongdeok.lng, memberCount = members, joined = joined,
        recruiting = true,
    )

    private val myCrew = crew("afterwork", "퇴근런 크루", 0, 25, joined = true)
    private val nearby = listOf(myCrew.copy(joined = false), crew("hangang", "한강 새벽런", 1, 48), crew("gongdeok", "공덕 점심런", 2, 8))

    private val room = CrewRoom(
        8801, "공덕 한 바퀴", "LOBBY", "u-junho", "준호", now - 600_000, 4, 0, 10,
        RoomCourse(1, "공덕 한 바퀴", 3.2, listOf(gongdeok)), mine = false, kicked = false, mode = RoomMode.TOGETHER,
        meetPlace = "공덕역 2번 출구", planAtMs = today.atTime(20, 0).atZone(zone).toInstant().toEpochMilli().let { if (it < now) it + 86_400_000L else it },
        memberNames = listOf("준호", "현우", "소라", "지연"), meetPoint = gongdeok,
    )

    private fun flash(id: Long, author: String, minutes: Long, joined: Int, cap: Int = 10, seconds: Long = 0) = Post(
        id = id, category = PostCategory.FLASH, crewId = "", author = author, title = "${author}님의 번개러닝", body = "",
        createdAt = now - 600_000, likes = 0, liked = false, commentCount = 0, mine = false, place = "", distanceKm = 0.0,
        meetAt = now + minutes * 60_000 + seconds * 1000, capacity = cap, joinedCount = joined, joined = false, remote = true,
    )

    private val flashes = listOf(flash(1, "소라", 7, 4, seconds = 42), flash(2, "준호", 13, 2, seconds = 5), flash(3, "지연", 18, 3))

    // ── 그리기 · 찍기 ──

    private fun render(dark: Boolean, font: Float, content: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, font)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(t.screen).testTag("shot-root")) { content() }
                }
            }
        }
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(4) {
            Thread.sleep(600)
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            compose.mainClock.advanceTimeBy(500)
            compose.waitForIdle()
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun save(name: String, dark: Boolean, font: Float) {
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
        for ((v, _) in ordered) v.draw(canvas)
        val suffix = (if (dark) "dark" else "light") + (if (font != 1f) "_f${(font * 100).toInt()}" else "")
        val f = File(Shots.dir, "${name}_$suffix.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath}")
    }

    private fun shot(name: String, dark: Boolean = false, font: Float = 1f, content: @Composable () -> Unit) {
        render(dark, font, content)
        save(name, dark, font)
    }

    /** 앱 틀의 하단 탭 자리(모양만) */
    @Composable
    private fun FakeTabs(selected: Int = 0) {
        val c = StepUpUi.colors
        val items = listOf(
            Icons.AutoMirrored.Filled.DirectionsRun to "러닝", Icons.Outlined.Groups to "함께 뛰기", Icons.Outlined.Hiking to "신발",
            Icons.Outlined.Inventory2 to "아이템", Icons.Outlined.AccountCircle to "내 정보",
        )
        Row(Modifier.fillMaxWidth().height(80.dp).background(c.card), verticalAlignment = Alignment.CenterVertically) {
            items.forEachIndexed { i, (icon, label) ->
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(icon, null, tint = if (i == selected) c.primary else c.secondaryLabel, modifier = Modifier.size(26.dp))
                    Text(label, fontSize = 12.sp, color = if (i == selected) c.primary else c.secondaryLabel)
                }
            }
        }
    }

    @Composable
    private fun WithTabs(content: @Composable () -> Unit) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth()) { content() }
            FakeTabs()
        }
    }

    // ── 메인 ──

    private val runnerLevel = com.stepup.android.domain.RunnerLevel(
        enabled = true, level = 3, maxLevel = 30, steps = 24_200, levelSteps = 10_000, levelFrom = 20_000, nextAt = 30_000,
        toNext = 5_800, energyMax = 6.6, energyMinutes = 24, levelEnergyMinutes = 24, nextEnergyMinutes = 26, energyCapLevel = 10,
        legacyFloor = false, badge = 0, freeBoxes = 2, giftBoxes = 0,
        rewards = com.stepup.android.domain.RunnerLevelRewards(energyMinutesPerLevel = 2, freeEveryLevel = 1, giftEvery = 5, badgeLevels = listOf(10, 20, 30)),
    )

    @Composable
    private fun Home(
        level: com.stepup.android.domain.RunnerLevel? = runnerLevel,
        earn: com.stepup.android.ui.screens.home.HomeEarnTime = com.stepup.android.ui.screens.home.HomeEarnTime(14, .58f, 24),
        steps: Int = 3_240,
        permission: Boolean = true,
    ) = WithTabs {
        Column(Modifier.fillMaxSize()) {
            com.stepup.android.ui.components.MainHeader(48.2, {}, Modifier.padding(horizontal = 20.dp), onOpenNotifications = {})
            Box(Modifier.weight(1f)) {
                com.stepup.android.ui.screens.home.HomeContent(
                    loaded = true, todaySteps = steps, goal = 6_000, hasPermission = permission, firstHome = false, running = false,
                    largeText = false, earned = 54.5, km = 5.1, weekRuns = 3, onStartRun = {}, onRequestPermission = {},
                    onOpenDetails = {}, shoe = shoe, runnerLevel = level, earnTime = earn,
                )
            }
        }
    }

    @Test fun h01_home() = shot("H_home-01_main") { Home() }
    @Test fun h01_homeDark() = shot("H_home-01_main", dark = true) { Home() }
    @Test fun h01_homeBig() = shot("H_home-01_main", font = 1.3f) { Home() }
    /** 오늘 에너지를 다 씀 — 0분 · 내일 0시에 다시 */
    @Test fun h02_empty() = shot("H_home-02_energy-empty", dark = true) {
        Home(earn = com.stepup.android.ui.screens.home.HomeEarnTime(0, 0f, 24), steps = 9_120)
    }
    /** 러너 레벨 · 에너지를 아직 모름 — 레벨 줄 없음 · "—" */
    @Test fun h03_unknown() = shot("H_home-03_unknown") {
        Home(level = null, earn = com.stepup.android.ui.screens.home.HomeEarnTime(null, 0f, null), permission = false)
    }

    // ── 러닝 시작 ──

    @Composable
    private fun Start(state: StartCrew, list: List<Post> = flashes) = WithTabs {
        RunStartMenuContent(onBack = {}, onFreeRun = {}, onGoals = {}, onDiet = null, balance = 48.2, crew = state, flashes = list, now = now)
    }

    @Test fun s01_next() = shot("H_start-01_crew-next") { Start(StartCrew.Next(myCrew, room)) }
    @Test fun s01_nextDark() = shot("H_start-01_crew-next", dark = true) { Start(StartCrew.Next(myCrew, room)) }
    @Test fun s01_nextBig() = shot("H_start-01_crew-next", font = 1.3f) { Start(StartCrew.Next(myCrew, room)) }
    @Test fun s02_noRoom() = shot("H_start-02_crew-none") { Start(StartCrew.NoRoom(myCrew)) }
    @Test fun s02_noRoomDark() = shot("H_start-02_crew-none", dark = true) { Start(StartCrew.NoRoom(myCrew)) }
    @Test fun s03_noCrew() = shot("H_start-03_no-crew") { Start(StartCrew.NoCrew(nearby), flashes.take(3)) }
    @Test fun s03_noCrewDark() = shot("H_start-03_no-crew", dark = true) { Start(StartCrew.NoCrew(nearby), flashes.take(3)) }
    @Test fun s04_first() = shot("H_start-04_first") { Start(StartCrew.FirstTime(flashes.first(), nearby.first())) }
    @Test fun s04_firstNone() = shot("H_start-04_first-none") { Start(StartCrew.FirstTime(null, nearby.first()), emptyList()) }
    @Test fun s04_firstDark() = shot("H_start-04_first", dark = true) { Start(StartCrew.FirstTime(flashes.first(), nearby.first())) }
    @Test fun s05_noFlash() = shot("H_start-02b_no-flash") { Start(StartCrew.NoRoom(myCrew), emptyList()) }

    // ── 내 기록 ──

    private val monday = mondayOf(today)

    private fun row(id: Long, day: Long, hour: Int, km: Double, sec: Long, crew: String = "", party: Int = 1) = RunRecordRow(
        id = id, startedAt = monday.plusDays(day).atTime(hour, 10).atZone(zone).toInstant().toEpochMilli(),
        endedAt = 0, durationSec = sec, distanceMeters = km * 1000, steps = 4000, uploadState = "SIGNED", hasTrack = true,
        crewId = crew, partySize = party,
    )

    private val weekRows = listOf(
        row(4, 4, 20, 4.3, 1_690, crew = "afterwork", party = 4),
        row(3, 2, 19, 5.0, 1_900, party = 5),
        row(2, 0, 7, 3.1, 1_195),
        row(1, -3, 21, 5.0, 1_842, crew = "afterwork", party = 3),
    )

    @Composable
    private fun Records() = WithTabs {
        val rows = weekRows.filter { it.startedAt >= monday.atStartOfDay(zone).toInstant().toEpochMilli() } + weekRows.last()
        RecordsContent(
            load = RecordsLoad.Ready(
                RecordPeriod.Week(monday), RecordTotals(3, 12_400.0, 4_785, 12_400.0, 4_785, 3), rows, anyRecords = true, more = false,
            ),
            period = RecordPeriod.Week(monday), zone = zone, today = monday.plusDays(4),
            crewOf = { if (it == "afterwork") RecordCrew("퇴근런 크루", 0) else null },
        )
    }

    @Test fun r01_records() = shot("H_records-01") { Records() }
    @Test fun r01_recordsDark() = shot("H_records-01", dark = true) { Records() }
    @Test fun r01_recordsBig() = shot("H_records-01", font = 1.3f) { Records() }

    // ── 크루 순위 ──

    private fun entry(id: String, name: String, rank: Int, km: Double, tint: Int, me: Boolean = false) =
        LeaderEntry(id = id, name = name, mark = name.take(1), rank = rank, metric = km, isMe = me, tint = tint)

    private val board = CrewBoard(
        period = LeaderPeriod(monday, monday.plusDays(7), "Asia/Seoul"),
        total = 5,
        top = listOf(
            entry("hangang", "한강 새벽런", 1, 210.4, 1), entry("yeouido", "여의도 나이트런", 2, 188.2, 3),
            entry("afterwork", "퇴근런 크루", 3, 142.3, 0, me = true), entry("gongdeok", "공덕 점심런", 4, 131.0, 2),
            entry("mangwon", "망원 한강런", 5, 118.6, 4),
        ),
        mine = entry("afterwork", "퇴근런 크루", 3, 142.3, 0, me = true),
        nearby = emptyList(),
    )

    @Composable
    private fun Ranking() = WithTabs {
        CrewRankContent(LeaderLoad.Ready(board), onBack = {}, onPersonal = {}, onRetry = {}, onMore = {}, loadingMore = false)
    }

    @Test fun k01_ranking() = shot("H_ranking-01") { Ranking() }
    @Test fun k01_rankingDark() = shot("H_ranking-01", dark = true) { Ranking() }
}
