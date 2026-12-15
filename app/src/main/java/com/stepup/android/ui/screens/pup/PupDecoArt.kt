package com.stepup.android.ui.screens.pup

import android.content.Context
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupLook
import com.stepup.android.domain.PupPlaced
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import com.stepup.android.ui.theme.StepUpSans
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 꾸민 방 그림(기획서 14.4 · 14.5 · 14.9 · 14.10 · 30.1). 자리 좌표는 납품 slots_ext.json(앱 방 px 720 × 465)이고,
 * 판(412dp, 방 730 정사각)으로는 live_slots.json 의 단계별 자르기로 옮긴다: X = left + (ox + x·s)·fz, Y = top + (oy + y·s)·fz.
 * 층: 테마 방 → 방 색 → 뒤(z back) 소품 · 이름표 · 밥그릇 받침 → (살아 있는 물건 · 강아지) → 앞(z front) 소품 · 누르는 곳.
 */

private const val FZ = 0.6083f

/** 단계별 앱 방 px → 판 dp 자르기(live_slots.json rooms[k]) */
@Immutable
private data class Crop(val s: Float, val ox: Float, val oy: Float, val left: Float, val top: Float) {
    fun x(px: Float) = left + (ox + px * s) * FZ
    fun y(px: Float) = top + (oy + px * s) * FZ
    fun w(px: Float) = px * s * FZ
}

private val CROPS = listOf(
    Crop(1.666f, -0.6f, 400.4f, -151.2f, 0f), Crop(1.666f, -0.6f, 400.4f, -151.2f, 0f),
    Crop(1.666f, -0.6f, 412.4f, -151.2f, 0f), Crop(1.666f, -0.6f, 403.4f, -151.2f, 0f),
    Crop(1.534f, 45.6f, 340.6f, -160.4f, 0f), Crop(1.666f, -0.6f, 377.4f, -159.2f, 0f),
    Crop(1.664f, 0.4f, 380.6f, -165.9f, 0f),
)

private fun crop(stage: Int) = CROPS[stage.coerceIn(1, 7) - 1]

/** 밥그릇 받침(14.5) — 앱 px left, top, w, h. 1 · 2단계는 받침 자리가 없다 */
private val MAT = mapOf(
    3 to floatArrayOf(164.3f, 335.4f, 121f, 34.2f), 4 to floatArrayOf(164.7f, 341.2f, 118.7f, 33.6f),
    5 to floatArrayOf(161.4f, 391.3f, 114.9f, 32.5f), 6 to floatArrayOf(178.1f, 320.1f, 90.2f, 25.5f),
    7 to floatArrayOf(184.0f, 360.5f, 92.5f, 26.1f),
)

/** 이름표(14.10) — 앱 px left, top, w, h */
private val PLATE = mapOf(
    1 to floatArrayOf(243f, 168f, 78f, 36f), 2 to floatArrayOf(154f, 155.8f, 84f, 38.5f), 3 to floatArrayOf(301f, 100f, 78f, 36f),
    4 to floatArrayOf(288f, 38f, 60f, 26.7f), 5 to floatArrayOf(248f, 93.4f, 84f, 37.2f), 6 to floatArrayOf(397f, 102.9f, 86f, 38.2f),
    7 to floatArrayOf(478f, 230.4f, 88f, 39.2f),
)

/** 한 자리 — 앱 px 바닥 가운데(x, y), 앞인가, 소품마다 놓는 칸 */
@Immutable
data class PupSpotGeo(val id: String, val x: Float, val y: Float, val front: Boolean, val kind: String, val place: Map<String, PupPlaceGeo>)

@Immutable
data class PupPlaceGeo(val left: Float, val top: Float, val w: Float, val h: Float, val file: String?)

/** slots_ext.json — 단계 → 자리 */
object PupSpotData {
    @Volatile private var cached: Map<Int, List<PupSpotGeo>>? = null

    fun of(context: Context): Map<Int, List<PupSpotGeo>> = cached ?: load(context).also { cached = it }

    private fun load(context: Context): Map<Int, List<PupSpotGeo>> = runCatching {
        val text = (PupAssetStore.open(context, "assets/pup/p14_ext/slots_ext.json") ?: context.assets.open("pup14/assets/pup/p14_ext/slots_ext.json"))
            .use { it.readBytes().decodeToString() }
        parse(text)
    }.getOrDefault(emptyMap())

