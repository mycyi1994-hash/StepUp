package com.stepup.android.ui.screens.pup

import android.content.Context
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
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
import com.stepup.android.R
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import com.stepup.android.ui.screens.pup.anim.PupLottie
import com.stepup.android.ui.theme.NumberFont
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * 스댕이 화면 공용 부품(기획서 25.9 디자인 값): 색 · 그림 읽기 · 로티 자리 · 아이콘 · 알약 · 시트 · 파란 무대.
 * 아이콘(사료 봉지 · 공 · 선물 상자 · 클립보드)은 납품 그림이 없어 Canvas 로 그린다(공은 그림이 오면 그림).
 */

/** 25.9 색 — 밝게 / 어둡게 */
class PupPalette(val dark: Boolean) {
    val page = if (dark) Color(0xFF000000) else Color(0xFFF2F2F7)
    val card = if (dark) Color(0xFF16171B) else Color.White
    val cardRim = if (dark) Color(0xFF26272C) else Color(0xFFE6E8EE)
    val sheet = if (dark) Color(0xFF1C1D21) else Color.White
    val fill = if (dark) Color(0xFF26272C) else Color(0xFFF2F3F6)
    val blue = if (dark) Color(0xFF3D74FA) else Color(0xFF2458E9)
    val text = if (dark) Color.White else Color(0xFF10192C)
    val sub = if (dark) Color(0xFFA2A9B6) else Color(0xFF606A7B)
    val faint = if (dark) Color(0xFF5B6270) else Color(0xFFB3B9C4)
    val track = if (dark) Color(0xFF2E3036) else Color(0xFFE3E6EC)
    val error = if (dark) Color(0xFFFF6B6B) else Color(0xFFE5484D)
    val menuCell = if (dark) Color(0xFF1C1D21) else Color.White
    val scrim = Color.Black.copy(alpha = if (dark) .55f else .35f)

    /** 8장 단계 바탕색(방 밖 여백 · P-03 · 배너) */
    fun stage(stage: Int): Color {
        val k = stage.coerceIn(0, 7)
        return if (dark) STAGE_DARK[k] else STAGE_LIGHT[k]
    }

    companion object {
        private val STAGE_LIGHT = listOf(0xFFE5E1EF, 0xFFE5E1EF, 0xFFF5E5E8, 0xFFE7EEDE, 0xFFDBF0E9, 0xFFF2E7D5, 0xFFDCEAF5, 0xFFD5DCF6).map { Color(it) }
        private val STAGE_DARK = listOf(0xFF211E33, 0xFF211E33, 0xFF2C1F29, 0xFF1C2627, 0xFF112929, 0xFF272530, 0xFF13253B, 0xFF171D3F).map { Color(it) }
    }
}

@Composable
fun pupPalette(): PupPalette {
    val dark = StepUpColors.dark
    return remember(dark) { PupPalette(dark) }
}

// ── 그림 읽기 ──

/** 납품 상대 경로 → 그림. 기본은 PupAssetStore → 앱 assets "pup14/<경로>". 캡처 검사는 바꿔 끼운다 */
fun interface PupImages {
    fun load(context: Context, rel: String): ImageBitmap?
}

object PupImageCache {
    private val cache = LruCache<String, ImageBitmap>(24)
    private val missing = HashSet<String>()

    val Default = PupImages { context, rel ->
        synchronized(this) { cache.get(rel)?.let { return@PupImages it }; if (rel in missing) return@PupImages null }
        val stream = runCatching { PupAssetStore.open(context, rel) }.getOrNull()
            ?: runCatching { context.assets.open("pup14/$rel") }.getOrNull()
        val bmp = stream?.use { runCatching { BitmapFactory.decodeStream(it) }.getOrNull() }?.asImageBitmap()
        synchronized(this) { if (bmp != null) cache.put(rel, bmp) else missing.add(rel) }
        bmp
    }

    fun clear() = synchronized(this) { cache.evictAll(); missing.clear() }
}

