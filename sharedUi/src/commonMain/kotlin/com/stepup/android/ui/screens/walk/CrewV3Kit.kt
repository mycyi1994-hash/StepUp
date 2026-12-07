package com.stepup.android.ui.screens.walk

import com.stepup.android.ui.components.RunBackButton
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.text.drawText
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.GeoPoint
import com.stepup.android.ui.components.BrightMapTone
import com.stepup.android.ui.components.KoreanLineBreak
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.StepUpMap
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.community.stories.rangeSpan
import com.stepup.android.ui.theme.StepUpFonts
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/*
 * 함께 뛰기 리디자인(2026-12-01, docs/redesign/together-2026-12-01) — 크루 달리기 · 크루 화면이 함께 쓰는 부품.
 *
 * 크루는 보라(#7B5CFF), 주 버튼은 앱의 파란 주 버튼 그대로. 크루원 얼굴은 사진이 서버에 없어 색 동그라미(사람 모양)다.
 * 빈 자리를 스댕이(앱 그림 home_pup_track · 어두운 테마 home_pup_night)로 채운다. 지도는 밝은 거리 지도(크루 달리기와 같다).
 */

/** 크루 보라 */
internal object CrewV3 {
    val Violet = Color(0xFF7B5CFF)
    val VioletDeep = Color(0xFF5A3BE6)

    /** 크루 바탕 번호(서버 image_bg 0 ~ 3) → 크루 색. 크루 만들기에서 고르는 넷이다 */
    val EmblemColors = listOf(Color(0xFF7B5CFF), Color(0xFF16B08A), Color(0xFFFF9F43), Color(0xFF2458E9))

    fun emblem(bg: Int): Color = EmblemColors[com.stepup.android.domain.javaFloorMod(bg, EmblemColors.size)]

    /** 사람 동그라미 — 이름마다 정해진 옅은 색 */
    private val FaceColors = listOf(
        Color(0xFFFFD6BE), Color(0xFFCFE0FF), Color(0xFFCDEFD9), Color(0xFFFFE3A3),
        Color(0xFFF6D0EC), Color(0xFFDCD3FF), Color(0xFFFFCFCF),
    )

    fun face(key: String): Color = FaceColors[com.stepup.android.domain.javaFloorMod(key.trim().hashCode(), FaceColors.size)]
}

/** 크루 화면 색 — 앱 테마(밝게 · 어둡게)를 따른다 */
@Immutable
internal data class CrewV3Ink(
    val screen: Color,
    val card: Color,
    val label: Color,
    val sub: Color,
    val faint: Color,
    val line: Color,
    val violet: Color,
    val violetText: Color,
    val violetSoft: Color,
    val chip: Color,
    val seat: Color,
    val dark: Boolean,
)

@Composable
internal fun crewV3Ink(): CrewV3Ink {
    val c = StepUpUi.colors
    return if (c.dark) {
        CrewV3Ink(
            screen = c.background, card = c.card, label = c.label, sub = c.secondaryLabel, faint = c.tertiaryLabel, line = c.separator,
            violet = CrewV3.Violet, violetText = Color(0xFFA996FF), violetSoft = Color(0xFF241F45), chip = Color(0xFF172236),
            seat = Color(0xFF2C3349), dark = true,
        )
    } else {
        CrewV3Ink(
            screen = Color(0xFFF2F2F7), card = Color.White, label = c.label, sub = c.secondaryLabel, faint = c.tertiaryLabel, line = c.separator,
            violet = CrewV3.Violet, violetText = CrewV3.Violet, violetSoft = Color(0xFFEFEAFF), chip = Color.White,
            seat = Color(0xFFF7F6FF), dark = false,
        )
    }
}

internal fun v3Text(size: TextUnit, color: Color, weight: FontWeight = FontWeight.Medium, height: Float = 1.35f) = TextStyle(
    fontFamily = StepUpFonts.sans, fontWeight = weight, fontSize = size, lineHeight = size * height, letterSpacing = (-0.02).em,
    color = color, lineBreak = KoreanLineBreak,
)

