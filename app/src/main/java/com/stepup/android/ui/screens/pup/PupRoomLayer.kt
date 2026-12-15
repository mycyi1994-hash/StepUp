package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.stepup.android.R

/*
 * 키우기 방 그림 층(기획서 14.18 · 25.6.1): 방 → 살아 있는 물건(그릇 · 바닥 공 · 출석 선물 · 졸업 상자) → [extra] 층(꾸미기 · 테마 · 소품 — C 갈래) →
 * 강아지 → 밤 막. 좌표는 412dp 판 기준(방 730dp 정사각, 위 0, 가운데) — 화면이 넓으면 (W − 412) / 2 만큼 옮긴다.
 */

/** 25.6.1 단계별 자리(412dp 판) — x 는 물건 아래 가운데, y 는 바닥 줄, w 는 폭. 바닥 공은 보충 납품 12-08 좌표(2 · 5 · 6단계 옮김) */
@Immutable
data class PupStageGeo(
    val lottie: Float,
    val left: Float,
    val top: Float,
    val footX: Float,
    val footY: Float,
    val poseH: Float,
    val bowl: Triple<Float, Float, Float>,
    val ball: Triple<Float, Float, Float>,
    val gift: Triple<Float, Float, Float>,
) {
    companion object {
        const val BOARD = 412f
        const val ROOM = 730f
        const val CARD_TOP = 679f
        const val MENU_BOTTOM = 191f

        private val ALL = listOf(
            PupStageGeo(424.0f, -6.0f, 261.8f, 206f, 615.1f, 117.8f, Triple(72.3f, 615.0f, 68.1f), Triple(351.7f, 615.0f, 44.6f), Triple(347.9f, 484.8f, 52.3f)),
            PupStageGeo(478.0f, -33.0f, 192.3f, 206f, 590.7f, 186.8f, Triple(124.4f, 615.0f, 83.7f), Triple(351.7f, 615.0f, 44.6f), Triple(392.5f, 480.7f, 52.3f)),
            PupStageGeo(420.9f, -4.4f, 255.2f, 206f, 605.9f, 183.9f, Triple(76.3f, 615.0f, 76.6f), Triple(353.5f, 556.9f, 41.0f), Triple(65.3f, 528.6f, 54.7f)),
            PupStageGeo(469.7f, -28.9f, 213.0f, 206f, 604.5f, 221.6f, Triple(41.1f, 615.0f, 75.2f), Triple(318.4f, 615.0f, 42.4f), Triple(313.4f, 486.6f, 52.3f)),
            PupStageGeo(502.1f, -45.1f, 165.0f, 206f, 583.5f, 260.4f, Triple(85.5f, 593.5f, 67.0f), Triple(356.3f, 604.7f, 35.3f), Triple(365.6f, 552.5f, 44.8f)),
            PupStageGeo(463.3f, -25.6f, 248.0f, 206f, 634.1f, 258.2f, Triple(92.0f, 572.1f, 57.2f), Triple(354.8f, 615.0f, 38.3f), Triple(138.5f, 606.6f, 38.9f)),
            PupStageGeo(544.2f, -66.1f, 166.1f, 206f, 619.6f, 323.5f, Triple(67.3f, 615.0f, 58.5f), Triple(354.8f, 615.0f, 38.3f), Triple(349.7f, 550.4f, 48.6f)),
        )

        fun of(stage: Int): PupStageGeo = ALL[stage.coerceIn(1, 7) - 1]

        /**
         * 큰 방(730 정사각)의 왼쪽 x — 단계별 Crop.left(live_slots.json · PupDecoArt CROPS 와 같은 값). 스댕이 · 그릇 · 공 · 소품이
         * 모두 이 기준이라 방 그림도 같은 자리에 둔다(보충 납품 12-08 좌표_변경 4.2 — 예전엔 모든 단계 (412 − 730) / 2 = −159).
         */
        private val ROOM_LEFT = floatArrayOf(-151.2f, -151.2f, -151.2f, -151.2f, -160.4f, -159.2f, -165.9f)

        fun roomLeft(stage: Int): Float = ROOM_LEFT[stage.coerceIn(1, 7) - 1]
    }
}

/** 방에 놓을 살아 있는 물건 */
@Immutable
data class PupRoomItems(
    val bowl: Int = 0,
    val floorBalls: Int = 0,
    val attendGift: Boolean = false,
    val graduateBox: Boolean = false,
)