val LocalPupImages = staticCompositionLocalOf { PupImageCache.Default }

/** 그림을 읽는 곳 — 기본은 IO. 캡처 검사는 그 자리에서 바로 읽게 바꾼다(찍기 전에 그림이 들어오게) */
val LocalPupImageDispatcher = staticCompositionLocalOf<kotlinx.coroutines.CoroutineDispatcher> { Dispatchers.IO }

/** 읽기 결과 — [done] 이 false 면 아직 읽는 중(대체 그림을 먼저 그리지 않는다) */
@Immutable
data class PupImageLoad(val done: Boolean, val image: ImageBitmap?)

/** 첫 경로부터 차례로 — 처음 읽히는 그림. 없으면 null(부르는 쪽이 대체) */
@Composable
fun rememberPupImage(vararg rels: String): State<ImageBitmap?> {
    val load = rememberPupImageLoad(*rels)
    return remember(load) { derivedStateOf { load.value.image } }
}

@Composable
fun rememberPupImageLoad(vararg rels: String): State<PupImageLoad> {
    val context = LocalContext.current
    val images = LocalPupImages.current
    val dispatcher = LocalPupImageDispatcher.current
    val key = rels.joinToString("|")
    return produceState(PupImageLoad(false, null), key, images) {
        value = PupImageLoad(true, withContext(dispatcher) { rels.firstNotNullOfOrNull { images.load(context, it) } })
    }
}

@Composable
fun PupImage(rels: Array<String>, modifier: Modifier = Modifier, scale: ContentScale = ContentScale.Fit, fallback: @Composable BoxScope.() -> Unit = {}) {
    val img = rememberPupImage(*rels).value
    Box(modifier) {
        if (img != null) Image(img, null, Modifier.fillMaxSize(), contentScale = scale) else fallback()
    }
}

// ── 강아지(로티) 자리 ──

/** 강아지 한 동작을 그리는 자리. 기본은 애니메이션 갈래의 [PupLottie] — 캡처 검사가 바꿔 끼운다 */
fun interface PupDogArt {
    @Composable
    fun Draw(stage: Int, action: String, modifier: Modifier, loop: Boolean, onMarker: (String) -> Unit, onEnd: () -> Unit)
}

val LocalPupDog = staticCompositionLocalOf<PupDogArt> {
    PupDogArt { stage, action, modifier, loop, onMarker, onEnd ->
        PupLottie(stage, action, modifier, loop = loop, reducedMotion = LocalMotion.current.reduced, onMarker = onMarker, onEnd = onEnd)
    }
}

@Composable
fun PupDog(stage: Int, action: String, modifier: Modifier = Modifier, loop: Boolean = false, onMarker: (String) -> Unit = {}, onEnd: () -> Unit = {}) {
    LocalPupDog.current.Draw(stage.coerceIn(1, 7), action, modifier, loop, onMarker, onEnd)
}

// ── 아이콘(Canvas) ──

enum class PupIcon { FOOD, BALL, GIFT, CLIPBOARD, MEDAL, SCARF, CROWN, PACK, BOX }

@Composable
fun PupIconArt(icon: PupIcon, size: Dp, modifier: Modifier = Modifier, dim: Boolean = false) {
    // 메뉴 아이콘(보충 납품 icon/ — 사료 · 공 · 선물 · 상자 · 미션판, 어두운 테마는 _d 판)
    val menu = when (icon) {
        PupIcon.FOOD -> "food"; PupIcon.BALL -> "ball"; PupIcon.GIFT -> "gift"; PupIcon.BOX -> "box"; PupIcon.CLIPBOARD -> "clipboard"
        else -> null
    }
    if (menu != null) {
        val d = if (StepUpColors.dark) "_d" else ""
        val img = rememberPupImage("assets/pup/p14/icon/$menu$d.png", "assets/pup/p14/icon/$menu.png").value
        if (img != null) {
            Image(img, null, modifier.size(size), alpha = if (dim) .45f else 1f)
            return
        }
    }
    val art = when (icon) {
        PupIcon.BALL -> "assets/pup/p14/live/ball.png"
        PupIcon.MEDAL -> "assets/pup/p14/record/menu_quests.png"
        PupIcon.SCARF -> "out/pupF_deco/tiles7/SCARF.png"
        PupIcon.CROWN -> "out/pupF_deco/tiles7/CROWN.png"
        else -> null
    }
    if (art != null) {
        val img = rememberPupImage(art).value
        if (img != null) {
            Image(img, null, modifier.size(size), alpha = if (dim) .45f else 1f)
            return
        }
    }
    Canvas(modifier.size(size)) { drawPupIcon(icon, if (dim) .45f else 1f) }
}

