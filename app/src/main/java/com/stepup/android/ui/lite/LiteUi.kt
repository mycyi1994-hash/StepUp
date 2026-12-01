package com.stepup.android.ui.lite

import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.ui.components.ArrowCircle
import com.stepup.android.ui.components.BluePageHeader
import com.stepup.android.ui.components.KoreanLineBreak
import com.stepup.android.ui.components.RasterCache
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpColors
import com.stepup.android.ui.theme.StepUpNumbers
import com.stepup.android.ui.theme.StepUpSans

/*
 * LITE 공용 부품(2026-12-01 라이트 시안 22장 — 밝은 톤). 값은 시안 HTML(base.css · z01b ~ z22a)의 색 · 크기 그대로다.
 * 어두운 테마를 고른 사람에게는 같은 자리를 앱의 어두운 면(DarkBlueUi 값)으로 칠한다. 러닝 쪽(ui/lite/run)도 이것을 쓸 수 있다.
 */

/** 라이트 색 — 시안 :root 와 자주 쓴 값 */
@Immutable
class LiteColors(
    val bg: Color,
    val panel: Color,
    /** 카드 테두리 */
    val line: Color,
    /** 묶음 안 구분선 */
    val divider: Color,
    val text: Color,
    val label: Color,
    val muted: Color,
    val blue: Color,
    val blueText: Color,
    /** 옅은 파랑(번개 아이콘 칸 · 신발 그림 칸 · 스댕이 둘레) */
    val blueSoft: Color,
    /** 회색 원 · 칩 바닥(설정 톱니 · 포인트 칩) */
    val inset: Color,
    val point: Color,
    val pointSoft: Color,
    val pointText: Color,
    val tabBar: Color,
    val tabIdle: Color,
    val ringTrack: Color,
    val adFill: Color,
    val adBar: Color,
    val adBar2: Color,
    val gold: Color,
    val navyTop: Color,
    val navyBottom: Color,
    val amber: Color,
    val dark: Boolean,
)

val LiteLight = LiteColors(
    bg = Color(0xFFF2F2F7), panel = Color.White, line = Color(0xFFE4E6EC), divider = Color(0xFFEEF0F4),
    text = Color(0xFF0E1424), label = Color(0xFF6B7280), muted = Color(0xFF9AA1AE),
    blue = Color(0xFF2453E6), blueText = Color(0xFF1F5EFF), blueSoft = Color(0xFFE8EFFF), inset = Color(0xFFE9EBF0),
    point = Color(0xFF14B08A), pointSoft = Color(0xFFE9FBF3), pointText = Color(0xFF0B8F6A),
    tabBar = Color(0xFFF7F8FB), tabIdle = Color(0xFF4B5563), ringTrack = Color(0xFFE4E8F2),
    adFill = Color(0xFFF2F4F8), adBar = Color(0xFFE4E6EC), adBar2 = Color(0xFFEEF0F4),
    gold = Color(0xFFF2C46D), navyTop = Color(0xFF0E1424), navyBottom = Color(0xFF1D2A52), amber = Color(0xFFF2A93B),
    dark = false,
)

val LiteDark = LiteColors(
    bg = Color(0xFF000000), panel = Color(0xFF0F1829), line = Color(0xFF20283D), divider = Color(0xFF1A2236),
    text = Color(0xFFF6F7FA), label = Color(0xFFA7AFBC), muted = Color(0xFF6E7686),
    blue = Color(0xFF3D74FA), blueText = Color(0xFF7DA2FF), blueSoft = Color(0xFF16264A), inset = Color(0xFF172236),
    point = Color(0xFF14B08A), pointSoft = Color(0xFF0E2A24), pointText = Color(0xFF4FD1A8),
    tabBar = Color(0xFF08090B), tabIdle = Color(0xFFA7AFBC), ringTrack = Color(0xFF1A2338),
    adFill = Color(0xFF121C2E), adBar = Color(0xFF20283D), adBar2 = Color(0xFF1A2236),
    gold = Color(0xFFF2C46D), navyTop = Color(0xFF142036), navyBottom = Color(0xFF22325E), amber = Color(0xFFF2A93B),
    dark = true,
)

object Lite {
    val colors: LiteColors get() = if (StepUpColors.dark) LiteDark else LiteLight

    /** 화면 양옆 여백 · 카드 모서리 */
    val Gutter = 16.dp
    val CardRadius = 22.dp
}

