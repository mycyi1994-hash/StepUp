package com.stepup.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 스댕이 꾸미기 · 방 테마 · 성격(서버 0141 · 0142, 기획서 14장 · 30장). pup_me 답의 꾸미기 칸([PupLook]),
 * pup_deco_list 한 줄([PupDecoItem]), 고정 목록([PupDecoCatalog]), 소품 행동 데이터([PupPropActions]) ·
 * 자율 행동 고르기([PupAutoPicker]) · 소품 쓴 횟수([PupPropUses]).
 * 가졌는지 · 놓였는지 · 값 · 진척은 모두 서버 값이다. 앱은 무엇을 어디에 그릴지만 고른다.
 */

/** 입은 것 하나 — [color] 는 그 소품의 색 번호(1 ~ 3) */
data class PupWorn(val code: String, val color: Int)

/** 방 자리 하나에 놓인 것 — 졸업 액자는 [frame] 시즌 */
data class PupPlaced(val code: String, val color: Int, val frame: Int? = null)

data class PupLook(
    val color: String,
    val wear: Map<String, PupWorn>,
    val roomColor: String,
    /** 이 단계 방의 자리 — 값이 null 이면 빈 자리 */
    val roomSlots: Map<String, PupPlaced?>,
    val roomTheme: String,
    val persona: String?,
    val lastPersona: String?,
    val favProp: String?,
    val themePickReady: Boolean,
    val calDays: Int,
    /** 시즌 몇째 날(0부터) 가운데 밥을 준 날 — 날짜는 받지 않는다(14.13) */
    val calFed: List<Int>,
    val mem: Map<String, Int>,
    val photoSeason: Int?,
    val photoStages: List<Int>,
) {
    /** 놓인 소품(자리 → 소품) */
    val placed: Map<String, PupPlaced> get() = roomSlots.mapNotNull { (k, v) -> v?.let { k to it } }.toMap()

    fun spotOf(code: String): String? = roomSlots.entries.firstOrNull { it.value?.code == code }?.key

    fun worn(code: String): Boolean = wear.values.any { it.code == code }

    /**
     * 로티에 입힐 이름(pupdress 설정의 키) — 머리 · 얼굴 · 목 차례. 색 번호가 2 · 3 이면 "이름:색"
     * (PupDress 가 설정 colors 의 꼬리 _c2 · _c3 를 붙인 그림을 쓴다)
     */
    val dress: List<String> get() = listOf("head", "face", "neck").mapNotNull { wear[it] }.mapNotNull { w ->
        PupDecoCatalog.dressOf(w.code)?.let { if (w.color in 2..3) "$it:${w.color}" else it }
    }

    companion object {
        val EMPTY = PupLook("BLUE", emptyMap(), "TH_BASE", emptyMap(), "RT_BASE", null, null, null, false, 0, emptyList(), emptyMap(), null, emptyList())

        fun of(o: JsonObject): PupLook {
            val wear = (o["wear"] as? JsonObject).orEmpty().mapNotNull { (slot, v) ->
                val w = v as? JsonObject ?: return@mapNotNull null
                val code = w.s("code") ?: return@mapNotNull null
                slot.lowercase() to PupWorn(code, w.i("c") ?: 1)
            }.toMap()
            val slots = (o["room_slots"] as? JsonObject).orEmpty().mapValues { (_, v) -> placedOf(v) }
            val cal = o["cal"] as? JsonObject
            val photos = o["photos"] as? JsonObject
            return PupLook(
                color = o.s("color") ?: "BLUE",
                wear = wear,
                roomColor = o.s("room_color") ?: "TH_BASE",
                roomSlots = slots,
                roomTheme = o.s("room_theme") ?: "RT_BASE",
                persona = o.s("persona"),
                lastPersona = o.s("last_persona"),
                favProp = o.s("fav_prop"),
                themePickReady = o.b("theme_pick_ready"),
                calDays = cal?.i("days") ?: 0,
                calFed = (cal?.get("fed") as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.distinct(),
                mem = (o["mem"] as? JsonObject).orEmpty().mapNotNull { (k, v) -> (v as? JsonPrimitive)?.content?.toDoubleOrNull()?.toInt()?.let { k to it } }.toMap(),
                photoSeason = photos?.i("season"),
                photoStages = (photos?.get("stages") as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() },
            )
        }

        private fun placedOf(v: JsonElement?): PupPlaced? {
            val o = v as? JsonObject ?: return null
            o.i("frame")?.let { return PupPlaced("GRAD_FRAME", 1, it) }
            return PupPlaced(o.s("code") ?: return null, o.i("c") ?: 1)
        }
    }
}

/** pup_deco_list 한 줄 */
data class PupDecoItem(
    val code: String,
    val slot: String,
    val placeKind: String?,
    val colors: List<String>,
    val phase: String?,
    val owned: Boolean,
    val placed: Boolean,
    val source: String?,
    val fromCode: String?,
    val fromN: Int?,
    val progress: Int?,
    val price: Int?,
) {
    val wear: Boolean get() = slot in PupDecoCatalog.WEAR_SLOTS
    val roomColor: Boolean get() = code.startsWith("TH_")
    val theme: Boolean get() = code.startsWith("RT_")
    val prop: Boolean get() = !wear && !roomColor && !theme && slot !in setOf("BODY", "FEET", "BACK")
    val memento: Boolean get() = code.startsWith("MEM_") || code == "GRAD_FRAME"
    val shop: Boolean get() = price != null || fromCode == "SHOP"

    /** 얻는 곳 한 줄(P-24 안 가진 칸, 14.16 네 줄) */
    val source4: PupSource?
        get() = when {
            owned -> null
            shop -> null
            memento -> PupSource.RUN
            fromCode == "GIFT" -> PupSource.GIFT
            fromCode?.startsWith("EV_") == true -> PupSource.EVENT
            fromCode?.startsWith("Q_") == true -> PupSource.QUEST
            fromCode == "PICK3" -> PupSource.PICK
            else -> null
        }

    companion object {
        fun parseList(body: String): List<PupDecoItem>? = runCatching {
            val o = Json.parseToJsonElement(body) as JsonObject
            (o["items"] as? JsonArray).orEmpty().mapNotNull { of(it) }
        }.getOrNull()

        fun of(e: JsonElement): PupDecoItem? {
            val o = e as? JsonObject ?: return null
            val from = o["from"] as? JsonObject
            return PupDecoItem(
                code = o.s("code") ?: return null,
                slot = o.s("slot") ?: "ROOM",
                placeKind = o.s("place_kind"),
                colors = (o["colors"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content },
                phase = o.s("phase"),
                owned = o.b("owned"),
                placed = o.b("placed") || (o["placed"] as? JsonPrimitive)?.isString == true,
                source = o.s("source"),
                fromCode = from?.s("code"),
                fromN = from?.i("n"),
                progress = o.i("progress"),
                price = o.i("price"),
            )
        }
    }
}

enum class PupSource { QUEST, GIFT, EVENT, RUN, PICK }

/** 쓰기 답의 got(교환대 · 첫 테마) */
data class PupGot(val code: String, val kind: String?, val spot: String?, val prop: String?)

object PupDecoCatalog {
    val WEAR_SLOTS = setOf("HEAD", "FACE", "NECK")

    /** 내 색 6(14.3) — 견본 색 */
    val MY_COLORS = linkedMapOf(
        "BLUE" to 0xFFA1B7D9, "SKY" to 0xFFAED0E0, "MINT" to 0xFFA7D7C6,
        "YELLOW" to 0xFFDFD1AA, "PINK" to 0xFFE1B7C3, "PURPLE" to 0xFFC5BADE,
    )

    /** 방 색(14.4) — 벽 · 바닥(밝게). 기본은 단계 그림 그대로 */
    val ROOM_COLORS = linkedMapOf(
        "TH_BASE" to null, "TH_SKY" to (0xFFDDEBFA to 0xFFEFE3D2), "TH_MINT" to (0xFFDCF1E8 to 0xFFE8DCC8),
        "TH_LEMON" to (0xFFFAF0CF to 0xFFE6D3BA), "TH_PEACH" to (0xFFFBE2D8 to 0xFFEBD6C4), "TH_LAVENDER" to (0xFFE8E1F7 to 0xFFE3D8CC),
    )

    /** 방 테마(30.1) — 1-b 첫 묶음 + 둘째 묶음(서버가 열면 목록에 온다) */
    val THEMES = listOf("RT_BASE", "RT_RIVER", "RT_FOREST", "RT_SNOW", "RT_BEACH", "RT_RACE")
    val THEME_PROP = mapOf("RT_RIVER" to "TENT", "RT_FOREST" to "LEAF_PILE", "RT_BEACH" to "SWIM_RING", "RT_SNOW" to "SLED", "RT_RACE" to "WATER_TABLE")
    val THEME_PICK = listOf("RT_RIVER", "RT_FOREST")
    val THEME_PROPS = THEME_PROP.values.toSet()

    val PERSONAS = listOf("BRAVE", "CALM", "SHY", "PLAYFUL")

    /** 성격이 좋아하는 무리(30.5, personality.json group_mult) */
    val PERSONA_MULT: Map<String, Map<String, Double>> = mapOf(
        "BRAVE" to mapOf("움직임" to 2.0, "기록" to 1.2, "쉼" to .7),
        "CALM" to mapOf("쉼" to 2.0, "돌봄" to 1.2, "움직임" to .6),
        "SHY" to mapOf("숨기" to 2.0, "쉼" to 1.2, "장난" to .6),
        "PLAYFUL" to mapOf("장난" to 2.0, "움직임" to 1.3, "기록" to .6),
    )
    val GROUP_WEIGHT = mapOf("움직임" to 1.2, "장난" to 1.2, "쉼" to .8, "숨기" to .8, "돌봄" to .7, "기록" to .5)

    /** 성격마다 러그에서 기다리는 대기 수(scheduler.json wait) */
    fun waitIdles(persona: String?): Int = when (persona) { "BRAVE", "PLAYFUL" -> 3; else -> 4 }

    /** 로티에 입힐 pupdress 이름 — 입힐 그림 값이 납품된 것만(왕관 · 산타 모자 · 목도리 + 보충 납품 12-08 몸 소품 다섯) */
    fun dressOf(code: String): String? = when (code) {
        "CROWN" -> "crown"
        "SANTA_HAT" -> "hat"
        "SCARF" -> "scarf"
        "RUN_CAP" -> "run_cap"
        "ROUND_GLASSES" -> "round_glasses"
        "GOGGLE" -> "goggle"
        "RUN_BANDANA" -> "bandana"
        "PAW_NECKLACE" -> "paw_necklace"
        else -> null
    }

    /** 단계 방마다 쓰는 자리와 받는 종류(서버 설정 pup_room_spots 기본값과 같다) */
    val ROOM_SPOTS: Map<Int, Map<String, List<String>>> = run {
        val floor = listOf("big", "small", "stand")
        val back = listOf("small", "stand")
        val wall = listOf("medal", "hang", "dual")
        // 5 · 6 · 7단계 선반에는 인형(TTPLUSH) 칸이 없다(12-08 결정 — 인형은 바닥 칸에)
        val shelf = listOf("stand", "medal", "dual")
        mapOf(
            1 to linkedMapOf("floor_l" to floor, "floor_r" to floor, "back" to back, "wall_1" to wall, "wall_2" to wall),
            2 to linkedMapOf("floor_l" to floor, "floor_r" to floor, "back" to back, "wall_1" to wall, "wall_2" to wall),
            3 to linkedMapOf("floor_l" to back, "floor_r" to floor, "back" to back, "shelf_1" to listOf("medal", "TTPLUSH"), "bowl_mat" to listOf("mat")),
            4 to linkedMapOf("floor_l" to floor, "floor_r" to floor, "back" to back, "wall_1" to wall, "bowl_mat" to listOf("mat")),
            5 to linkedMapOf("floor_r" to floor, "wall_1" to wall, "shelf_1" to shelf, "shelf_2" to shelf, "bowl_mat" to listOf("mat")),
            6 to linkedMapOf("floor_l" to floor, "floor_r" to floor, "back" to back, "wall_1" to wall, "wall_2" to wall, "shelf_1" to shelf, "shelf_2" to shelf, "bowl_mat" to listOf("mat")),
            7 to linkedMapOf("floor_l" to floor, "floor_r" to floor, "wall_1" to wall, "shelf_1" to shelf, "bowl_mat" to listOf("mat")),
        )
    }

    /**
     * 밥그릇 · 출석 상자와 자리가 겹치는 칸(12-08 결정) — 꾸미기(P-24) 배치 목록에서 뺀다. 이미 놓인 소품은 그대로 그린다.
     * 1 · 4 · 6단계 floor_l(밥그릇), 1 · 3단계 back(출석 상자)
     */
    val SHARED_SPOTS: Map<Int, Set<String>> = mapOf(1 to setOf("floor_l", "back"), 3 to setOf("back"), 4 to setOf("floor_l"), 6 to setOf("floor_l"))

    /** 꾸미기에서 고를 수 있는 자리(겹치는 칸 빼고) */
    fun pickSpots(stage: Int): List<String> {
        val k = stage.coerceIn(1, 7)
        return ROOM_SPOTS[k].orEmpty().keys.filter { it !in SHARED_SPOTS[k].orEmpty() }
    }

    /** 놓는 종류 — 서버 place_kind 가 비었으면(테마 소품 · 예전 줄) 이름으로 */
    fun kindOf(code: String, placeKind: String?): String = placeKind ?: when (code) {
        in THEME_PROPS -> "big"
        "MEM_5K", "MEM_10K", "MEM_100K" -> "medal"
        "MEM_1K", "MEM_HALF", "GRAD_FRAME" -> "stand"
        else -> "small"
    }

    /** [stage] 방의 [spot] 에 [code] 를 놓을 수 있나 */
    fun accepts(stage: Int, spot: String, code: String, placeKind: String?): Boolean {
        val list = ROOM_SPOTS[stage.coerceIn(1, 7)]?.get(spot) ?: return false
        if (code == "DOGHOUSE" && !doghouseFits(stage, spot)) return false
        return code in list || kindOf(code, placeKind) in list
    }

    /** 강아지 집은 1 · 2단계 바닥 왼쪽, 3단계 바닥 오른쪽, 4단계 둘 다, 5 ~ 7단계 없음(14.9) */
    fun doghouseFits(stage: Int, spot: String): Boolean = when (stage) {
        1, 2 -> spot == "floor_l"
        3 -> spot == "floor_r"
        4 -> spot == "floor_l" || spot == "floor_r"
        else -> false
    }

    fun spotsFor(stage: Int, code: String, placeKind: String?): List<String> =
        pickSpots(stage).filter { accepts(stage, it, code, placeKind) }

    /** 목록 머리글(14.16) */
    enum class Group { HEAD, FACE, NECK, FLOOR, SHELF, WALL, MEMENTO }

    fun groupOf(item: PupDecoItem): Group? = when {
        item.slot == "HEAD" -> Group.HEAD
        item.slot == "FACE" -> Group.FACE
        item.slot == "NECK" -> Group.NECK
        item.memento -> Group.MEMENTO
        item.roomColor || item.theme -> null
        else -> when (kindOf(item.code, item.placeKind)) {
            "hang", "dual" -> Group.WALL
            "medal" -> Group.SHELF
            else -> if (kindOf(item.code, item.placeKind) == "stand") Group.SHELF else Group.FLOOR
        }
    }
}

/** 소품 하나의 행동(items_actions.json) — 무리 · 말풍선 앞붙임 · 단계별 흐름(클립 차례) */
data class PupPropAction(val code: String, val group: String, val linePrefix: String?, val flows: List<PupPropFlow>) {
    /** [stage] 에서 쓸 흐름 — [visit] 번째로 들를 때 다음 벌 */
    fun flow(stage: Int, visit: Int): PupPropFlow? {
        val list = flows.filter { stage in it.from..it.to }
        if (list.isEmpty()) return null
        return list[visit.mod(list.size)]
    }
}

data class PupPropFlow(val mode: String, val from: Int, val to: Int, val clips: List<String>) {
    /** _lr 클립은 소품이 스댕이 왼쪽이면 _l, 아니면 _r(30.3 clip_resolve) */
    fun resolved(propLeft: Boolean): List<String> = clips.map { c ->
        if (c.endsWith("_lr")) c.removeSuffix("_lr") + if (propLeft) "_l" else "_r" else c
    }
}

object PupPropActions {
    fun parse(text: String): Map<String, PupPropAction> = runCatching {
        val root = Json.parseToJsonElement(text) as JsonObject
        (root["items"] as? JsonArray).orEmpty().mapNotNull { e ->
            val o = e as? JsonObject ?: return@mapNotNull null
            val code = o.s("code") ?: return@mapNotNull null
            val flows = (o["flows"] as? JsonArray).orEmpty().mapNotNull { f ->
                val fo = f as? JsonObject ?: return@mapNotNull null
                val st = (fo["stages"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toIntOrNull() }.orEmpty()
                val steps = (fo["steps"] as? JsonArray).orEmpty().flatMap { s ->
                    val so = s as? JsonObject ?: return@flatMap emptyList()
                    val clip = so.s("clip") ?: return@flatMap emptyList()
                    List((so.i("n") ?: 1).coerceIn(1, 6)) { clip }
                }
                if (st.isEmpty() || steps.isEmpty()) null else PupPropFlow(fo.s("mode") ?: "SIDE", st.first(), st.last(), steps)
            }
            code to PupPropAction(code, o.s("group") ?: "쉼", o.s("line_prefix"), flows)
        }.toMap()
    }.getOrDefault(emptyMap())
}

/**
 * 자율 행동 고르기(30.6 — 가중 라운드로빈, 확률 없음). 후보마다 credit += w, 가장 큰 후보를 고르고 credit −= Σw.
 * 같은 소품 두 번 연속은 하지 않는다. 같은 날 다시 들르면 [credits] 를 이어 쓴다(부르는 쪽 메모리).
 */
class PupAutoPicker(private val credits: MutableMap<String, Double> = HashMap()) {
    var last: String? = null
        private set

    fun next(candidates: Map<String, Double>): String? {
        val cands = candidates.filter { it.value > 0 }
        if (cands.isEmpty()) return null
        val usable = if (cands.size > 1) cands - (last ?: "") else cands
        val sum = usable.values.sum()
        usable.forEach { (k, w) -> credits[k] = (credits[k] ?: 0.0) + w }
        val pick = usable.keys.sortedWith(compareByDescending<String> { credits[it] ?: 0.0 }.thenBy { it }).first()
        credits[pick] = (credits[pick] ?: 0.0) - sum
        last = pick
        return pick
    }

    companion object {
        /** 후보 무게 = 무리 무게 × 성격 배수(없으면 1) × 좋아하는 소품 1.5 × 그 단계에 흐름이 없으면 0.3 */
        fun weight(group: String, persona: String?, favorite: Boolean, usable: Boolean): Double {
            val base = PupDecoCatalog.GROUP_WEIGHT[group] ?: .8
            val mult = persona?.let { PupDecoCatalog.PERSONA_MULT[it]?.get(group) } ?: 1.0
            return base * mult * (if (favorite) 1.5 else 1.0) * (if (usable) 1.0 else .3)
        }
    }
}

/** 소품 쓴 횟수(pup_prop_log — 누름 tap · 스스로 self). 하루치를 모아 나갈 때 보낸다 */
class PupPropUses {
    private val day = HashMap<String, IntArray>()
    var dayKey: String? = null
        private set

    fun add(today: String, code: String, self: Boolean) {
        if (dayKey != today) { day.clear(); dayKey = today }
        val v = day.getOrPut(code) { IntArray(2) }
        if (self) v[1]++ else v[0]++
    }

    fun isEmpty(): Boolean = day.isEmpty()
    fun clear() { day.clear(); dayKey = null }

    /** {"TENT": {"tap": 1, "self": 2}} — 같은 날은 서버가 큰 값만 남기므로 그날 모은 값 그대로 */
    fun payload(): JsonObject = JsonObject(day.mapValues { (_, v) -> JsonObject(mapOf("tap" to JsonPrimitive(v[0]), "self" to JsonPrimitive(v[1]))) })
}

private fun JsonObject?.orEmpty(): Map<String, JsonElement> = this ?: emptyMap()
private fun JsonArray?.orEmpty(): List<JsonElement> = this ?: emptyList()
private fun JsonObject.b(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content == "true"
private fun JsonObject.i(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.toDoubleOrNull()?.toInt()
private fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull && it.isString }?.content