/**
 * 방 그림 경로(밝게 · 어둡게) — 앞 것부터. 밤은 같은 방에 곱하기 막 한 장(25.6).
 * 구운 밤 그림(live/big/room{k}_night)은 낮 방(pupF_room)과 소품 그림이 달라(깃발 · 액자) 밤에 방이 바뀌어 보여 쓰지 않는다.
 */
fun pupRoomPaths(stage: Int, dark: Boolean): Array<String> {
    val k = stage.coerceIn(1, 7)
    val d = if (dark) "_d" else ""
    return arrayOf("out/pupF_room/rooms/room$k$d.jpg", "assets/pup/p14/live/big/room$k$d.jpg")
}

private fun roomFallback(stage: Int, dark: Boolean): Int = when (stage.coerceIn(1, 7)) {
    1 -> if (dark) R.drawable.pup_room_1_d else R.drawable.pup_room_1
    2 -> if (dark) R.drawable.pup_room_2_d else R.drawable.pup_room_2
    3 -> if (dark) R.drawable.pup_room_3_d else R.drawable.pup_room_3
    4 -> if (dark) R.drawable.pup_room_4_d else R.drawable.pup_room_4
    5 -> if (dark) R.drawable.pup_room_5_d else R.drawable.pup_room_5
    6 -> if (dark) R.drawable.pup_room_6_d else R.drawable.pup_room_6
    else -> if (dark) R.drawable.pup_room_7_d else R.drawable.pup_room_7
}

/** 판 좌표의 물건 하나 — 폭 w, 아래 가운데가 (x, y) */
@Composable
private fun BoardItem(img: ImageBitmap?, x: Float, y: Float, w: Float, shift: Dp, alpha: Float = 1f) {
    if (img == null) return
    Layout({ Image(img, null, Modifier.width(w.dp), contentScale = ContentScale.FillWidth, alpha = alpha) }) { m, c ->
        val p = m.first().measure(androidx.compose.ui.unit.Constraints())
        layout(c.maxWidth, c.maxHeight) {
            p.place(((x - w / 2).dp + shift).roundToPx(), y.dp.roundToPx() - p.height)
        }
    }
}

/** 판 좌표의 상자 — 화면보다 커도(방 730 · 로티 상자) 줄이지 않고 그 크기 그대로 (x, y) 에 둔다 */
@Composable
private fun BoardBox(x: Float, y: Float, w: Float, h: Float, shift: Dp, content: @Composable () -> Unit) {
    Box(
        Modifier.wrapContentSize(androidx.compose.ui.Alignment.TopStart, unbounded = true)
            .offset(x = x.dp + shift, y = y.dp).requiredSize(w.dp, h.dp),
    ) { content() }
}

/**
 * 방 한 판. [dog] 는 강아지 자리(판 좌표의 로티 상자를 받는다 — 동작은 부르는 쪽이 고른다), [extra] 는 꾸미기 · 테마 층(C 갈래).
 * [onDog] 는 강아지 몸(포즈 상자)을 눌렀을 때 — 쓰다듬기. [onGift] 출석 선물 · [onBalls] 바닥 공 · [onBox] 졸업 상자.
 * [room] 을 주면 단계 방 그림 대신 그것을 그린다(처음 바구니 — PupIntroFlow).
 */