internal fun v3Number(size: TextUnit, color: Color) = TextStyle(
    fontFamily = StepUpFonts.numbers, fontWeight = FontWeight.Bold, fontSize = size, lineHeight = size * 1.05f, color = color,
)

// ── 스댕이 ─────────────────────────────────────────────────────────

/** 스댕이 그림 한 조각 — 그림 파일에서 [src] 네모를 잘라 칸에 채운다 */
@Composable
private fun PupCrop(image: ImageBitmap, src: IntOffset, srcSize: IntSize, modifier: Modifier) {
    Canvas(modifier) {
        drawImage(
            image, srcOffset = src, srcSize = srcSize,
            dstSize = IntSize(size.width.toInt().coerceAtLeast(1), size.height.toInt().coerceAtLeast(1)),
        )
    }
}

/** 동그란 스댕이 얼굴 — 밝은 테마는 달리는 스댕이, 어두운 테마는 밤의 스댕이. [ring] 이 있으면 그 색 테두리 */
@Composable
internal fun PupFace(size: Dp, modifier: Modifier = Modifier, ring: Color? = CrewV3.Violet, ringWidth: Dp = 3.dp) {
    val ink = crewV3Ink()
    val image = ImageBitmap.imageResource(if (ink.dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track)
    val (src, side) = if (ink.dark) IntOffset(233, 640) to 560 else IntOffset(152, 650) to 580
    Box(
        modifier.size(size).clip(CircleShape).background(ring ?: Color.Transparent).padding(if (ring != null) ringWidth else 0.dp)
            .clip(CircleShape),
    ) {
        PupCrop(image, src, IntSize(side, side), Modifier.fillMaxSize())
    }
}

/** 잠든 스댕이(방석) — 놓친 출발 · 취소된 방 */
@Composable
internal fun PupSleeping(size: Dp, modifier: Modifier = Modifier) {
    val image = ImageBitmap.imageResource(Res.drawable.pup_soon_cushion)
    Box(modifier.size(size).clip(CircleShape).background(Color.White).padding(4.dp).clip(CircleShape)) {
        PupCrop(image, IntOffset(600, 0), IntSize(400, 360), Modifier.fillMaxSize())
    }
}

/** 트랙 그림(하늘빛 트랙 · 풀숲) — 크루 머리 그림 · 크루 찾기 띠. 어두운 테마는 밤 풀밭 */
@Composable
internal fun TrackScene(modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    val image = ImageBitmap.imageResource(if (ink.dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track)
    PupCrop(image, IntOffset(0, 1250), IntSize(941, 330), modifier)
}

// ── 사람 ──────────────────────────────────────────────────────────

/** 크루원 한 사람 — 색 동그라미에 사람 모양(사진은 서버에 없다) */
@Composable
internal fun PersonDot(key: String, size: Dp, modifier: Modifier = Modifier, border: Color = Color.White, borderWidth: Dp = 2.dp) {
    Box(
        modifier.size(size).clip(CircleShape).background(border).padding(borderWidth).clip(CircleShape).background(CrewV3.face(key)),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Icon(Icons.Rounded.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.74f).offset(y = size * 0.06f))
    }
}

/** 겹친 얼굴 줄 — 앞 [max] 명. [meFirst] 면 마지막에 내 스댕이 */
@Composable
internal fun FaceStack(keys: List<String>, size: Dp, modifier: Modifier = Modifier, max: Int = 4, me: Boolean = false) {
    val shown = keys.take(max)
    val overlap = size * 0.28f
    Box(modifier.height(size)) {
        shown.forEachIndexed { i, key ->
            PersonDot(key, size, Modifier.offset(x = (size - overlap) * i))
        }
        if (me) PupFace(size, Modifier.offset(x = (size - overlap) * shown.size), ring = Color.White, ringWidth = 2.dp)
    }
}

internal fun faceStackWidth(count: Int, size: Dp): Dp = if (count <= 0) 0.dp else size + (size * 0.72f) * (count - 1)

/** 크루 이름 첫 글자 네모 — 크루 색 */
@Composable
internal fun CrewEmblem(monogram: String, color: Color, size: Dp, modifier: Modifier = Modifier, raised: Boolean = false) {
    val radius = size * 0.26f
    val shape = RoundedCornerShape(radius)
    if (raised) {
        // 머리 그림 위 큰 상징 — 흰 테두리와 아래 두께
        Box(modifier.size(size + 8.dp, size + 14.dp)) {
            Box(Modifier.offset(y = 6.dp).size(size + 8.dp).clip(RoundedCornerShape(radius + 4.dp)).background(Color.White))
            Box(Modifier.offset(x = 4.dp, y = 10.dp).size(size).clip(shape).background(CrewV3.VioletDeep.takeIf { color == CrewV3.Violet } ?: color.copy(alpha = 0.85f)))
            Box(Modifier.size(size + 8.dp).clip(RoundedCornerShape(radius + 4.dp)).background(Color.White).padding(4.dp).clip(shape).background(color),
                contentAlignment = Alignment.Center) {
                Text(monogram.take(1), style = v3Text((size.value * 0.42f).sp, Color.White, FontWeight.ExtraBold, 1.1f))
            }
        }
    } else {
        Box(modifier.size(size).clip(shape).background(color), contentAlignment = Alignment.Center) {
            Text(monogram.take(1), style = v3Text((size.value * 0.42f).sp, Color.White, FontWeight.ExtraBold, 1.1f))
        }
    }
}

// ── 틀 ───────────────────────────────────────────────────────────

/** 화면 틀 — 머리 · 넘기는 내용 · 아래 버튼(시스템 영역 위) */
@Composable
internal fun CrewV3Page(
    modifier: Modifier = Modifier,
    top: (@Composable () -> Unit)? = null,
    bottom: (@Composable ColumnScope.() -> Unit)? = null,
    scroll: Boolean = true,
    content: @Composable ColumnScope.() -> Unit,
) {
    val ink = crewV3Ink()
    Box(modifier.fillMaxSize().background(ink.screen)) {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            top?.invoke()
            Column(
                Modifier.weight(1f).fillMaxWidth().then(if (scroll) Modifier.verticalScroll(rememberScrollState()) else Modifier)
                    .padding(horizontal = 16.dp),
                content = content,
            )
            if (bottom != null) {
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 10.dp, bottom = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    content = bottom,
                )
            }
        }
    }
}

