package com.stepup.android.ui.screens.pup

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.remote.PupCall
import com.stepup.android.core.ServiceLocator
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import com.stepup.android.domain.PupFriend
import com.stepup.android.domain.PupFriendList

/*
 * 같이 달린 사람 방 구경(1-b+, P-47 ~ P-50, 기획서 13장 · 0142): 함께 달린 사람의 스댕이 방을 본다. 소품을 누르면 소품 카드(P-49),
 * 「내 방에 놓아 보기」(P-50)는 내 방에 놓은 모습 — 친구 것을 가져오지 않고 내 소품 · 교환대 · 도전 과제로만(PupFriendProp).
 * 서버(pup_friend_view_rule)가 끄면 목록은 빈 채로 돌아간다. 방 그림 위 꾸미기 · 테마 층은 꾸미기 갈래가 [PupFriendHooks.layer] 로 넣는다.
 */

object PupFriendHooks {
    /** 친구 방의 꾸미기 · 소품 · 테마 층(판 좌표 이동값) — 없으면 빈 방에 스댕이만 */
    @Volatile var layer: (@Composable (friend: PupFriend, shift: Dp) -> Unit)? = null
}

@Composable
fun PupFriendsScreen(onBack: () -> Unit) {
    val p = pupPalette()
    val repo = PupMore.repository
    var list by remember { mutableStateOf<PupFriendList?>(null) }
    var failed by remember { mutableStateOf(false) }
    var reload by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(reload) {
        failed = false
        when (val r = repo.friends()) {
            is PupCall.Ok -> list = r.value
            PupCall.Missing -> list = PupFriendList(true, emptyList())
            else -> failed = true
        }
    }
    val friends = list?.friends.orEmpty()
    Box(Modifier.fillMaxSize().background(p.page).testTag("pup-friends-screen")) {
        Column(Modifier.fillMaxSize()) {
            PupHeader(stringResource(R.string.pup_friend_t), onBack)
            val l = list
            when {
                l == null && failed -> Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.pup_load_fail), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(16.dp))
                    PupWideButton(stringResource(R.string.pup_retry), blue = false, tag = "pup-friends-retry") { reload++ }
                }
                l == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { com.stepup.android.ui.components.StepUpSpinner(color = p.blue) }
                friends.isEmpty() -> Column(Modifier.fillMaxWidth().padding(20.dp).pupCard(p, 22.dp).padding(vertical = 36.dp, horizontal = 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(96.dp)) { PupDog(3, "idle_loop", Modifier.fillMaxSize()) }
                    Spacer(Modifier.height(12.dp))
                    Text(stringResource(R.string.pup_friend_empty), color = p.sub, fontSize = 15.sp, textAlign = TextAlign.Center,
                        modifier = Modifier.testTag("pup-friends-empty"))
                }
                else -> Column(
                    Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 8.dp).navigationBarsPadding(),
                ) {
                    Column(Modifier.fillMaxWidth().pupCard(p, 22.dp).padding(horizontal = 14.dp, vertical = 6.dp)) {
                        friends.forEachIndexed { i, f ->
                            if (i > 0) HorizontalDivider(color = p.fill)
                            FriendRow(f) { open = i }
                        }
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
        open?.let { i ->
            val f = friends.getOrNull(i)
            if (f != null) {
                BackHandler { open = null }
                PupFriendRoomScreen(f, onBack = { open = null }, onNext = if (friends.size > 1) ({ open = (i + 1) % friends.size }) else null)
            }
        }
    }
}

@Composable
private fun FriendRow(f: PupFriend, onOpen: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("pup-friend-${f.userId}"), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(width = 96.dp, height = 76.dp).clip(RoundedCornerShape(14.dp))) {
            PupRoomThumb(f.stage, Modifier.fillMaxSize(), extra = { shift -> PupFriendHooks.layer?.invoke(f, shift) })
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(friendTitle(context, f), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(8.dp))
                PupGreyPill(stringResource(if (f.visitedToday) R.string.pup_friend_revisit else R.string.pup_friend_go), "pup-friend-go-${f.userId}", onClick = onOpen)
            }
            Text(friendSub(context, f), color = p.sub, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            pupItemName(context, f.favProp)?.let { Text(context.getString(R.string.pup_fav_row, it), color = p.sub, fontSize = 13.sp, maxLines = 1) }
        }
    }
}

