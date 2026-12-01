package com.stepup.android.shots

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthSessionStore
import com.stepup.android.data.remote.AuthUser
import com.stepup.android.data.remote.CommentRow
import com.stepup.android.data.remote.CommunityApi
import com.stepup.android.data.remote.CourseApi
import com.stepup.android.data.remote.CourseRow
import com.stepup.android.data.remote.CrewApi
import com.stepup.android.data.remote.CrewChatApi
import com.stepup.android.data.remote.CrewHomeApi
import com.stepup.android.data.remote.CrewRunApi
import com.stepup.android.data.remote.HttpPoster
import com.stepup.android.data.remote.HttpResponse
import com.stepup.android.data.remote.PartyApi
import com.stepup.android.data.remote.PostRow
import com.stepup.android.data.remote.SessionHolder
import com.stepup.android.data.remote.StepUpServer
import com.stepup.android.data.remote.SupabaseAuth
import com.stepup.android.data.repo.CommunityRepository
import com.stepup.android.data.repo.CourseRepository
import com.stepup.android.data.repo.CrewCardRepository
import com.stepup.android.data.repo.CrewChatRepository
import com.stepup.android.data.repo.CrewHomeRepository
import com.stepup.android.data.repo.CrewRepository
import com.stepup.android.data.repo.CrewRunRepository
import com.stepup.android.data.repo.CrewImageStore
import com.stepup.android.domain.StoryPlace
import com.stepup.android.ui.MainScaffold
import com.stepup.android.ui.Routes
import com.stepup.android.ui.Screen
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.screens.community.chat.ChatRoutes
import com.stepup.android.domain.CrewDraftMode
import com.stepup.android.ui.screens.community.crew.CrewRoutes
import com.stepup.android.ui.screens.community.home.CrewHomeRoutes
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.util.TimeZone