/** 한글 글(Paperlogy) — 시안 font 굵기 그대로(600 → SemiBold, 700 → Bold) */
fun liteText(size: TextUnit, color: Color, weight: FontWeight = FontWeight.SemiBold, height: Float = 1.35f): TextStyle = TextStyle(
    fontFamily = StepUpSans, fontWeight = weight, fontSize = size, color = color,
    lineHeight = size * height, letterSpacing = (-0.02).em, lineBreak = KoreanLineBreak,
)

/** 숫자(Saira Condensed) — 거리 · 걸음 · 포인트 */
fun liteNum(size: TextUnit, color: Color): TextStyle = TextStyle(
    fontFamily = StepUpNumbers, fontWeight = FontWeight.SemiBold, fontSize = size, color = color,
    lineHeight = size * 1.05f, letterSpacing = (-0.01).em, fontFeatureSettings = "tnum",
)

/** "곧 열려요" 한 줄 — 잠근 칸을 누르면 라이트 셸이 아래에 잠깐 띄운다 */
val LocalLiteSoon = compositionLocalOf<() -> Unit> { {} }

@Composable
internal fun ProvideLiteSoon(show: () -> Unit, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalLiteSoon provides show, content = content)
}

/** 화면 머리 — 설정 상세와 같은 "← 제목" 한 줄(공용 BluePageHeader — 시안 .mhd). 상태바 아래에서 시작한다 */
@Composable
fun LiteHeader(title: String, onBack: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.statusBars).padding(horizontal = Lite.Gutter).padding(top = 2.dp)) {
        BluePageHeader(title, onBack)
    }
}

/**
 * 화면 높이를 채우는 세로 줄 — 남은 자리는 안의 `Modifier.weight(1f)`(광고 칸 · 그림)가 채우고, 화면보다 길면(작은 화면 · 큰 글씨) 넘겨 본다.
 * 양옆 여백은 [Lite.Gutter].
 */
@Composable
fun LiteFillColumn(modifier: Modifier = Modifier, gutter: Dp = Lite.Gutter, content: @Composable ColumnScope.() -> Unit) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight).padding(horizontal = gutter),
            content = content,
        )
    }
}

/** 흰 카드(시안 .qcard — 모서리 22 · 1px 선) */
@Composable
fun LiteCard(modifier: Modifier = Modifier, radius: Dp = Lite.CardRadius, content: @Composable ColumnScope.() -> Unit) {
    val c = Lite.colors
    val shape = RoundedCornerShape(radius)
    Column(modifier.clip(shape).background(c.panel, shape).border(1.dp, c.line, shape), content = content)
}

/** 파란 줄무늬 면(시안 .qdraw.b — 115° 옅은 흰 줄) — 거리 카드 · 기록 카드 */
fun Modifier.liteStripes(color: Color, stripe: Color = Color.White.copy(alpha = .07f)): Modifier = drawBehind {
    drawRect(color)
    val band = 16.dp.toPx()
    val gap = 38.dp.toPx()
    // 115° 그라데이션의 줄 — 오른쪽 위로 기운 "/" 줄(가로 1 에 세로 약 2.1)
    val lean = size.height * 0.47f
    var x = -lean
    while (x < size.width + lean) {
        val p = Path().apply {
            moveTo(x, size.height)
            lineTo(x + lean, 0f)
            lineTo(x + lean + band, 0f)
            lineTo(x + band, size.height)
            close()
        }
        drawPath(p, stripe)
        x += gap
    }
}

/**
 * 주 버튼(시안 .primary · 메인 64) — 파란 알약 · 안쪽 흰 테 · 왼쪽 글 · 오른쪽 흰 원 화살표.
 * [locked] 면 흐린 면 · 화살표 대신 자물쇠와 "준비 중" — 누르면 [onClick](곧 열려요 안내).
 */
@Composable
fun LitePrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    height: Dp = 58.dp,
    fontSize: TextUnit = 18.sp,
    locked: Boolean = false,
) {
    val c = Lite.colors
    val shape = RoundedCornerShape(height / 2)
    Row(
        modifier.fillMaxWidth().heightIn(min = height).clip(shape)
            .background(if (locked) c.blue.copy(alpha = .35f) else c.blue, shape)
            .border(2.dp, Color.White.copy(alpha = if (locked) .25f else .5f), shape)
            .feedbackClickable(onClick = onClick)
            .padding(start = 26.dp, end = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text, style = liteText(fontSize, Color.White, FontWeight.Bold), maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(vertical = 8.dp),
        )
        if (locked) {
            LiteSoonChip(onBlue = true, modifier = Modifier.padding(end = 12.dp))
        } else {
            ArrowCircle(circle = Color.White, arrow = c.blue, size = height - 14.dp)
        }
    }
}