/**
 * 성격 타일 그림(보충 납품 persona/tile/). 2단계 · 4단계 판만 왔다 — 1 ~ 3단계는 2단계 판, 4 ~ 7단계는 4단계 판(가까운 단계)을 쓴다.
 * 그림이 없으면 아무것도 그리지 않는다.
 */
@Composable
fun PupPersonaTile(persona: String, stage: Int, size: Dp, modifier: Modifier = Modifier) {
    val k = if (stage >= 4) 4 else 2
    val img = rememberPupImage("assets/pup/p14/persona/tile/p${k}_${persona.lowercase()}.png").value ?: return
    Image(img, null, modifier.size(size).clip(RoundedCornerShape(size * .22f)))
}

private val Navy = Color(0xFF26407A)
private val Blue = Color(0xFF3F6FE8)
private val LightBlue = Color(0xFFBFD5FF)
private val Gold = Color(0xFFF5C23B)
private val BallGreen = Color(0xFFD8EC3C)

fun DrawScope.drawPupIcon(icon: PupIcon, alpha: Float = 1f) {
    val w = size.width
    val h = size.height
    val line = Stroke(width = w * .055f)
    when (icon) {
        PupIcon.BALL -> {
            drawCircle(BallGreen, w * .42f, alpha = alpha)
            drawCircle(Color(0xFF8CA51E), w * .42f, style = line, alpha = alpha)
            val p = Path().apply {
                moveTo(w * .2f, h * .22f); cubicTo(w * .45f, h * .4f, w * .45f, h * .6f, w * .2f, h * .78f)
                moveTo(w * .8f, h * .22f); cubicTo(w * .55f, h * .4f, w * .55f, h * .6f, w * .8f, h * .78f)
            }
            drawPath(p, Color.White, style = Stroke(w * .05f), alpha = alpha)
        }
        PupIcon.FOOD -> {
            val body = Path().apply {
                moveTo(w * .24f, h * .22f); lineTo(w * .76f, h * .22f); lineTo(w * .84f, h * .86f)
                quadraticTo(w * .5f, h * .94f, w * .16f, h * .86f); close()
            }
            drawPath(body, LightBlue, alpha = alpha)
            drawPath(body, Navy, style = line, alpha = alpha)
            drawRoundRect(Color.White, Offset(w * .22f, h * .1f), Size(w * .56f, h * .14f), CornerRadius(w * .04f), alpha = alpha)
            drawRoundRect(Navy, Offset(w * .22f, h * .1f), Size(w * .56f, h * .14f), CornerRadius(w * .04f), style = line, alpha = alpha)
            drawCircle(Blue, w * .14f, Offset(w * .5f, h * .62f), alpha = alpha)
            listOf(.36f to .46f, .45f to .4f, .55f to .4f, .64f to .46f).forEach { (x, y) -> drawCircle(Blue, w * .05f, Offset(w * x, h * y), alpha = alpha) }
        }
        PupIcon.GIFT, PupIcon.BOX -> {
            drawRoundRect(Blue, Offset(w * .14f, h * .42f), Size(w * .72f, h * .46f), CornerRadius(w * .05f), alpha = alpha)
            drawRoundRect(Color(0xFF5A86F2), Offset(w * .1f, h * .3f), Size(w * .8f, h * .16f), CornerRadius(w * .05f), alpha = alpha)
            drawRect(Gold, Offset(w * .45f, h * .3f), Size(w * .1f, h * .58f), alpha = alpha)
            drawRect(Gold, Offset(w * .14f, h * .6f), Size(w * .72f, h * .08f), alpha = alpha)
            drawCircle(Gold, w * .1f, Offset(w * .4f, h * .24f), style = Stroke(w * .06f), alpha = alpha)
            drawCircle(Gold, w * .1f, Offset(w * .6f, h * .24f), style = Stroke(w * .06f), alpha = alpha)
        }
        PupIcon.CLIPBOARD -> {
            drawRoundRect(Color.White, Offset(w * .2f, h * .16f), Size(w * .6f, h * .74f), CornerRadius(w * .08f), alpha = alpha)
            drawRoundRect(Navy, Offset(w * .2f, h * .16f), Size(w * .6f, h * .74f), CornerRadius(w * .08f), style = line, alpha = alpha)
            drawRoundRect(Blue, Offset(w * .36f, h * .09f), Size(w * .28f, h * .13f), CornerRadius(w * .04f), alpha = alpha)
            for (i in 0..2) {
                val y = h * (.38f + i * .16f)
                drawRect(Blue, Offset(w * .3f, y - h * .03f), Size(w * .07f, h * .06f), alpha = alpha)
                drawLine(Navy, Offset(w * .44f, y), Offset(w * .7f, y), w * .05f, alpha = alpha)
            }
        }
        PupIcon.MEDAL -> {
            drawRect(Blue, Offset(w * .32f, h * .06f), Size(w * .14f, h * .36f), alpha = alpha)
            drawRect(Color(0xFF5A86F2), Offset(w * .54f, h * .06f), Size(w * .14f, h * .36f), alpha = alpha)
            drawCircle(Gold, w * .27f, Offset(w * .5f, h * .64f), alpha = alpha)
            drawCircle(Color(0xFFC9932A), w * .27f, Offset(w * .5f, h * .64f), style = line, alpha = alpha)
        }
        PupIcon.SCARF -> {
            drawRoundRect(Blue, Offset(w * .12f, h * .26f), Size(w * .76f, h * .2f), CornerRadius(w * .1f), alpha = alpha)
            drawRoundRect(Blue, Offset(w * .5f, h * .38f), Size(w * .18f, h * .48f), CornerRadius(w * .06f), alpha = alpha)
        }
        PupIcon.CROWN -> {
            val p = Path().apply {
                moveTo(w * .14f, h * .74f); lineTo(w * .1f, h * .3f); lineTo(w * .32f, h * .5f); lineTo(w * .5f, h * .22f)
                lineTo(w * .68f, h * .5f); lineTo(w * .9f, h * .3f); lineTo(w * .86f, h * .74f); close()
            }
            drawPath(p, Gold, alpha = alpha)
            drawPath(p, Color(0xFFC9932A), style = line, alpha = alpha)
        }
        PupIcon.PACK -> {
            val p = Path().apply {
                moveTo(w * .3f, h * .3f); quadraticTo(w * .1f, h * .9f, w * .5f, h * .9f); quadraticTo(w * .9f, h * .9f, w * .7f, h * .3f); close()
            }
            drawPath(p, LightBlue, alpha = alpha)
            drawPath(p, Navy, style = line, alpha = alpha)
            drawLine(Navy, Offset(w * .32f, h * .26f), Offset(w * .68f, h * .26f), w * .06f, alpha = alpha)
            val bolt = Path().apply {
                moveTo(w * .54f, h * .42f); lineTo(w * .42f, h * .64f); lineTo(w * .52f, h * .64f); lineTo(w * .46f, h * .8f); lineTo(w * .6f, h * .56f); lineTo(w * .5f, h * .56f); close()
            }
            drawPath(bolt, Blue, alpha = alpha)
        }
    }
}