    fun parse(text: String): Map<Int, List<PupSpotGeo>> {
        val rooms = (Json.parseToJsonElement(text) as JsonObject)["rooms"] as? JsonObject ?: return emptyMap()
        return rooms.mapNotNull { (k, v) ->
            val stage = k.toIntOrNull() ?: return@mapNotNull null
            val cells = ((v as? JsonObject)?.get("cells") as? JsonArray).orEmpty().mapNotNull { c ->
                val o = c as? JsonObject ?: return@mapNotNull null
                val place = (o["place"] as? JsonObject).orEmpty().mapNotNull { (code, pv) ->
                    val p = pv as? JsonObject ?: return@mapNotNull null
                    code to PupPlaceGeo(p.f("left") ?: return@mapNotNull null, p.f("top") ?: 0f, p.f("w") ?: 60f, p.f("h") ?: 60f,
                        (p["file"] as? JsonPrimitive)?.takeIf { it.isString }?.content)
                }.toMap()
                PupSpotGeo(o.s("id") ?: return@mapNotNull null, o.f("x") ?: 0f, o.f("y") ?: 0f, o.s("z") == "front", o.s("kind") ?: "floor", place)
            }
            stage to cells
        }.toMap()
    }

    private fun JsonObject.f(k: String) = (this[k] as? JsonPrimitive)?.content?.toFloatOrNull()
    private fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
    private fun JsonObject?.orEmpty(): Map<String, kotlinx.serialization.json.JsonElement> = this ?: emptyMap()
    private fun JsonArray?.orEmpty(): List<kotlinx.serialization.json.JsonElement> = this ?: emptyList()
}

/** 소품 그림 경로(앞 것부터) — 놓는 칸의 그림 · 새 소품 그림(색) · 행동 그림 · 목록 칸 그림 */
fun pupPropArt(code: String, color: Int, file: String? = null): Array<String> {
    val c = color.coerceIn(1, 3)
    val suffix = if (c > 1) "_c$c" else ""
    val out = ArrayList<String>()
    if (file != null) out += if (file.startsWith("../")) "assets/pup/p14/" + file.removePrefix("../") else "assets/pup/p14/room/$file"
    when (code) {
        "RUG" -> out += "assets/pup/p14/room/items/cushion.png"
        "DOGHOUSE" -> out += "assets/pup/p14/room/items/house.png"
        "MEM_1K" -> out += "assets/pup/p14/room/items/pawframe.png"
        "GRAD_FRAME" -> out += "assets/pup/p14/room/items/drawframe.png"
        "MEM_HALF" -> out += "assets/pup/p14/record/trophy_room.png"
        "MEM_5K" -> out += "assets/pup/p14/record/medalshelf_5k.png"
        "MEM_10K" -> out += "assets/pup/p14/record/medalshelf_10k.png"
        "MEM_100K" -> out += "assets/pup/p14/record/medalshelf_100k.png"
        "TTPLUSH" -> out += "assets/pup/p14/act/act_doll.png"
        "ROPE" -> out += "assets/pup/p14/act/act_rope_c$c.png"
        "DISC" -> out += "assets/pup/p14/act/act_disc_c$c.png"
        "SQUEAK" -> out += "assets/pup/p14/act/act_bone_c$c.png"
    }
    out += "assets/pup/p14/newitems/$code$suffix.png"
    out += "assets/pup/p14/newitems/$code.png"
    out += "out/pupF_deco/tiles7/$code.png"
    return out.toTypedArray()
}

/** 테마 방 그림(30.1) — 큰 합친 그림(3 · 4단계)이 있으면 방 전체, 아니면 앱 방 칸(720 × 465) */
fun pupThemeRoomBig(theme: String, stage: Int, dark: Boolean): Array<String> =
    if (stage in 3..4) arrayOf("out/pupT_theme/rooms/${theme}_room$stage${if (dark) "_d" else ""}.jpg") else emptyArray()

fun pupThemeRoomBand(theme: String, stage: Int, dark: Boolean, withProp: Boolean): Array<String> {
    val k = stage.coerceIn(1, 7)
    val d = if (dark) "_d" else ""
    val base = "assets/pup/p14/themeset/$theme/room$k"
    return if (withProp) arrayOf("${base}_items$d.webp", "$base$d.webp") else arrayOf("$base$d.webp")
}