/** P 원 + 숫자(시안 메인 머리 칩 · 포인트 칸) — 모르면 "—" */
@Composable
fun LitePointChip(points: Long?, modifier: Modifier = Modifier, soft: Boolean = false, height: Dp = 34.dp) {
    val c = Lite.colors
    Row(
        modifier.height(height).clip(CircleShape).background(if (soft) c.pointSoft else c.inset)
            .padding(start = 5.dp, end = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        LitePointMark(size = height - 10.dp)
        Text(
            points?.let { com.stepup.android.domain.lite.LiteFormat.count(it) } ?: "—",
            style = liteNum(15.sp, if (soft) c.pointText else c.text),
        )
    }
}

/** 초록 P 원 */
@Composable
fun LitePointMark(size: Dp = 24.dp) {
    Box(Modifier.size(size).clip(CircleShape).background(Lite.colors.point), contentAlignment = Alignment.Center) {
        Text(stringResource(R.string.lsh_point_unit), style = liteText((size.value * .54f).sp, Color.White, FontWeight.Bold, 1f))
    }
}

/** "준비 중" 작은 칩 — 자물쇠 + 글. 잠근 상품 · 구독 · 신발 사기 자리 */
@Composable
fun LiteSoonChip(modifier: Modifier = Modifier, onBlue: Boolean = false) {
    val c = Lite.colors
    val fg = if (onBlue) Color.White else c.label
    Row(
        modifier.height(28.dp).clip(CircleShape).background(if (onBlue) Color.White.copy(alpha = .18f) else c.inset)
            .padding(horizontal = 10.dp).testTag("lite-soon-chip"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(Icons.Rounded.Lock, contentDescription = null, tint = fg, modifier = Modifier.size(14.dp))
        Text(stringResource(R.string.runflow_soon), style = liteText(12.sp, fg, FontWeight.Bold, 1.1f))
    }
}

/**
 * 스댕이 동그라미(시안 pup_run) — 러닝 홈 그림(home_pup_track, 어두운 테마는 home_pup_night)에서 스댕이 둘레만 잘라 원에 담는다.
 * 같은 그림을 다시 풀지 않게 앱 그림 캐시를 쓴다. 장식이라 읽지 않는다.
 */
@Composable
fun LitePup(modifier: Modifier = Modifier, shape: androidx.compose.ui.graphics.Shape = CircleShape) {
    val resources = LocalContext.current.resources
    val id = if (Lite.colors.dark) R.drawable.home_pup_night else R.drawable.home_pup_track
    val image = remember(resources, id) { RasterCache.get(resources, id) }
    Box(modifier.clip(shape).background(Lite.colors.blueSoft)) {
        if (image != null) {
            // 그림(941 × 1672) 안 스댕이 둘레 690 × 690 — 그림 크기가 다르면 같은 비율로 맞춘다
            val sx = image.width / 941f
            val sy = image.height / 1672f
            val painter = remember(image) {
                BitmapPainter(
                    image,
                    srcOffset = IntOffset((125 * sx).toInt(), (580 * sy).toInt()),
                    srcSize = IntSize((690 * sx).toInt().coerceAtMost(image.width), (690 * sx).toInt().coerceAtMost(image.height)),
                )
            }
            Image(painter, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
    }
}

/** 흰 테 · 그림자를 두른 스댕이 동그라미(시안 .pupc2) */
@Composable
fun LitePupBadge(size: Dp, modifier: Modifier = Modifier, ring: Dp = 4.dp) {
    Box(
        modifier.size(size).shadow(8.dp, CircleShape, clip = false).clip(CircleShape).background(Color.White).padding(ring),
    ) {
        LitePup(Modifier.fillMaxSize())
    }
}

/** 큰 그림 카드(시안 15 · 17 · 22 의 스댕이 트랙 그림) — 남은 자리를 채운다 */
@Composable
fun LitePupScene(modifier: Modifier = Modifier, focus: Float = 0.5f, radius: Dp = Lite.CardRadius) {
    val id = if (Lite.colors.dark) R.drawable.home_pup_night else R.drawable.home_pup_track
    Image(
        com.stepup.android.ui.components.cachedPainterResource(id), contentDescription = null,
        contentScale = ContentScale.Crop, alignment = androidx.compose.ui.BiasAlignment(0f, focus * 2 - 1),
        modifier = modifier.clip(RoundedCornerShape(radius)),
    )
}

/** 잠긴 칸 흐림 — 잠근 상품 카드 · 신발 칸이 쓴다 */
@Composable
fun LiteDim(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    Box(modifier.alpha(LOCKED_ALPHA), content = content)
}

/** 잠근 칸의 흐림 정도 */
const val LOCKED_ALPHA = .5f