// ── 알약 · 칸 ──

/** 아래 카드 행동 알약(56, 둥근 끝) — 파랑이면 흰 글, 아니면 회색 면 */
@Composable
fun PupPillButton(
    title: String,
    sub: String?,
    icon: PupIcon?,
    blue: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    tag: String = "",
    onClick: () -> Unit,
) {
    val p = pupPalette()
    val bg = if (blue) p.blue else p.fill
    val fg = when {
        blue -> Color.White
        enabled -> p.text
        else -> p.faint
    }
    Row(
        modifier.height(56.dp).clip(RoundedCornerShape(28.dp)).background(bg)
            .clickable(enabled = enabled, onClick = onClick).testTag(tag).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (icon != null) {
            Box(Modifier.size(36.dp).clip(CircleShape).background(if (blue) Color.White else p.card), contentAlignment = Alignment.Center) {
                PupIconArt(icon, 24.dp, dim = !enabled && !blue)
            }
            Spacer(Modifier.width(10.dp))
        }
        Column(horizontalAlignment = if (icon == null) Alignment.CenterHorizontally else Alignment.Start) {
            PupFitText(title, fg, 16.sp, FontWeight.Bold)
            if (sub != null) PupFitText(sub, fg.copy(alpha = .8f), 12.sp, FontWeight.Normal, min = 9.sp)
        }
    }
}