/** 머리 — ← (또는 ✕) · 제목(위에 작은 보라 글) · 오른쪽 하나 */
@Composable
internal fun CrewV3Top(
    title: String,
    onBack: (() -> Unit)?,
    kicker: String? = null,
    close: Boolean = false,
    action: (@Composable () -> Unit)? = null,
) {
    val ink = crewV3Ink()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = 4.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null && !close) {
            RunBackButton(onBack, tag = "crew3-back", tint = ink.label, iconSize = 26.dp)
        } else if (onBack != null) {
            val back = stringResource(Res.string.common_close)
            Box(
                Modifier.size(48.dp).clip(CircleShape).feedbackClickable(role = Role.Button, onClick = onBack)
                    .semantics { contentDescription = back }.testTag("crew3-back"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Rounded.Close, contentDescription = null, tint = ink.label, modifier = Modifier.size(26.dp))
            }
        } else {
            Spacer(Modifier.width(12.dp))
        }
        Column(Modifier.weight(1f).padding(start = 6.dp)) {
            if (kicker != null) Text(kicker, style = v3Text(14.sp, ink.violetText, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                title, style = v3Text(22.sp, ink.label, FontWeight.ExtraBold, 1.25f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() },
            )
        }
        action?.invoke()
    }
}

/** 머리 오른쪽 둥근 아이콘 버튼 */
@Composable
internal fun CrewV3IconButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    filled: Boolean = false,
) {
    val ink = crewV3Ink()
    Box(
        modifier.size(48.dp).clip(CircleShape).background(if (filled) ink.card else Color.Transparent)
            .feedbackClickable(role = Role.Button, onClick = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = ink.label, modifier = Modifier.size(24.dp))
    }
}