@Composable
fun PupRoomLayer(
    stage: Int,
    dark: Boolean,
    night: Boolean,
    items: PupRoomItems,
    modifier: Modifier = Modifier,
    page: Color = PupPalette(dark).stage(stage),
    onGift: (() -> Unit)? = null,
    onBalls: (() -> Unit)? = null,
    onBox: (() -> Unit)? = null,
    onDog: (() -> Unit)? = null,
    extra: @Composable (shift: Dp) -> Unit = {},
    backdrop: @Composable (shift: Dp) -> Unit = {},
    front: @Composable (shift: Dp) -> Unit = {},
    room: (@Composable (shift: Dp) -> Unit)? = null,
    dog: @Composable (Modifier) -> Unit,
) {
    val k = stage.coerceIn(1, 7)
    val g = PupStageGeo.of(k)
    val roomLoad = rememberPupImageLoad(*if (room != null) emptyArray() else pupRoomPaths(k, dark)).value
    val roomImage = roomLoad.image
    val bowl = rememberPupImage("assets/pup/p14/live/placed/lv$k/bowl_${items.bowl.coerceIn(0, 5)}.png",
        if (k <= 2) "out/pupF_room/live/bowl_milk_soft_${items.bowl.coerceIn(0, 5)}.png" else "out/pupF_room/live/bowl_soft_${items.bowl.coerceIn(0, 5)}.png").value
    val ball = rememberPupImage("assets/pup/p14/live/placed/lv$k/ball.png", "assets/pup/p14/live/ball.png").value
    val gift = rememberPupImage("assets/pup/p14/live/placed/lv$k/gift.png", "assets/pup/p14/live/gift_floor.png").value
    BoxWithConstraints(modifier.fillMaxSize().background(page)) {
        val shift = (maxWidth - PupStageGeo.BOARD.dp) / 2
        val fadePx = with(androidx.compose.ui.platform.LocalDensity.current) { 91.dp.toPx() }
        // 방(730 정사각, 왼쪽은 단계별 Crop.left) — 그림이 아직 없으면 앱에 든 예전 방 그림
        if (room != null) room(shift)
        else BoardBox(PupStageGeo.roomLeft(k), 0f, PupStageGeo.ROOM, PupStageGeo.ROOM, shift) {
            if (roomImage != null) Image(roomImage, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            else if (roomLoad.done) Image(painterResource(roomFallback(k, dark)), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
        backdrop(shift)
        // 카드 위로 방이 바탕에 녹는다(639 → 0 · 667 → .72 · 684 → 1)
        Box(
            Modifier.offset(y = 639.dp).fillMaxWidth().height(maxHeight.coerceAtLeast(700.dp) - 639.dp)
                .background(Brush.verticalGradient(0f to Color.Transparent, (28f / 91f) to page.copy(alpha = .72f), (45f / 91f) to page, 1f to page, startY = 0f, endY = fadePx)),
        )
        // 살아 있는 물건
        if (room == null) BoardItem(bowl, g.bowl.first, g.bowl.second, g.bowl.third, shift)
        if (items.floorBalls > 0) {
            BoardItem(ball, g.ball.first, g.ball.second, g.ball.third, shift)
            if (items.floorBalls > 1) BoardItem(ball, g.ball.first - g.ball.third * .7f, g.ball.second - 6f, g.ball.third * .9f, shift)
        }
        // 출석 선물과 졸업 선물은 같은 자리 — 다 크면 졸업 선물이 그 자리를 쓴다(시안 P-07 다 큼)
        if (items.attendGift || items.graduateBox) BoardItem(gift, g.gift.first, g.gift.second, g.gift.third, shift)
        extra(shift)
        // 밤 — 방 층(방 · 물건 · 꾸미기)에 곱하기 막 한 장(밝게 150 · 170 · 214, 어둡게 112 · 134 · 196), 스댕이는 같은 곱을 절반 세기로
        val nightTint = if (dark) Color(112, 134, 196) else Color(150, 170, 214)
        if (night) {
            Box(Modifier.fillMaxWidth().height(PupStageGeo.CARD_TOP.dp).drawBehind { drawRect(nightTint, blendMode = BlendMode.Multiply) })
        }
        // 강아지
        BoardBox(g.left, g.top, g.lottie, g.lottie, shift) {
            Box(Modifier.fillMaxSize().then(if (night) Modifier.nightHalf(nightTint) else Modifier)) { dog(Modifier.fillMaxSize()) }
        }
        // 누르는 곳(그림 위 투명 칸)
        if (onDog != null) Tap(g.footX - 70f, g.footY - g.poseH, 140f, g.poseH, shift, "pup-dog", onDog)
        if (onGift != null && items.attendGift && !items.graduateBox) Tap(g.gift.first - 36f, g.gift.second - 72f, 72f, 72f, shift, "pup-gift-floor", onGift)
        if (onBalls != null && items.floorBalls > 0) Tap(g.ball.first - 40f, g.ball.second - 56f, 80f, 56f, shift, "pup-balls-floor", onBalls)
        if (onBox != null && items.graduateBox) Tap(g.gift.first - 36f, g.gift.second - 72f, 72f, 72f, shift, "pup-box-floor", onBox)
        front(shift)
    }
}

/** 그린 것에 곱하기 색을 절반 세기로(투명한 곳은 그대로) */
private fun Modifier.nightHalf(tint: Color): Modifier = drawWithContent {
    val half = androidx.compose.ui.graphics.lerp(Color.White, tint, .5f)
    val paint = androidx.compose.ui.graphics.Paint().apply {
        colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(half, BlendMode.Modulate)
    }
    drawIntoCanvas { canvas ->
        canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), paint)
        drawContent()
        canvas.restore()
    }
}

@Composable
private fun Tap(x: Float, y: Float, w: Float, h: Float, shift: Dp, tag: String, onClick: () -> Unit) {
    Box(
        Modifier.offset(x = shift + x.dp, y = y.dp).size(w.dp, h.dp).testTag(tag)
            .clickable(remember { MutableInteractionSource() }, null, onClick = onClick),
    )
}