/** 한 줄 글 — 큰 글씨(1.3배) · 좁은 화면에서 잘리지 않게 칸에 맞춰 줄인다 */
@Composable
fun PupFitText(
    text: String,
    color: Color,
    size: androidx.compose.ui.unit.TextUnit,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    min: androidx.compose.ui.unit.TextUnit = 10.sp,
    align: TextAlign = TextAlign.Start,
) {
    androidx.compose.foundation.text.BasicText(
        text,
        style = androidx.compose.material3.LocalTextStyle.current.merge(
            androidx.compose.ui.text.TextStyle(fontSize = size, fontWeight = weight, color = color, textAlign = align),
        ),
        maxLines = 1, softWrap = false,
        autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(minFontSize = min, maxFontSize = size, stepSize = 0.5.sp),
        modifier = modifier,
    )
}

/** 화면 폭 큰 버튼(파랑 또는 회색 면, 56) */
@Composable
fun PupWideButton(text: String, modifier: Modifier = Modifier, blue: Boolean = true, enabled: Boolean = true, busy: Boolean = false, tag: String = "", onClick: () -> Unit) {
    val p = pupPalette()
    Box(
        modifier.fillMaxWidth().height(56.dp).clip(RoundedCornerShape(28.dp))
            .background(if (blue) (if (enabled) p.blue else p.blue.copy(alpha = .4f)) else p.fill)
            .clickable(enabled = enabled && !busy, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        if (busy) com.stepup.android.ui.components.StepUpSpinner(Modifier.size(22.dp), color = if (blue) Color.White else p.blue)
        else Text(text, color = if (blue) Color.White else p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
fun PupTextButton(text: String, modifier: Modifier = Modifier, color: Color? = null, onClick: () -> Unit) {
    val p = pupPalette()
    Box(modifier.fillMaxWidth().height(44.dp).clip(RoundedCornerShape(22.dp)).clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Text(text, color = color ?: p.sub, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}

/** 화면 머리 — ← 제목 · 오른쪽 글자 알약(앨범) */
@Composable
fun PupHeader(title: String?, onBack: () -> Unit, modifier: Modifier = Modifier, onPhoto: Boolean = false, right: String? = null, onRight: (() -> Unit)? = null) {
    val p = pupPalette()
    Row(modifier.fillMaxWidth().statusBarsPadding().height(56.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(40.dp).clip(CircleShape).background(if (onPhoto) p.card.copy(alpha = .72f) else Color.Transparent)
                .clickable(onClick = onBack).testTag("pup-back"),
            contentAlignment = Alignment.Center,
        ) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, null, tint = p.text) }
        Spacer(Modifier.width(8.dp))
        if (title != null) Text(title, color = p.text, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
        else Spacer(Modifier.weight(1f))
        if (right != null && onRight != null) {
            Box(
                Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).background(p.card.copy(alpha = if (onPhoto) .85f else 1f))
                    .clickable(onClick = onRight).padding(horizontal = 14.dp).testTag("pup-album"),
                contentAlignment = Alignment.Center,
            ) { Text(right, color = p.text, fontSize = 14.sp, fontWeight = FontWeight.Bold) }
        }
    }
}

/** 게이지(높이 10, 둥근 끝) */
@Composable
fun PupGaugeBar(pct: Int, modifier: Modifier = Modifier) {
    val p = pupPalette()
    Canvas(modifier.height(10.dp)) {
        val r = CornerRadius(size.height / 2)
        drawRoundRect(p.track, cornerRadius = r)
        val f = (pct.coerceIn(0, 100) / 100f)
        if (f > 0f) drawRoundRect(p.blue, size = Size(size.width * f, size.height), cornerRadius = r)
    }
}

/** 그릇 다섯 칸(회색 그릇, 찬 칸은 사료 색) */
@Composable
fun PupBowls(filled: Int, modifier: Modifier = Modifier) {
    val p = pupPalette()
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        repeat(5) { i ->
            Canvas(Modifier.size(width = 22.dp, height = 12.dp)) {
                val bowl = Path().apply {
                    moveTo(0f, size.height * .3f); lineTo(size.width, size.height * .3f)
                    lineTo(size.width * .85f, size.height); lineTo(size.width * .15f, size.height); close()
                }
                drawPath(bowl, p.track)
                drawOval(if (i < filled) Color(0xFFC98A3D) else p.faint.copy(alpha = .6f), Offset(0f, 0f), Size(size.width, size.height * .6f))
            }
        }
    }
}

// ── 시트 · 팝업 ──

/** 아래에서 올라오는 시트(손잡이 · 제목 · ✕). 뒤를 누르면 닫는다 */
@Composable
fun PupSheet(title: String?, onClose: () -> Unit, tag: String, content: @Composable ColumnScope.() -> Unit) {
    val p = pupPalette()
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    androidx.activity.compose.BackHandler(onBack = onClose)
    Box(Modifier.fillMaxSize().background(p.scrim).clickable(remember { MutableInteractionSource() }, null, onClick = onClose)) {
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp)).background(p.sheet)
                .clickable(remember { MutableInteractionSource() }, null) {}
                .navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 20.dp).testTag(tag),
        ) {
            Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp).size(36.dp, 4.dp).clip(CircleShape).background(p.faint.copy(alpha = .5f)))
            if (title != null) {
                Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(title, color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
                    Box(Modifier.size(36.dp).clip(CircleShape).background(p.fill).clickable(onClick = onClose).testTag("$tag-close"), contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.Close, null, tint = p.sub, modifier = Modifier.size(20.dp))
                    }
                }
            } else Spacer(Modifier.height(12.dp))
            content()
        }
    }
}