/**
 * 방 색 그림(14.4 — 보충 납품 roomcolor/room<단계>_<색>[_d].webp, 앱 방 칸 720 × 465 를 그 색으로 구운 판).
 * 1 · 2단계는 APK, 3 ~ 7단계는 그 단계 내려받기 묶음. 기본(TH_BASE)이면 빈 목록.
 */
fun pupRoomColorPaths(code: String, stage: Int, dark: Boolean): Array<String> {
    if (code == "TH_BASE" || !code.startsWith("TH_")) return emptyArray()
    val k = stage.coerceIn(1, 7)
    return arrayOf("assets/pup/p14/roomcolor/room${k}_${code.removePrefix("TH_").lowercase()}${if (dark) "_d" else ""}.webp")
}

/** 앱 방 칸(720 × 465) 한 장을 판 자리에 — 위 끝 40dp 는 큰 방 그림에 녹인다(테마 방 띠 · 방 색) */
@Composable
private fun RoomBand(img: androidx.compose.ui.graphics.ImageBitmap, cr: Crop, shift: Dp) {
    val x0 = cr.x(0f); val y0 = cr.y(0f); val w = cr.w(720f); val h = cr.w(465f)
    Box(
        Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(x = x0.dp + shift, y = y0.dp).requiredSize(w.dp, h.dp),
    ) {
        Image(
            img, null,
            Modifier.fillMaxSize()
                .graphicsLayer { compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    drawRect(Brush.verticalGradient(0f to Color.Transparent, 1f to Color.Black, startY = 0f, endY = 40.dp.toPx()), blendMode = BlendMode.DstIn)
                },
            contentScale = ContentScale.FillBounds,
        )
    }
}

/** 판 좌표에 둔 그림 한 장(왼쪽 위 · 폭 · 높이 dp) */
@Composable
private fun BoardImage(
    rels: Array<String>, x: Float, y: Float, w: Float, h: Float, shift: Dp,
    scale: ContentScale = ContentScale.Fit, alpha: Float = 1f, align: Alignment = Alignment.Center,
) {
    val img = rememberPupImage(*rels).value ?: return
    Box(
        Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(x = x.dp + shift, y = y.dp).requiredSize(w.dp, h.dp),
    ) { Image(img, null, Modifier.fillMaxSize(), contentScale = scale, alpha = alpha, alignment = align) }
}

/** 방 바로 위 — 테마 방 · 방 색 · 뒤 소품 · 이름표 · 밥그릇 받침 */
@Composable
fun PupDecoBackdrop(look: PupLook, stage: Int, dark: Boolean, name: String?, shift: Dp) {
    val k = stage.coerceIn(1, 7)
    val cr = crop(k)
    val theme = look.roomTheme
    if (theme != "RT_BASE") {
        val prop = PupDecoCatalog.THEME_PROP[theme]
        val withProp = prop != null && look.placed.values.any { it.code == prop }
        val big = rememberPupImage(*pupThemeRoomBig(theme, k, dark)).value
        if (big != null && !withProp) {
            BoardImage(pupThemeRoomBig(theme, k, dark), PupStageGeo.roomLeft(k), 0f, PupStageGeo.ROOM, PupStageGeo.ROOM, shift, ContentScale.Crop)
        } else {
            val band = rememberPupImage(*pupThemeRoomBand(theme, k, dark, withProp)).value
            if (band != null) RoomBand(band, cr, shift)
        }
    }
    // 방 색 — 테마가 없으면 그 색으로 구운 방 칸 그림. 그림이 아직 없거나(3 ~ 7단계 묶음을 받기 전) 테마 위에는 옅은 곱하기 막
    val colorRoom = if (theme == "RT_BASE") rememberPupImage(*pupRoomColorPaths(look.roomColor, k, dark)).value else null
    if (colorRoom != null) RoomBand(colorRoom, cr, shift)
    else PupDecoCatalog.ROOM_COLORS[look.roomColor]?.let { (wall, floor) ->
        val floorTop = cr.y(300f)
        Box(Modifier.fillMaxWidth().height(floorTop.dp).drawBehind {
            drawRect(androidx.compose.ui.graphics.lerp(Color.White, Color(wall), .7f), blendMode = BlendMode.Multiply)
        })
        Box(Modifier.offset(y = floorTop.dp).fillMaxWidth().height((PupStageGeo.CARD_TOP - floorTop).coerceAtLeast(0f).dp).drawBehind {
            drawRect(androidx.compose.ui.graphics.lerp(Color.White, Color(floor), .6f), blendMode = BlendMode.Multiply)
        })
    }
    // 밥그릇 받침
    look.roomSlots["bowl_mat"]?.let { p ->
        MAT[k]?.let { m -> BoardImage(pupPropArt(p.code, p.color), cr.x(m[0]), cr.y(m[1]), cr.w(m[2]), cr.w(m[3]), shift, ContentScale.FillBounds) }
    }
    // 이름표
    if (!name.isNullOrBlank()) PLATE[k]?.let { m -> NamePlate(name, k, cr.x(m[0]), cr.y(m[1]), cr.w(m[2]), cr.w(m[3]), shift) }
    PlacedProps(look, k, front = false, shift)
}

