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
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthSessionStore
import com.stepup.android.data.remote.AuthUser
import com.stepup.android.data.remote.CommentRow
import com.stepup.android.data.remote.CommunityApi
import com.stepup.android.data.remote.CrewApi
import com.stepup.android.data.remote.CrewChatApi
import com.stepup.android.data.remote.CrewHomeApi
import com.stepup.android.data.remote.HttpPoster
import com.stepup.android.data.remote.HttpResponse
import com.stepup.android.data.remote.PartyApi
import com.stepup.android.data.remote.PostRow
import com.stepup.android.data.remote.SessionHolder
import com.stepup.android.data.remote.StepUpServer
import com.stepup.android.data.remote.SupabaseAuth
import com.stepup.android.data.repo.CommunityRepository
import com.stepup.android.data.repo.CrewCardRepository
import com.stepup.android.data.repo.CrewChatRepository
import com.stepup.android.data.repo.CrewHomeRepository
import com.stepup.android.data.repo.CrewImageStore
import com.stepup.android.data.repo.CrewRepository
import com.stepup.android.domain.StoryPlace
import com.stepup.android.ui.MainScaffold
import com.stepup.android.ui.Routes
import com.stepup.android.ui.Screen
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.screens.community.chat.ChatRoutes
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
 * 함께 뛰기 탭 — 실제 앱 화면(MainScaffold)을 흉내 낸 서버 하나로 돌려 찍는다. 저장소 · 뷰모델 · 화면은 실제 코드다.
 * 자료는 기기 검사(CrewHomeDesignTest · CommunityStoriesTest · CrewCardsDesignTest)의 흉내 서버와 같은 모양.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/T*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class TogetherShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val server = FakeTogetherServer()

    @Before fun setUp() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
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
        // 크루 저장소는 기기 검사용 바꾸기 길이 없다 — 검사에서만 필드를 바꾼다
        ServiceLocator::class.java.getDeclaredField("crewRepository").apply { isAccessible = true }.set(null, crews)
        val cards = CrewCardRepository(
            api = crewApi, crews = crews,
            images = CrewImageStore(fetch = crewApi::image, dir = File(context.cacheDir, "together-images").apply { deleteRecursively() }),
            prefs = ServiceLocator.userPrefs, owner = { owner }, ownerFlow = flowOf(owner),
            draftDir = File(context.filesDir, "together_drafts").apply { deleteRecursively() },
        )
        val chat = CrewChatRepository(
            api = CrewChatApi(stepUp), crewApi = crewApi, prefs = ServiceLocator.userPrefs, owner = { owner },
            photoDir = File(context.cacheDir, "together-photos").apply { deleteRecursively() },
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

    private fun asset64(path: String): String {
        val file = listOf(File("src/androidTest/assets/$path"), File("app/src/androidTest/assets/$path")).first { it.exists() }
        return java.util.Base64.getEncoder().encodeToString(file.readBytes())
    }

    // ── 그리기 · 찍기 ──

    private fun app(dark: Boolean = false, route: String? = null, width: Int = 393, fontScale: Float = 1f) {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, fontScale)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(width.dp, 852.dp).background(t.screen).testTag("shot-root")) {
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

    private fun tap(tag: String) {
        compose.onAllNodesWithTag(tag).onFirst().performClick()
        settle()
    }

    @Suppress("UNCHECKED_CAST")
    private fun save(name: String, dark: Boolean = false) {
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
        val f = File(Shots.dir, "${name}_${if (dark) "dark" else "light"}.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath} windows=${ordered.size} calls=${server.calls.distinct().joinToString()}")
    }

    // ── 화면 ──

    @Test fun t01_meetups() { app(); save("T01_모집중") }

    @Test fun t01_meetupsDark() { app(dark = true); save("T01_모집중", dark = true) }

    /** 모집 중을 아래로 — 번개러닝 목록 */
    @Test fun t01b_meetupsScrolled() {
        app()
        compose.onNodeWithTag("community-meetups").performTouchInput { swipeUp(startY = bottom - 10f, endY = top + 10f) }
        settle()
        save("T01b_모집중_아래")
    }

    @Test fun t02_createPicker() { app(); tap("together-create"); save("T02_함께뛰기만들기") }

    @Test fun t03_stories() { app(); tap("community-tab-stories"); save("T03_이야기") }

    @Test fun t04_storyDetail() { app(route = Routes.storyDetail(302)); save("T04_이야기상세") }

    @Test fun t05_storyCompose() { app(route = Routes.storyCompose()); save("T05_이야기쓰기") }

    @Test fun t06_crews() { app(); tap("community-tab-crews"); save("T06_크루") }

    @Test fun t06b_crewsScrolled() {
        app(); tap("community-tab-crews")
        compose.onNodeWithTag("crew-list-scroll").performTouchInput { swipeUp(startY = bottom - 10f, endY = top + 10f) }
        settle()
        save("T06b_크루_아래")
    }

    /** 번개러닝 "모두 보기" */
    @Test fun t09b_allFlashes() { app(); tap("community-all-meetups"); save("T09b_번개러닝모두보기") }

    @Test fun t07_crewHome() { app(route = CrewHomeRoutes.home("afterwork")); save("T07_크루홈") }

    /** 좁은 폭 · 큰 글자(360dp · 130%) — 머리 카드 인원 · 다음 러닝 시각이 잘리지 않는지 */
    @Test fun t07b_crewHomeNarrow() { app(route = CrewHomeRoutes.home("afterwork"), width = 360, fontScale = 1.3f); save("T07b_크루홈_360f130") }

    @Test fun t08_crewChat() { app(route = ChatRoutes.room("afterwork")); save("T08_크루채팅") }

    @Test fun t09_flashDetail() { app(route = Routes.flashDetail(501)); save("T09_번개러닝상세") }

    @Test fun t10_flashCompose() { app(route = Routes.postCompose("", flash = true)); save("T10_번개러닝글쓰기") }

    @Test fun t11_crewBoard() { app(route = Routes.crewBoard("afterwork")); save("T11_크루게시판") }

    @Test fun t12_storyMap() { app(route = Routes.STORY_MAP); settle(); save("T12_이야기지도") }

    // ── 흉내 서버 ──

    private object SignedIn : AuthSessionStore {
        override suspend fun load() = AuthSession(
            accessToken = "token", refreshToken = "refresh", expiresIn = 3600, expiresAt = 9_999_999_999L,
            user = AuthUser(id = ME, isAnonymous = false),
        )
        override suspend fun save(session: AuthSession) = Unit
        override suspend fun clear() = Unit
    }

    /** 크루 목록 · 크루 홈 · 채팅 · 대기실 목록 · 글(번개 · 이야기 · 크루 게시판) · 댓글 — 0049 · 0072 · 0076 과 같은 모양 */
    private class FakeTogetherServer : HttpPoster {
        class Person(val id: String, val name: String, val joinedAt: String = "2026-08-03T01:00:00Z")

        class Run(val id: Long, val userId: String, val name: String, val meters: Double, val seconds: Int, val end: LocalDateTime)

        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
        private val zone: ZoneId = ZoneId.of("Asia/Seoul")
        val images = java.util.concurrent.ConcurrentHashMap<String, String>()
        val calls = java.util.concurrent.CopyOnWriteArrayList<String>()
        private val members = mutableListOf<Person>()
        private val responses = mutableMapOf<String, String>()
        private val runs = mutableListOf<Run>()
        private val monday: LocalDate get() = LocalDate.now(zone).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        private val today: LocalDate get() = LocalDate.now(zone)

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
        private fun member(user: String) = members.any { it.id == user }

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
            add(story(304, "도윤", "비 오는 날 러닝화 추천해 주세요", "", "여의도공원", "서울특별시 영등포구 여의공원로",
                37.5261, 126.9225, 120, 2, 0, mine = true))
            add(story(305, "지우", "IFC 앞 계단, 인터벌 하기 좋아요", "\n열 번 오르내리면 다리가 풀려요.",
                "IFC몰", "서울특별시 영등포구 국제금융로", 37.5251, 126.9255, 200, 11, 0))
            // 번개러닝 — 같이 뛰기 · 원격 뛰기
            add(PostRow(id = 501, category = "FLASH", authorId = "u-sora", author = "소라", title = "오늘 저녁 한강 5km 같이 달려요",
                body = "6분 30초 페이스로 편하게 달려요. 처음 오셔도 괜찮아요.\n물은 각자 챙겨 주세요.",
                place = "여의나루역 2번 출구", lat = 37.5271, lng = 126.9327, distanceKm = 5.0, meetAt = iso(today.atTime(20, 30)),
                capacity = 8, createdAt = ago(40), joinedCount = 3, commentCount = 2, likes = 4, runMode = "TOGETHER"))
            add(PostRow(id = 502, category = "FLASH", authorId = "u-hyun", author = "현수", title = "내일 아침 각자 동네에서 3km",
                body = "출근 전에 가볍게. 시간 맞춰 같이 출발해요.", distanceKm = 3.0,
                meetAt = iso(today.plusDays(1).atTime(6, 30)), capacity = 10, createdAt = ago(90), joinedCount = 6, runMode = "REMOTE"))
            add(PostRow(id = 503, category = "FLASH", authorId = "u-yerin", author = "예린", title = "망원 한강공원 7km 천천히",
                place = "망원한강공원 주차장", lat = 37.5550, lng = 126.8960, distanceKm = 7.0, meetAt = iso(today.plusDays(1).atTime(19, 0)),
                capacity = 6, createdAt = ago(150), joinedCount = 2, runMode = "TOGETHER"))
            // 크루 게시판
            add(PostRow(id = 601, category = "FREE", crewId = "afterwork", authorId = JUNHO, author = "준호", title = "이번 주 목요일 코스 바꿔요",
                body = "공덕역에서 출발해서 마포대교 찍고 돌아와요. 4km 정도예요.", createdAt = ago(35), likes = 6, commentCount = 3))
            add(PostRow(id = 602, category = "TIP", crewId = "afterwork", authorId = JIYEON, author = "지연", title = "겨울 러닝 장갑 추천",
                body = "터치되는 얇은 장갑이 제일 편했어요.", createdAt = ago(300), likes = 9, commentCount = 1))
            add(PostRow(id = 603, category = "FREE", crewId = "afterwork", authorId = MINSU, author = "민수", title = "지난주 사진 올려요",
                body = "다들 수고 많으셨어요!", createdAt = ago(1_500), likes = 12, commentCount = 4))
        }

        private val comments: Map<Long, List<CommentRow>> = mapOf(
            301L to listOf(CommentRow(4003, 301, 0, "u-302", "수진", "바람 좋은 날이었죠.", ago(8))),
            302L to listOf(
                CommentRow(4001, 302, 0, "u-ara", "아라", "첫 완주 축하해요!", ago(20)),
                CommentRow(4002, 302, 0, "u-bo", "보현", "저도 다음 주에 같이 뛰어요.", ago(15)),
                CommentRow(4004, 302, 4001, "u-302", "수진", "고마워요! 다음엔 같이 달려요.", ago(10)),
            ),
            501L to listOf(
                CommentRow(4101, 501, 0, "u-ara", "아라", "늦으면 바로 따라갈게요.", ago(30)),
                CommentRow(4102, 501, 0, "u-sora", "소라", "출구 앞 편의점에서 기다릴게요.", ago(20)),
            ),
        )

        // ── 크루 ──
        private fun crewRow(
            id: String, name: String, tagline: String, note: String, leader: String, leaderId: String, area: String,
            lat: Double, lng: Double, days: Int, time: Int, distance: String, moods: List<String>, count: Int, capacity: Int,
            goal: Int?, level: Int?, weekKm: Double, runners: Int, joined: Boolean, bg: Int,
        ): JsonObject = buildJsonObject {
            put("id", id); put("owner_id", leaderId); put("name", name); put("monogram", name.take(1)); put("tagline", tagline)
            put("area", area); put("lat", lat); put("lng", lng); put("join_policy", "APPROVAL"); put("created_at", "2026-08-01T01:00:00Z")
            put("member_count", count); put("roster", buildJsonArray { add(JsonPrimitive(leader)) })
            put("joined", joined); put("requested", false); put("pending_count", 0); put("owned", false)
            put("leader_name", leader); put("leader_note", note)
            put("image_bg", bg); put("image_ver", 1); put("has_image", true)
            put("meet_days", days); put("meet_time", time); put("run_distance", distance)
            put("moods", JsonArray(moods.map(::JsonPrimitive))); put("capacity", capacity); put("recruiting", true)
            put("recruit_changed_at", "2026-11-27T09:00:00Z"); put("weekly_goal_km", goal); put("level", level)
            put("week_km", weekKm); put("week_runners", runners)
        }

        private fun crewRows(): List<JsonObject> = listOf(
            crewRow("afterwork", "퇴근런", "퇴근 후\n가볍게 한 바퀴", "빠르게보다 꾸준하게.\n퇴근 후 함께 달리는 시간을 만들어요.", "준호", JUNHO,
                "공덕", 37.5446, 126.9515, 0b1010, 19 * 60 + 30, "D3_5", listOf("EASY", "BEGINNER"), members.size, 30, 160, 7, 126.0, 9, true, 1),
            crewRow("sunrise", "해뜨런", "도시가 깨기 전에, 먼저", "한강의 아침을 같이 시작해요.\n가볍게 5km를 달리고 각자의 하루로.", "서윤", "u-seoyun",
                "여의도", 37.5270, 126.9330, 0b10101, 6 * 60, "D5P", listOf("RECORD"), 18, 24, 200, 12, 162.0, 11, false, 3),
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
                put("host_id", JUNHO); put("host_name", "준호"); put("host_owner", true); put("attendees", going.size)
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
            put("rooms", JsonArray(listOf(
                buildJsonObject {
                    put("id", 8801); put("name", "퇴근 후 3km 같이"); put("status", "LOBBY"); put("host_id", JUNHO); put("host_name", "준호")
                    put("created_at", ago(12)); put("members_count", 5); put("ready_count", 3); put("capacity", 10)
                    put("course_name", "공덕 한 바퀴"); put("course_km", 3.2); put("course_rev", 1); put("mine", false)
                    put("run_mode", "TOGETHER"); put("meet_place", "공덕역 2번 출구"); put("plan_at", iso(today.atTime(19, 30)))
                },
                buildJsonObject {
                    put("id", 8802); put("name", "각자 동네에서 5km"); put("status", "LOBBY"); put("host_id", JIYEON); put("host_name", "지연")
                    put("created_at", ago(30)); put("members_count", 3); put("ready_count", 1); put("capacity", 8); put("mine", false)
                    put("run_mode", "REMOTE"); put("plan_at", iso(today.atTime(21, 0)))
                },
            )))
        }

        private val chatLines = listOf(
            Triple(JUNHO, "준호", "오늘은 공덕역 2번 출구에서 만나요. 7시 30분에 출발해요!"),
            Triple(JIYEON, "지연", "저도 오늘 함께할게요!"),
            Triple(MINSU, "민수", "회사에서 조금 늦게 나와서 7시 35분쯤 도착할 것 같아요"),
            Triple(JUNHO, "준호", "천천히 오세요. 출구 앞에서 몸 풀고 있을게요."),
            Triple(ME, "도윤", "저는 바로 앞이라 먼저 가 있을게요"),
            Triple(JIYEON, "지연", "오늘 바람 많이 분대요. 바람막이 챙기세요"),
        )

        private fun ok(body: Any): HttpResponse = HttpResponse(200, body.toString())
        private fun posts(list: List<PostRow>) = HttpResponse(200, json.encodeToString(ListSerializer(PostRow.serializer()), list))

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
                "/post_feed" in url -> {
                    val id = Regex("[?&]id=eq\\.(\\d+)").find(url)?.groupValues?.get(1)?.toLong()
                    val crew = Regex("crew_id=eq\\.([^&]+)").find(url)?.groupValues?.get(1)
                    when {
                        id != null -> posts(posts.filter { it.id == id })
                        crew != null -> posts(posts.filter { it.crewId == crew })
                        "mine=is.true" in url -> posts(posts.filter { it.mine })
                        else -> posts(posts.filter { it.crewId == null })
                    }
                }
                "/comment_feed" in url -> {
                    val id = Regex("post_id=eq\\.(\\d+)").find(url)!!.groupValues[1].toLong()
                    HttpResponse(200, json.encodeToString(ListSerializer(CommentRow.serializer()), comments[id].orEmpty()))
                }
                "/flash_roster" in url -> ok(JsonArray(listOf("소라" to "u-sora", "아라" to "u-ara", "준" to "u-jun").mapIndexed { i, (n, id) ->
                    buildJsonObject { put("user_id", id); put("name", n); put("is_host", i == 0); put("is_me", false) }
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
            return when (name) {
                "party_rooms" -> if (text("p_crew") == "afterwork") ok(roomsJson()) else ok(buildJsonObject {
                    put("server_now", Instant.now().toString()); put("rooms", JsonArray(emptyList()))
                })
                "crew_home" -> ok(buildJsonObject {
                    put("crew_id", "afterwork"); put("role", "MEMBER"); put("owner_id", JUNHO)
                    put("member_count", members.size); put("unread", 3)
                    put("meeting", meetingJson())
                    put("week", buildJsonObject { put("week_start", monday.toString()); put("km", 126.0); put("runners", 9); put("goal_km", 160) })
                    put("notice", noticeJson(61))
                })
                "crew_meeting" -> ok(meetingJson())
                "crew_meeting_attendees" -> ok(JsonArray(members.filter { responses[it.id] == "YES" }.map { p ->
                    buildJsonObject { put("user_id", p.id); put("name", p.name); put("host", p.id == JUNHO); put("owner", p.id == JUNHO) }
                }))
                "crew_meetings_upcoming" -> ok(JsonArray(listOf(meetingJson())))
                "crew_week" -> ok(weekJson(text("p_week")?.let(LocalDate::parse) ?: monday))
                "crew_runs" -> ok(JsonArray(runs.sortedByDescending { it.end }.map { runJson(it) }))
                "crew_member_last_run" -> runs.filter { it.userId == text("p_user") }.maxByOrNull { it.end }?.let { ok(runJson(it)) } ?: ok("null")
                "crew_roster" -> ok(JsonArray(members.sortedByDescending { it.id == JUNHO }.map { p ->
                    buildJsonObject {
                        put("user_id", p.id); put("name", p.name); put("role", if (p.id == JUNHO) "OWNER" else "MEMBER")
                        put("joined_at", p.joinedAt); put("week_km", 0.0); put("week_runs", 0)
                    }
                }))
                "crew_level" -> ok(buildJsonObject { put("level", 7); put("week_km", 126.0); put("week_runners", 9); put("member_count", members.size) })
                "crew_chat_rooms" -> ok(JsonArray(listOf(buildJsonObject {
                    put("crew_id", "afterwork"); put("name", "퇴근런"); put("image_bg", 1); put("image_ver", 1); put("has_image", true)
                    put("owner_id", JUNHO); put("role", "MEMBER"); put("member_count", members.size); put("unread", 3)
                    put("created_at", "2026-08-01T01:00:00Z")
                })))
                "crew_chat_sync" -> ok(buildJsonObject {
                    put("room", buildJsonObject {
                        put("crew_id", "afterwork"); put("name", "퇴근런"); put("image_bg", 1); put("image_ver", 1); put("has_image", true)
                        put("owner_id", JUNHO); put("role", "MEMBER"); put("member_count", members.size)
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
                "story_runs" -> HttpResponse(200, """{"today":"${today}","total":0,"voided":0,"last_ended_at":null,"runs":[]}""")
                else -> HttpResponse(404, """{"message":"unknown $name"}""")
            }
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
