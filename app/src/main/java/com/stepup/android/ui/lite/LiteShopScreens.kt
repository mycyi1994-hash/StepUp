package com.stepup.android.ui.lite

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Checkroom
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material.icons.outlined.Tv
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.repo.LitePlusFlow
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.ui.components.StepUpIcons
import com.stepup.android.ui.components.cachedPainterResource
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.launch

/*
 * 잠근 화면 셋 — 포인트 쓰기(16) · 신발 사기(18) · 광고 없애기(22). 모양은 시안대로 보이되 상품은 흐리게 · 자물쇠 · "준비 중",
 * 값(원 · 포인트)은 보이지 않는다. 누르면 "곧 열려요"만.
 * 경제 2판(서버 0144)이면 포인트 쓰기의 "광고 없는 하루"와 광고 없애기(StepUp 플러스 구독)만 연다 — LitePlusScreens.kt.
 */

/** 포인트 쓰기(시안 16) — 가진 포인트(초록 카드, 서버 값) · 잠근 상품 넷 · 남은 자리를 채우는 광고 */
@Composable
fun LitePointsScreen(onBack: () -> Unit) {
    val me by rememberLiteMe()
    val context = LocalContext.current
    val notice = LocalLiteNotice.current
    val scope = rememberCoroutineScope()
    var working by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf(false) }
    val now = remember(me) { System.currentTimeMillis() }
    // 경제 2판 — "광고 없는 하루"만 포인트로 연다(나머지 상품은 그대로 잠금)
    val tile = LiteNoadsTile.of(me?.economy, now, working)
    LitePointsContent(
        points = me?.points, onBack = onBack, noads = tile,
        onNoads = {
            val price = tile?.price ?: 0
            if ((me?.points ?: 0L) < price) notice(context.getString(R.string.lmo_noads_short), false) else asking = true
        },
    )
    if (asking && tile != null) {
        LiteNoadsDialog(
            price = tile.price,
            onConfirm = {
                asking = false
                if (!working) {
                    working = true
                    scope.launch {
                        val outcome = try {
                            LitePlusFlow.shared.buyNoads()
                        } finally {
                            working = false
                        }
                        val (text, ok) = LiteNoadsText.of(context, outcome)
                        notice(text, ok)
                    }
                }
            },
            onDismiss = { asking = false },
        )
    }
}

@Composable
fun LitePointsContent(
    points: Long?,
    onBack: () -> Unit = {},
    ads: Boolean = liteAdsShown(),
    noads: LiteNoadsTile? = null,
    onNoads: () -> Unit = {},
) {
    val c = Lite.colors
    val soon = LocalLiteSoon.current
    Column(Modifier.fillMaxSize().testTag("lite-points")) {
        LiteHeader(stringResource(R.string.lsh_points_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            val shape = RoundedCornerShape(26.dp)
            Column(
                Modifier.fillMaxWidth().heightIn(min = 110.dp).clip(shape).liteStripes(c.point)
                    .padding(horizontal = 20.dp, vertical = 18.dp).semantics(mergeDescendants = true) {},
            ) {
                Text(stringResource(R.string.lsh_points_have), style = liteText(13.sp, Color.White.copy(alpha = .85f), FontWeight.SemiBold))
                Text(
                    points?.let { LiteFormat.count(it) } ?: "—", style = liteNum(46.sp, Color.White),
                    modifier = Modifier.padding(top = 4.dp).testTag("lite-points-have"),
                )
            }
            Spacer(Modifier.height(12.dp))
            val items = listOf(
                Triple(StepUpIcons.Shoe, R.string.lsh_item_shoe, "shoe"),
                Triple(Icons.Outlined.StarOutline, R.string.lsh_item_card, "card"),
                Triple(Icons.Outlined.Tv, R.string.lsh_item_noads, "noads"),
                Triple(Icons.Outlined.Checkroom, R.string.lsh_item_pup, "pup"),
            )
            items.chunked(2).forEach { pair ->
                Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    pair.forEach { (icon, name, key) ->
                        if (key == "noads" && noads != null) {
                            NoadsItemCard(noads, onNoads, Modifier.weight(1f).testTag("lite-item-$key"))
                        } else {
                            LockedItemCard(icon, stringResource(name), soon, Modifier.weight(1f).testTag("lite-item-$key"))
                        }
                    }
                }
            }
            if (ads) LiteAdSlot(Modifier.weight(1f), minHeight = 110.dp) else Spacer(Modifier.weight(1f))
            Spacer(Modifier.height(12.dp))
        }
    }
}

