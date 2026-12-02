package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewDistance
import com.stepup.android.domain.CrewMood
import com.stepup.android.domain.CrewRoom
import com.stepup.android.domain.CrewRooms
import com.stepup.android.domain.CrewSchedule
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RoomCourse
import com.stepup.android.domain.RoomMode
import com.stepup.android.domain.RunCourse
import com.stepup.android.domain.StoryPlace
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.community.CrewTabFind
import com.stepup.android.ui.screens.community.CrewTabMine
import com.stepup.android.ui.screens.community.crew.CrewDetailFooterV3
import com.stepup.android.ui.screens.community.crew.CrewDetailV3Content
import com.stepup.android.ui.screens.community.crew.CrewJoinSheetV3
import com.stepup.android.ui.screens.community.crew.CrewMakeV3Content
import com.stepup.android.ui.screens.community.crew.rememberCrewWords
import com.stepup.android.ui.screens.walk.CrewCalendarSheet
import com.stepup.android.ui.screens.walk.CrewCancelledDialog
import com.stepup.android.ui.screens.walk.CrewChoice
import com.stepup.android.ui.screens.walk.CrewChoiceSheet
import com.stepup.android.ui.screens.walk.CrewCourseDrawContent
import com.stepup.android.ui.screens.walk.CrewLobbyV3
import com.stepup.android.ui.screens.walk.CrewLobbyV3Actions
import com.stepup.android.ui.screens.walk.CrewMeetCoursePickerContent
import com.stepup.android.ui.screens.walk.CrewMeetRoomFrame
import com.stepup.android.ui.screens.walk.CrewMeetSetupContent
import com.stepup.android.ui.screens.walk.CrewMissedPage
import com.stepup.android.ui.screens.walk.CrewOpenPickContent
import com.stepup.android.ui.screens.walk.CrewOpenedContent
import com.stepup.android.ui.screens.walk.CrewPlacePickerContent
import com.stepup.android.ui.screens.walk.CrewRoomPreviewContent
import com.stepup.android.ui.screens.walk.CrewTimeSheet
import com.stepup.android.ui.screens.walk.MeetPlace
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.LocalDate
import java.util.TimeZone