@Composable
private fun PupFriendRoomScreen(f0: PupFriend, onBack: () -> Unit, onNext: (() -> Unit)?) {
    val p = pupPalette()
    val context = LocalContext.current
    var f by remember(f0.userId) { mutableStateOf(f0) }
    var gone by remember(f0.userId) { mutableStateOf(false) }
    // P-49 누른 소품 · P-50 놓아 보기 · 도전 과제 시트
    var prop by remember(f0.userId) { mutableStateOf<String?>(null) }
    var trying by remember { mutableStateOf<String?>(null) }
    var quests by remember { mutableStateOf(false) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    LaunchedEffect(f0.userId) {
        when (val r = PupMore.repository.friendRoom(f0.userId)) {
            is PupCall.Ok -> r.value.room?.let { f = it.copy(userId = f0.userId, name = it.name ?: f0.name) } ?: run { gone = r.value.reason == "not_friend" }
            else -> Unit
        }
    }
    Box(Modifier.fillMaxSize().background(p.stage(f.stage)).testTag("pup-friend-room")) {
        PupRoomLayer(f.stage, p.dark, night = false, items = PupRoomItems(), extra = { shift ->
            // 꾸미기 갈래의 친구 방 층 — 소품을 누르면 소품 카드(P-49)
            if (PupFriendHooks.layer != null) {
                val l = PupDecoHooks.friendLook(f)
                PupDecoBackdrop(l, f.stage, p.dark, f.pupName, shift)
                PupDecoFront(l, f.stage, shift, onProp = { code -> prop = code })
            }
        }) { m ->
            PupDog(f.stage, "idle_loop", m, loop = true)
        }
        PupHeader(friendTitle(context, f), onBack)
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 20.dp)
                .pupCard(p, 22.dp).padding(16.dp),
        ) {
            val picked = prop
            if (!gone && picked != null) {
                BackHandler { prop = null }
                PupFriendPropCard(picked, fav = picked == f.favProp, onTry = { trying = picked })
            } else if (gone) {
                Text(stringResource(R.string.pup_friend_gone), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(vertical = 8.dp).testTag("pup-friend-gone"))
            } else Row(verticalAlignment = Alignment.CenterVertically) {
                f.favProp?.let { PupThingTile(it, 56.dp); Spacer(Modifier.width(14.dp)) }
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.pup_friend_room_t, f.pupName.orEmpty()), color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                    pupItemName(context, f.favProp)?.let { Text(context.getString(R.string.pup_fav_row, it), color = p.sub, fontSize = 13.sp) }
                }
            }
            if (onNext != null && prop == null) {
                Spacer(Modifier.height(6.dp))
                PupTextButton(stringResource(R.string.pup_friend_next), Modifier.testTag("pup-friend-next"), color = p.text, onClick = onNext)
            }
        }
        trying?.let { code -> PupTryRoom(code, onClose = { trying = null }, onQuests = { quests = true }) }
        if (quests) {
            val more = PupMore.repository
            val q by more.quests.collectAsStateWithLifecycle()
            var busy by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) { runCatching { more.refreshQuests() } }
            BackHandler { quests = false }
            PupQuestSheet(q, busy, onClose = { quests = false }, onClaim = { quest ->
                busy = true
                scope.launch { runCatching { more.questClaim(quest.code) }; runCatching { ServiceLocator.pupDeco.refreshList() }; busy = false }
            })
        }
    }
}

private fun friendTitle(context: Context, f: PupFriend): String {
    val pup = f.pupName.orEmpty()
    val name = f.name?.takeIf { it.isNotBlank() } ?: return pup
    return context.getString(R.string.pup_friend_room, name, pup)
}

private fun friendSub(context: Context, f: PupFriend): String {
    val theme = pupNamed(context, "pup_theme_name_", f.roomTheme) ?: context.getString(R.string.pup_friend_theme_base)
    val adj = f.persona?.let { pupNamed(context, "pup_persona_adj_", it) } ?: context.getString(R.string.pup_persona_adj_none)
    return context.getString(R.string.pup_friend_row_sub, theme, adj)
}
