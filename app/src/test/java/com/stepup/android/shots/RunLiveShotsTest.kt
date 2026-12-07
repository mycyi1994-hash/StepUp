package com.stepup.android.shots

import android.Manifest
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
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.AuthSession
import com.stepup.android.data.remote.AuthSessionStore
import com.stepup.android.data.remote.AuthUser
import com.stepup.android.data.remote.CrewApi
import com.stepup.android.data.remote.CrewRunApi
import com.stepup.android.data.remote.HttpPoster
import com.stepup.android.data.remote.HttpResponse
import com.stepup.android.data.remote.PartyApi
import com.stepup.android.data.remote.SessionHolder
import com.stepup.android.data.remote.StepUpServer
import com.stepup.android.data.remote.SupabaseAuth
import com.stepup.android.data.repo.CrewRepository
import com.stepup.android.data.repo.CrewRunRepository
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyState
import com.stepup.android.data.repo.toEntity
import com.stepup.android.domain.CrewRunState
import com.stepup.android.domain.Faction
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.TrackPoint
import com.stepup.android.service.RunGroup
import com.stepup.android.service.WalkSessionService
import com.stepup.android.service.WalkSessionState
import com.stepup.android.ui.MainScaffold
import com.stepup.android.ui.Routes
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.ExperienceProvider
import com.stepup.android.ui.theme.StepUpTheme
import com.stepup.android.ui.theme.ThemeMode
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.TimeZone