/** 흰 카드 */
@Composable
internal fun CrewV3Card(modifier: Modifier = Modifier, onClick: (() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(22.dp)
    Column(
        modifier.fillMaxWidth().clip(shape).background(ink.card).border(1.dp, ink.line.copy(alpha = if (ink.dark) 1f else 0.7f), shape)
            .then(if (onClick != null) Modifier.feedbackClickable(role = Role.Button, onClick = onClick) else Modifier),
        content = content,
    )
}

/** 이름 | 값 한 줄 — 값 뒤 보라 글([accent]) · 누를 수 있으면 › */
internal data class CrewV3Row(
    val label: String,
    val value: String,
    val accent: String? = null,
    val onClick: (() -> Unit)? = null,
    val tag: String? = null,
)

@Composable
internal fun CrewV3Rows(rows: List<CrewV3Row>, modifier: Modifier = Modifier, divideTop: Boolean = false) {
    val ink = crewV3Ink()
    Column(modifier.fillMaxWidth()) {
        rows.forEachIndexed { i, row ->
            if (i > 0 || divideTop) Box(Modifier.fillMaxWidth().height(1.dp).background(ink.line))
            Row(
                Modifier.fillMaxWidth().heightIn(min = 60.dp)
                    .then(if (row.onClick != null) Modifier.feedbackClickable(role = Role.Button, onClick = row.onClick) else Modifier)
                    .padding(horizontal = 20.dp, vertical = 10.dp)
                    .then(if (row.tag != null) Modifier.testTag(row.tag) else Modifier),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(row.label, style = v3Text(16.sp, ink.sub, FontWeight.Medium), modifier = Modifier.padding(end = 12.dp))
                Text(
                    row.value, style = v3Text(16.sp, ink.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.End, modifier = Modifier.weight(1f),
                )
                if (row.accent != null) {
                    Spacer(Modifier.width(10.dp))
                    Text(row.accent, style = v3Text(15.sp, ink.violetText, FontWeight.Bold), maxLines = 1)
                }
                if (row.onClick != null) {
                    Spacer(Modifier.width(6.dp))
                    Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(20.dp))
                }
            }
        }
    }
}

/** 작은 제목(카드 위) */
@Composable
internal fun CrewV3Label(text: String, modifier: Modifier = Modifier) {
    val ink = crewV3Ink()
    Text(text, style = v3Text(15.sp, ink.sub, FontWeight.Bold), modifier = modifier.padding(start = 4.dp, top = 16.dp, bottom = 8.dp))
}

// ── 배번 · 정원 ─────────────────────────────────────────────────────

/**
 * 배번 모양 버튼(시안 crewopen-02 거리 · crewopen-03 날짜) — 위 두 모서리에 구멍 점, 아래 두께. 고르면 보라.
 */
@Composable
internal fun CrewV3Bib(
    top: String,
    bottom: String?,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    numeric: Boolean = false,
    tag: String? = null,
) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(18.dp)
    val face = if (selected) ink.violet else ink.card
    val edge = if (selected) CrewV3.VioletDeep else if (ink.dark) Color(0xFF0A1020) else Color(0xFFD9DCE6)
    val fg = if (selected) Color.White else ink.label
    val sub = if (selected) Color.White.copy(alpha = 0.92f) else ink.sub
    Box(
        modifier.heightIn(min = 78.dp).clip(shape).background(edge)
            .feedbackClickable(role = Role.RadioButton, onClick = onClick)
            .semantics { contentDescription = listOfNotNull(top, bottom).joinToString(" ") }
            .then(if (tag != null) Modifier.testTag(tag) else Modifier),
    ) {
        Box(
            Modifier.matchParentSize().padding(bottom = 5.dp).clip(shape).background(face)
                .border(1.dp, if (selected) Color.Transparent else ink.line, shape),
        )
        Column(
            Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 16.dp, start = 6.dp, end = 6.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                top, style = if (numeric) v3Number(30.sp, fg) else v3Text(20.sp, fg, FontWeight.ExtraBold, 1.2f),
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            if (bottom != null) Text(bottom, style = v3Text(13.sp, sub, FontWeight.SemiBold, 1.2f), maxLines = 1)
        }
        // 배번 구멍 — 위 두 모서리
        val hole = if (selected) Color.White.copy(alpha = 0.55f) else ink.faint.copy(alpha = 0.6f)
        Box(Modifier.align(Alignment.TopStart).padding(start = 9.dp, top = 8.dp).size(6.dp).clip(CircleShape).background(hole))
        Box(Modifier.align(Alignment.TopEnd).padding(end = 9.dp, top = 8.dp).size(6.dp).clip(CircleShape).background(hole))
    }
}