/** 받기 결과 · 확인 팝업(아래 카드 자리에 뜨는 흰 카드 — P-09) */
@Composable
fun PupCardPopup(
    icons: List<PupIcon>,
    title: String,
    line: String?,
    primary: String,
    onPrimary: () -> Unit,
    secondary: String?,
    onSecondary: () -> Unit,
    tag: String,
    lineColor: Color? = null,
    busy: Boolean = false,
) {
    val p = pupPalette()
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    Box(Modifier.fillMaxSize().background(p.scrim.copy(alpha = .2f)).clickable(remember { MutableInteractionSource() }, null, onClick = onSecondary)) {
        Column(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp).fillMaxWidth()
                .clip(RoundedCornerShape(22.dp)).background(p.card).border(1.dp, p.cardRim, RoundedCornerShape(22.dp))
                .clickable(remember { MutableInteractionSource() }, null) {}
                .padding(20.dp).testTag(tag),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { icons.forEach { PupIconArt(it, 64.dp) } }
            Spacer(Modifier.height(14.dp))
            Text(title, color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            if (line != null) {
                Spacer(Modifier.height(4.dp))
                Text(line, color = lineColor ?: p.sub, fontSize = 14.sp, textAlign = TextAlign.Center)
            }
            Spacer(Modifier.height(18.dp))
            PupWideButton(primary, tag = "$tag-ok", busy = busy, onClick = onPrimary)
            if (secondary != null) {
                Spacer(Modifier.height(4.dp))
                PupTextButton(secondary, onClick = onSecondary)
            }
        }
    }
}