/** 강아지 앞 — 앞 소품 · 누르는 곳 */
@Composable
fun PupDecoFront(look: PupLook, stage: Int, shift: Dp, onProp: ((String) -> Unit)?, selectedSpot: String? = null, onSpot: ((String) -> Unit)? = null) {
    val k = stage.coerceIn(1, 7)
    PlacedProps(look, k, front = true, shift)
    val context = LocalContext.current
    val cr = crop(k)
    val spots = PupSpotData.of(context)[k].orEmpty()
    // 자리 고르기(꾸미기 미리보기) — 점선 칸
    if (onSpot != null) {
        PupDecoCatalog.pickSpots(k).forEach { id ->
            val geo = spotBox(id, k, spots) ?: return@forEach
            val sel = id == selectedSpot
            Box(
                Modifier.offset(x = shift + cr.x(geo[0]).dp, y = cr.y(geo[1]).dp).size(cr.w(geo[2]).dp, cr.w(geo[3]).dp)
                    .drawBehind {
                        if (sel) drawRoundRect(Color(0xFF2458E9), style = Stroke(2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f))),
                            cornerRadius = androidx.compose.ui.geometry.CornerRadius(8.dp.toPx()))
                    }
                    .clickable(remember { MutableInteractionSource() }, null) { onSpot(id) }.testTag("pup-spot-$id"),
            )
        }
        return
    }
    if (onProp == null) return
    look.placed.forEach { (spot, p) ->
        val geo = placedBox(spot, p, k, spots) ?: return@forEach
        Box(
            Modifier.offset(x = shift + cr.x(geo.left).dp, y = cr.y(geo.top).dp).size(cr.w(geo.w).coerceAtLeast(44f).dp, cr.w(geo.h).coerceAtLeast(44f).dp)
                .clickable(remember { MutableInteractionSource() }, null) { onProp(p.code) }.testTag("pup-prop-${p.code}"),
        )
    }
}

/** 자리 칸(앱 px left, top, w, h) — 자리 그림 칸이 없으면 그 자리 바닥 가운데의 작은 칸 */
private fun spotBox(id: String, stage: Int, spots: List<PupSpotGeo>): FloatArray? {
    if (id == "bowl_mat") return MAT[stage]
    val s = spots.firstOrNull { it.id == id } ?: return null
    val any = s.place.values.maxByOrNull { it.w * it.h }
    return if (any != null) floatArrayOf(any.left, any.top, any.w, any.h) else floatArrayOf(s.x - 40f, s.y - 60f, 80f, 60f)
}

private fun placedBox(spot: String, p: PupPlaced, stage: Int, spots: List<PupSpotGeo>): PupPlaceGeo? {
    if (spot == "bowl_mat") return MAT[stage]?.let { PupPlaceGeo(it[0], it[1], it[2], it[3], null) }
    val s = spots.firstOrNull { it.id == spot } ?: return null
    return s.place[p.code] ?: PupPlaceGeo(s.x - 40f, s.y - 70f, 80f, 70f, null)
}