/** − 값 + 줄(정원) */
@Composable
internal fun CrewV3Stepper(
    value: Int,
    onMinus: () -> Unit,
    onPlus: () -> Unit,
    minusEnabled: Boolean,
    plusEnabled: Boolean,
    modifier: Modifier = Modifier,
) {
    val ink = crewV3Ink()
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        StepCircle("−", onMinus, minusEnabled, "crew3-capacity-minus")
        Text(value.toString(), style = v3Number(30.sp, ink.label), textAlign = TextAlign.Center, modifier = Modifier.width(56.dp).testTag("crew3-capacity"))
        StepCircle("+", onPlus, plusEnabled, "crew3-capacity-plus")
    }
}

@Composable
private fun StepCircle(mark: String, onClick: () -> Unit, enabled: Boolean, tag: String) {
    val ink = crewV3Ink()
    Box(
        Modifier.size(44.dp).clip(CircleShape).background(ink.violetSoft)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(mark, style = v3Text(22.sp, if (enabled) ink.violetText else ink.faint, FontWeight.Bold, 1f))
    }
}

// ── 지도 · 자리 ─────────────────────────────────────────────────────

/** 지도 — 가운데 [center] 둘레 [spanMeters]. 자리를 모르면 지도 대신 옅은 바탕. [overlay] 는 지도 위 */
@Composable
internal fun CrewV3Map(
    center: GeoPoint?,
    modifier: Modifier = Modifier,
    spanMeters: Int = 700,
    focus: List<GeoPoint>? = null,
    dim: Boolean = false,
    /** 지도 위에 좌표로 그릴 것(내 자리 등) — 지도의 배치 계획을 받는다 */
    draw: (androidx.compose.ui.graphics.drawscope.DrawScope.(com.stepup.android.ui.components.TilePlan) -> Unit)? = null,
    overlay: @Composable BoxScope.() -> Unit = {},
) {
    val ink = crewV3Ink()
    Box(modifier.background(if (ink.dark) Color(0xFF1A2233) else Color(0xFFEDEBE4))) {
        val points = focus ?: center?.let { remember(it, spanMeters) { rangeSpan(it, spanMeters) } }
        if (!points.isNullOrEmpty()) {
            CompositionLocalProvider(LocalMapTone provides BrightMapTone) {
                StepUpMap(focus = points, modifier = Modifier.fillMaxSize(), seed = 12, overlay = draw ?: {})
            }
            if (ink.dark || dim) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = if (dim) 0.45f else 0.38f)))
        }
        overlay()
    }
}

/**
 * 만나는 곳 둘레의 자리(시안 crewopen-03 · meet-08) — 보라 원 위에 정원만큼 자리. 들어온 사람은 얼굴, 남은 자리는 점선 동그라미.
 * 가운데는 스댕이(진행자 자리). [taken] 은 들어온 사람의 열쇠(이름 · id) — 정원보다 많으면 정원까지만 그린다.
 */
@Composable
internal fun SeatRing(capacity: Int, taken: List<String>, modifier: Modifier = Modifier, meIn: Boolean = false) {
    val ink = crewV3Ink()
    BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
        val side = min(maxWidth.value, maxHeight.value).dp
        val ring = side * 0.86f
        val seats = capacity.coerceIn(2, 20)
        val radius = ring / 2 * 0.74f
        val circumference = 2 * PI.toFloat() * radius.value
        val seat = (circumference / seats * 0.72f).coerceIn(24f, 44f).dp
        val center = side * 0.26f
        Box(
            Modifier.size(ring).clip(CircleShape).background(ink.violet.copy(alpha = if (ink.dark) 0.22f else 0.16f))
                .border(1.5.dp, ink.violet.copy(alpha = 0.55f), CircleShape),
        )
        // 들어온 사람은 오른쪽 위부터 시계 방향으로 — 남은 자리는 그 뒤
        val people = taken.take(seats)
        for (i in 0 until seats) {
            val angle = -PI / 2 + 2 * PI * (i + 0.6) / seats
            val dx = (radius.value * cos(angle)).dp
            val dy = (radius.value * sin(angle)).dp
            val key = people.getOrNull(i)
            val at = Modifier.offset(x = dx, y = dy)
            when {
                key == null -> EmptySeat(seat, at)
                meIn && i == people.lastIndex -> PupFace(seat, at, ring = ink.violet, ringWidth = 2.dp)
                else -> PersonDot(key, seat, at)
            }
        }
        PupFace(center, ring = ink.violet, ringWidth = 4.dp)
    }
}

