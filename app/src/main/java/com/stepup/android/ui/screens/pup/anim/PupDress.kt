package com.stepup.android.ui.screens.pup.anim

import android.content.Context
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

/**
 * 스댕이 꾸미기 부착기 — 납품 proto/pupdress.js 를 Kotlin 으로 옮긴 것(꾸미기 갈래가 쓴다).
 *
 * 쓰는 법:
 * - 화면은 `CompositionLocalProvider(LocalPupDress provides listOf("hat", "scarf")) { PupLottie(stage, action) }`.
 *   [PupLottie] 가 로티 JSON 에 소품 이미지 층을 넣어 그린다(같은 slot 은 나중 것만, 그 단계에 없는 소품은 뺀다).
 * - 직접 쓸 때: `PupDress.dress(json, items, stage, PupDress.config(ctx)!!) { name -> 그림 폭 to 높이 }` → 새 JSON 글.
 * - 값(위치 · 크기 · 회전 · 앞뒤 · slot · cut)은 assets/pup14/proto/pupdress_config.json, 그림은
 *   assets/pup14/proto/pupdress/<이름>.webp(tools/pup_assets.py 가 pupdress_assets.js 에서 꺼냄).
 *
 * 규칙(pupdress.js 와 같다):
 * - 소품은 리그 널(ty 3, head_base_rig · neck_rig · body_rig — 단계 값 parent 차례)의 자식 이미지 층(ind 3000부터).
 * - 앞서 입힌 소품(dress_ 층 · asset · 마스크)은 빼고 다시 입힌다.
 * - w = ratio × 그 단계 head_w(단계 값 w 가 있으면 그것), 크기 = w / 그림 폭 × 100, flip 이면 가로 뒤집기.
 * - z.above 의 가장 위 층 바로 위, z.below 보다는 아래. 리그 파츠보다 앞의 효과 층(하트 · Zzz 등)은 늘 소품 앞.
 * - 이름 뒤 ":2" · ":3" 은 색 번호 — 설정 items.<이름>.colors.<번호>.suffix(_c2 · _c3)를 그림 이름에 붙인다(보충 납품 12-08 몸 소품).
 *   색이 없는 소품이나 모르는 번호면 기본 그림.
 * - cut 이 있으면 head_base 층에 「cut.y 선 아래만 보이기」 마스크(모자 · 왕관 씌우기). 좌표는 그 층의 a · p · s 로 옮긴다.
 */
object PupDress {
    const val PREFIX = "dress_"
    const val IND_BASE = 3000
    /** 로티 안 소품 그림의 u — [PupLottieLoader] 가 [ASSET_DIR] 에서 연다 */
    const val DIR = "dress/"
    const val ASSET_DIR = "proto/pupdress"
    const val CONFIG = "proto/pupdress_config.json"

    private val json = Json { ignoreUnknownKeys = true }
    @Volatile private var cached: JsonObject? = null

    fun config(ctx: Context): JsonObject? = cached ?: runCatching {
        PupAssetStore.open(ctx, CONFIG)?.use { json.parseToJsonElement(it.readBytes().decodeToString()).jsonObject }
    }.getOrNull()?.also { cached = it }

    /** "이름:색" → 이름 */
    fun baseName(item: String): String = item.substringBefore(':')

    /** "이름:색" → 색 번호(없으면 1) */
    fun colorOf(item: String): Int = item.substringAfter(':', "1").toIntOrNull() ?: 1

    /** 같은 slot 에 둘 이상이면 나중 것만, 모르는 이름은 뺀다(넣은 차례 유지) */
    fun normalize(items: List<String>, config: JsonObject): List<String> {
        val defs = config.obj("items") ?: return emptyList()
        val bySlot = LinkedHashMap<String, String>()
        items.forEach { item -> defs.obj(baseName(item))?.let { bySlot[it.str("slot") ?: baseName(item)] = item } }
        return items.filter { item -> defs.obj(baseName(item))?.let { bySlot[it.str("slot") ?: baseName(item)] == item } == true }.distinct()
    }

    /** 그 단계에서 입힐 수 있는 소품 */
    fun available(stage: Int, config: JsonObject): List<String> {
        val lv = config.obj("levels")?.obj(stage.toString()) ?: return emptyList()
        return config.obj("items")?.keys.orEmpty().filter { n -> lv.obj(n)?.let { it["off"]?.jsonPrimitive?.contentOrNull != "true" } == true }
    }

    /**
     * [lottie] 로티 JSON 글에 [items] 를 입힌 새 글. [size] 는 소품 그림 이름(img 또는 소품 이름) → 폭 · 높이(없으면 그 소품은 뺀다).
     */
    fun dress(lottie: String, items: List<String>, stage: Int, config: JsonObject, size: (String) -> Pair<Int, Int>?): String {
        val src = json.parseToJsonElement(lottie).jsonObject
        return json.encodeToString(JsonObject.serializer(), dress(src, items, stage, config, size))
    }