@Composable
private fun PlacedProps(look: PupLook, stage: Int, front: Boolean, shift: Dp) {
    val context = LocalContext.current
    val cr = crop(stage)
    val spots = PupSpotData.of(context)[stage].orEmpty()
    // 테마 소품은 테마 방 그림에 함께 그려 있다(room_items)
    val themeProp = PupDecoCatalog.THEME_PROP[look.roomTheme]
    look.placed.forEach { (spot, p) ->
        if (spot == "bowl_mat" || p.code == themeProp) return@forEach
        val cell = spots.firstOrNull { it.id == spot } ?: return@forEach
        if (cell.front != front) return@forEach
        val geo = placedBox(spot, p, stage, spots) ?: return@forEach
        // 소품 그림은 여백을 잘라 낸 판(보충 납품 12-08) — 바닥 · 선반은 아래 끝, 벽은 위 끝(못)에 맞춘다
        val align = if (cell.kind == "wall") Alignment.TopCenter else Alignment.BottomCenter
        val x = cr.x(geo.left); val y = cr.y(geo.top); val w = cr.w(geo.w); val h = cr.w(geo.h)
        BoardImage(pupPropArt(p.code, p.color, geo.file), x, y, w, h, shift, align = align)
        if (p.code == "CAL") PupCalendarMarks(look, wall = geo.file?.contains("calendar_desk") != true, x, y, w, h, shift, align)
    }
}

/** 달력 칸(record_items.json 의 calendar_wall · calendar_desk grid — 그림 폭 · 높이에 대한 비율) */
@Immutable
data class PupCalGrid(val cols: Int, val max: Int, val ox: Float, val oy: Float, val cw: Float, val ch: Float, val gap: Float, val radius: Float, val paw: Float)

@Immutable
data class PupCalArt(val w: Float, val h: Float, val grids: Map<Int, PupCalGrid>) {
    /** 함께한 날 수에 맞는 판 — 14일까지는 큰 칸(7 × 2), 그 뒤는 7 × 5(최근 35일) */
    fun gridFor(days: Int): PupCalGrid? = grids[if (days <= 14) 14 else 35] ?: grids.values.firstOrNull()
}

object PupCalData {
    @Volatile private var cached: Map<String, PupCalArt>? = null

    /** "calendar_wall" · "calendar_desk" → 칸 */
    fun of(context: Context): Map<String, PupCalArt> = cached ?: runCatching {
        val text = (PupAssetStore.open(context, "assets/pup/p14/record/record_items.json") ?: context.assets.open("pup14/assets/pup/p14/record/record_items.json"))
            .use { it.readBytes().decodeToString() }
        parse(text)
    }.getOrDefault(emptyMap()).also { cached = it }