/**
 * 러닝 중 화면 — 실제 러닝 화면(MainScaffold › RunScreen)에 러닝 상태(WalkSessionService.showStateForTest) ·
 * 방 상태(showPartyForTest) · 크루 러닝 서버 상태(흉내 서버의 crew_run_beat)를 넣어 찍는다. 서비스는 켜지 않는다.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/R*.png.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class RunLiveShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val server = LiveServer()
    private lateinit var crewRun: CrewRunRepository

    /** 12:34 · 2.05km */
    private val elapsed = 754L
    private val km = 2.05
    private val now = System.currentTimeMillis()
    private val startedAt = now - elapsed * 1_000 - 4_000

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

    /** 반포 한강공원 — 서래섬 앞에서 달빛무지개분수를 지나 강변을 따라 북동쪽으로 약 2km. 마지막 점이 지금 자리 */
    private val path: List<GeoPoint> = buildList {
        val n = 80
        for (i in 0..n) {
            val f = i / n.toDouble()
            add(GeoPoint(37.5070 + 0.0075 * f + 0.00012 * kotlin.math.sin(f * 13), 126.9850 + 0.0190 * f))
        }
    }

    private val track: List<TrackPoint> = path.mapIndexed { i, p ->
        TrackPoint(p.lat, p.lng, startedAt + 20_000 + (now - 2_000 - startedAt - 20_000) * i / (path.size - 1))
    }

    private fun at(f: Double): GeoPoint = path[((path.size - 1) * f).toInt().coerceIn(0, path.size - 1)]

    @Before fun setUp() {
        Shots.require()
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"))
        val context = compose.activity
        shadowOf(context.application).grantPermissions(
            Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACTIVITY_RECOGNITION, Manifest.permission.POST_NOTIFICATIONS,
        )
        val owner = "account:$ME"
        runBlocking {
            ServiceLocator.userPrefs.setReducedMotion(true)
            ServiceLocator.userPrefs.setSounds(false)
            ServiceLocator.userPrefs.setHaptics(false)
            ServiceLocator.userPrefs.setGuideSeen()
            val dao = ServiceLocator.database.sneakerDao()
            if (dao.count() == 0) dao.insert(shoe.toEntity())
        }
        val stepUp = StepUpServer(
            baseUrl = "https://runlive.test",
            apiKey = "sb_publishable_test",
            sessions = SessionHolder(auth = SupabaseAuth("https://runlive.test", "sb_publishable_test", server), store = SignedIn),
            http = server,
        )
        val db = ServiceLocator.database
        val crews = CrewRepository(CrewApi(stepUp), db.crewDao(), db.crewInfoDao(), db.walkSessionDao(), ServiceLocator.rewardRepository, PartyApi(stepUp))
        ServiceLocator::class.java.getDeclaredField("crewRepository").apply { isAccessible = true }.set(null, crews)
        crewRun = CrewRunRepository(api = CrewRunApi(stepUp), owner = { owner })
        ServiceLocator.useCrewRunForTest(crewRun)
        server.startedAt = startedAt
    }

    // ── 상태 ──

    private fun running(group: RunGroup, crewId: String = "", name: String = "", size: Int = 1, paused: Boolean = false) = WalkSessionState(
        isActive = true, isPaused = paused, steps = 2_760, elapsedSec = elapsed, startedAt = startedAt,
        partySize = size, partyCrewId = crewId, group = group, groupCrewId = crewId, groupName = name,
        track = track, gpsFix = true, here = path.last(), hereAt = now - 1_000, hereAccurate = true, movingAt = now - 1_000,
        precise = true, locationOn = true, gpsKm = km, topSpeedKmh = 12.4, validSegments = 80,
        startSneakerId = shoe.id,
    )

    private fun member(id: String, name: String, f: Double?, kmNow: Double?, host: Boolean = false, goal: Int? = null) = PartyMember(
        id = id, name = name, ready = true, isMe = id == ME, isHost = host, seenSec = 2,
        point = f?.let { at(it) }, km = kmNow, sharing = f != null, goalKm = goal,
    )

    /** 크루 러닝 — [remote] 면 랜선(같은 목표 5km), 아니면 만나서(3.2km 코스를 함께) */
    private fun crewParty(remote: Boolean = false) = PartyState(
        phase = PartyPhase.RUNNING, partyId = 8801, crewId = "afterwork", crewName = "퇴근런 크루",
        members = if (remote) listOf(
            member(JUNHO, "준호", 0.9, 2.7, host = true, goal = 5),
            member(ME, "도윤", 1.0, km, goal = 5),
            member(JIYEON, "지연", 0.72, 4.0, goal = 5),
            member(MINSU, "현우", 0.5, 1.0, goal = 5),
        ) else listOf(
            member(JUNHO, "준호", 0.98, 2.03, host = true),
            member(ME, "도윤", 1.0, km),
            member(JIYEON, "지연", 0.97, 2.01),
            member(MINSU, "현우", 0.96, 1.99),
        ),
        roomName = "토요일 아침 런", capacity = 10,
        roomMode = if (remote) com.stepup.android.domain.RoomMode.REMOTE else com.stepup.android.domain.RoomMode.TOGETHER,
        course = if (remote) null else com.stepup.android.domain.RoomCourse(rev = 1, name = "한강 한 바퀴", km = 3.2),
    )

    /** 번개러닝 — 각자 고른 거리(3 · 5 · 7 · 10km). [myGoal] 을 낮추면 도착한 뒤 */
    private fun flashParty(myGoal: Int = 5) = PartyState(
        phase = PartyPhase.RUNNING, partyId = 9901, flashPostId = 501,
        members = listOf(
            member("u-sora", "소라", 0.92, 4.3, host = true, goal = 7),
            member(ME, "도윤", 1.0, km, goal = myGoal),
            member("u-ara", "지연", 0.8, 7.8, goal = 10),
            member("u-hyun", "준호", 0.66, 0.4, goal = 3),
        ),
        capacity = 8,
    )

    // ── 그리기 · 찍기 ──

    /**
     * 늘 떠 있는 모임 출발(PartyRunStartHost)이 "이 방은 이미 출발을 맡았다"고 보게 한다 — 아니면 달리는 방을 보고 내비게이션 그래프가
     * 서기 전에 러닝 화면으로 옮기려다 멈춘다(검사에서만 — 실제 앱은 대기실에서 출발해 그 방을 이미 적어 둔다)
     */
    private fun markStarted(partyId: Long) {
        val cls = Class.forName("com.stepup.android.ui.screens.community.PartyRunStart")
        val inst = cls.getDeclaredField("INSTANCE").apply { isAccessible = true }.get(null)
        cls.getDeclaredMethod("mark", Long::class.javaPrimitiveType).apply { isAccessible = true }.invoke(inst, partyId)
    }

    private fun app(dark: Boolean) {
        ServiceLocator.crewRepository.party.value.partyId?.let(::markStarted)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                StepUpTheme(if (dark) ThemeMode.DARK else ThemeMode.LIGHT) {
                    val t = runTone()
                    Box(Modifier.requiredSize(393.dp, 852.dp).background(t.screen).testTag("shot-root")) {
                        ExperienceProvider { MainScaffold(initialRoute = Routes.RUN) }
                    }
                }
            }
        }
        settle()
    }

    /** 지도 타일은 실제 시간으로 받아 온다 — 실제로 기다렸다가 다시 그린다 */
    private fun settle(rounds: Int = 8) {
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        repeat(rounds) {
            Thread.sleep(1_000)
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
            canvas.save(); canvas.translate(x, y); v.draw(canvas); canvas.restore()
        }
        val f = File(Shots.dir, "${name}_${if (dark) "dark" else "light"}.png")
        f.outputStream().use { img.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("SHOT ${f.absolutePath} windows=${ordered.size} calls=${server.calls.distinct().joinToString()}")
    }

    // ── 화면 ──

    /** 출발 2분 뒤 한 번 뜨는 "인원 보너스 확정" 시트를 닫는다(러닝마다 한 번 — 그 뒤 화면) */
    private fun closeBonus() {
        if (compose.onAllNodesWithTag("run-crew-bonus-ok").fetchSemanticsNodes().isNotEmpty()) {
            compose.onAllNodesWithTag("run-crew-bonus-ok").onFirst().performClick()
            settle(4)
        }
    }

    private fun crew(name: String, dark: Boolean, remote: Boolean = false, paused: Boolean = false, bonusSheet: Boolean = false,
                     state: (WalkSessionState) -> WalkSessionState = { it }) {
        server.paused = paused
        WalkSessionService.showStateForTest(state(running(RunGroup.CREW, "afterwork", "퇴근런 크루", 4, paused)))
        ServiceLocator.crewRepository.showPartyForTest(crewParty(remote))
        runBlocking { crewRun.beat(8801, if (paused) CrewRunState.PAUSED else CrewRunState.RUNNING) }
        app(dark)
        if (!bonusSheet) closeBonus()
        save(name, dark)
    }

    private fun flash(name: String, dark: Boolean, paused: Boolean = false, state: (WalkSessionState) -> WalkSessionState = { it }) {
        WalkSessionService.showStateForTest(state(running(RunGroup.FLASH, name = "반포 한강 야간 번개", size = 4, paused = paused)))
        ServiceLocator.crewRepository.showPartyForTest(flashParty())
        app(dark)
        save(name, dark)
    }

    private fun solo(name: String, dark: Boolean, state: (WalkSessionState) -> WalkSessionState = { it }) {
        WalkSessionService.showStateForTest(state(running(RunGroup.NONE)))
        ServiceLocator.crewRepository.showPartyForTest(PartyState())
        app(dark)
        save(name, dark)
    }

    @Test fun r1_crewMeetLight() = crew("R1_크루만나서_달리는중", false)

    @Test fun r1_crewMeetDark() = crew("R1_크루만나서_달리는중", true)

    @Test fun r1b_crewBonusSheet() = crew("R1b_크루러닝_인원보너스확정시트", false, bonusSheet = true)

    @Test fun r1r_crewRemoteLight() = crew("R1r_크루랜선_달리는중", false, remote = true)

    @Test fun r1r_crewRemoteDark() = crew("R1r_크루랜선_달리는중", true, remote = true)

    @Test fun r2_flashLight() = flash("R2_번개러닝_달리는중", false)

    @Test fun r2_flashDark() = flash("R2_번개러닝_달리는중", true)

    @Test fun r3_soloLight() = solo("R3_혼자러닝_달리는중", false)

    @Test fun r3_soloDark() = solo("R3_혼자러닝_달리는중", true)

    @Test fun r4_flashPausedLight() = flash("R4_번개러닝_일시정지", false, paused = true)

    @Test fun r4_crewPausedDark() = crew("R4_크루러닝_일시정지", true, paused = true)

    /** 정지를 누르고 있는 동안(0.5초) — 일시정지가 동그라미로 줄고 "끝내는 중"이 찬다 */
    @Test fun r5_stopHold() {
        WalkSessionService.showStateForTest(running(RunGroup.NONE))
        ServiceLocator.crewRepository.showPartyForTest(PartyState())
        app(false)
        compose.onNodeWithTag("run-finish").performTouchInput { down(center) }
        compose.mainClock.advanceTimeBy(500)
        compose.waitForIdle()
        save("R5_혼자러닝_정지길게누르는중", false)
        compose.onNodeWithTag("run-finish").performTouchInput { up() }
    }

    private fun locked(dark: Boolean) {
        WalkSessionService.showStateForTest(running(RunGroup.FLASH, name = "반포 한강 야간 번개", size = 4))
        ServiceLocator.crewRepository.showPartyForTest(flashParty())
        app(dark)
        compose.onNodeWithTag("run-lock").performClick()
        settle(3)
        save("R6_번개러닝_화면잠금", dark)
    }

    @Test fun r6_lockLight() = locked(false)

    @Test fun r6_lockDark() = locked(true)

    @Test fun r7_overspeed() = flash("R7_과속경고", false) {
        it.copy(overspeed = com.stepup.android.domain.RunOverspeed.Streak(since = now - 6_000, lastAt = now - 500))
    }

    @Test fun r8_still() = flash("R8_30초멈춤", false) { it.copy(still = true) }

    @Test fun r9_shoeWorn() = solo("R9_신발다씀", false) { it.copy(shoeLifeSec = 600) }

    @Test fun r10_gpsWeak() = solo("R10_위치신호약함", false) { it.copy(gpsLost = true) }

    @Test fun r11_crewPoolEmpty() {
        server.poolEmpty = true
        crew("R11_크루체력다씀", false, remote = true)
    }

    @Test fun r12_crewAlone() {
        WalkSessionService.showStateForTest(running(RunGroup.CREW, "afterwork", "퇴근런 크루", 4))
        ServiceLocator.crewRepository.showPartyForTest(crewParty(remote = true))
        runBlocking { crewRun.beat(8801, CrewRunState.RUNNING) }
        val field = CrewRunRepository::class.java.getDeclaredField("_alone").apply { isAccessible = true }
        @Suppress("UNCHECKED_CAST")
        (field.get(crewRun) as kotlinx.coroutines.flow.MutableStateFlow<com.stepup.android.domain.CrewAloneGrace?>).value =
            com.stepup.android.domain.CrewAloneGrace(startedAt, android.os.SystemClock.elapsedRealtime() + 48_000)
        app(false)
        closeBonus()
        save("R12_크루원모두끝냄", false)
    }

    /** 번개 — 고른 거리(2km)에 닿으면 멈추고 도착 화면. 서비스는 켜지 않으니 멈춘 상태는 검사가 넣는다 */
    @Test fun r13_flashArrived() {
        val run = running(RunGroup.FLASH, name = "반포 한강 야간 번개", size = 4)
        WalkSessionService.showStateForTest(run)
        ServiceLocator.crewRepository.showPartyForTest(flashParty(myGoal = 2))
        app(false)
        WalkSessionService.showStateForTest(run.copy(isPaused = true))
        settle(3)
        save("R13_번개러닝_도착", false)
    }

    @Test fun r14_crewCourseDone() {
        val run = running(RunGroup.CREW, "afterwork", "퇴근런 크루", 4).copy(gpsKm = 3.24)
        WalkSessionService.showStateForTest(run)
        ServiceLocator.crewRepository.showPartyForTest(crewParty())
        runBlocking { crewRun.beat(8801, CrewRunState.RUNNING) }
        app(false)
        closeBonus()
        WalkSessionService.showStateForTest(run.copy(isPaused = true))
        settle(3)
        closeBonus()
        save("R14_크루만나서_코스완주", false)
    }

    // ── 흉내 서버 ──

    private object SignedIn : AuthSessionStore {
        override suspend fun load() = AuthSession(
            accessToken = "token", refreshToken = "refresh", expiresIn = 3600, expiresAt = 9_999_999_999L,
            user = AuthUser(id = ME, isAnonymous = false),
        )
        override suspend fun save(session: AuthSession) = Unit
        override suspend fun clear() = Unit
    }

    /** 크루 러닝 상태 알림(crew_run_beat) · 대기실(crew_run_room) · 오늘(crew_run_today)만 답한다 */
    class LiveServer : HttpPoster {
        @Volatile var startedAt = 0L
        @Volatile var paused = false
        @Volatile var poolEmpty = false
        val calls = java.util.concurrent.CopyOnWriteArrayList<String>()
        private val zone = ZoneId.of("Asia/Seoul")
        private val today: LocalDate get() = LocalDate.now(zone)

        private fun pool(): JsonObject = buildJsonObject {
            put("day", today.toString()); put("total", 1240.0); put("remaining", if (poolEmpty) 0.0 else 612.4); put("consumed", if (poolEmpty) 1240.0 else 627.6); put("contributors", 4)
            put("active_runners", if (paused) 3 else 4); put("version", 12); put("as_of", Instant.now().toString())
        }

        private fun live(): JsonObject = buildJsonObject {
            put("crew_run", true); put("server_now", Instant.now().toString()); put("party_id", 8801); put("crew_id", "afterwork")
            put("day", today.toString()); put("started_at", Instant.ofEpochMilli(startedAt).toString())
            put("state", if (paused) "PAUSED" else "RUNNING"); put("contribution", 340.0); put("consumed", 62.8); put("active_sec", 754.0)
            put("pool", pool()); put("participants", 4); put("not_ended", 4); put("room_active_runners", if (paused) 3 else 4)
            put("bonus", buildJsonObject {
                put("status", "CONFIRMED"); put("check_at", Instant.ofEpochMilli(startedAt + 120_000).toString())
                put("count", 4); put("pct", 0.3)
            })
            put("level", buildJsonObject { put("level", 3); put("pct", 0.04) })
            put("earning_state", if (paused) "PAUSED" else if (poolEmpty) "POOL_EMPTY" else "ACCRUING")
        }

        private fun room(): JsonObject = buildJsonObject {
            put("party_id", 8801); put("crew_id", "afterwork"); put("status", "RUNNING"); put("capacity", 10); put("crew_level", 3)
            put("stamina_bonus", 0.12); put("reward_bonus", 0.04); put("members_count", 4); put("ready_count", 4)
            put("my_contribution", 340.0); put("pool", pool())
        }

        override suspend fun get(url: String, headers: Map<String, String>): HttpResponse {
            calls += "GET " + url.substringAfter("/rest/v1/").substringBefore("?")
            return HttpResponse(200, "[]")
        }

        override suspend fun post(url: String, body: String, headers: Map<String, String>): HttpResponse {
            val name = url.substringAfterLast("/rpc/")
            calls += name
            return when (name) {
                "crew_run_beat" -> HttpResponse(200, live().toString())
                "crew_run_room" -> HttpResponse(200, room().toString())
                "crew_run_today" -> HttpResponse(200, buildJsonObject {
                    put("server_now", Instant.now().toString()); put("day", today.toString()); put("pool", pool())
                    put("mine", buildJsonObject { put("used_today", true); put("state", "RUNNING") }); put("crew_level", 3)
                }.toString())
                "party_ping", "party_share" -> HttpResponse(204, "")
                else -> HttpResponse(404, """{"message":"unknown $name"}""")
            }
        }
    }

    companion object {
        private const val ME = "u-doyun"
        private const val JUNHO = "u-junho"
        private const val MINSU = "u-minsu"
        private const val JIYEON = "u-jiyeon"
    }
}