    fun dress(src: JsonObject, items: List<String>, stage: Int, config: JsonObject, size: (String) -> Pair<Int, Int>?): JsonObject {
        val lv = config.obj("levels")?.obj(stage.toString()) ?: return src
        val defs = config.obj("items") ?: return src
        val parts = config["parts"]?.jsonArray?.mapNotNull { it.jsonPrimitive.contentOrNull }.orEmpty()
        val layers = src["layers"]?.jsonArray.orEmpty()
            .map { it.jsonObject }
            .filter { it.str("nm")?.startsWith(PREFIX) != true }
            .map(::stripCut)
            .toMutableList()
        val assets = src["assets"]?.jsonArray.orEmpty().map { it.jsonObject }
            .filter { it.str("id")?.startsWith(PREFIX) != true }
            .toMutableList()
        val op = src["op"] ?: JsonPrimitive(0)
        val used = layers.mapNotNull { it["ind"]?.jsonPrimitive?.intOrNull }.toMutableSet()
        var n = 0
        normalize(items, config).forEach { item ->
            val name = baseName(item)
            val it = defs.obj(name) ?: return@forEach
            val v = lv.obj(name) ?: return@forEach
            if (v["off"]?.jsonPrimitive?.contentOrNull == "true") return@forEach
            val w = v.num("w") ?: run {
                val ratio = v.num("ratio") ?: it.num("ratio") ?: return@forEach
                val headW = lv.num("head_w") ?: return@forEach
                ratio * headW
            }
            val suffix = it.obj("colors")?.obj(colorOf(item).toString())?.str("suffix").orEmpty()
            val imgKey = (v.str("img") ?: name) + suffix
            val (iw, ih) = size(imgKey) ?: return@forEach
            val parents = (v["parent"] ?: it["parent"])?.jsonArray?.mapNotNull { p -> p.jsonPrimitive.contentOrNull }.orEmpty()
            val parent = parents.firstNotNullOfOrNull { pn -> layers.firstOrNull { l -> l.str("nm") == pn && l.int("ty") == 3 } } ?: return@forEach
            val z = v.obj("z") ?: it.obj("z")
            var pos = 0
            idxByName(layers, z?.strs("above")).takeIf { a -> a.isNotEmpty() }?.let { a -> pos = a.min() }
            idxByName(layers, z?.strs("below")).takeIf { b -> b.isNotEmpty() }?.let { b -> pos = maxOf(pos, b.max() + 1) }
            val fp = layers.indexOfFirst { l -> l.int("ty") == 2 && l.str("nm") in parts }.let { i -> if (i < 0) layers.size else i }
            for (ei in 0 until fp) if (isEffect(layers[ei], parts)) pos = maxOf(pos, ei + 1)
            val anc = (v["anchor"] ?: it["anchor"])?.jsonArray?.mapNotNull { a -> a.jsonPrimitive.doubleOrNull } ?: listOf(0.5, 0.5)
            val sc = w / iw * 100.0
            val sx = if (v["flip"]?.jsonPrimitive?.contentOrNull == "true") -sc else sc
            val aid = PREFIX + name
            assets += buildJsonObject {
                put("id", aid); put("w", iw); put("h", ih); put("u", DIR); put("p", "$imgKey.webp"); put("e", 0)
            }
            var ind = IND_BASE + n
            while (ind in used) ind++
            used += ind; n++
            val layer = buildJsonObject {
                put("ddd", 0); put("ind", ind); put("ty", 2); put("nm", aid); put("cl", "png"); put("refId", aid); put("sr", 1)
                put("parent", parent["ind"] ?: JsonPrimitive(0))
                put("ks", buildJsonObject {
                    put("a", static(anc.getOrElse(0) { 0.5 } * iw, anc.getOrElse(1) { 0.5 } * ih, 0.0))
                    put("p", static(v.num("x") ?: 0.0, v.num("y") ?: 0.0, 0.0))
                    put("s", static(sx, sc, 100.0))
                    put("r", buildJsonObject { put("a", 0); put("k", v.num("r") ?: 0.0) })
                    put("o", buildJsonObject { put("a", 0); put("k", v.num("o") ?: 100.0) })
                })
                put("ao", 0); put("ip", 0); put("op", op); put("st", 0); put("bm", 0)
            }
            layers.add(pos.coerceIn(0, layers.size), layer)
            v.obj("cut")?.let { cut ->
                val target = cut.str("layer") ?: "head_base"
                val ti = idxByName(layers, listOf(target)).firstOrNull() ?: return@let
                val tl = layers[ti]
                val ta = assets.firstOrNull { a -> a.str("id") == tl.str("refId") }
                layers[ti] = addCut(tl, cut, ta)
            }
        }
        return JsonObject(src + mapOf("layers" to JsonArray(layers), "assets" to JsonArray(assets)))
    }

