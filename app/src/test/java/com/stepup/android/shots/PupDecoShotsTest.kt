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
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.repo.PupDecoRepository
import com.stepup.android.data.repo.PupLocalStore
import com.stepup.android.data.repo.PupRepository
import com.stepup.android.domain.PupDecoItem
import com.stepup.android.domain.PupEconomy
import com.stepup.android.ui.screens.pup.DecoTab
import com.stepup.android.ui.screens.pup.LocalPupDog
import com.stepup.android.ui.screens.pup.LocalPupImageDispatcher
import com.stepup.android.ui.screens.pup.LocalPupImages
import com.stepup.android.ui.screens.pup.LocalPupOnline
import com.stepup.android.ui.screens.pup.PupCalendarSheet
import com.stepup.android.ui.screens.pup.PupDecoRoom
import com.stepup.android.ui.screens.pup.PupDecoSheet
import com.stepup.android.ui.screens.pup.PupDogArt
import com.stepup.android.ui.screens.pup.PupImages
import com.stepup.android.ui.screens.pup.PupMementoCard
import com.stepup.android.ui.screens.pup.PupNav
import com.stepup.android.ui.screens.pup.PupPersonaSheet
import com.stepup.android.ui.screens.pup.PupRoomScreen
import com.stepup.android.ui.screens.pup.PupThemePickSheet
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * 스댕이 꾸미기 · 방 테마 · 성격(1-b — P-24 · P-38 ~ P-41 · 방에 놓인 소품) × 밝게 · 어둡게. `-Pshots=1` 로만 돈다(build/shots/스댕이꾸미기_*.png).
 * 납품 그림은 저장소에 없다 — PUP14_DIR(05_개발전달) · PUP_ANIM_DIR(03_애니메이션/lottie)이 있으면 그것으로 그린다.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "ko-rKR-w393dp-h852dp-xxhdpi")
class PupDecoShotsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val decoded = HashMap<String, androidx.compose.ui.graphics.ImageBitmap?>()
    private val images = PupImages { _, rel ->
        val dir = System.getenv("PUP14_DIR") ?: return@PupImages null
        decoded.getOrPut(rel) {
            listOf(rel, rel.replace(".png", ".webp"), rel.replace(".webp", ".png")).map { File(dir, it) }.firstOrNull { it.isFile }
                ?.let { f -> BitmapFactory.decodeFile(f.path)?.asImageBitmap() }
        }
    }

    private val compositions = HashMap<String, LottieComposition?>()

    private fun composition(stage: Int, action: String): LottieComposition? = compositions.getOrPut("$stage/$action") {
        val dir = System.getenv("PUP_ANIM_DIR")
        val file = dir?.let { d -> listOf(action, "idle_loop").map { File(d, "lv$stage/$it.json") }.firstOrNull { it.isFile } }
        val c = if (file != null) LottieCompositionFactory.fromJsonStringSync(file.readText(), "$stage/$action").value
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

    private val dog = PupDogArt { stage, action, modifier, _, _, _ ->
        LottieAnimation(composition(stage, if (action == "idle_loop") action else action), { .35f }, modifier)
    }

    private val nav = PupNav({}, {}, {}, {}, {}, {}, {}, {})

    @Before fun setUp() { Shots.require() }

    private fun use(json: String): Pair<PupEconomy, PupDecoRepository> {
        val repo = PupRepository(fetch = { PupCall.Failed }, send = { PupCall.Failed }, backend = null, local = PupLocalStore.Memory())
        ServiceLocator.usePupForTest(repo)
        val e = PupEconomy.parse(json)!!
        repo.setForTest(com.stepup.android.domain.PupState(on = true, stage = e.stage), e)
        val deco = PupDecoRepository(backend = null, pup = { repo })
        deco.setForTest(PupDecoItem.parseList(ITEMS))
        ServiceLocator.usePupDecoForTest(deco)
        return e to deco
    }

    private fun one(name: String, json: String, dark: Boolean, content: @Composable (PupEconomy, PupDecoRepository) -> Unit) {
        val (e, deco) = use(json)
        compose.mainClock.autoAdvance = false
        compose.shot("스댕이꾸미기_$name", dark, ShotSizes[0]) {
            CompositionLocalProvider(
                LocalPupImages provides images, LocalPupDog provides dog, LocalPupOnline provides true,
                LocalPupImageDispatcher provides kotlinx.coroutines.Dispatchers.Unconfined,
            ) { Box(Modifier.fillMaxSize()) { content(e, deco) } }
        }
    }

    // 꾸민 방(P-07 위 소품 · 이름표 · 받침 · 입은 것)
    @Test fun room_light() = one("방_꾸민방", view(), false) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }
    @Test fun room_dark() = one("방_꾸민방", view(), true) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }
    @Test fun room_stage5() = one("방_꾸민방_5단계", view(stage = 5, slots = """{"floor_r":{"code":"TOY_BASKET","c":1},"wall_1":{"code":"CAL","c":1},"shelf_1":{"code":"MEM_1K","c":1},"shelf_2":{"code":"BOTTLE","c":2},"bowl_mat":{"code":"PAW_MAT","c":1}}"""), false) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }
    @Test fun room_mint() = one("방_방색민트", view(roomColor = "TH_MINT"), false) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }

    // P-40 테마 방(강변 공원 · 텐트)
    @Test fun theme_river_light() = one("P40_강변공원방", view(theme = "RT_RIVER", slots = """{"floor_l":null,"floor_r":{"code":"TENT","c":1},"back":null,"shelf_1":null,"bowl_mat":null}"""), false) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }
    @Test fun theme_river_dark() = one("P40_강변공원방", view(theme = "RT_RIVER", slots = """{"floor_l":null,"floor_r":{"code":"TENT","c":1},"back":null,"shelf_1":null,"bowl_mat":null}"""), true) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }
    @Test fun theme_forest() = one("P40_숲트레일방", view(stage = 4, theme = "RT_FOREST", slots = """{"floor_l":null,"floor_r":null,"back":null,"wall_1":null,"bowl_mat":null}"""), false) { e, _ -> PupDecoRoom(e) { PupRoomScreen(e, nav) } }

    // P-24 꾸미기 시트
    @Test fun p24_dog_light() = one("P24_스댕이", view(), false) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.DOG) }
    @Test fun p24_dog_dark() = one("P24_스댕이", view(), true) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.DOG) }
    @Test fun p24_lv1() = one("P24_1단계", view(stage = 1, slots = """{"floor_l":null,"floor_r":null,"back":null,"wall_1":null,"wall_2":null}"""), false) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.DOG) }
    @Test fun p24_room_light() = one("P24_방", view(), false) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.ROOM) }
    @Test fun p24_room_dark() = one("P24_방", view(), true) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.ROOM) }
    @Test fun p40_theme_light() = one("P40_테마탭", view(theme = "RT_RIVER"), false) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.THEME) }
    @Test fun p40_theme_dark() = one("P40_테마탭", view(theme = "RT_RIVER"), true) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.THEME) }
    @Test fun p24_shop_light() = one("P24_바꾸기", view(), false) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.SHOP) }
    @Test fun p24_shop_dark() = one("P24_바꾸기", view(), true) { e, d -> PupDecoSheet(e, e.look!!, d, {}, {}, DecoTab.SHOP) }
    @Test fun p24_calendar() = one("P24_달력", view(), false) { e, _ ->
        PupDecoRoom(e) { PupRoomScreen(e, nav) }
        PupCalendarSheet(e.look!!) {}
    }
    @Test fun p24_memento() = one("P24_기념품카드", view(), false) { e, _ ->
        PupDecoRoom(e) { PupRoomScreen(e, nav) }
        PupMementoCard("MEM_1K", e.look!!) {}
    }

    // P-38 성격 · P-39 바꾸기 · P-41 첫 테마
    @Test fun p38_light() = one("P38_성격고르기", view(persona = null), false) { e, d ->
        PupRoomScreen(e, nav)
        PupPersonaSheet(e, e.look!!, d, {}, {}, {})
    }
    @Test fun p38_dark() = one("P38_성격고르기", view(persona = null), true) { e, d ->
        PupRoomScreen(e, nav)
        PupPersonaSheet(e, e.look!!, d, {}, {}, {})
    }
    @Test fun p39_change() = one("P39_성격바꾸기", view(), false) { e, d ->
        PupRoomScreen(e, nav)
        PupPersonaSheet(e, e.look!!, d, {}, {}, {})
    }
    @Test fun p41_light() = one("P41_첫테마", view(pickReady = true), false) { e, d ->
        PupRoomScreen(e, nav)
        PupThemePickSheet(e, d, {}, {})
    }
    @Test fun p41_dark() = one("P41_첫테마", view(pickReady = true), true) { e, d ->
        PupRoomScreen(e, nav)
        PupThemePickSheet(e, d, {}, {})
    }

    private fun view(
        stage: Int = 3,
        theme: String = "RT_BASE",
        roomColor: String = "TH_BASE",
        persona: String? = "BRAVE",
        pickReady: Boolean = false,
        slots: String = """{"floor_l":{"code":"TTPLUSH","c":1},"floor_r":{"code":"RUG","c":1},"back":{"code":"PEDOMETER","c":1},"shelf_1":{"code":"MEM_5K","c":1},"bowl_mat":{"code":"PAW_MAT","c":1}}""",
    ) = """
        {"on":true,"season":2,"points":20,"stage":$stage,"seasons_done":1,"economy":true,"holdout":false,"food":5,"ball":72,"mood":"FULL","bowl":3,
         "can_eat":true,"can_play":true,"cap_tier":"FULL","gauge":{"from_stage":$stage,"to_stage":${stage + 1},"pct":40},"missions":[],
         "yesterday":{"food":0,"ball":0,"codes":[]},"today":{"food_got":0,"ball_got":0,"left_food":4,"left_ball":14,"claimable":0},
         "pile":{"ready_n":0,"got_today":0},"attend":{"claimed":true},"night":false,"name":"보리","need_season":false,"ready_to_graduate":false,
         "color":"BLUE","wear":{"head":null,"face":null,"neck":{"code":"SCARF","c":1}},"room_color":"$roomColor","room_slots":$slots,
         "photos":{"season":2,"stages":[2]},"room_theme":"$theme","persona":${persona?.let { "\"$it\"" } ?: "null"},"last_persona":null,
         "fav_prop":"RUG","theme_pick_ready":$pickReady,"cal":{"days":12,"fed":[0,1,2,4,5,6,7,9,10,11]},"mem":{"MEM_1K":1000,"MEM_5K":5000}}
    """.trimIndent()

    private companion object {
        val ITEMS = """{"on":true,"economy":true,"items":[
          {"code":"SANTA_HAT","slot":"HEAD","colors":["BASE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"EV_WINTER"}},
          {"code":"RUN_CAP","slot":"HEAD","colors":["BLUE","PINK","MINT"],"owned":true,"placed":false,"phase":"1b","from":{"code":"Q_RUN10","n":10},"progress":10},
          {"code":"TTP_HAT","slot":"HEAD","colors":["BASE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"GIFT"}},
          {"code":"ROUND_GLASSES","slot":"FACE","colors":["BLUE","PINK","PURPLE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":80},"price":80},
          {"code":"GOGGLE","slot":"FACE","colors":["YELLOW","SKY","PINK"],"owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":120},"price":120},
          {"code":"SCARF","slot":"NECK","colors":["SKY","PINK","YELLOW"],"owned":true,"placed":false,"phase":"1b"},
          {"code":"RUN_BANDANA","slot":"NECK","colors":["BLUE","YELLOW","PURPLE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"Q_RUN30","n":30},"progress":12},
          {"code":"PAW_NECKLACE","slot":"NECK","colors":["BLUE","PINK","MINT"],"owned":false,"placed":false,"phase":"1b","from":{"code":"Q_WALK15","n":15},"progress":9},
          {"code":"RUG","slot":"ROOM","place_kind":"big","colors":["SKY","PINK","MINT"],"owned":true,"placed":true,"phase":"1b"},
          {"code":"TTPLUSH","slot":"ROOM","place_kind":"small","colors":["BASE"],"owned":true,"placed":true,"phase":"1b"},
          {"code":"PEDOMETER","slot":"ROOM","place_kind":"stand","colors":["BASE"],"owned":true,"placed":true,"phase":"1b"},
          {"code":"BANDAGE","slot":"ROOM","place_kind":"stand","colors":["BASE"],"owned":true,"placed":false,"phase":"1b"},
          {"code":"ROPE","slot":"ROOM","place_kind":"small","colors":["BLUE","PINK","MINT"],"owned":true,"placed":false,"phase":"1b","from":{"code":"SHOP","n":40},"price":40},
          {"code":"SHOE_CARE","slot":"ROOM","place_kind":"stand","colors":["BASE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"Q_REPAIR15","n":15},"progress":6},
          {"code":"DISC","slot":"ROOM","place_kind":"small","colors":["BLUE","YELLOW","PINK"],"owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":60},"price":60},
          {"code":"SQUEAK","slot":"ROOM","place_kind":"small","colors":["YELLOW","SKY","PINK"],"owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":100},"price":100},
          {"code":"PAW_MAT","slot":"ROOM","place_kind":"mat","colors":["BASE"],"owned":true,"placed":true,"phase":"1b"},
          {"code":"CAL","slot":"ROOM","place_kind":"dual","colors":["BASE"],"owned":true,"placed":false,"phase":"1b"},
          {"code":"LEASH_HOOK","slot":"ROOM","place_kind":"hang","colors":["BLUE","PINK","MINT"],"owned":false,"placed":false,"phase":"1b","from":{"code":"Q_TOGETHER3","n":3},"progress":1},
          {"code":"MEM_1K","slot":"SHELF","place_kind":"stand","colors":["BASE"],"owned":true,"placed":false,"phase":"1b","from":{"code":"MEM_1K"}},
          {"code":"MEM_5K","slot":"SHELF","place_kind":"medal","colors":["BASE"],"owned":true,"placed":true,"phase":"1b","from":{"code":"MEM_5K"}},
          {"code":"MEM_10K","slot":"SHELF","place_kind":"medal","colors":["BASE"],"owned":false,"placed":false,"phase":"1b","from":{"code":"MEM_10K"}},
          {"code":"TH_SKY","slot":"THEME","owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":80},"price":80},
          {"code":"TH_MINT","slot":"THEME","owned":true,"placed":false,"phase":"1b"},
          {"code":"RT_RIVER","slot":"THEME","owned":true,"placed":false,"phase":"1b","from":{"code":"PICK3"}},
          {"code":"RT_FOREST","slot":"THEME","owned":false,"placed":false,"phase":"1b","from":{"code":"SHOP","n":150},"price":150},
          {"code":"RT_SNOW","slot":"THEME","owned":false,"placed":false,"phase":"1b","from":{"code":"EV_WINTER3"}}]}"""
    }
}