/** 잠근 상품 카드 — 초록 아이콘 칸 · 이름 · 값 자리에 "준비 중"(값은 보이지 않는다) */
@Composable
private fun LockedItemCard(icon: ImageVector, name: String, onClick: () -> Unit, modifier: Modifier) {
    val c = Lite.colors
    val soonText = stringResource(R.string.runflow_soon)
    LiteCard(modifier.feedbackClickable(onClick = onClick).semantics(mergeDescendants = true) { contentDescription = "$name $soonText" }) {
        Column(Modifier.padding(16.dp)) {
            Box(Modifier.alpha(LOCKED_ALPHA)) {
                Box(Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(c.pointSoft), contentAlignment = Alignment.Center) {
                    Icon(icon, null, tint = c.point, modifier = Modifier.size(22.dp))
                }
            }
            Text(
                name, style = liteText(15.sp, c.text.copy(alpha = .6f), FontWeight.SemiBold), maxLines = 2,
                modifier = Modifier.padding(top = 12.dp),
            )
            Spacer(Modifier.height(8.dp))
            LiteSoonChip()
        }
    }
}

/** 신발 사기(시안 18) — 큰 신발 무대 · 다른 신발 여섯 칸 · 사기 버튼. 모두 잠금(값 · 이름 없이 "준비 중") */
@Composable
fun LiteShopScreen(onBack: () -> Unit) {
    val c = Lite.colors
    val soon = LocalLiteSoon.current
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-shop")) {
        LiteHeader(stringResource(R.string.lsh_buy_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            // 큰 무대가 남은 자리를 채운다(빈 자리를 두지 않게)
            ShoeStage(SHOP_SHOES.first(), Modifier.fillMaxWidth().weight(1f).heightIn(min = 220.dp).feedbackClickable(onClick = soon), locked = true)
            Text(
                stringResource(R.string.lsh_buy_others), style = liteText(18.sp, c.text, FontWeight.Bold),
                modifier = Modifier.padding(start = 4.dp, top = 18.dp, bottom = 8.dp),
            )
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SHOP_SHOES.chunked(3).forEach { row ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { art -> ShopCell(art, soon, Modifier.weight(1f)) }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
            LitePrimaryButton(stringResource(R.string.lsh_buy_title), soon, Modifier.testTag("lite-shop-buy"), locked = true)
            Spacer(Modifier.height(12.dp))
        }
    }
}

/** 다른 신발 한 칸 — 옅은 파란 칸 안 신발 그림(흐리게) · 자물쇠 */
@Composable
private fun ShopCell(@DrawableRes art: Int, onClick: () -> Unit, modifier: Modifier) {
    val c = Lite.colors
    val soonText = stringResource(R.string.runflow_soon)
    LiteCard(modifier.feedbackClickable(onClick = onClick).semantics(mergeDescendants = true) { contentDescription = soonText }) {
        Column(Modifier.padding(8.dp)) {
            Box(Modifier.fillMaxWidth().aspectRatio(1.5f).clip(RoundedCornerShape(12.dp)).background(c.blueSoft), contentAlignment = Alignment.Center) {
                Image(cachedPainterResource(art), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize(.86f).alpha(LOCKED_ALPHA))
            }
            Row(Modifier.padding(top = 6.dp, start = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Lock, null, tint = c.muted, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(4.dp))
                Text(soonText, style = liteText(12.sp, c.muted, FontWeight.Bold, 1.1f))
            }
        }
    }
}

/**
 * 신발 무대(시안 .qst — 가운데가 밝은 파란 원형 빛 · 비스듬한 빛줄 · 바닥 고리 · 그림자). 내 신발(17)과 신발 사기(18)가 쓴다.
 * [locked] 면 그림을 흐리게 하고 왼쪽 위에 "준비 중".
 */
@Composable
internal fun ShoeStage(
    @DrawableRes art: Int,
    modifier: Modifier = Modifier,
    locked: Boolean = false,
    top: @Composable () -> Unit = {},
) {
    val shape = RoundedCornerShape(26.dp)
    BoxWithConstraints(
        modifier.clip(shape).background(
            Brush.radialGradient(
                0f to Color(0xFF5A88FF), .38f to Color(0xFF2E5DF0), .72f to Color(0xFF1D44C8), 1f to Color(0xFF17349E),
            ),
        ),
    ) {
        // 시안 z17a 의 자리를 높이 · 폭에 맞춰 — 신발 가운데는 높이의 57%, 바닥 고리는 신발 밑창에 걸친다
        val h = if (maxHeight == androidx.compose.ui.unit.Dp.Infinity) 250.dp else maxHeight
        val shoeW = min(maxWidth * .78f, h * .74f * SHOE_RATIO)
        val shoeH = shoeW / SHOE_RATIO
        val shoeTop = (h * .57f - shoeH / 2).coerceAtLeast(36.dp)
        Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Color.Transparent, Color.White.copy(alpha = .10f), Color.Transparent))))
        Canvas(Modifier.fillMaxSize()) {
            val cx = size.width / 2
            val sole = (shoeTop + shoeH).toPx()
            // 그림자(시안 .flo) · 바닥 고리(.ring)
            val shadowW = shoeW.toPx() * .66f
            drawOval(
                Brush.radialGradient(listOf(Color(0x61091650), Color.Transparent), center = Offset(cx, sole - 5.dp.toPx()), radius = shadowW / 2),
                topLeft = Offset(cx - shadowW / 2, sole - 14.dp.toPx()), size = Size(shadowW, 18.dp.toPx()),
            )
            val ringW = shoeW.toPx() * .78f
            val ringH = shoeH.toPx() * .21f
            drawOval(
                Color.White.copy(alpha = .32f), topLeft = Offset(cx - ringW / 2, sole - shoeH.toPx() * .15f), size = Size(ringW, ringH),
                style = Stroke(2.dp.toPx()),
            )
        }
        Image(
            cachedPainterResource(art), null, contentScale = ContentScale.Fit,
            modifier = Modifier.align(Alignment.TopCenter).padding(top = shoeTop).size(shoeW, shoeH)
                .alpha(if (locked) LOCKED_ALPHA else 1f),
        )
        Box(Modifier.padding(start = 20.dp, top = 18.dp)) {
            if (locked) LiteSoonChip(onBlue = true) else top()
        }
    }
}