// ── 파란 무대(단계 오름 · 졸업, 25.9) ──

@Composable
fun PupRayStage(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val dark = StepUpColors.dark
    val colors = if (dark) listOf(Color(0xFF3468F2), Color(0xFF2052DA), Color(0xFF1740B4))
    else listOf(Color(0xFF4F86FF), Color(0xFF2C61F0), Color(0xFF1D4BD6))
    val motion = LocalMotion.current
    val turn = remember { Animatable(0f) }
    LaunchedEffect(motion.decorative) {
        if (!motion.decorative) return@LaunchedEffect
        while (true) { turn.animateTo(360f, tween(60_000, easing = androidx.compose.animation.core.LinearEasing)); turn.snapTo(0f) }
    }
    Box(modifier.fillMaxSize().background(Brush.verticalGradient(colors))) {
        Canvas(Modifier.fillMaxSize()) {
            val c = Offset(size.width / 2, size.height * .38f)
            val radius = 686.dp.toPx()
            rotate(turn.value, c) {
                for (i in 0 until 18) {
                    val a0 = Math.toRadians(i * 20.0)
                    val a1 = Math.toRadians(i * 20.0 + 9.0)
                    val ray = Path().apply {
                        moveTo(c.x, c.y)
                        lineTo(c.x + (radius * Math.cos(a0)).toFloat(), c.y + (radius * Math.sin(a0)).toFloat())
                        lineTo(c.x + (radius * Math.cos(a1)).toFloat(), c.y + (radius * Math.sin(a1)).toFloat())
                        close()
                    }
                    drawPath(ray, Color.White.copy(alpha = .07f))
                }
            }
        }
        content()
    }
}

