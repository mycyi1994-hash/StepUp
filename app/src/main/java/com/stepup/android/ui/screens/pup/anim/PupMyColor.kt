package com.stepup.android.ui.screens.pup.anim

import android.content.Context
import android.graphics.Bitmap
import com.airbnb.lottie.LottieComposition
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull

/**
 * 내 색(기획서 14.3 — 보충 납품 12-08 mycolor/). 내 색은 털이 아니라 리본 · 소품 색이다.
 * 로티는 그대로 두고 머리(head_base) · 몸(body) 그림만 그 색 판(rig/lv<단계>_<부위>_<색>.png)으로 바꿔 끼운다.
 * 어느 그림인지는 납품 lottie_refids.json(단계 → 부위 → 파일 이름 → refId)을 먼저 보고, 목록에 없는 파일(성격 판 등)은
 * 맨 위 층 가운데 이름이 head_base · body 인 그림 층의 refId 를 쓴다. 파랑(BLUE)은 기본 그림 그대로다.
 * 1단계(엎드린 아기)는 색 판이 없다. 3 ~ 7단계 색 판은 그 단계 내려받기 묶음에 있다 — 아직 없으면 기본 그림.
 */
object PupMyColor {
    const val BASE = "BLUE"
    const val REFIDS = "assets/pup/p14/mycolor/lottie_refids.json"
    val PARTS = listOf("head_base", "body")

    private val json = Json { ignoreUnknownKeys = true }
    @Volatile private var refids: JsonObject? = null
    @Volatile private var refidsRead = false

    fun colored(color: String?, stage: Int): Boolean = color != null && color != BASE && stage in 2..7

    fun rigPath(stage: Int, part: String, color: String): String =
        "assets/pup/p14/mycolor/rig/lv${stage}_${part}_${color.lowercase()}.png"

    /**
     * 정지 그림(움직임 줄이기 · 로딩 중 — 보충 납품 st/p<단계>_1, 내 색 still/p<단계>_1_<색>). 앞 것부터.
     * 색 판이 아직 없으면 기본 정지 그림.
     */
    fun stillPaths(stage: Int, color: String?): Array<String> {
        val k = stage.coerceIn(1, 7)
        val base = "assets/pup/st/p${k}_1.png"
        return if (colored(color, k)) arrayOf("assets/pup/p14/mycolor/still/p${k}_1_${color!!.lowercase()}.png", base) else arrayOf(base)
    }

    /** [file] (anim/ 기준) 의 부위 → refId. 목록 → 층 이름 차례 */
    internal fun refIdsOf(table: JsonObject?, lottie: JsonObject?, file: String, stage: Int): Map<String, String> {
        val name = file.substringAfterLast('/')
        val byTable = (table?.get("lv$stage") as? JsonObject)?.let { lv ->
            PARTS.mapNotNull { part ->
                val ref = ((((lv[part] as? JsonObject)?.get("files") as? JsonObject)?.get(name) as? JsonObject)?.get("refId") as? JsonPrimitive)?.contentOrNull
                ref?.let { part to it }
            }.toMap()
        }.orEmpty()
        if (byTable.size == PARTS.size || lottie == null) return byTable
        val layers = (lottie["layers"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
        val byLayer = PARTS.mapNotNull { part ->
            layers.firstOrNull { (it["nm"] as? JsonPrimitive)?.contentOrNull == part && (it["ty"] as? JsonPrimitive)?.intOrNull == 2 }
                ?.let { (it["refId"] as? JsonPrimitive)?.contentOrNull }?.let { part to it }
        }.toMap()
        return byLayer + byTable
    }

    /** [comp] 의 머리 · 몸 그림을 [color] 판으로 바꾼다(IO 스레드). [raw] 는 그 로티 글 — 목록에 없는 파일일 때만 읽는다 */
    fun paint(ctx: Context, comp: LottieComposition, raw: String, file: String, stage: Int, color: String) {
        if (!colored(color, stage)) return
        val table = table(ctx)
        val name = file.substringAfterLast('/')
        val listed = (table?.get("lv$stage") as? JsonObject)?.let { lv ->
            PARTS.all { (((lv[it] as? JsonObject)?.get("files") as? JsonObject)?.get(name)) != null }
        } == true
        val lottie = if (listed) null else runCatching { json.parseToJsonElement(raw) as JsonObject }.getOrNull()
        refIdsOf(table, lottie, file, stage).forEach { (part, ref) ->
            val asset = comp.images[ref] ?: return@forEach
            val src = PupLottieLoader.bitmap(ctx, rigPath(stage, part, color)) ?: return@forEach
            val w = asset.width.takeIf { it > 0 } ?: src.width
            val h = asset.height.takeIf { it > 0 } ?: src.height
            val full = if (src.width == w && src.height == h) src else Bitmap.createScaledBitmap(src, w, h, true)
            asset.bitmap = full
            // 몸을 위 · 다리 둘로 나눈 판(lv4 play — img_11_top · img_11_legs): 같은 폭이면 위는 위에서, 다리는 아래에서 잘라 쓴다
            listOf("_top" to true, "_legs" to false).forEach { (suffix, fromTop) ->
                val piece = comp.images[ref + suffix] ?: return@forEach
                if (piece.width != w || piece.height <= 0 || piece.height > h) return@forEach
                piece.bitmap = Bitmap.createBitmap(full, 0, if (fromTop) 0 else h - piece.height, w, piece.height)
            }
        }
    }

    private fun table(ctx: Context): JsonObject? {
        if (refidsRead) return refids
        synchronized(this) {
            if (!refidsRead) {
                refids = runCatching {
                    PupAssetStore.open(ctx, REFIDS)?.use { json.parseToJsonElement(it.readBytes().decodeToString()) as JsonObject }
                }.getOrNull()
                refidsRead = true
            }
        }
        return refids
    }
}