/** 신발 그림 가로 : 세로(시안 280 × 184) */
private const val SHOE_RATIO = 280f / 184f

/** 신발 사기 칸에 보이는 그림 — 지금 앱에 있는 신발 그림 가운데 여섯(라이트 신발 상품은 아직 정하지 않았다) */
private val SHOP_SHOES = listOf(
    R.drawable.sneaker_water_03, R.drawable.sneaker_wind_10, R.drawable.sneaker_fire_05,
    R.drawable.sneaker_lightning_07, R.drawable.sneaker_fire_13, R.drawable.sneaker_water_11,
)

/** 광고 없애기(시안 22) — 스댕이 그림 · 구독 카드(이름 · 혜택 셋, 값 없이 "준비 중") · 구독하기(잠금) */
@Composable
fun LiteNoAdsScreen(onBack: () -> Unit) {
    val me by rememberLiteMe()
    // 경제 2판이면 플러스 구독(Play 결제), 아니면 예전처럼 잠근 모양
    val economy = me?.economy
    if (economy != null) LitePlusScreen(economy, onBack) else LiteNoAdsLocked(onBack)
}

@Composable
private fun LiteNoAdsLocked(onBack: () -> Unit) {
    val c = Lite.colors
    val soon = LocalLiteSoon.current
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).testTag("lite-noads")) {
        LiteHeader(stringResource(R.string.lsh_noads_title), onBack)
        LiteFillColumn(Modifier.weight(1f)) {
            LitePupScene(Modifier.fillMaxWidth().weight(1f).heightIn(min = 180.dp), focus = .42f, radius = 26.dp)
            Spacer(Modifier.height(12.dp))
            val shape = RoundedCornerShape(22.dp)
            Column(
                Modifier.fillMaxWidth().clip(shape).background(c.panel, shape).border(2.dp, c.blue.copy(alpha = .45f), shape)
                    .feedbackClickable(onClick = soon).padding(18.dp).testTag("lite-noads-plan"),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.lsh_plus_name), style = liteText(18.sp, c.text, FontWeight.Bold), modifier = Modifier.weight(1f))
                    LiteSoonChip()
                }
                Column(Modifier.padding(top = 12.dp).alpha(.7f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(R.string.lsh_plus_ad, R.string.lsh_plus_card, R.string.lsh_plus_pup).forEach { line ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(20.dp).clip(CircleShape).background(c.blue), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(14.dp))
                            }
                            Spacer(Modifier.width(8.dp))
                            Text(stringResource(line), style = liteText(14.sp, c.text, FontWeight.SemiBold))
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
            LitePrimaryButton(stringResource(R.string.lsh_subscribe), soon, Modifier.testTag("lite-noads-subscribe"), locked = true)
            Spacer(Modifier.height(12.dp))
        }
    }
}
