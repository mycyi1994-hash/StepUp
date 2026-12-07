package com.stepup.android.ui.screens.pup

import android.content.Context
import com.stepup.android.ui.components.SystemBackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupAlbumBook
import com.stepup.android.domain.PupAlbumEntry
import com.stepup.android.ui.theme.NumberFont

/*
 * 앨범(P-21 · P-22, 기획서 16장): 배지 1 · 3 · 5마리 → 키우는 중 카드 → 다 키운 스댕이 카드(방 그림 위 다 큰 모습 · 이름 · N번째 · 함께한 기간).
 * 카드를 누르면 상세(함께한 날 · 받은 선물 · 놀아 준 횟수 · 쓰다듬어 준 날 · 좋아한 소품 · 일곱 단계에 이른 날).
 * 방 사진(단계마다 찍은 방)은 사진 갈래가 [PupAlbumHooks.photos] 로 넣는다 — 없으면 칸을 그리지 않는다.
 * 같이 달린 사람 방 구경(1-b+)은 서버가 켰을 때만 아래 줄 하나.
 */

/** 다른 갈래가 앨범에 끼울 자리(방 사진 · 선반 액자) — 없으면 숨긴다 */
object PupAlbumHooks {
    /** 시즌 → 단계 → 방 사진 경로(이 폰 파일) */
    @kotlin.concurrent.Volatile var photos: ((season: Int) -> Map<Int, String>)? = null

    /** 선반에 액자로 올리기 */
    @kotlin.concurrent.Volatile var frame: ((season: Int) -> Unit)? = null
}