    private fun idxByName(layers: List<JsonObject>, names: List<String>?): List<Int> = names.orEmpty().mapNotNull { nm ->
        layers.indexOfFirst { it.str("nm") == nm && it.int("ty") != 3 }.takeIf { it >= 0 }
    }

    private fun isEffect(l: JsonObject, parts: List<String>): Boolean {
        if (l.str("nm")?.startsWith(PREFIX) == true) return false
        val ty = l.int("ty")
        return ty == 4 || (ty == 2 && l.str("nm") !in parts)
    }

    private fun staticVal(prop: JsonElement?, def: List<Double>): List<Double> {
        val o = prop as? JsonObject ?: return def
        val k = o["k"] ?: return def
        val animated = o["a"]?.jsonPrimitive?.intOrNull == 1
        val arr = if (animated) (k as? JsonArray)?.firstOrNull()?.let { (it as? JsonObject)?.get("s") } else k
        return (arr as? JsonArray)?.mapNotNull { it.jsonPrimitive.doubleOrNull }?.takeIf { it.size >= 2 } ?: def
    }

    private fun addCut(layer: JsonObject, cut: JsonObject, asset: JsonObject?): JsonObject {
        val ks = layer.obj("ks")
        val p = staticVal(ks?.get("p"), listOf(0.0, 0.0, 0.0))
        val s = staticVal(ks?.get("s"), listOf(100.0, 100.0, 100.0))
        val a = staticVal(ks?.get("a"), listOf(0.0, 0.0, 0.0))
        fun toY(y: Double) = a[1] + (y - p[1]) / (s[1] / 100.0)
        fun toX(x: Double) = a[0] + (x - p[0]) / (s[0] / 100.0)
        val w = asset?.num("w") ?: 2000.0
        val h = asset?.num("h") ?: 2000.0
        val l = -w; val r = 2 * w; val b = 2 * h; val t = -h
        val y = toY(cut.num("y") ?: 0.0)
        val x0 = cut.num("x0"); val x1 = cut.num("x1")
        val v: List<Pair<Double, Double>> = if (x0 != null && x1 != null) {
            val a0 = toX(x0); val a1 = toX(x1)
            listOf(l to t, a0 to t, a0 to y, a1 to y, a1 to t, r to t, r to b, l to b)
        } else listOf(l to y, r to y, r to b, l to b)
        val mask = buildJsonObject {
            put("inv", false); put("mode", "a"); put("nm", PREFIX + "cut")
            put("o", buildJsonObject { put("a", 0); put("k", 100) })
            put("x", buildJsonObject { put("a", 0); put("k", 0) })
            put("pt", buildJsonObject {
                put("a", 0)
                put("k", buildJsonObject {
                    put("i", buildJsonArray { v.forEach { _ -> add(buildJsonArray { add(JsonPrimitive(0)); add(JsonPrimitive(0)) }) } })
                    put("o", buildJsonArray { v.forEach { _ -> add(buildJsonArray { add(JsonPrimitive(0)); add(JsonPrimitive(0)) }) } })
                    put("v", buildJsonArray { v.forEach { (vx, vy) -> add(buildJsonArray { add(JsonPrimitive(vx)); add(JsonPrimitive(vy)) }) } })
                    put("c", true)
                })
            })
        }
        val masks = layer["masksProperties"]?.jsonArray.orEmpty() + mask
        return JsonObject(layer + mapOf("masksProperties" to JsonArray(masks), "hasMask" to JsonPrimitive(true)))
    }

    private fun stripCut(layer: JsonObject): JsonObject {
        val masks = layer["masksProperties"]?.jsonArray ?: return layer
        val kept = masks.filter { (it as? JsonObject)?.str("nm")?.startsWith(PREFIX) != true }
        if (kept.size == masks.size) return layer
        return if (kept.isEmpty()) JsonObject(layer - "masksProperties" - "hasMask")
        else JsonObject(layer + ("masksProperties" to JsonArray(kept)))
    }

    private fun static(x: Double, y: Double, z: Double) = buildJsonObject {
        put("a", 0)
        put("k", buildJsonArray { add(JsonPrimitive(x)); add(JsonPrimitive(y)); add(JsonPrimitive(z)) })
    }

    private fun JsonObject.obj(key: String): JsonObject? = this[key] as? JsonObject
    private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
    private fun JsonObject.int(key: String): Int? = (this[key] as? JsonPrimitive)?.intOrNull
    private fun JsonObject.num(key: String): Double? = (this[key] as? JsonPrimitive)?.doubleOrNull
    private fun JsonObject.strs(key: String): List<String>? = (this[key] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
}