@Composable
private fun EmptySeat(size: Dp, modifier: Modifier) {
    val ink = crewV3Ink()
    Canvas(modifier.size(size)) {
        val r = this.size.minDimension / 2f
        drawCircle(ink.seat.copy(alpha = if (ink.dark) 0.9f else 0.95f), radius = r - 1.dp.toPx())
        drawCircle(
            ink.violet, radius = r - 1.5.dp.toPx(),
            style = Stroke(width = 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
        )
    }
}

/** 지도 위 작은 알약 — 흰 바탕(어두우면 남색) · 글 */
@Composable
internal fun MapPill(text: String, modifier: Modifier = Modifier, lead: (@Composable () -> Unit)? = null, accent: Boolean = false) {
    val ink = crewV3Ink()
    Row(
        modifier.clip(RoundedCornerShape(50)).background(if (ink.dark) Color(0xEE0F1829) else Color.White)
            .padding(start = if (lead != null) 6.dp else 14.dp, end = 14.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (lead != null) {
            lead()
            Spacer(Modifier.width(8.dp))
        }
        Text(text, style = v3Text(14.sp, if (accent) ink.violetText else ink.label, FontWeight.Bold), maxLines = 1)
    }
}

/** 지도 위 보라 인원 칩 "4/10" */
@Composable
internal fun CountChip(text: String, modifier: Modifier = Modifier) {
    Box(
        modifier.clip(RoundedCornerShape(14.dp)).background(CrewV3.VioletDeep).padding(bottom = 3.dp).clip(RoundedCornerShape(14.dp))
            .background(CrewV3.Violet).padding(horizontal = 14.dp, vertical = 8.dp),
    ) {
        Text(text, style = v3Number(18.sp, Color.White))
    }
}

// ── 남은 시간 카드 ───────────────────────────────────────────────────

/** 보라 남은 시간 카드(시안 crewopen-02 · meet-13) — 왼쪽 큰 시간 · 오른쪽 [trailing] · 아래 막대(있으면) */
@Composable
internal fun CrewCountdownCard(
    clock: String,
    caption: String,
    modifier: Modifier = Modifier,
    fraction: Float? = null,
    trailing: @Composable () -> Unit = {},
) {
    val shape = RoundedCornerShape(24.dp)
    Box(modifier.fillMaxWidth().clip(shape).background(CrewV3.VioletDeep).padding(bottom = 5.dp).clip(shape).background(CrewV3.Violet)) {
        // 옅은 점 무늬
        Canvas(Modifier.matchParentSize()) {
            val step = 18.dp.toPx()
            var y = step / 2
            while (y < size.height) {
                var x = step / 2
                while (x < size.width) {
                    drawCircle(Color.White.copy(alpha = 0.08f), radius = 2.2.dp.toPx(), center = Offset(x, y))
                    x += step
                }
                y += step
            }
        }
        Column(Modifier.fillMaxWidth().padding(horizontal = 22.dp, vertical = 18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), verticalAlignment = Alignment.Bottom) {
                    Text(clock, style = v3Number(52.sp, Color.White), modifier = Modifier.testTag("crew3-countdown"))
                    Spacer(Modifier.width(10.dp))
                    Text(caption, style = v3Text(19.sp, Color.White.copy(alpha = 0.92f), FontWeight.Bold), modifier = Modifier.padding(bottom = 6.dp))
                }
                trailing()
            }
            if (fraction != null) {
                Spacer(Modifier.height(10.dp))
                Box(Modifier.fillMaxWidth(0.78f).height(7.dp).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = 0.28f))) {
                    Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).height(7.dp).clip(RoundedCornerShape(4.dp)).background(Color.White))
                }
            }
        }
    }
}

