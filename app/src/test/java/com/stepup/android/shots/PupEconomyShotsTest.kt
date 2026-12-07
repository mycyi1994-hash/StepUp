package com.stepup.android.shots

import android.graphics.BitmapFactory
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.airbnb.lottie.LottieComposition
import com.airbnb.lottie.LottieCompositionFactory
import com.airbnb.lottie.compose.LottieAnimation
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupBackend
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.PupSnapshot
import com.stepup.android.data.repo.PupLocalStore
import com.stepup.android.data.repo.PupRepository
import com.stepup.android.domain.PupAlbum
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupReward
import com.stepup.android.domain.PupRewardKind
import com.stepup.android.domain.ItemKind
import com.stepup.android.ui.screens.pup.LocalPupDog
import com.stepup.android.ui.screens.pup.LocalPupImages
import com.stepup.android.ui.screens.pup.LocalPupOnline
import com.stepup.android.ui.screens.pup.LocalPupImageDispatcher
import com.stepup.android.ui.screens.pup.PupCardPopup
import com.stepup.android.ui.screens.pup.PupDogArt
import com.stepup.android.ui.screens.pup.PupGraduateScreen
import com.stepup.android.ui.screens.pup.PupIcon
import com.stepup.android.ui.screens.pup.PupImages
import com.stepup.android.ui.screens.pup.PupIntroContent
import com.stepup.android.ui.screens.pup.PupMissionSheet
import com.stepup.android.ui.screens.pup.PupNav
import com.stepup.android.ui.screens.pup.PupRoomScreen
import com.stepup.android.ui.screens.pup.PupStageUpScreen
import com.stepup.android.ui.screens.pup.PupStagesSheet
import com.stepup.android.ui.screens.pup.PupStatus
import com.stepup.android.ui.screens.pup.PupStatusScreen
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * 스댕이 키우기 0140 화면(기획서 28장 #3 캡처 목록: P-03 ~ P-12, P-15, P-19, P-20 · P-30 ~ P-32 · P-37) × 밝게 · 어둡게 × 393 · 360(글자 1.3).
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/스댕이_*.png.
 * 납품 그림은 저장소에 없다 — 환경 변수 PUP14_DIR(05_개발전달 폴더) · PUP_ANIM_DIR(03_애니메이션/lottie 폴더)이 있으면 그것으로 그리고,
 * 없으면 앱에 든 예전 방 그림 · 로티(assets/pup/lv<단계>/idle_loop.json)로 그린다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class PupEconomyShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val images = PupImages { _, rel ->
        val dir = System.getenv("PUP14_DIR") ?: return@PupImages null
        decoded.getOrPut(rel) { File(dir, rel).takeIf { it.isFile }?.let { f -> BitmapFactory.decodeFile(f.path)?.asImageBitmap() } }
    }

    private val decoded = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()

    private val compositions = HashMap<String, LottieComposition?>()

    private fun composition(stage: Int, action: String): LottieComposition? {
        val key = "$stage/$action"
        return compositions.getOrPut(key) {
            val dir = System.getenv("PUP_ANIM_DIR")
            val file = dir?.let { d -> listOf(action, "idle_loop").map { File(d, "lv$stage/$it.json") }.firstOrNull { it.isFile } }
            val c = if (file != null) LottieCompositionFactory.fromJsonStringSync(file.readText(), key).value
            else LottieCompositionFactory.fromAssetSync(compose.activity, "pup/lv$stage/idle_loop.json").value
            // 앱의 rememberLottieComposition 은 그림(base64)을 미리 풀어 둔다 — 동기 읽기는 그러지 않아 강아지가 비어 그려진다
            c?.images?.values?.forEach { asset ->
                val uri = asset.fileName
                if (asset.bitmap == null && uri.startsWith("data:") && uri.indexOf("base64,") > 0) {
                    val bytes = android.util.Base64.decode(uri.substring(uri.indexOf(',') + 1), android.util.Base64.DEFAULT)
                    asset.bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                }
            }
            c
        }
    }

    /** 캡처는 늘 가만히 있는 모습 — 들어올 때 인사(hello)처럼 화면 밖에서 시작하는 동작은 한 장에 담기지 않는다 */
    private val dog = PupDogArt { stage, action, modifier, _, _, _ ->
        val c = composition(stage, if (action.startsWith("sleep")) action else "idle_loop")
        LottieAnimation(c, { .35f }, modifier)
    }

    private val nav = PupNav({}, {}, {}, {}, {}, {}, {}, {})

    private class Fake(val view: String) : PupBackend {
        override suspend fun snapshot(): PupCall<PupSnapshot> = PupCall.Ok(PupSnapshot.parse(view)!!)
        override suspend fun visit(pettedOn: String?) = PupCall.Ok(PupReply.parse(view)!!)
        override suspend fun claim(code: String, day: String?) = PupCall.Failed
        override suspend fun claimAll() = PupCall.Failed
        override suspend fun eat(count: Int, req: String) = PupCall.Failed
        override suspend fun play(count: Int, req: String) = PupCall.Failed
        override suspend fun seasonStart(name: String, gift: String) = PupCall.Failed
        override suspend fun rename(name: String) = PupCall.Failed
        override suspend fun graduate() = PupCall.Failed
        override suspend fun album(): PupCall<PupAlbum> = PupCall.Ok(PupAlbum.parse("""{"seasons":[{"season":1,"name":"보리","graduated_at":"2026-11-30"}]}""")!!)
    }

    @Before fun setUp() { Shots.require() }

    /** 다음 공은 지금부터 1시간 12분 뒤 — 시안의 01:12:00 */
    private val nextAt: String get() = java.time.Instant.ofEpochMilli(System.currentTimeMillis() + 72 * 60_000L).toString()

    private fun use(json: String): PupEconomy {
        val repo = PupRepository(fetch = { PupCall.Failed }, send = { PupCall.Failed }, backend = Fake(json), local = PupLocalStore.Memory())
        ServiceLocator.usePupForTest(repo)
        val e = PupEconomy.parse(json)!!
        repo.setForTest(com.stepup.android.domain.PupState(on = true, stage = e.stage), e)
        return e
    }

    /** 테스트 하나에 setContent 는 한 번 — 변형마다 테스트를 따로 둔다. 무한 연출(빛살)은 시계를 손으로만 돌린다. */
    private fun one(name: String, json: String, dark: Boolean, content: @Composable (PupEconomy) -> Unit) =
        sized(name, json, dark, ShotSizes[0], content)

    private fun sized(name: String, json: String, dark: Boolean, size: ShotSize, content: @Composable (PupEconomy) -> Unit) {
        val e = use(json)
        compose.mainClock.autoAdvance = false
        compose.shot("스댕이_$name", dark, size) {
            CompositionLocalProvider(LocalPupImages provides images, LocalPupDog provides dog, LocalPupOnline provides true, LocalPupImageDispatcher provides kotlinx.coroutines.Dispatchers.Unconfined) {
                Box(Modifier.fillMaxSize()) { content(e) }
            }
        }
    }

    // P-07 키우기 방
    @Test fun p07_hungry_light() = one("P07_배고픔", view(), false) { PupRoomScreen(it, nav) }
    @Test fun p07_hungry_dark() = one("P07_배고픔", view(), true) { PupRoomScreen(it, nav) }
    @Test fun p07_full_light() = one("P07_배부름", view(stage = 2, mood = "FULL", bowl = 5, food = 3, ball = 9), false) { PupRoomScreen(it, nav) }
    @Test fun p07_full_dark() = one("P07_배부름", view(stage = 2, mood = "FULL", bowl = 5, food = 3, ball = 9), true) { PupRoomScreen(it, nav) }
    @Test fun p07_cap() = one("P07_오늘다놀았음", view(mood = "FULL", playDone = true), false) { PupRoomScreen(it, nav) }
    @Test fun p07_base() = one("P07_활동없는날상한", view(mood = "FULL", baseCap = true), false) { PupRoomScreen(it, nav) }
    @Test fun p07_grown() = one("P07_다큼", view(stage = 7, grad = true, mood = "FULL"), false) { PupRoomScreen(it, nav) }
    @Test fun p07_sizes() = sized("P07_크기", view(), false, ShotSizes[1]) { PupRoomScreen(it, nav) }
    @Test fun p33_new() = one("P33_새계정", view(stage = 2, accountNew = true), false) { PupRoomScreen(it, nav) }

    // P-10 쌓인 공 · 출석 선물
    @Test fun p10_pile() = one("P10_쌓인공", view(ready = 2, attend = false), false) { PupRoomScreen(it, nav) }

    // P-15 밤
    @Test fun p15_night_light() = one("P15_밤", view(night = true), false) { PupRoomScreen(it, nav) }
    @Test fun p15_night_dark() = one("P15_밤", view(night = true), true) { PupRoomScreen(it, nav) }

    // P-08 오늘 미션 · P-09 받기 결과
    @Test fun p08_missions() = one("P08_오늘미션", view(), false) { e ->
        PupRoomScreen(e, nav)
        PupMissionSheet(e, System.currentTimeMillis(), false, {}, { _, _ -> }, {}, {})
    }
    @Test fun p09_attend() = one("P09_출석", view(), false) { e ->
        PupRoomScreen(e, nav)
        PupCardPopup(listOf(PupIcon.FOOD, PupIcon.BALL), "오늘 첫 사료와 공을 받았어요", "사료 1개, 공 2개", "놀아 주기", {}, "닫기", {}, "pup-got")
    }

    // P-03 · P-23 처음 시작, P-04 · P-05
    @Test fun p03_closed() = one("P03_닫힌바구니", view(needSeason = true, seasonsDone = 0), false) { PupIntroContent(it, {}, {}) }
    @Test fun p23_new() = one("P23_새바구니", view(needSeason = true, seasonsDone = 1), false) { PupIntroContent(it, {}, {}) }

    // P-19 단계 오름 · P-20 졸업
    @Test fun p19_stageup() = one("P19_단계오름", view(stage = 2), false) {
        PupStageUpScreen(it, listOf(PupReward(2, 0, PupRewardKind.Item(ItemKind.ENERGY_DRINK), true))) {}
    }
    @Test fun p19_stageup_dark() = one("P19_단계오름", view(stage = 2), true) {
        PupStageUpScreen(it, listOf(PupReward(2, 0, PupRewardKind.Item(ItemKind.ENERGY_DRINK), true))) {}
    }
    @Test fun p03_closed_dark() = one("P03_닫힌바구니", view(needSeason = true, seasonsDone = 0), true) { PupIntroContent(it, {}, {}) }
    @Test fun p20_graduate() = one("P20_졸업", view(stage = 7, grad = true), false) { PupGraduateScreen(it) {} }

    // P-37 자라는 길
    @Test fun p37_stages() = one("P37_자라는길", view(), false) { e ->
        PupRoomScreen(e, nav)
        PupStagesSheet(e, {}, {})
    }

    // P-30 · P-31 · P-32
    @Test fun p30_signin() = one("P30_로그인", view(), false) { PupStatusScreen({}, PupStatus.SIGN_IN) {} }
    @Test fun p31_fail() = one("P31_불러오기실패", view(), false) { PupStatusScreen({}, PupStatus.FAILED) {} }
    @Test fun p32_off() = one("P32_서버꺼짐", view(), true) { PupStatusScreen({}, PupStatus.OFF) {} }

    private fun view(
        stage: Int = 4,
        food: Int = 7,
        ball: Int = 7,
        mood: String = "HUNGRY",
        bowl: Int = 0,
        playDone: Boolean = false,
        baseCap: Boolean = false,
        night: Boolean = false,
        attend: Boolean = true,
        ready: Int = 0,
        grad: Boolean = false,
        needSeason: Boolean = false,
        seasonsDone: Int = 0,
        accountNew: Boolean = false,
    ) = """
        {"on":true,"season":2,"points":44,"stage":$stage,"seasons_done":$seasonsDone,"account_new":$accountNew,
         "rewards":[{"stage":2,"at":4,"reward":"ITEM:ENERGY_DRINK","got":true},{"stage":3,"at":8,"reward":"BOX:FREE","got":true},
                    {"stage":4,"at":12,"reward":"ITEM:DURABILITY_RESET","got":false},{"stage":5,"at":17,"reward":"BOX:FREE","got":false},
                    {"stage":6,"at":24,"reward":"ITEM:RUN_BOOSTER","got":false}],
         "economy":true,"holdout":false,"food":$food,"ball":$ball,"mood":"$mood","bowl":$bowl,"can_eat":${bowl < 5},"can_play":true,
         "cap_tier":"FULL","play_done_today":$playDone,"base_cap_hit":$baseCap,"gauge":{"from_stage":$stage,"to_stage":${stage + 1},"pct":${if (grad) 100 else 44}},
         "missions":[
            {"code":"ATTEND","ready":true,"visible":true,"claimed":$attend,"food":1,"ball":2},
            {"code":"WALK6K","ready":true,"visible":true,"claimed":false,"food":1,"ball":2},
            {"code":"RUN_STEPS","ready":true,"visible":true,"claimed":false,"food":0,"ball":2},
            {"code":"WALK10K","ready":false,"visible":true,"claimed":false,"food":0,"ball":2},
            {"code":"RUN2","ready":false,"visible":true,"claimed":false,"food":1,"ball":2},
            {"code":"GOAL","ready":false,"visible":true,"claimed":false,"food":2,"ball":6,"goal":8000},
            {"code":"TOGETHER","ready":false,"visible":true,"claimed":false,"food":1,"ball":2}],
         "yesterday":{"food":0,"ball":0,"codes":[]},
         "today":{"food_got":4,"ball_got":11,"left_food":4,"left_ball":14,"claimable":0},
         "pile":{"ready_n":$ready,"next_at":"$nextAt","got_today":1},
         "attend":{"claimed":$attend},"night":$night,"name":"보리","gift":"BOX","need_season":$needSeason,"ready_to_graduate":$grad,
         "stages_reached":[{"stage":1,"at":"2026-11-22T08:00:00+09:00"},{"stage":2,"at":"2026-11-22T20:00:00+09:00"},
                           {"stage":3,"at":"2026-11-25T08:00:00+09:00"},{"stage":4,"at":"2026-11-29T08:00:00+09:00"}],
         "account_ready_at":"2026-12-06T15:00:00+09:00"}
    """.trimIndent()
}