/** 파란 무대 위 흰 알약(파란 글) */
@Composable
fun PupWhitePill(text: String, modifier: Modifier = Modifier, busy: Boolean = false, tag: String = "", onClick: () -> Unit) {
    val blue = if (StepUpColors.dark) Color(0xFF3D74FA) else Color(0xFF2458E9)
    Box(
        modifier.fillMaxWidth().height(56.dp).clip(RoundedCornerShape(28.dp)).background(Color.White)
            .clickable(enabled = !busy, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        if (busy) com.stepup.android.ui.components.StepUpSpinner(Modifier.size(22.dp), color = blue)
        else Text(text, color = blue, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    }
}

/** 퍼센트 숫자(Saira) */
@Composable
fun PupPercent(pct: Int, color: Color, modifier: Modifier = Modifier) {
    Text("$pct%", color = color, fontFamily = NumberFont, fontSize = 22.sp, fontWeight = FontWeight.SemiBold, modifier = modifier)
}

/** 짧은 알림(아래 카드 위에 2초) */
@Composable
fun PupToast(text: String?, modifier: Modifier = Modifier) {
    if (text == null) return
    Box(
        modifier.clip(RoundedCornerShape(20.dp)).background(Color(0xE6202228)).padding(horizontal = 16.dp, vertical = 10.dp)
            .semantics { contentDescription = text }.testTag("pup-toast"),
    ) { Text(text, color = Color.White, fontSize = 14.sp) }
}

/** 단계 이름(0 = 첫 놀이 전) */
fun pupStageName(stage: Int): Int = when (stage) {
    1 -> R.string.pup_stage_1
    2 -> R.string.pup_stage_2
    3 -> R.string.pup_stage_3
    4 -> R.string.pup_stage_4
    5 -> R.string.pup_stage_5
    6 -> R.string.pup_stage_6
    7 -> R.string.pup_stage_7
    else -> R.string.pup_stage0_play
}

/** 이름 + 조사 — ko 에서만 받침에 맞춘다 */
fun pupJosa(context: Context, text: String, name: String): String =
    if (context.resources.configuration.locales[0].language == "ko") com.stepup.android.domain.PupJosa.fix(text, name) else text

/** 남은 시간 h:mm:ss */
fun pupClock(ms: Long): String {
    val s = (ms / 1000).coerceAtLeast(0)
    return "%d:%02d:%02d".format(s / 3600, (s / 60) % 60, s % 60)
}

/** 서버 날짜("2026-12-06T…" · "2026-12-06") → 지역 형식 날짜 */
fun pupDate(context: Context, iso: String?): String? {
    if (iso.isNullOrBlank()) return null
    val date = runCatching { java.time.OffsetDateTime.parse(iso).atZoneSameInstant(java.time.ZoneId.of("Asia/Seoul")).toLocalDate() }.getOrNull()
        ?: runCatching { java.time.LocalDate.parse(iso.take(10)) }.getOrNull() ?: return null
    val locale = context.resources.configuration.locales[0]
    // 시안 「11월 22일」 — 올해가 아니면 해도 함께
    val skeleton = if (date.year == java.time.LocalDate.now().year) "MMMd" else "yMMMd"
    val pattern = android.text.format.DateFormat.getBestDateTimePattern(locale, skeleton)
    return java.time.format.DateTimeFormatter.ofPattern(pattern, locale).format(date)
}

/** 날짜 + 시각(24시간 대기) */
fun pupDateTime(context: Context, iso: String?): String? {
    if (iso.isNullOrBlank()) return null
    val t = runCatching { java.time.OffsetDateTime.parse(iso).atZoneSameInstant(java.time.ZoneId.of("Asia/Seoul")) }.getOrNull() ?: return pupDate(context, iso)
    val locale = context.resources.configuration.locales[0]
    // 시안 「오후 3시부터」 — 오늘이면 시각만, 정시면 분을 빼고
    val today = t.toLocalDate() == java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul"))
    val time = if (t.minute == 0) "ah" else "ahm"
    val pattern = android.text.format.DateFormat.getBestDateTimePattern(locale, if (today) time else "MMMd$time")
    return java.time.format.DateTimeFormatter.ofPattern(pattern, locale).format(t)
}

/** 위아래 단순 쌓기 */
@Composable
fun PupSpacer(h: Dp) = Spacer(Modifier.height(h))

/** 둥근 흰 칸(메뉴 칸 · 선물 칸) */
fun Modifier.pupTile(p: PupPalette, size: Dp, radius: Dp = 16.dp): Modifier =
    this.size(size).clip(RoundedCornerShape(radius)).background(p.menuCell)

/** 시트 · 팝업이 떠 있을 때 뒤 화면을 만지지 못하게 덮는 빈 판 */
@Composable
fun PupBlocker() = Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null) {})

/** 카드 테두리 */
fun Modifier.pupCard(p: PupPalette, radius: Dp = 22.dp): Modifier =
    this.clip(RoundedCornerShape(radius)).background(p.card).border(1.dp, p.cardRim, RoundedCornerShape(radius))

/** 둥근 원 버튼 */
@Composable
fun PupRoundButton(modifier: Modifier = Modifier, onClick: () -> Unit, content: @Composable BoxScope.() -> Unit) {
    val p = pupPalette()
    Box(modifier.size(36.dp).clip(CircleShape).background(p.fill).clickable(onClick = onClick), contentAlignment = Alignment.Center, content = content)
}