/** "02:14" — 남은 초를 분:초로(한 시간 넘으면 시:분:초) */
internal fun clockText(leftMs: Long): String {
    val s = (leftMs.coerceAtLeast(0L) + 999) / 1000
    val h = s / 3600
    val m = (s % 3600) / 60
    val sec = s % 60
    return if (h > 0) "${h}:${com.stepup.android.domain.zeroPad((m).toLong(), 2)}:${com.stepup.android.domain.zeroPad((sec).toLong(), 2)}" else "${com.stepup.android.domain.zeroPad((m).toLong(), 2)}:${com.stepup.android.domain.zeroPad((sec).toLong(), 2)}"
}

/** 얼굴 줄 카드 — 겹친 얼굴 · 굵은 한 줄 · 작은 한 줄 · › */
@Composable
internal fun FacesCard(
    keys: List<String>,
    title: String,
    sub: String?,
    modifier: Modifier = Modifier,
    me: Boolean = false,
    onClick: (() -> Unit)? = null,
) {
    val ink = crewV3Ink()
    CrewV3Card(modifier, onClick = onClick) {
        Row(Modifier.fillMaxWidth().heightIn(min = 76.dp).padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            val shown = keys.take(if (me) 3 else 4)
            FaceStack(shown, 40.dp, Modifier.width(faceStackWidth(shown.size + if (me) 1 else 0, 40.dp)), max = shown.size, me = me)
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f)) {
                Text(title, style = v3Text(17.sp, ink.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (sub != null) Text(sub, style = v3Text(14.sp, ink.sub, FontWeight.Medium), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (onClick != null) Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = ink.faint, modifier = Modifier.size(22.dp))
        }
    }
}

/** 보라 글 버튼(주 버튼 아래 · 머리 오른쪽) */
@Composable
internal fun CrewV3TextButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, muted: Boolean = false, tag: String? = null) {
    val ink = crewV3Ink()
    Box(
        modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 12.dp).then(if (tag != null) Modifier.testTag(tag) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = v3Text(16.sp, if (muted) ink.sub else StepUpUi.colors.accentText, FontWeight.Bold))
    }
}

/** 지도 위 내 자리 — 파란 테의 스댕이 얼굴과 아래 이름표("나 5km") */
internal fun androidx.compose.ui.graphics.drawscope.DrawScope.drawPupAt(
    at: Offset,
    image: ImageBitmap,
    dark: Boolean,
    ring: Color,
    label: androidx.compose.ui.text.TextLayoutResult?,
    radiusDp: Dp = 32.dp,
) {
    val r = radiusDp.toPx()
    drawCircle(ring, radius = r + 4.dp.toPx(), center = at)
    val (src, side) = if (dark) IntOffset(233, 640) to 560 else IntOffset(152, 650) to 580
    val clip = androidx.compose.ui.graphics.Path().apply {
        addOval(androidx.compose.ui.geometry.Rect(at.x - r, at.y - r, at.x + r, at.y + r))
    }
    clipPath(clip) {
        drawImage(image, srcOffset = src, srcSize = IntSize(side, side),
            dstOffset = IntOffset((at.x - r).toInt(), (at.y - r).toInt()), dstSize = IntSize((2 * r).toInt(), (2 * r).toInt()))
    }
    if (label != null) {
        val padX = 10.dp.toPx()
        val padY = 4.dp.toPx()
        val w = label.size.width + padX * 2
        val h = label.size.height + padY * 2
        val top = Offset(at.x - w / 2, at.y + r + 8.dp.toPx())
        drawRoundRect(if (dark) Color(0xEE0F1829) else Color.White, topLeft = top, size = androidx.compose.ui.geometry.Size(w, h),
            cornerRadius = androidx.compose.ui.geometry.CornerRadius(h / 2))
        drawText(label, topLeft = Offset(top.x + padX, top.y + padY))
    }
}
