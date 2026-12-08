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
import com.stepup.android.data.remote.PupMoreBackend
import com.stepup.android.data.remote.PupSnapshot
import com.stepup.android.data.repo.PupLocalStore
import com.stepup.android.data.repo.PupMoreRepository
import com.stepup.android.data.repo.PupRepository
import com.stepup.android.domain.PupAlbum
import com.stepup.android.domain.PupAlbumBook
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupFriendList
import com.stepup.android.domain.PupFriendRoom
import com.stepup.android.domain.PupGive
import com.stepup.android.domain.PupMoreReply
import com.stepup.android.domain.PupQuests
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupWeek
import com.stepup.android.ui.screens.pup.LocalPupDog
import com.stepup.android.ui.screens.pup.LocalPupImageDispatcher
import com.stepup.android.ui.screens.pup.LocalPupImages
import com.stepup.android.ui.screens.pup.LocalPupOnline
import com.stepup.android.ui.screens.pup.LocalPupRoomExtras
import com.stepup.android.ui.screens.pup.PupAlbumMoreScreen
import com.stepup.android.ui.screens.pup.PupDogArt
import com.stepup.android.ui.screens.pup.PupFriendsScreen
import com.stepup.android.ui.screens.pup.PupGiveArt
import com.stepup.android.ui.screens.pup.PupImages
import com.stepup.android.ui.screens.pup.PupMissionSheet
import com.stepup.android.ui.screens.pup.PupMore
import com.stepup.android.ui.screens.pup.PupNav
import com.stepup.android.ui.screens.pup.PupQuestSheet
import com.stepup.android.ui.screens.pup.PupRoomExtras
import com.stepup.android.ui.screens.pup.PupRoomScreen
import com.stepup.android.ui.screens.pup.PupThingPopup
import com.stepup.android.ui.screens.pup.PupWeekEntry
import com.stepup.android.ui.screens.pup.PupWeekSheet
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * 스댕이 1-b · 1-b+ 화면(P-08 입구 · P-17 이번 주 도장 · P-18 도전 과제 · P-21 · P-22 앨범 · P-47 · P-48 같이 달린 사람) × 밝게 · 어둡게.
 * `-Pshots=1` 로만 돈다. 결과는 build/shots/스댕이더_*.png. 납품 그림은 PUP14_DIR · PUP_ANIM_DIR(PupEconomyShotsTest 와 같다).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class PupMoreShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val decoded = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
    private val images = PupImages { _, rel ->
        val dir = System.getenv("PUP14_DIR") ?: return@PupImages null
        decoded.getOrPut(rel) { File(dir, rel).takeIf { it.isFile }?.let { f -> BitmapFactory.decodeFile(f.path)?.asImageBitmap() } }
    }

    private val compositions = HashMap<String, LottieComposition?>()
    private fun composition(stage: Int): LottieComposition? = compositions.getOrPut("$stage") {
        val dir = System.getenv("PUP_ANIM_DIR")
        val file = dir?.let { File(it, "lv$stage/idle_loop.json") }?.takeIf { it.isFile }
        val c = if (file != null) LottieCompositionFactory.fromJsonStringSync(file.readText(), "lv$stage").value
        else LottieCompositionFactory.fromAssetSync(compose.activity, "pup/lv$stage/idle_loop.json").value
        c?.images?.values?.forEach { asset ->
            val uri = asset.fileName
            if (asset.bitmap == null && uri.startsWith("data:") && uri.indexOf("base64,") > 0) {
                val bytes = android.util.Base64.decode(uri.substring(uri.indexOf(',') + 1), android.util.Base64.DEFAULT)
                asset.bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            }
        }
        c
    }
    private val dog = PupDogArt { stage, _, modifier, _, _, _ -> LottieAnimation(composition(stage), { .35f }, modifier) }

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
        override suspend fun album(): PupCall<PupAlbum> = PupCall.Failed
    }

    private class MoreFake(val friends: String) : PupMoreBackend {
        override suspend fun week() = PupCall.Ok(PupWeek.parse(WEEK)!!)
        override suspend fun weekClaim(monday: String, n: Int): PupCall<PupMoreReply> = PupCall.Failed
        override suspend fun weekMissionClaim(code: String): PupCall<PupMoreReply> = PupCall.Failed
        override suspend fun quests() = PupCall.Ok(PupQuests.parse(QUESTS)!!)
        override suspend fun questClaim(code: String): PupCall<PupMoreReply> = PupCall.Failed
        override suspend fun album() = PupCall.Ok(PupAlbumBook.parse(ALBUM)!!)
        override suspend fun friends() = PupCall.Ok(PupFriendList.parse(friends)!!)
        override suspend fun photos(season: Int?) = PupCall.Ok(com.stepup.android.domain.PupPhotos.parse(PHOTOS)!!)
        override suspend fun friendRoom(userId: String) = PupCall.Ok(PupFriendRoom.parse("""{"ok":true,"room":{"user_id":"$userId","stage":5,"pup_name":"콩이","fav_prop":"DOGHOUSE"}}""")!!)
    }

    @Before fun setUp() { Shots.require() }
    @After fun tearDown() { PupMore.useForTest(null) }

    private fun shot(name: String, dark: Boolean, friends: String = FRIENDS, content: @Composable (PupEconomy) -> Unit) {
        val repo = PupRepository(fetch = { PupCall.Failed }, send = { PupCall.Failed }, backend = Fake(VIEW), local = PupLocalStore.Memory())
        ServiceLocator.usePupForTest(repo)
        val e = PupEconomy.parse(VIEW)!!
        repo.setForTest(com.stepup.android.domain.PupState(on = true, stage = e.stage), e)
        val more = PupMoreRepository(MoreFake(friends))
        more.setForTest(PupWeek.parse(WEEK), PupQuests.parse(QUESTS), true)
        PupMore.useForTest(more)
        compose.mainClock.autoAdvance = false
        compose.shot("스댕이더_$name", dark, ShotSizes[0]) {
            CompositionLocalProvider(
                LocalPupImages provides images, LocalPupDog provides dog, LocalPupOnline provides true,
                LocalPupImageDispatcher provides kotlinx.coroutines.Dispatchers.Unconfined,
                LocalPupRoomExtras provides PupRoomExtras(onQuests = {}, questDot = true, onDeco = {}, missionFooter = { c -> PupWeekEntry(PupWeek.parse(WEEK)) { c() } }),
            ) { Box(Modifier.fillMaxSize()) { content(e) } }
        }
    }

    @Composable private fun Week(e: PupEconomy, w: String) {
        PupRoomScreen(e, nav)
        PupWeekSheet(PupWeek.parse(w), false, {}, { _, _ -> }, {}, {}, {})
    }

    // P-08 오늘 미션 아래 입구
    @Test fun p08_entry() = shot("P08_도장입구", false) { e ->
        PupRoomScreen(e, nav)
        PupMissionSheet(e, System.currentTimeMillis(), false, {}, { _, _ -> }, {}, {})
    }

    // P-17 이번 주 도장
    @Test fun p17_light() = shot("P17_기본", false) { Week(it, WEEK) }
    @Test fun p17_dark() = shot("P17_기본", true) { Week(it, WEEK) }
    @Test fun p17_claimed() = shot("P17_도장받음", false) { Week(it, WEEK.replace("\"claimed\":[],\"claimable\":[3]", "\"claimed\":[3],\"claimable\":[]")) }
    @Test fun p17_prev() = shot("P17_지난주", false) { Week(it, WEEK.replace("\"claimable\":[]}", "\"claimable\":[5,7]}")) }
    @Test fun p17_all() = shot("P17_다모음", false) {
        Week(it, WEEK.replace("[true,false,true,true,false,false,false]", "[true,true,true,true,true,true,true]").replace("\"claimable\":[3]", "\"claimable\":[3,5,7]"))
    }

    // P-18 도전 과제
    @Test fun p18_list() = shot("P18_목록", false) { e ->
        PupRoomScreen(e, nav)
        PupQuestSheet(PupQuests.parse(QUESTS_FLAT), false, {}, {})
    }
    @Test fun p18_list_dark() = shot("P18_목록", true) { e ->
        PupRoomScreen(e, nav)
        PupQuestSheet(PupQuests.parse(QUESTS_FLAT), false, {}, {})
    }
    @Test fun p18_tiers() = shot("P18_갈래", false) { e ->
        PupRoomScreen(e, nav)
        PupQuestSheet(PupQuests.parse(QUESTS), false, {}, {})
    }
    @Test fun p18_got() = shot("P18_목도리받기", false) { e ->
        PupRoomScreen(e, nav)
        PupQuestSheet(PupQuests.parse(QUESTS_FLAT), false, {}, {})
        val g = PupGive.parse("DECO:SCARF")
        PupThingPopup({ PupGiveArt(g) }, "목도리 1개를 받았어요", "꾸미기에서 둘러 줄 수 있어요", "꾸미기", {}, "닫기", {}, "pup-quest-got")
    }

    // P-21 · P-22 앨범
    @Test fun p21_album() = shot("P21_앨범", false) { PupAlbumMoreScreen({}, {}) }
    @Test fun p21_album_dark() = shot("P21_앨범", true) { PupAlbumMoreScreen({}, {}) }

    // P-22 방 사진 7칸(0143 pup_photos)
    @Test fun p22_photos() = shot("P22_방사진", false) { com.stepup.android.ui.screens.pup.PupPhotoAlbumPage(2, "보리", 4) {} }
    @Test fun p22_photos_dark() = shot("P22_방사진", true) { com.stepup.android.ui.screens.pup.PupPhotoAlbumPage(2, "보리", 4) {} }

    // P-47 · P-48 같이 달린 사람
    @Test fun p47_list() = shot("P47_목록", false) { PupFriendsScreen {} }
    @Test fun p47_list_dark() = shot("P47_목록", true) { PupFriendsScreen {} }
    @Test fun p47_empty() = shot("P47_없음", false, friends = """{"ok":true,"friends":[]}""") { PupFriendsScreen {} }

    companion object {
        const val VIEW = """
        {"on":true,"season":4,"points":44,"stage":4,"seasons_done":3,"economy":true,"holdout":false,"food":7,"ball":7,"mood":"HUNGRY","bowl":0,
         "can_eat":true,"can_play":true,"cap_tier":"FULL","play_done_today":false,"base_cap_hit":false,"gauge":{"from_stage":4,"to_stage":5,"pct":44},
         "missions":[{"code":"ATTEND","ready":true,"visible":true,"claimed":true,"food":1,"ball":2},
            {"code":"WALK6K","ready":true,"visible":true,"claimed":true,"food":1,"ball":2},
            {"code":"RUN2","ready":false,"visible":true,"claimed":false,"food":1,"ball":2}],
         "yesterday":{"food":0,"ball":0,"codes":[]},"today":{"food_got":4,"ball_got":11,"left_food":1,"left_ball":2,"claimable":0},
         "pile":{"ready_n":0,"next_at":"2026-12-06T23:00:00+09:00","got_today":1},"attend":{"claimed":true},"night":false,"name":"보리","gift":"BOX",
         "need_season":false,"ready_to_graduate":false,"quests_claimable":1,"account_ready_at":"2026-11-01T15:00:00+09:00"}
        """

        const val PHOTOS = """
        {"ok":true,"season":2,"photos":[
         {"stage":1,"at":"2026-11-22T08:00:00+09:00","state":{"name":"보리"}},
         {"stage":2,"at":"2026-11-24T08:00:00+09:00","state":{"name":"보리","wear":{"NECK":{"code":"SCARF","c":1}}}},
         {"stage":3,"at":"2026-11-27T08:00:00+09:00","state":{"name":"보리","room_color":"TH_MINT"}},
         {"stage":4,"at":"2026-11-29T19:00:00+09:00","state":{"name":"보리"}}]}
        """

        const val WEEK = """
        {"server_now":"2026-12-03T01:00:00+00:00","week":{"monday":"2026-11-30","stamps":[true,false,true,true,false,false,false],"claimed":[],"claimable":[3],
         "prev":{"monday":"2026-11-23","claimable":[]},"rewards":{"3":"FOOD:2","5":"BALL:5","7":"FOOD:3,BALL:5"}}}
        """

        const val QUESTS_FLAT = """
        {"quests":[
          {"code":"Q_RUN3","kind":"RUN","goal":3,"progress":3,"reward":"DECO:SCARF","claimable":true},
          {"code":"Q_DAYS30","kind":"DAYS","goal":30,"progress":12,"reward":"ROOM:DOGHOUSE"},
          {"code":"Q_PLAY100","kind":"PLAY","goal":100,"progress":79,"reward":"BALL:10"},
          {"code":"Q_WEEKFULL2","kind":"WEEKFULL","goal":2,"progress":0,"reward":"DECO:RUN_CAP"},
          {"code":"Q_REPAIR5","kind":"REPAIR","goal":5,"progress":0,"reward":"ROOM:SHOE_CARE"},
          {"code":"Q_TOGETHER10","kind":"TOGETHER","goal":10,"progress":1,"reward":"ROOM:BOTTLE"},
          {"code":"Q_KM50","kind":"KM","goal":50,"progress":10,"reward":"FOOD:10,BALL:10"},
          {"code":"Q_DAYS7","kind":"DAYS","goal":7,"progress":7,"reward":"ROOM:RUG","claimed":true},
          {"code":"Q_GRAD1","kind":"GRAD","goal":1,"progress":1,"reward":"FOOD:10,BALL:10","claimed":true}],
         "mementos":[{"code":"MEM_1K","claimed":true},{"code":"MEM_5K"},{"code":"MEM_10K"},{"code":"MEM_HALF"},{"code":"MEM_100K"}],
         "events":[]}
        """

        const val QUESTS = """
        {"quests":[
          {"code":"Q_RUN3","kind":"RUN","goal":3,"progress":3,"reward":"DECO:SCARF","claimed":true},
          {"code":"Q_RUN10","kind":"RUN","goal":10,"progress":10,"reward":"DECO:RUN_CAP","claimed":true},
          {"code":"Q_RUN30","kind":"RUN","goal":30,"progress":12,"reward":"DECO:RUN_BANDANA"},
          {"code":"Q_WALK5","kind":"WALK","goal":5,"progress":5,"reward":"DECO:PEDOMETER","claimed":true},
          {"code":"Q_WALK15","kind":"WALK","goal":15,"progress":9,"reward":"DECO:PAW_NECKLACE"},
          {"code":"Q_WALK40","kind":"WALK","goal":40,"progress":9,"reward":"ROOM:PAW_MAT"},
          {"code":"Q_DAYS7","kind":"DAYS","goal":7,"progress":7,"reward":"ROOM:RUG","claimed":true},
          {"code":"Q_DAYS30","kind":"DAYS","goal":30,"progress":12,"reward":"ROOM:DOGHOUSE"},
          {"code":"Q_KM50","kind":"KM","goal":50,"progress":10,"reward":"FOOD:10,BALL:10"}],
         "mementos":[],
         "events":[{"code":"EV_WINTER","kind":"TOGETHER","goal":3,"progress":1,"reward":"DECO:SANTA_HAT","from":"2026-12-01","to":"2027-02-28"}]}
        """

        const val ALBUM = """
        {"seasons":[
          {"season":1,"name":"호두","started_at":"2026-07-06T09:00:00+09:00","graduated_at":"2026-08-04T09:00:00+09:00","plays":120,"pet_days":20,"stages":[]},
          {"season":2,"name":"머루","started_at":"2026-08-11T09:00:00+09:00","graduated_at":"2026-09-16T09:00:00+09:00","plays":150,"pet_days":12,"stages":[]},
          {"season":3,"name":"라떼","started_at":"2026-09-27T09:00:00+09:00","graduated_at":"2026-11-09T09:00:00+09:00","plays":160,"pet_days":15,"stages":[]}],
         "badges":[],"seasons_done":3}
        """

        const val FRIENDS = """
        {"ok":true,"friends":[
          {"user_id":"u1","name":"지수","pup_name":"콩이","stage":5,"persona":"BRAVE","fav_prop":"DOGHOUSE","visited_today":false},
          {"user_id":"u2","name":"민준","pup_name":"두부","stage":4,"persona":"CALM","fav_prop":"RUG","visited_today":true},
          {"user_id":"u3","name":"서연","pup_name":"호두","stage":6,"persona":"SHY","visited_today":false}]}
        """
    }
}