/**
 * 함께 뛰기 리디자인(2026-12-01) 크루 화면 — 크루 달리기 열기 · 대기실 · 방 · 크루 탭 · 크루 보기 · 만들기.
 * 시안 이름(docs/redesign/together-2026-12-01)으로 build/shots/C*.png 에 남긴다. `-Pshots=1` 로만 돈다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class CrewV3ShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Before fun only() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    private val now = System.currentTimeMillis()
    private val today = LocalDate.now()
    private val gongdeok = GeoPoint(37.5436, 126.9516)
    private val track = listOf(
        37.5446 to 126.9515, 37.5458 to 126.9540, 37.5475 to 126.9556, 37.5490 to 126.9541, 37.5487 to 126.9510,
        37.5470 to 126.9490, 37.5452 to 126.9495, 37.5446 to 126.9515,
    ).map { GeoPoint(it.first, it.second) }
    private val course = RoomCourse(1, "공덕 한 바퀴", 3.2, track)

    private val crew = CrewCard(
        id = "afterwork", name = "퇴근런 크루", tagline = "퇴근하고 공덕역에서 같이 달려요.",
        leaderNote = "처음이어도 괜찮아요. 6분대 페이스로 천천히 갑니다.", leaderName = "준호", leaderId = "u-junho", imageBg = 0,
        area = "마포구", lat = gongdeok.lat, lng = gongdeok.lng, schedule = CrewSchedule(0b1010, 20 * 60), distance = CrewDistance.D3_5,
        moods = listOf(CrewMood.EASY, CrewMood.BEGINNER), memberCount = 25, capacity = 30, level = 3, weekKm = 142.0, weekRunners = 9,
        goalKm = 160,
    )

    private fun member(id: String, name: String, ready: Boolean = false, host: Boolean = false, me: Boolean = false, goal: Int? = null) =
        PartyMember(id = id, name = name, ready = ready, isMe = me, isHost = host, seenSec = 1, goalKm = goal)

    private val remoteParty = PartyState(
        phase = PartyPhase.LOBBY, partyId = 9, crewId = "afterwork", crewName = "퇴근런 크루", roomName = "준호님의 크루 달리기",
        roomMode = RoomMode.REMOTE, planAtLocal = now + 134_000, roomCreatedAt = now - 466_000, capacity = 20, autoStart = true,
        members = listOf(
            member("u-junho", "준호", ready = true, host = true, goal = 5), member("u-me", "도윤", me = true, goal = 5),
            member("u-sora", "소라", ready = true, goal = 10), member("u-hyun", "현우", goal = 3), member("u-ji", "지연", ready = true, goal = 7),
        ),
    )

    private fun meetParty(left: Long, host: Boolean = false, readyAll: Boolean = false) = PartyState(
        phase = PartyPhase.LOBBY, partyId = 8801, crewId = "afterwork", crewName = "퇴근런 크루", roomName = "공덕 한 바퀴",
        roomMode = RoomMode.TOGETHER, planAtLocal = now + left, roomCreatedAt = now - 600_000, capacity = 10,
        meetPlace = "공덕역 2번 출구", meetPoint = gongdeok, course = course, courseRev = 1, courseSeenRev = 1,
        members = listOf(
            member("u-junho", "준호", ready = true, host = !host), member("u-sora", "소라", ready = true), member("u-hyun", "현우", ready = true),
            member("u-ji", "지연", ready = true), member("u-minsu", "민수", ready = readyAll), member("u-me", "도윤", ready = host, me = true, host = host),
        ),
    )

    private val rooms = listOf(
        CrewRoom(8801, "공덕 한 바퀴", "LOBBY", "u-junho", "준호", now - 600_000, 4, 0, 10, course, mine = false, kicked = false,
            mode = RoomMode.TOGETHER, meetPlace = "공덕역 2번 출구", planAtMs = now + 100 * 60_000, memberNames = listOf("준호", "소라", "현우", "지연"),
            meetPoint = gongdeok),
        CrewRoom(8802, "준호님의 크루 달리기", "LOBBY", "u-ji", "지연", now - 60_000, 2, 1, 20, null, mine = false, kicked = false,
            mode = RoomMode.REMOTE, planAtMs = now + 9 * 60_000, memberNames = listOf("지연", "민수")),
        CrewRoom(8803, "경의선숲길 왕복", "LOBBY", "u-sora", "소라", now - 3_600_000, 6, 0, 20,
            RoomCourse(2, "경의선숲길 왕복", 5.0, track), mine = false, kicked = false, mode = RoomMode.TOGETHER, meetPlace = "공덕역 5번 출구",
            planAtMs = now + 4 * 86_400_000L, memberNames = listOf("소라", "하나", "유진")),
    )

    private val actions = CrewLobbyV3Actions({}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {})

    // ── 그리기 · 찍기 ──

    private fun render(dark: Boolean, content: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(t.screen).testTag("shot-root")) { content() }
                }
            }
        }
        settle()
    }

    private fun settle() {
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(5) {
            Thread.sleep(800)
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

    private val crewChoice = CrewChoice("afterwork", "퇴근런 크루", "퇴", 25, 0)

    @Composable
    private fun Pick() = CrewOpenPickContent(crewChoice, multi = true, busy = false, problem = null, meetCenter = gongdeok, onBack = {}, onCrew = {}, onMeet = {}, onRemote = {})

    @Composable
    private fun Setup() = CrewMeetSetupContent(
        place = MeetPlace("공덕역 2번 출구", gongdeok), course = course, day = today, minuteOfDay = 20 * 60 + 30, capacity = 10, center = gongdeok,
        busy = false, problem = null, onBack = {}, onPlace = {}, onCourse = {}, onDay = {}, onCalendar = {}, onTime = {}, onCapacity = {}, onOpen = {},
        nowMs = now - 24 * 3_600_000L,
    )

    // ── 크루 달리기 열기 ──

    @Test fun c01_pick() = shot("C_crewopen-01_pick") { Pick() }
    @Test fun c01_pickDark() = shot("C_crewopen-01_pick", dark = true) { Pick() }
    @Test fun c02_remoteLobby() = shot("C_crewopen-02_remote") {
        CrewLobbyV3(remoteParty, "퇴근런 크루", canNotify = true, actions = actions, room = null, crewToday = null, shoes = emptyList(),
            shoeFailed = false, courseFailed = false, nowMs = now)
    }
    @Test fun c02_remoteLobbyDark() = shot("C_crewopen-02_remote", dark = true) {
        CrewLobbyV3(remoteParty, "퇴근런 크루", canNotify = true, actions = actions, room = null, crewToday = null, shoes = emptyList(),
            shoeFailed = false, courseFailed = false, nowMs = now)
    }
    @Test fun c03_setup() = shot("C_crewopen-03_meet") { Setup() }
    @Test fun c03_setupDark() = shot("C_crewopen-03_meet", dark = true) { Setup() }
    @Test fun m01_place() = shot("C_meet-01_place") {
        CrewPlacePickerContent(
            focus = gongdeok, mapKey = 0, query = "", centered = StoryPlace("공덕역 2번 출구", "서울 마포구 마포대로 92", gongdeok.lat, gongdeok.lng),
            results = listOf(
                StoryPlace("공덕역 5번 출구", "서울 마포구 마포대로 100", 37.5440, 126.9520),
                StoryPlace("경의선숲길 공덕 입구", "서울 마포구 신공덕동", 37.5465, 126.9530),
            ),
            picked = null, onQuery = {}, onCenter = {}, onResult = {}, onBack = {}, onPick = {},
        )
    }
    @Test fun m02_course() = shot("C_meet-02_course") {
        CrewMeetCoursePickerContent(
            current = null,
            courses = listOf(
                RunCourse(41, "공덕 한 바퀴", "마포구", 3.2, 12, track, "준호", false, true, 8, false, 12, 0),
                RunCourse(42, "경의선숲길 왕복", "마포구", 5.0, 4, track.reversed(), "소라", false, true, 3, false, 8, 0),
                RunCourse(43, "효창공원 두 바퀴", "용산구", 2.6, 6, track.take(5), "지연", false, true, 2, false, 5, 0),
            ),
            onBack = {}, onDraw = {}, onPick = {},
        )
    }
    @Test fun m03_draw() = shot("C_meet-03_draw") {
        CrewCourseDrawContent(points = track.take(6), here = gongdeok, center = gongdeok, onAdd = {}, onUndo = {}, onLoop = {}, onClear = {}, onBack = {}, onUse = {})
    }
    @Test fun m04_calendar() = shot("C_meet-04_calendar") {
        Setup()
        CrewCalendarSheet(selected = today.plusDays(4), onPick = {}, onDismiss = {})
    }
    @Test fun m05_time() = shot("C_meet-05_time") {
        Setup()
        CrewTimeSheet(minuteOfDay = 20 * 60, onPick = {}, onDismiss = {})
    }
    @Test fun m06_crewPick() = shot("C_meet-06_crew_pick") {
        Pick()
        CrewChoiceSheet(
            listOf(crewChoice, CrewChoice("dawn", "한강 새벽런", "한", 48, 1), CrewChoice("stepup", "스텝업 러닝회", "스", 12, 2)),
            selected = "afterwork", onPick = {}, onDismiss = {},
        )
    }
    @Test fun m07_opened() = shot("C_meet-07_opened") {
        CrewOpenedContent("퇴근런 크루", MeetPlace("공덕역 2번 출구", gongdeok), course, now + 3_600_000, 10, onClose = {}, onRoom = {}, shareText = "")
    }

    // ── 방 ──

    @Test fun m08_preview() = shot("C_meet-08_room_before_join") {
        CrewRoomPreviewContent(rooms[0], "퇴근런 크루", gongdeok, now, doneToday = false, onBack = {}, onJoin = {})
    }
    @Test fun m08_previewDark() = shot("C_meet-08_room_before_join", dark = true) {
        CrewRoomPreviewContent(rooms[0], "퇴근런 크루", gongdeok, now, doneToday = false, onBack = {}, onJoin = {})
    }
    @Test fun m09_joined() = shot("C_meet-09_room_joined") {
        CrewLobbyV3(meetParty(100 * 60_000L).copy(members = meetParty(0).members.map { it.copy(ready = false) }), "퇴근런 크루", true, actions, null, null,
            emptyList(), false, false, nowMs = now)
    }
    @Test fun m10_full() = shot("C_meet-10_room_full") {
        CrewRoomPreviewContent(rooms[0].copy(members = 10, memberNames = listOf("준호", "소라", "현우", "지연")), "퇴근런 크루", gongdeok, now,
            doneToday = false, onBack = {}, onJoin = {})
    }
    @Test fun m11_hostMenu() {
        render(false) {
            CrewLobbyV3(meetParty(100 * 60_000L, host = true), "퇴근런 크루", true, actions, null, null, emptyList(), false, false, nowMs = now)
        }
        compose.onAllNodesWithTag("crew3-room-menu-open")[0].performClick()
        settle()
        save("C_meet-11_host_menu", false)
    }
    @Test fun m13_site() = shot("C_meet-13_site_lobby") {
        CrewLobbyV3(meetParty(462_000L), "퇴근런 크루", true, actions, null, null, emptyList(), false, false, nowMs = now)
    }
    @Test fun m13_siteDark() = shot("C_meet-13_site_lobby", dark = true) {
        CrewLobbyV3(meetParty(462_000L), "퇴근런 크루", true, actions, null, null, emptyList(), false, false, nowMs = now)
    }
    @Test fun m14_siteHost() = shot("C_meet-14_site_lobby_host") {
        CrewLobbyV3(meetParty(462_000L, host = true), "퇴근런 크루", true, actions, null, null, emptyList(), false, false, nowMs = now)
    }
    @Test fun m16_missed() = shot("C_meet-16_missed") {
        CrewMissedPage(
            meetParty(0).copy(partyId = null, problem = PartyProblem.MISSED_START, startsAtLocal = now - 7 * 60_000),
            now, onBack = {}, onSolo = {}, onCrewHome = {},
        )
    }
    @Test fun m17_cancelled() = shot("C_meet-17_cancelled") {
        val p = meetParty(100 * 60_000L)
        CrewMeetRoomFrame(
            "퇴근런 크루", 10, p.members.map { it.id }, p.members.map { it.name }, p.members.size, "준호", false, true, gongdeok, p.meetPlace,
            course, p.planAtLocal, now, {}, null, null, null, {}, primary = {}, tag = "x",
        )
        CrewCancelledDialog("준호", "오늘 오후 8:00, 공덕역 2번 출구", onOk = {})
    }
    @Test fun m18_handover() {
        var party by mutableStateOf(meetParty(100 * 60_000L))
        render(false) { CrewLobbyV3(party, "퇴근런 크루", true, actions, null, null, emptyList(), false, false, nowMs = now) }
        party = party.copy(members = party.members.filterNot { it.id == "u-junho" }.map { if (it.id == "u-ji") it.copy(isHost = true) else it })
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(600)
        compose.waitForIdle()
        save("C_meet-18_host_left", false)
    }

    // ── 크루 탭 · 크루 ──

    @Composable
    private fun Mine() = CrewTabMine(
        crew.copy(joined = true), multi = true, rooms = CrewRooms(rooms, 20, false), roomsFailed = false,
        onHome = {}, onChoose = {}, onFind = {}, onOpenRun = {}, onOpenRoom = {},
    )

    @Composable
    private fun Find() = CrewTabFind(
        crews = listOf(
            crew,
            crew.copy(id = "dawn", name = "한강 새벽런", imageBg = 1, memberCount = 48, weekKm = 210.0, recruiting = false),
            crew.copy(id = "forest", name = "경의선숲길 러너스", imageBg = 2, area = "용산구", memberCount = 12, weekKm = 38.0),
            crew.copy(id = "lunch", name = "공덕 점심런", imageBg = 3, memberCount = 8, weekKm = 21.5),
        ),
        loading = false, failed = false, area = "마포구", near = true, recruitingOnly = false,
        onNear = {}, onNationwide = {}, onRecruiting = {}, onOpen = {}, onCreate = {}, onMine = null, onRetry = {},
    )

    @Test fun t07_mine() = shot("C_crew-07_tab") { Mine() }
    @Test fun t07_mineDark() = shot("C_crew-07_tab", dark = true) { Mine() }
    @Test fun t01_find() = shot("C_crew-01_find") { Find() }
    @Test fun t01_findDark() = shot("C_crew-01_find", dark = true) { Find() }

    @Composable
    private fun Detail(card: CrewCard, onApply: () -> Unit = {}) = CrewDetailV3Content(
        card = card, words = rememberCrewWords(), onBack = {}, onMore = {}, onMembers = {}, activity = null, banner = null,
        footer = { CrewDetailFooterV3(card, busy = false, onApply = onApply, onJoinNow = {}, onPending = {}, onMembers = {}, onManage = {}) },
    )

    @Test fun d02_view() = shot("C_crew-02_view") { Detail(crew) }
    @Test fun d02_viewDark() = shot("C_crew-02_view", dark = true) { Detail(crew) }
    @Test fun d03_join() = shot("C_crew-03_join_request") {
        Detail(crew)
        CrewJoinSheetV3("퇴근런 크루", "회사가 공덕이라 퇴근하고 같이 뛰고 싶어요! 5km 정도 달려요", {}, busy = false, failed = false, onSend = {}, onDismiss = {})
    }
    @Test fun d04_waiting() = shot("C_crew-04_join_waiting") { Detail(crew.copy(requested = true, myApplicationId = 905)) }
    @Test fun d04_waitingDark() = shot("C_crew-04_join_waiting", dark = true) { Detail(crew.copy(requested = true, myApplicationId = 905)) }
    @Test fun d04_waitingBottomDark() {
        render(true) { Detail(crew.copy(requested = true, myApplicationId = 905)) }
        compose.onNodeWithTag("crew-detail-members").performScrollTo()
        settle()
        save("C_crew-04_join_waiting_bottom", true)
    }
    @Test fun d05_make() = shot("C_crew-05_make") {
        CrewMakeV3Content(bg = 0, name = "새벽 한강 러너스", intro = "", open = true, busy = false, failed = false,
            onBg = {}, onName = {}, onIntro = {}, onOpen = {}, onBack = {}, onCreate = {})
    }
}