/**
 * 함께 뛰기 탭의 안쪽 화면 — TogetherShotsTest 와 같은 방식(실제 MainScaffold · 저장소 · 뷰모델, 흉내 서버)으로
 * 대기실 · 러닝 만들기 · 코스 고르기 · 이야기 범위 · 장소 · 기록 첨부 · 크루 가입 · 만들기 · 관리 · 명단 · 채팅방 정보 · 공지 · 모임과 빈 상태를 찍는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/U*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class TogetherMoreShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val server = FakeServer()

    @Before fun setUp() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
    }

    /** 흉내 서버의 모양을 정한 뒤 저장소를 바꿔 끼운다 */
    private fun boot(configure: FakeServer.() -> Unit = {}) {
        server.configure()
        val context = compose.activity
        val owner = "account:$ME"
        runBlocking {
            ServiceLocator.userPrefs.setReducedMotion(true)
            ServiceLocator.userPrefs.setSounds(false)
            ServiceLocator.userPrefs.setHaptics(false)
            ServiceLocator.userPrefs.setGuideSeen()
            ServiceLocator.userPrefs.setStoryRegion(StoryPlace("여의도동", "서울특별시 영등포구", 37.5267, 126.9238))
        }
        val stepUp = StepUpServer(
            baseUrl = "https://together.test",
            apiKey = "sb_publishable_test",
            sessions = SessionHolder(auth = SupabaseAuth("https://together.test", "sb_publishable_test", server), store = SignedIn),
            http = server,
        )
        val db = ServiceLocator.database
        val crewApi = CrewApi(stepUp)
        val crews = CrewRepository(crewApi, db.crewDao(), db.crewInfoDao(), db.walkSessionDao(), ServiceLocator.rewardRepository, PartyApi(stepUp))
        swap("crewRepository", crews)
        swap(
            "courseRepository",
            CourseRepository(dao = db.courseDao(), prefs = ServiceLocator.userPrefs, rewardRepository = ServiceLocator.rewardRepository, api = CourseApi(stepUp)),
        )
        ServiceLocator.useCrewRunForTest(CrewRunRepository(api = CrewRunApi(stepUp), owner = { owner }))
        val cards = CrewCardRepository(
            api = crewApi, crews = crews,
            images = CrewImageStore(fetch = crewApi::image, dir = File(context.cacheDir, "together-more-images").apply { deleteRecursively() }),
            prefs = ServiceLocator.userPrefs, owner = { owner }, ownerFlow = flowOf(owner),
            draftDir = File(context.filesDir, "together_more_drafts").apply { deleteRecursively() },
        )
        val chat = CrewChatRepository(
            api = CrewChatApi(stepUp), crewApi = crewApi, prefs = ServiceLocator.userPrefs, owner = { owner },
            photoDir = File(context.cacheDir, "together-more-photos").apply { deleteRecursively() },
        )
        val home = CrewHomeRepository(CrewHomeApi(stepUp), owner = { owner }, onEnded = { chat.forget(it) })
        ServiceLocator.useCrewCardsForTest(cards)
        ServiceLocator.useCrewChatForTest(chat)
        ServiceLocator.useCrewHomeForTest(home)
        ServiceLocator.useCommunityForTest(
            CommunityRepository(
                api = CommunityApi(stepUp), postDao = db.postDao(), commentDao = db.commentDao(), notificationDao = db.notificationDao(),
                prefs = ServiceLocator.userPrefs, owner = { owner }, ownerFlow = flowOf(owner),
            ),
            ServiceLocator.placeSearch,
        )
        server.images["afterwork"] = asset64("crew/afterwork.png")
        server.images["sunrise"] = asset64("crew/sunrise.png")
        server.images["slowsteps"] = asset64("crew/slowsteps.png")
        runBlocking { crews.refresh() }
    }

    private fun swap(field: String, value: Any) {
        ServiceLocator::class.java.getDeclaredField(field).apply { isAccessible = true }.set(null, value)
    }

    private fun asset64(path: String): String {
        val file = listOf(File("src/androidTest/assets/$path"), File("app/src/androidTest/assets/$path")).first { it.exists() }
        return java.util.Base64.getEncoder().encodeToString(file.readBytes())
    }

    // ── 그리기 · 찍기 ──

    private fun app(route: String? = null) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(t.screen).testTag("shot-root")) {
                        ExperienceProvider {
                            if (route == null) MainScaffold(initialTab = Screen.Community) else MainScaffold(initialRoute = route)
                        }
                    }
                }
            }
        }
        settle()
    }

    private fun settle(rounds: Int = 6) {
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(1_500)
        repeat(rounds) {
            Thread.sleep(500)
            org.robolectric.shadows.ShadowLooper.idleMainLooper()
            compose.mainClock.advanceTimeBy(500)
            compose.waitForIdle()
        }
    }

    private fun has(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun tap(tag: String) {
        compose.onAllNodesWithTag(tag).onFirst().apply { runCatching { performScrollTo() } }.performClick()
        settle()
    }

    private fun tapText(text: String) {
        compose.onAllNodesWithText(text).onFirst().apply { runCatching { performScrollTo() } }.performClick()
        settle()
    }

    private fun type(tag: String, text: String) {
        compose.onAllNodesWithTag(tag).onFirst().performTextInput(text)
        settle(2)
    }

    @Suppress("UNCHECKED_CAST")
    private fun save(name: String) {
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
            canvas.save(); canvas.translate(x, y); v.draw(canvas); canvas.restore()
        }
        val f = File(Shots.dir, "${name}_light.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath} windows=${ordered.size} calls=${server.calls.distinct().joinToString()}")
    }

    // ── U1 모집 중 ──

    @Test fun u1_crewLobby() { boot(); app(Routes.room("afterwork", 8801)); settle(); save("U1_모집중_크루대기실") }

    @Test fun u1_flashLobby() { boot(); app(Routes.flashLobby(501)); settle(); save("U1_모집중_번개러닝대기실") }

    @Test fun u1_crewRoomsList() { boot(); app(Routes.crewRooms("afterwork")); save("U1_모집중_크루열린대기실") }

    @Test fun u1_roomCreate() { boot(); app(Routes.crewRoomNew("afterwork")); save("U1_모집중_크루러닝만들기") }

    @Test fun u1_roomCreateFilled() {
        boot(); app(Routes.crewRoomNew("afterwork"))
        type("crew-create-name", "목요일 공덕 한 바퀴")
        if (has("crew-create-capacity")) tap("crew-create-capacity")
        save("U1_모집중_크루러닝만들기_정원")
    }

    @Test fun u1_coursePicker() {
        boot(); app(Routes.crewRoomNew("afterwork"))
        tap("crew-create-course-set")
        save("U1_모집중_코스고르기")
        val tag = "crew-course-${FakeServer.COURSE_ID + CourseRepository.REMOTE_BASE}"
        if (has(tag)) {
            tap(tag)
            save("U1_모집중_코스상세")
            if (has("crew-course-pick")) {
                tap("crew-course-pick")
                save("U1_모집중_크루러닝만들기_코스고름")
            }
        }
    }

    @Test fun u1_courseDraw() {
        boot(); app(Routes.crewRoomNew("afterwork"))
        tap("crew-create-course-set")
        tap("crew-courses-draw")
        save("U1_모집중_지도에서직접그리기")
    }

    @Test fun u1_empty() { boot { noRooms = true; noFlash = true }; app(); save("U1_모집중_빈상태") }

    // ── U2 이야기 ──

    @Test fun u2_rangeSheet() {
        boot(); app(); tap("community-tab-stories")
        tap("stories-area")
        save("U2_이야기_범위시트")
        if (has("story-range-region")) {
            tap("story-range-region")
            save("U2_이야기_지역선택")
        }
    }

    @Test fun u2_location() { boot(); app(Routes.STORY_LOCATION); save("U2_이야기_내주변") }

    @Test fun u2_region() { boot(); app(Routes.STORY_REGION); save("U2_이야기_지역직접선택") }

    @Test fun u2_placePicker() {
        boot(); app(Routes.storyCompose())
        tap("story-compose-pick")
        save("U2_이야기_장소고르기")
    }

    @Test fun u2_attachRun() {
        boot(); app(Routes.storyCompose())
        save("U2_이야기_쓰기_기록있음")
        tap("story-record-pick")
        save("U2_이야기_기록첨부")
    }

    @Test fun u2_empty() { boot { noStories = true }; app(); tap("community-tab-stories"); save("U2_이야기_빈상태") }

    // ── U3 크루 ──

    @Test fun u3_detailUnjoined() { boot(); app(CrewRoutes.detail("sunrise")); save("U3_크루_가입전상세") }

    @Test fun u3_joinFlow() {
        boot(); app(CrewRoutes.join("sunrise"))
        save("U3_크루_가입신청")
        if (has("crew-join-message")) type("crew-join-message", "아침에 같이 달리고 싶어요.")
        tap("crew-join-send")
        save("U3_크루_가입신청보냄")
    }

    @Test fun u3_unjoinedMembers() { boot(); app(CrewRoutes.members("sunrise")); save("U3_크루_가입전크루원") }

    @Test fun u3_create() {
        boot(); app(CrewRoutes.draft(CrewDraftMode.CREATE))
        save("U3_크루_만들기1")
        type("crew-draft-name", "망원 저녁런")
        type("crew-draft-tagline", "퇴근하고 한강까지")
        tap("crew-draft-primary")
        save("U3_크루_만들기2")
        tap("crew-draft-primary")
        save("U3_크루_만들기3")
    }

    @Test fun u3_manage() { boot { owner = true }; app(CrewRoutes.manage("afterwork")); save("U3_크루_관리") }

    @Test fun u3_requests() { boot { owner = true }; app(CrewRoutes.requests("afterwork")); save("U3_크루_가입신청목록") }

    @Test fun u3_review() { boot { owner = true }; app(CrewRoutes.review("afterwork", 701)); save("U3_크루_신청검토") }

    @Test fun u3_settings() { boot { owner = true }; app(CrewRoutes.settings("afterwork")); save("U3_크루_설정") }

    @Test fun u3_ownerHome() { boot { owner = true }; app(CrewHomeRoutes.home("afterwork")); save("U3_크루_크루장홈") }

    @Test fun u3_members() { boot(); app(CrewHomeRoutes.members("afterwork")); save("U3_크루_크루원명단") }

    @Test fun u3_person() { boot(); app(CrewHomeRoutes.person("afterwork", JIYEON)); save("U3_크루_크루원프로필") }

    @Test fun u3_chatInfo() { boot(); app(ChatRoutes.info("afterwork")); save("U3_크루_채팅방정보") }

    @Test fun u3_notices() { boot(); app(ChatRoutes.notices("afterwork")); save("U3_크루_공지모음") }

    @Test fun u3_notice() { boot(); app(ChatRoutes.notice("afterwork", 61)); save("U3_크루_공지") }

    @Test fun u3_meeting() { boot(); app(CrewHomeRoutes.meeting("afterwork", MEETING_ID)); save("U3_크루_모임") }

    @Test fun u3_attendees() { boot(); app(CrewHomeRoutes.attendees("afterwork", MEETING_ID)); save("U3_크루_모임참석자") }

    @Test fun u3_week() { boot(); app(CrewHomeRoutes.week("afterwork")); save("U3_크루_주간기록") }

    @Test fun u3_level() { boot(); app(CrewHomeRoutes.level("afterwork")); save("U3_크루_레벨") }

    @Test fun u3_noCrew() { boot { joined = false }; app(); tap("community-tab-crews"); save("U3_크루_내크루없음") }

    @Test fun u3_noCrewsAtAll() { boot { joined = false; noCrews = true }; app(); tap("community-tab-crews"); save("U3_크루_목록없음") }

    // ── 흉내 서버 ──

    private object SignedIn : AuthSessionStore {
        override suspend fun load() = AuthSession(
            accessToken = "token", refreshToken = "refresh", expiresIn = 3600, expiresAt = 9_999_999_999L,
            user = AuthUser(id = ME, isAnonymous = false),
        )
        override suspend fun save(session: AuthSession) = Unit
        override suspend fun clear() = Unit
    }

    /** TogetherShotsTest 의 흉내 서버 + 대기실 · 코스 · 크루 러닝 · 가입 신청 · 크루장 */
    class FakeServer : HttpPoster {
        class Person(val id: String, val name: String, val joinedAt: String = "2026-08-03T01:00:00Z")

        class Run(val id: Long, val userId: String, val name: String, val meters: Double, val seconds: Int, val end: LocalDateTime)

        var noRooms = false
        var noFlash = false
        var noStories = false
        var noCrews = false
        var joined = true
        var owner = false

        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
        private val zone: ZoneId = ZoneId.of("Asia/Seoul")
        val images = java.util.concurrent.ConcurrentHashMap<String, String>()
        val calls = java.util.concurrent.CopyOnWriteArrayList<String>()
        private val members = mutableListOf<Person>()
        private val responses = mutableMapOf<String, String>()
        private val runs = mutableListOf<Run>()
        private val monday: LocalDate get() = LocalDate.now(zone).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        private val today: LocalDate get() = LocalDate.now(zone)
        private var applied: Long? = null

        init {
            members += Person(JUNHO, "준호", "2026-08-01T01:00:00Z")
            members += Person(ME, "도윤", "2026-09-02T01:00:00Z")
            members += Person(JIYEON, "지연", "2026-08-12T01:00:00Z")
            members += Person(MINSU, "민수")
            listOf("서연", "현우", "유진", "태훈", "소희", "지우", "하린", "태오", "수아", "민재", "예린", "도현", "시우", "서아", "준서", "하은", "지호", "채원", "건우", "다은", "은우")
                .forEachIndexed { index, name -> members += Person("u-${index + 10}", name) }
            responses[JUNHO] = "YES"
            listOf(JIYEON, MINSU, "u-10", "u-11", "u-12", "u-13", "u-14").forEach { responses[it] = "YES" }
            runs += Run(71, JIYEON, "지연", 5200.0, 2184, today.atTime(7, 15))
            runs += Run(72, JUNHO, "준호", 4800.0, 2016, today.atTime(7, 0))
            runs += Run(73, MINSU, "민수", 3400.0, 1500, today.atTime(6, 40))
            runs += Run(74, "u-11", "현우", 6000.0, 2280, monday.atTime(20, 20))
        }

        private fun iso(time: LocalDateTime): String = time.atZone(zone).toOffsetDateTime().toString()
        private fun ago(minutes: Long) = Instant.now().minusSeconds(minutes * 60).toString()
        private val leaderId get() = if (owner) ME else JUNHO
        private val leaderName get() = if (owner) "도윤" else "준호"

        // ── 글 ──
        private val posts: List<PostRow> = buildList {
            fun story(
                id: Long, author: String, title: String, body: String, place: String, address: String,
                lat: Double, lng: Double, minutes: Long, likes: Int, commentCount: Int, liked: Boolean = false, mine: Boolean = false,
            ) = PostRow(
                id = id, category = "FREE", authorId = if (mine) ME else "u-$id", author = author, title = title, body = body,
                place = place, placeAddress = address, lat = lat, lng = lng, createdAt = ago(minutes),
                likes = likes, commentCount = commentCount, liked = liked, mine = mine,
            )
            add(story(301, "민수", "여의도공원 한 바퀴, 오늘 바람이 좋아요", "\n걷다가 천천히 한 바퀴 달렸어요.",
                "여의도공원", "서울특별시 영등포구 여의공원로", 37.5261, 126.9225, 12, 8, 1))
            add(story(302, "수진", "처음으로 5km 완주했어요!", "\n느리게 뛰어도 끝까지 가니까 좋네요.\n다음 주에는 6km 도전!",
                "여의나루", "서울특별시 영등포구 여의동로", 37.5269, 126.9325, 25, 24, 3, liked = true))
            add(story(303, "하준", "여의도 한강공원에서 마포대교까지 왕복 코스 공유해요",
                "\n물 챙기세요. 편의점은 반환점 근처에 있어요.", "여의도한강공원", "서울특별시 영등포구 여의동로",
                37.5284, 126.9340, 60, 5, 0))
            add(PostRow(id = 501, category = "FLASH", authorId = "u-sora", author = "소라", title = "오늘 저녁 한강 5km 같이 달려요",
                body = "6분 30초 페이스로 편하게 달려요. 처음 오셔도 괜찮아요.\n물은 각자 챙겨 주세요.",
                place = "여의나루역 2번 출구", lat = 37.5271, lng = 126.9327, distanceKm = 5.0, meetAt = iso(today.atTime(20, 30)),
                capacity = 8, createdAt = ago(40), joinedCount = 3, commentCount = 2, likes = 4, runMode = "TOGETHER", joined = true))
            add(PostRow(id = 502, category = "FLASH", authorId = "u-hyun", author = "현수", title = "내일 아침 각자 동네에서 3km",
                body = "출근 전에 가볍게. 시간 맞춰 같이 출발해요.", distanceKm = 3.0,
                meetAt = iso(today.plusDays(1).atTime(6, 30)), capacity = 10, createdAt = ago(90), joinedCount = 6, runMode = "REMOTE"))
            add(PostRow(id = 601, category = "FREE", crewId = "afterwork", authorId = JUNHO, author = "준호", title = "이번 주 목요일 코스 바꿔요",
                body = "공덕역에서 출발해서 마포대교 찍고 돌아와요. 4km 정도예요.", createdAt = ago(35), likes = 6, commentCount = 3))
        }

        private val comments: Map<Long, List<CommentRow>> = mapOf(
            501L to listOf(
                CommentRow(4101, 501, 0, "u-ara", "아라", "늦으면 바로 따라갈게요.", ago(30)),
                CommentRow(4102, 501, 0, "u-sora", "소라", "출구 앞 편의점에서 기다릴게요.", ago(20)),
            ),
        )

        // ── 크루 ──
        private fun crewRow(
            id: String, name: String, tagline: String, note: String, leader: String, leaderId: String, area: String,
            lat: Double, lng: Double, days: Int, time: Int, distance: String, moods: List<String>, count: Int, capacity: Int,
            goal: Int?, level: Int?, weekKm: Double, runners: Int, joined: Boolean, bg: Int, owned: Boolean = false, pending: Int = 0,
            appId: Long? = null,
        ): JsonObject = buildJsonObject {
            put("id", id); put("owner_id", leaderId); put("name", name); put("monogram", name.take(1)); put("tagline", tagline)
            put("area", area); put("lat", lat); put("lng", lng); put("join_policy", "APPROVAL"); put("created_at", "2026-08-01T01:00:00Z")
            put("member_count", count); put("roster", buildJsonArray { add(JsonPrimitive(leader)) })
            put("joined", joined); put("requested", appId != null); put("pending_count", pending); put("owned", owned)
            put("leader_name", leader); put("leader_note", note)
            put("image_bg", bg); put("image_ver", 1); put("has_image", true)
            put("meet_days", days); put("meet_time", time); put("run_distance", distance)
            put("moods", JsonArray(moods.map(::JsonPrimitive))); put("capacity", capacity); put("recruiting", true)
            put("recruit_changed_at", "2026-11-27T09:00:00Z"); put("weekly_goal_km", goal); put("level", level)
            put("week_km", weekKm); put("week_runners", runners)
            put("my_application_id", appId); put("my_application_status", if (appId != null) "PENDING" else null); put("my_application_seen", false)
        }

        private fun crewRows(): List<JsonObject> = if (noCrews) emptyList() else listOf(
            crewRow("afterwork", "퇴근런", "퇴근 후\n가볍게 한 바퀴", "빠르게보다 꾸준하게.\n퇴근 후 함께 달리는 시간을 만들어요.", leaderName, leaderId,
                "공덕", 37.5446, 126.9515, 0b1010, 19 * 60 + 30, "D3_5", listOf("EASY", "BEGINNER"), members.size, 30, 160, 7, 126.0, 9, joined, 1,
                owned = owner, pending = if (owner) 2 else 0),
            crewRow("sunrise", "해뜨런", "도시가 깨기 전에, 먼저", "한강의 아침을 같이 시작해요.\n가볍게 5km를 달리고 각자의 하루로.", "서윤", "u-seoyun",
                "여의도", 37.5270, 126.9330, 0b10101, 6 * 60, "D5P", listOf("RECORD"), 18, 24, 200, 12, 162.0, 11, false, 3, appId = applied),
            crewRow("slowsteps", "천천히 걸음", "걷다가 뛰다가", "", "하린", "u-harin",
                "마포", 37.5530, 126.9290, 0b1000000, 8 * 60, "D1_3", listOf("WALK_FIRST", "BEGINNER"), 3, 10, null, null, 0.0, 0, false, 0),
        )

        private fun meetingJson(): JsonObject {
            val going = members.filter { responses[it.id] == "YES" }.sortedByDescending { it.id == JUNHO }
            return buildJsonObject {
                put("id", MEETING_ID); put("crew_id", "afterwork"); put("title", "퇴근 후, 가볍게 3km")
                put("body", "처음 오셔도 괜찮아요. 물 한 병 챙겨주세요.\n늦으시면 크루 채팅에 알려주세요.")
                put("place", "공덕역 2번 출구"); put("lat", 37.5446); put("lng", 126.9515); put("distance_km", 3.0)
                put("meet_at", iso(today.atTime(19, 30))); put("capacity", 0)
                put("host_id", JUNHO); put("host_name", "준호"); put("host_owner", !owner); put("attendees", going.size)
                put("faces", JsonArray(going.take(3).map { p -> buildJsonObject { put("user_id", p.id); put("name", p.name) } }))
                put("my_response", responses[ME]); put("open", true)
            }
        }

        private fun noticeJson(id: Long): JsonObject = buildJsonObject {
            val first = id == 61L
            put("id", id); put("crew_id", "afterwork")
            put("title", if (first) "오늘도 천천히 3km 함께 달려요" else "처음 오시는 분들께")
            put("body", if (first) "오늘 저녁 7시 30분에 만나요.\n\n공덕역 2번 출구 앞에서 출발해서\n천천히 3km를 달리고 돌아올게요." else "만나는 장소와 준비물을 확인해 주세요.")
            put("pinned", first); put("author_id", JUNHO); put("author_name", "준호")
            val at = if (first) iso(today.atTime(9, 0)) else iso(today.minusDays(5).atTime(19, 0))
            put("created_at", at); put("updated_at", at)
            if (first) put("meeting", buildJsonObject {
                put("id", MEETING_ID); put("title", "퇴근 후, 가볍게 3km"); put("place", "공덕역 2번 출구"); put("meet_at", iso(today.atTime(19, 30)))
            }) else put("meeting", JsonNull)
        }

        private fun weekJson(start: LocalDate): JsonObject {
            val thisWeek = start == monday
            val todayIndex = (today.toEpochDay() - monday.toEpochDay()).toInt()
            val days: List<Double?> = if (thisWeek) List(7) { i -> when { i > todayIndex -> null; i == 0 -> 61.2; i == todayIndex -> 64.8; else -> 0.0 } }
            else listOf(20.0, 18.0, 0.0, 28.0, 22.0, 34.0, 20.0)
            val km = days.filterNotNull().sum()
            return buildJsonObject {
                put("week_start", start.toString()); put("this_week", thisWeek); put("goal_km", 160); put("km", km)
                put("runners", if (thisWeek) 9 else 11)
                put("days", JsonArray(days.map { if (it == null) JsonNull else JsonPrimitive(it) }))
                put("members", JsonArray(listOf(Triple(JIYEON, "지연", 18.6), Triple(JUNHO, "준호", 16.2), Triple(MINSU, "민수", 14.0), Triple("u-11", "현우", 12.0)).map { (id, name, total) ->
                    buildJsonObject {
                        put("user_id", id); put("name", name); put("km", total); put("runs", 3)
                        put("last_km", 5.2); put("last_at", iso(today.atTime(7, 0)))
                    }
                }))
                put("weeks", JsonArray(listOf(monday, monday.minusDays(7), monday.minusDays(14)).map { JsonPrimitive(it.toString()) }))
            }
        }

        private fun runJson(run: Run): JsonObject = buildJsonObject {
            put("id", run.id); put("crew_id", "afterwork"); put("user_id", run.userId); put("name", run.name)
            put("distance_m", run.meters); put("duration_s", run.seconds)
            put("started_at", iso(run.end.minusSeconds(run.seconds.toLong()))); put("ended_at", iso(run.end))
        }

        private fun roomsJson(): JsonObject = buildJsonObject {
            put("server_now", Instant.now().toString()); put("capacity", 20); put("done_today", false)
            put("rooms", JsonArray(if (noRooms) emptyList() else listOf(
                buildJsonObject {
                    put("id", 8801); put("name", "퇴근 후 3km 같이"); put("status", "LOBBY"); put("host_id", JUNHO); put("host_name", "준호")
                    put("created_at", ago(12)); put("members_count", 5); put("ready_count", 3); put("capacity", 10)
                    put("course_name", "공덕 한 바퀴"); put("course_km", 3.2); put("course_rev", 1); put("course_track", track); put("mine", false)
                    put("run_mode", "TOGETHER"); put("meet_place", "공덕역 2번 출구"); put("plan_at", iso(today.atTime(19, 30)))
                    put("member_names", JsonArray(listOf("준호", "지연", "민수", "현우").map(::JsonPrimitive)))
                },
                buildJsonObject {
                    put("id", 8802); put("name", "각자 동네에서 5km"); put("status", "LOBBY"); put("host_id", JIYEON); put("host_name", "지연")
                    put("created_at", ago(30)); put("members_count", 3); put("ready_count", 1); put("capacity", 8); put("mine", false)
                    put("run_mode", "REMOTE"); put("plan_at", iso(today.atTime(21, 0)))
                },
            )))
        }

        // ── 대기실 ──
        private val track = listOf(
            37.5446 to 126.9515, 37.5458 to 126.9540, 37.5475 to 126.9556, 37.5490 to 126.9541, 37.5487 to 126.9510,
            37.5470 to 126.9490, 37.5452 to 126.9495, 37.5446 to 126.9515,
        ).joinToString(";") { "${it.first},${it.second}" }

        private fun partyMember(id: String, name: String, ready: Boolean, host: Boolean = false) = buildJsonObject {
            put("user_id", id); put("name", name); put("ready", ready); put("is_me", id == ME); put("is_host", host)
            put("seen_sec", 1); put("share", true)
        }

        private fun crewPartyJson(): JsonObject = buildJsonObject {
            put("id", 8801); put("status", "LOBBY"); put("host_id", JUNHO); put("crew_id", "afterwork")
            put("server_now", Instant.now().toString()); put("name", "퇴근 후 3km 같이"); put("created_at", ago(12))
            put("course_name", "공덕 한 바퀴"); put("course_km", 3.2); put("course_rev", 1)
            put("run_mode", "TOGETHER"); put("meet_place", "공덕역 2번 출구"); put("plan_at", iso(today.atTime(19, 30))); put("capacity", 10)
            put("members", JsonArray(listOf(
                partyMember(JUNHO, "준호", true, host = true), partyMember(JIYEON, "지연", true), partyMember(ME, "도윤", false),
                partyMember(MINSU, "민수", false), partyMember("u-11", "현우", true),
            )))
        }

        private fun flashPartyJson(): JsonObject = buildJsonObject {
            put("id", 9901); put("status", "LOBBY"); put("host_id", "u-sora"); put("flash_post_id", 501)
            put("server_now", Instant.now().toString()); put("created_at", ago(20))
            put("run_mode", "TOGETHER"); put("meet_place", "여의나루역 2번 출구"); put("plan_at", iso(today.atTime(20, 30))); put("capacity", 8)
            put("members", JsonArray(listOf(
                partyMember("u-sora", "소라", true, host = true), partyMember("u-ara", "아라", true), partyMember(ME, "도윤", false),
            )))
        }

        private fun poolJson(): JsonObject = buildJsonObject {
            put("day", today.toString()); put("total", 1240.0); put("remaining", 980.0); put("consumed", 260.0); put("contributors", 4)
            put("active_runners", 0); put("version", 3); put("as_of", Instant.now().toString())
        }

        private fun crewRunRoomJson(): JsonObject = buildJsonObject {
            put("party_id", 8801); put("crew_id", "afterwork"); put("status", "LOBBY"); put("capacity", 10); put("crew_level", 7)
            put("stamina_bonus", 0.36); put("reward_bonus", 0.12); put("members_count", 5); put("ready_count", 3)
            put("bonus_preview", buildJsonObject { put("count", 3); put("pct", 20.0); put("next_pct", 30.0) })
            put("my_contribution", 0.0); put("pool", poolJson())
            put("members", JsonArray(listOf(Triple(JUNHO, "준호", true), Triple(JIYEON, "지연", true), Triple(ME, "도윤", false), Triple(MINSU, "민수", false), Triple("u-11", "현우", true)).map { (id, n, r) ->
                buildJsonObject {
                    put("user_id", id); put("name", n); put("is_me", id == ME); put("is_host", id == JUNHO); put("ready", r)
                    put("crew_member", true); put("ran_today", false)
                    put("rarity", if (id == JIYEON) "EPIC" else "RARE"); put("shoe_level", 4); put("dur_max", 1500); put("dur_now", 1200)
                }
            }))
        }

        private fun crewRunTodayJson(): JsonObject = buildJsonObject {
            put("server_now", Instant.now().toString()); put("day", today.toString()); put("resets_at", iso(today.plusDays(1).atStartOfDay()))
            put("pool", poolJson()); put("mine", buildJsonObject { put("used_today", false) })
            put("crew_level", 7); put("run_km", 126.0); put("next_level_km", 160.0); put("stamina_bonus", 0.36); put("reward_bonus", 0.12)
        }

        // ── 가입 신청 ──
        private fun appJson(id: Long, crewId: String, userId: String, name: String, phrases: List<String>, message: String) = buildJsonObject {
            put("id", id); put("crew_id", crewId); put("user_id", userId); put("name", name); put("status", "PENDING")
            put("phrases", JsonArray(phrases.map(::JsonPrimitive))); put("message", message)
            put("created_at", ago(40)); put("decided_at", null as String?); put("seen", false)
        }

        private fun pendingApps() = listOf(
            appJson(701, "afterwork", "u-seojun", "서준", listOf("AFTERWORK"), "퇴근 후 함께 뛰고 싶어요.\n천천히, 꾸준히 같이 달려요."),
            appJson(702, "afterwork", "u-jiwoo2", "지우", listOf("BEGINNER"), "러닝이 처음인데 같이 시작하고 싶어요."),
        )

        private fun courseRows() = listOf(
            CourseRow(id = COURSE_ID, author = "준호", name = "공덕 한 바퀴", area = "마포구", distanceKm = 3.2, elevationM = 12, track = track,
                runCount = 24, createdAt = "2026-11-10T09:00:00Z", likes = 8),
            CourseRow(id = COURSE_ID + 1, author = "지연", name = "여의도공원 순환", area = "영등포구", distanceKm = 2.5, elevationM = 3,
                track = "37.5261,126.9225;37.5285,126.9245;37.5270,126.9270;37.5245,126.9250;37.5261,126.9225",
                runCount = 41, createdAt = "2026-11-02T09:00:00Z", likes = 15),
        )

        private val chatLines = listOf(
            Triple(JUNHO, "준호", "오늘은 공덕역 2번 출구에서 만나요. 7시 30분에 출발해요!"),
            Triple(JIYEON, "지연", "저도 오늘 함께할게요!"),
            Triple(ME, "도윤", "저는 바로 앞이라 먼저 가 있을게요"),
        )

        private fun ok(body: Any): HttpResponse = HttpResponse(200, body.toString())
        private fun posts(list: List<PostRow>) = HttpResponse(200, json.encodeToString(ListSerializer(PostRow.serializer()), list))

        private fun visiblePosts() = posts.filter {
            !(noFlash && it.category == "FLASH") && !(noStories && it.category != "FLASH")
        }

        override suspend fun get(url: String, headers: Map<String, String>): HttpResponse {
            calls += "GET " + url.substringAfterLast("/").substringBefore("?")
            return when {
                "/crew_feed" in url -> {
                    val id = Regex("[?&]id=eq\\.([^&]+)").find(url)?.groupValues?.get(1)
                    ok(JsonArray(crewRows().filter { id == null || it["id"]!!.jsonPrimitive.content == id }))
                }
                "/crew_images" in url -> {
                    val id = Regex("crew_id=eq\\.([^&]+)").find(url)?.groupValues?.get(1)
                    val data = id?.let { images[it] }
                    HttpResponse(200, if (data == null) "[]" else """[{"data":"$data"}]""")
                }
                "/course_feed" in url -> HttpResponse(200, json.encodeToString(ListSerializer(CourseRow.serializer()), courseRows()))
                "/post_feed" in url -> {
                    val id = Regex("[?&]id=eq\\.(\\d+)").find(url)?.groupValues?.get(1)?.toLong()
                    val crew = Regex("crew_id=eq\\.([^&]+)").find(url)?.groupValues?.get(1)
                    when {
                        id != null -> posts(posts.filter { it.id == id })
                        crew != null -> posts(posts.filter { it.crewId == crew })
                        "mine=is.true" in url -> posts(posts.filter { it.mine })
                        else -> posts(visiblePosts().filter { it.crewId == null })
                    }
                }
                "/comment_feed" in url -> {
                    val id = Regex("post_id=eq\\.(\\d+)").find(url)!!.groupValues[1].toLong()
                    HttpResponse(200, json.encodeToString(ListSerializer(CommentRow.serializer()), comments[id].orEmpty()))
                }
                "/flash_roster" in url -> ok(JsonArray(listOf("소라" to "u-sora", "아라" to "u-ara", "도윤" to ME).mapIndexed { i, (n, id) ->
                    buildJsonObject { put("user_id", id); put("name", n); put("is_host", i == 0); put("is_me", id == ME) }
                }))
                else -> HttpResponse(200, "[]")
            }
        }

        override suspend fun post(url: String, body: String, headers: Map<String, String>): HttpResponse {
            val name = url.substringAfterLast("/rpc/")
            calls += name
            val args = runCatching { json.parseToJsonElement(body).jsonObject }.getOrDefault(JsonObject(emptyMap()))
            fun text(key: String) = args[key]?.takeIf { it !is JsonNull }?.jsonPrimitive?.content
            fun long(key: String) = args[key]?.takeIf { it !is JsonNull }?.jsonPrimitive?.longOrNull
            val role = if (owner) "OWNER" else "MEMBER"
            return when (name) {
                "party_rooms" -> if (text("p_crew") == "afterwork") ok(roomsJson()) else ok(buildJsonObject {
                    put("server_now", Instant.now().toString()); put("rooms", JsonArray(emptyList()))
                })
                "party_join" -> ok(long("p_party") ?: 8801)
                "party_open" -> ok(if (text("p_post") != null) 9901 else 8801)
                "party_state" -> ok(if (long("p_party") == 9901L) flashPartyJson() else crewPartyJson())
                "party_course" -> ok(buildJsonObject { put("course_rev", 1); put("course_name", "공덕 한 바퀴"); put("course_km", 3.2); put("course_track", track) })
                "party_share", "party_ready", "party_leave", "party_ping" -> HttpResponse(204, "")
                "crew_run_today" -> ok(crewRunTodayJson())
                "crew_run_room" -> ok(crewRunRoomJson())
                "crew_home" -> ok(buildJsonObject {
                    put("crew_id", "afterwork"); put("role", role); put("owner_id", leaderId)
                    put("member_count", members.size); put("unread", 3)
                    put("meeting", meetingJson())
                    put("week", buildJsonObject { put("week_start", monday.toString()); put("km", 126.0); put("runners", 9); put("goal_km", 160) })
                    put("notice", noticeJson(61))
                })
                "crew_meeting" -> ok(meetingJson())
                "crew_meeting_attendees" -> ok(JsonArray(members.filter { responses[it.id] == "YES" }.map { p ->
                    buildJsonObject { put("user_id", p.id); put("name", p.name); put("host", p.id == JUNHO); put("owner", p.id == leaderId) }
                }))
                "crew_meetings_upcoming" -> ok(JsonArray(listOf(meetingJson())))
                "crew_week" -> ok(weekJson(text("p_week")?.let(LocalDate::parse) ?: monday))
                "crew_runs" -> ok(JsonArray(runs.sortedByDescending { it.end }.map { runJson(it) }))
                "crew_member_last_run" -> runs.filter { it.userId == text("p_user") }.maxByOrNull { it.end }?.let { ok(runJson(it)) } ?: ok("null")
                "crew_roster" -> if (text("p_crew") == "sunrise") ok(JsonArray(listOf("u-seoyun" to "서윤", "u-a" to "가람", "u-b" to "나래", "u-c" to "다온").mapIndexed { i, (id, n) ->
                    buildJsonObject {
                        put("user_id", id); put("name", n); put("role", if (i == 0) "OWNER" else "MEMBER")
                        put("joined_at", "2026-08-01T01:00:00Z"); put("week_km", 20.0 - i * 4); put("week_runs", 3 - i % 3)
                    }
                })) else ok(JsonArray(members.sortedByDescending { it.id == leaderId }.map { p ->
                    buildJsonObject {
                        put("user_id", p.id); put("name", p.name); put("role", if (p.id == leaderId) "OWNER" else "MEMBER")
                        put("joined_at", p.joinedAt); put("week_km", if (p.id == JIYEON) 18.6 else 0.0); put("week_runs", if (p.id == JIYEON) 3 else 0)
                    }
                }))
                "crew_person" -> {
                    val user = text("p_user").orEmpty()
                    val app = pendingApps().firstOrNull { it["user_id"]!!.jsonPrimitive.content == user }
                    val member = members.firstOrNull { it.id == user }
                    ok(buildJsonObject {
                        put("user_id", user)
                        put("name", member?.name ?: app?.get("name")?.jsonPrimitive?.content.orEmpty())
                        put("role", when { user == leaderId -> "OWNER"; member != null -> "MEMBER"; app != null -> "APPLICANT"; else -> "NONE" })
                        put("joined_at", member?.joinedAt)
                        put("week_km", if (user == JIYEON) 18.6 else 0.0)
                        if (app != null) put("application", buildJsonObject {
                            put("id", app["id"]!!); put("phrases", app["phrases"]!!); put("message", app["message"]!!); put("created_at", ago(40))
                        })
                    })
                }
                "crew_level" -> ok(buildJsonObject {
                    put("level", 7); put("week_km", 126.0); put("week_runners", 9); put("member_count", members.size)
                    put("run_km", 412.0); put("next_level_km", 480.0); put("stamina_bonus", 0.36); put("reward_bonus", 0.12)
                    put("levels", JsonArray((1..10).map { lv ->
                        buildJsonObject { put("level", lv); put("km", (lv - 1) * (lv - 1) * 10.0); put("stamina", (lv - 1) * 0.06); put("reward", (lv - 1) * 0.02) }
                    }))
                })
                "crew_pending_applications" -> ok(JsonArray(if (owner) pendingApps() else emptyList()))
                "crew_application" -> {
                    val id = long("p_application") ?: 0
                    ok(pendingApps().firstOrNull { it["id"]!!.jsonPrimitive.longOrNull == id }
                        ?: appJson(id, "sunrise", ME, "도윤", listOf("MORNING"), "아침에 같이 달리고 싶어요."))
                }
                "crew_apply" -> {
                    applied = 905
                    ok(buildJsonObject { put("result", "PENDING"); put("application_id", 905); put("duplicate", false) })
                }
                "crew_application_seen" -> HttpResponse(204, "")
                "crew_chat_rooms" -> ok(JsonArray(if (!joined) emptyList() else listOf(buildJsonObject {
                    put("crew_id", "afterwork"); put("name", "퇴근런"); put("image_bg", 1); put("image_ver", 1); put("has_image", true)
                    put("owner_id", leaderId); put("role", role); put("member_count", members.size); put("unread", 3)
                    put("created_at", "2026-08-01T01:00:00Z")
                })))
                "crew_chat_sync" -> ok(buildJsonObject {
                    put("room", buildJsonObject {
                        put("crew_id", "afterwork"); put("name", "퇴근런"); put("image_bg", 1); put("image_ver", 1); put("has_image", true)
                        put("owner_id", leaderId); put("role", role); put("member_count", members.size)
                        put("last_rev", chatLines.size); put("notify", true); put("notice_count", 2); put("pinned", noticeJson(61)); put("my_read_seq", chatLines.size)
                    })
                    put("messages", JsonArray(chatLines.mapIndexed { i, (author, authorName, text) ->
                        val id = i + 1L
                        buildJsonObject {
                            put("id", id); put("seq", id); put("rev", id); put("author_id", author); put("author_name", authorName)
                            put("kind", "TEXT"); put("state", "VISIBLE"); put("body", text); put("has_image", false)
                            put("can_delete", author == ME); put("created_at", iso(today.atTime(18, 40 + i * 3)))
                        }
                    }))
                    put("reset", true); put("last_rev", chatLines.size)
                })
                "crew_chat_history" -> ok("[]")
                "crew_chat_read" -> ok(chatLines.size)
                "crew_chat_notices" -> ok(JsonArray(listOf(noticeJson(61), noticeJson(60))))
                "crew_chat_notice" -> ok(noticeJson(long("p_notice") ?: 61))
                "story_runs" -> ok(buildJsonObject {
                    put("today", today.toString()); put("total", 12); put("voided", 0); put("last_ended_at", iso(today.atTime(7, 32)))
                    put("runs", JsonArray(listOf(
                        Triple(9001L, today.atTime(7, 32), 5230 to 1840), Triple(9002L, today.minusDays(1).atTime(20, 10), 3120 to 1190),
                        Triple(9003L, today.minusDays(3).atTime(6, 50), 7040 to 2610),
                    ).map { (id, end, dm) ->
                        buildJsonObject {
                            put("id", id); put("started_at", iso(end.minusSeconds(dm.second.toLong()))); put("ended_at", iso(end))
                            put("distance_m", dm.first); put("duration_s", dm.second); put("day", end.toLocalDate().toString())
                            put("route", "37.5261,126.9225;37.5270,126.9260;37.5284,126.9300;37.5269,126.9325")
                        }
                    }))
                })
                else -> HttpResponse(404, """{"message":"unknown $name"}""")
            }
        }

        companion object {
            const val COURSE_ID = 41L
        }
    }

    companion object {
        private const val ME = "u-doyun"
        private const val JUNHO = "u-junho"
        private const val MINSU = "u-minsu"
        private const val JIYEON = "u-jiyeon"
        private const val MEETING_ID = 501L
    }
}