    fun parse(text: String): Map<String, PupCalArt> {
        val items = (Json.parseToJsonElement(text) as JsonObject)["items"] as? JsonObject ?: return emptyMap()
        return listOf("calendar_wall", "calendar_desk").mapNotNull { id ->
            val o = items[id] as? JsonObject ?: return@mapNotNull null
            val png = (o["png"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toFloatOrNull() } ?: return@mapNotNull null
            val grids = (o["grid"] as? JsonObject).orEmpty().mapNotNull { (k, v) ->
                val g = v as? JsonObject ?: return@mapNotNull null
                fun pair(key: String) = (g[key] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toFloatOrNull() }
                val origin = pair("origin") ?: return@mapNotNull null
                val cell = pair("cell") ?: return@mapNotNull null
                fun num(key: String) = (g[key] as? JsonPrimitive)?.content?.toFloatOrNull()
                (k.toIntOrNull() ?: return@mapNotNull null) to PupCalGrid(
                    num("cols")?.toInt() ?: 7, num("max_cells")?.toInt() ?: 35, origin[0], origin[1], cell[0], cell[1],
                    num("gap") ?: 0f, num("radius") ?: 0f, num("paw_size") ?: cell[0],
                )
            }.toMap()
            if (png.size < 2 || grids.isEmpty()) null else id to PupCalArt(png[0], png[1], grids)
        }.toMap()
    }

    private fun JsonObject?.orEmpty(): Map<String, kotlinx.serialization.json.JsonElement> = this ?: emptyMap()
}

/** 놓인 달력 위 칸 · 발도장(14.13 — 이번 시즌 최근 날, 밥을 준 날에 발도장). 그림은 [align] 으로 상자 안에 Fit */
@Composable
private fun PupCalendarMarks(look: PupLook, wall: Boolean, x: Float, y: Float, w: Float, h: Float, shift: Dp, align: Alignment) {
    val context = LocalContext.current
    val art = PupCalData.of(context)[if (wall) "calendar_wall" else "calendar_desk"] ?: return
    val days = look.calDays.coerceAtLeast((look.calFed.maxOrNull() ?: -1) + 1)
    if (days <= 0) return
    val g = art.gridFor(days) ?: return
    val paw = rememberPupImage("assets/pup/p14/record/calendar_paw.png").value
    val fed = look.calFed.toSet()
    val shown = days.coerceAtMost(g.max)
    val start = days - shown
    Box(
        Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(x = x.dp + shift, y = y.dp).requiredSize(w.dp, h.dp)
            .drawBehind {
                // Fit 한 그림 자리
                val s = minOf(size.width / art.w, size.height / art.h)
                val iw = art.w * s; val ih = art.h * s
                val left = (size.width - iw) / 2
                val top = if (align == Alignment.TopCenter) 0f else if (align == Alignment.BottomCenter) size.height - ih else (size.height - ih) / 2
                val cw = g.cw * iw; val ch = g.ch * ih; val gap = g.gap * iw
                val r = androidx.compose.ui.geometry.CornerRadius(g.radius * iw)
                val ps = g.paw * iw
                for (i in 0 until shown) {
                    val cx = left + g.ox * iw + (i % g.cols) * (cw + gap)
                    val cy = top + g.oy * ih + (i / g.cols) * (ch + gap)
                    drawRoundRect(CalCell, androidx.compose.ui.geometry.Offset(cx, cy), androidx.compose.ui.geometry.Size(cw, ch), r)
                    if ((start + i) in fed && paw != null) {
                        val px = cx + (cw - ps) / 2; val py = cy + (ch - ps * paw.height / paw.width.coerceAtLeast(1)) / 2
                        drawImage(paw, dstOffset = androidx.compose.ui.unit.IntOffset(px.toInt(), py.toInt()),
                            dstSize = androidx.compose.ui.unit.IntSize(ps.toInt().coerceAtLeast(1), (ps * paw.height / paw.width.coerceAtLeast(1)).toInt().coerceAtLeast(1)))
                    }
                }
            },
    )
}

private val CalCell = Color(0xFFE5EDF3)

/** 이름표 — 판 그림 위 이름(Paperlogy Bold #10192C, 한 줄 네 글자) */
@Composable
private fun NamePlate(name: String, stage: Int, x: Float, y: Float, w: Float, h: Float, shift: Dp) {
    val lines = name.chunked(4).take(2)
    Box(
        Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(x = x.dp + shift, y = y.dp).requiredSize(w.dp, h.dp)
            .semantics { contentDescription = name },
        contentAlignment = Alignment.Center,
    ) {
        PupImage(arrayOf("assets/pup/p14/live/hold/nameplate/lv${stage}_plate.png"), Modifier.fillMaxSize(), ContentScale.FillBounds)
        Text(
            lines.joinToString("\n"), color = Color(0xFF10192C), fontFamily = StepUpSans, fontWeight = FontWeight.Bold,
            fontSize = (h * .42f / lines.size.coerceAtLeast(1)).coerceIn(7f, 16f).sp, lineHeight = (h * .46f / lines.size.coerceAtLeast(1)).coerceIn(8f, 18f).sp,
            textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 6.dp),
        )
    }
}

/** 꾸미기 미리보기 — 방 판을 [height] 칸 안에서 강아지 발이 아래쪽에 오게 올려 그린다 */
@Composable
fun PupRoomPreview(modifier: Modifier, stage: Int, content: @Composable () -> Unit) {
    val foot = PupStageGeo.of(stage).footY
    BoxWithConstraints(modifier.fillMaxWidth().clipToBounds()) {
        // 받은 높이 안에서 강아지 발이 아래에서 24dp 위에 오게 판을 올린다
        val top = (maxHeight.value - 24f - foot).coerceAtMost(0f)
        Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(y = top.dp).requiredSize(maxWidth, PupStageGeo.CARD_TOP.dp)) {
            content()
        }
    }
}