@Composable
actual fun PupAlbumMoreScreen(onBack: () -> Unit, onFriends: () -> Unit) {
    val p = pupPalette()
    val more = PupMore.repository
    val e by AppServices.pup.economy.collectAsStateWithLifecycle()
    val friendsOn by more.friendsOn.collectAsStateWithLifecycle()
    var book by remember { mutableStateOf<PupAlbumBook?>(null) }
    var failed by remember { mutableStateOf(false) }
    var reload by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf<PupAlbumEntry?>(null) }
    LaunchedEffect(reload) {
        failed = false
        when (val r = more.album()) {
            is PupCall.Ok -> book = r.value
            else -> failed = true
        }
    }
    LaunchedEffect(Unit) { runCatching { more.friends() } }
    Box(Modifier.fillMaxSize().background(p.page).testTag("pup-album-screen")) {
        Column(Modifier.fillMaxSize()) {
            PupHeader(stringResource(Res.string.pup_album), onBack)
            val a = book
            when {
                a == null && failed -> Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(Res.string.pup_load_fail), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(16.dp))
                    PupWideButton(stringResource(Res.string.pup_retry), blue = false, tag = "pup-album-retry") { reload++ }
                }
                a == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { com.stepup.android.ui.components.StepUpSpinner(color = p.blue) }
                else -> Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding()) {
                    Badges(a)
                    val cards = buildList<@Composable (Modifier) -> Unit> {
                        val now = e
                        if (now != null && !now.needSeason) {
                            add { m -> AlbumTile(now.name.orEmpty(), stringResource(Res.string.pup_album_nth, now.season), now.stage.coerceIn(1, 7),
                                stringResource(Res.string.pup_album_now), true, m, "pup-album-now") {} }
                        }
                        a.graduated.forEach { s ->
                            add { m ->
                                val context = LocalContext.current
                                AlbumTile(s.name.orEmpty(), stringResource(Res.string.pup_album_nth, s.season), 7, period(context, s), false, m, "pup-album-${s.season}") { open = s }
                            }
                        }
                    }
                    cards.chunked(2).forEach { row ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            row.forEach { it(Modifier.weight(1f)) }
                            if (row.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                    if (a.graduated.isEmpty()) {
                        Text(stringResource(Res.string.pup_album_empty), color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center,
                            modifier = Modifier.fillMaxWidth().padding(vertical = 28.dp).testTag("pup-album-empty"))
                    }
                    // 서버가 켜고(pup_friend_view_rule) 앱도 열었을 때만 — 앱은 아직 닫음(PupFeature.FRIENDS), 테스트 판은 미리 본다
                    if (friendsOn == true && (PupFeature.FRIENDS || PupFeature.TEST)) {
                        Spacer(Modifier.height(10.dp))
                        Row(
                            Modifier.fillMaxWidth().pupCard(p, 18.dp).clickable(onClick = onFriends).padding(16.dp).testTag("pup-album-friends"),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(stringResource(Res.string.pup_friend_t), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                                Text(stringResource(Res.string.pup_album_friends_s), color = p.sub, fontSize = 13.sp)
                            }
                            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = p.faint)
                        }
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
        open?.let { s ->
            SystemBackHandler { open = null }
            AlbumDetail(s, onClose = { open = null })
        }
    }
}

@Composable
private fun Badges(a: PupAlbumBook) {
    val p = pupPalette()
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("pup-album-badges"), horizontalArrangement = Arrangement.SpaceEvenly) {
        listOf(1 to Res.string.pup_badge_1, 3 to Res.string.pup_badge_3, 5 to Res.string.pup_badge_5).forEach { (n, label) ->
            val on = a.badgeOn(n)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.size(56.dp).clip(CircleShape).background(p.card), contentAlignment = Alignment.Center) {
                    Box(Modifier.size(50.dp).then(if (on) Modifier else Modifier.greyed()), contentAlignment = Alignment.Center) {
                        PupDog(7, "idle_loop", Modifier.fillMaxSize())
                    }
                }
                Spacer(Modifier.height(6.dp))
                Text(stringResource(label), color = if (on) p.text else p.faint, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun AlbumTile(name: String, nth: String, stage: Int, foot: String, now: Boolean, modifier: Modifier, tag: String, onClick: () -> Unit) {
    val p = pupPalette()
    Column(modifier.pupCard(p, 18.dp).clickable(enabled = !now, onClick = onClick).testTag(tag)) {
        PupRoomThumb(stage, Modifier.fillMaxWidth().aspectRatio(1.05f))
        Column(Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) {
            Text(name, color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(nth, color = p.sub, fontSize = 13.sp)
            Text(foot, color = if (now) p.blue else p.sub, fontSize = 13.sp, fontWeight = if (now) FontWeight.Bold else FontWeight.Normal, maxLines = 1)
        }
    }
}

private fun period(context: Context, s: PupAlbumEntry): String {
    val from = pupDate(context, s.startedAt)
    val to = pupDate(context, s.graduatedAt)
    return if (from != null && to != null) com.stepup.android.ui.components.stringNow(Res.string.pup_album_period, from, to) else to.orEmpty()
}

/** 방 그림 한 판을 작게(카드 · 목록) — 강아지가 가운데 오게 위를 자른다 */
@Composable
internal fun PupRoomThumb(
    stage: Int,
    modifier: Modifier = Modifier,
    zoom: Float = 1.4f,
    extra: @Composable (shift: androidx.compose.ui.unit.Dp) -> Unit = {},
) {
    val p = pupPalette()
    val k = stage.coerceIn(1, 7)
    BoxWithConstraints(modifier.clipToBounds().background(p.stage(k))) {
        val w = maxWidth.value.coerceAtLeast(1f)
        val h = maxHeight.value.coerceAtLeast(1f)
        // 판 폭의 [zoom] 배를 보인다(방 그림은 판 밖으로 159dp 씩 더 있다) — 강아지 발이 가운데 아래쪽에 오게
        val roomLeft = (PupStageGeo.BOARD - PupStageGeo.ROOM) / 2
        val visW = (PupStageGeo.BOARD * zoom).coerceAtMost(PupStageGeo.ROOM)
        val scale = w / visW
        val visH = h / scale
        val g = PupStageGeo.of(k)
        val left = (g.footX - visW / 2).coerceIn(roomLeft, roomLeft + PupStageGeo.ROOM - visW)
        val top = (g.footY + 34f - visH).coerceIn(0f, (PupStageGeo.CARD_TOP - visH).coerceAtLeast(0f))
        Box(
            Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).requiredSize(PupStageGeo.BOARD.dp, PupStageGeo.CARD_TOP.dp)
                .graphicsLayer {
                    scaleX = scale; scaleY = scale
                    transformOrigin = TransformOrigin(0f, 0f)
                    translationX = -left.dp.toPx() * scale
                    translationY = -top.dp.toPx() * scale
                },
        ) {
            PupRoomLayer(k, p.dark, night = false, items = PupRoomItems(), extra = extra) { m -> PupDog(k, "idle_loop", m) }
        }
    }
}

/** P-22 앨범 상세(가운데 카드) */
@Composable
private fun AlbumDetail(s: PupAlbumEntry, onClose: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    Box(Modifier.fillMaxSize().background(p.scrim).clickable(remember { MutableInteractionSource() }, null, onClick = onClose), contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(horizontal = 18.dp).fillMaxWidth().pupCard(p, 24.dp).clickable(remember { MutableInteractionSource() }, null) {}
                .verticalScroll(rememberScrollState()).padding(16.dp).testTag("pup-album-detail"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().aspectRatio(1.55f).clip(RoundedCornerShape(16.dp))) {
                PupRoomThumb(7, Modifier.fillMaxSize())
                Box(
                    Modifier.align(Alignment.TopEnd).padding(8.dp).size(34.dp).clip(CircleShape).background(p.card.copy(alpha = .85f))
                        .clickable(onClick = onClose).testTag("pup-album-detail-close"),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Rounded.Close, stringResource(Res.string.pup_close), tint = p.sub, modifier = Modifier.size(18.dp)) }
            }
            Spacer(Modifier.height(14.dp))
            Text(s.name.orEmpty(), color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
            Text(stringResource(Res.string.pup_album_nth, s.season), color = p.sub, fontSize = 13.sp)
            Spacer(Modifier.height(10.dp))
            s.days?.let { Fact(stringResource(Res.string.pup_album_days), stringResource(Res.string.pup_unit_days, it)) }
            s.giftReward?.let { Fact(stringResource(Res.string.pup_album_gift), giftName(context, it)) }
            Fact(stringResource(Res.string.pup_album_plays), stringResource(Res.string.pup_unit_times, s.plays))
            Fact(stringResource(Res.string.pup_album_pets), stringResource(Res.string.pup_unit_days, s.petDays))
            pupItemName(context, s.favProp)?.let { Fact(stringResource(Res.string.pup_album_fav), it) }
            val photos = PupAlbumHooks.photos?.invoke(s.season).orEmpty()
            if (photos.isNotEmpty()) {
                Text(stringResource(Res.string.pup_album_photos), color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 6.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    (1..7).forEach { st ->
                        Box(Modifier.weight(1f).aspectRatio(1f).clip(RoundedCornerShape(8.dp)).background(p.fill)) {
                            photos[st]?.let { path -> PupImage(arrayOf(path), Modifier.fillMaxSize()) {} }
                        }
                    }
                }
            }
            Spacer(Modifier.height(14.dp))
            Row(Modifier.fillMaxWidth().testTag("pup-album-stages"), horizontalArrangement = Arrangement.SpaceBetween) {
                (1..7).forEach { st ->
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(Modifier.size(40.dp)) { PupDog(st, "idle_loop", Modifier.fillMaxSize()) }
                        Text(shortDate(context, s.reachedAt(st)), color = p.sub, fontSize = 11.sp, textAlign = TextAlign.Center, lineHeight = 13.sp)
                    }
                }
            }
            PupAlbumHooks.frame?.let { frame ->
                Spacer(Modifier.height(8.dp))
                PupTextButton(stringResource(Res.string.pup_album_frame), Modifier.testTag("pup-album-frame"), color = p.blue) { frame(s.season) }
            }
        }
    }
}

@Composable
private fun Fact(label: String, value: String) {
    val p = pupPalette()
    Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = p.sub, fontSize = 15.sp, modifier = Modifier.weight(1f))
        Text(value, color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFamily = if (value.firstOrNull()?.isDigit() == true) NumberFont else null)
    }
}

private fun shortDate(context: Context, iso: String?): String = pupDate(context, iso)?.replace(' ', '\n') ?: "-"

private fun giftName(context: Context, reward: String): String = when {
    reward.contains("BOX") -> com.stepup.android.ui.components.stringNow(Res.string.pup_gift_box_t)
    reward.contains("PACK") -> com.stepup.android.ui.components.stringNow(Res.string.pup_gift_pack_t)
    reward.contains("CROWN") -> com.stepup.android.ui.components.stringNow(Res.string.pup_gift_crown_t)
    reward.contains("FOOD") -> com.stepup.android.ui.components.stringNow(Res.string.pup_gift_deco_none_t)
    else -> com.stepup.android.ui.components.stringNow(Res.string.pup_gift_set_t)
}
