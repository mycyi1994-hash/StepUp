package com.stepup.android.ui.screens.pup

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupDecoItem
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupLook
import com.stepup.android.domain.PupPlaced
import com.stepup.android.domain.PupSource
import com.stepup.android.ui.theme.NumberFont
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.launch

/*
 * 친구 방 소품(1-b+, P-49 · P-50, 기획서 13장 · 30.12): 친구 방 소품을 누르면 소품 카드(이름 · 하는 일 · 내가 가졌는지 · 얻는 곳),
 * 「내 방에 놓아 보기」는 내 방에 그 소품을 놓은 모습을 보이고 — 가졌으면 놓기(자리가 찼으면 바꾸기), 교환대 품목이면 공으로 바꾸기,
 * 도전 과제 · 이벤트 소품이면 도전 과제 보기. 돈으로 사는 버튼은 없다. 숫자(값 · 진척)는 내 pup_deco_list 그대로.
 */

/** P-50 놓아 보기 결정(화면이 무엇을 보일지만) */
internal sealed interface PupTry {
    /** 가졌고 빈 자리가 있다 */
    data class Place(val spot: String) : PupTry

    /** 가졌는데 맞는 자리가 다 찼다 — [occupant] 를 보관함으로 보내고 바꾼다 */
    data class Swap(val spot: String, val occupant: String) : PupTry

    /** 교환대 품목 — [short] 공이 모자란 수(0 이면 바꿀 수 있다) */
    data class Exchange(val price: Int, val short: Int, val spot: String?) : PupTry

    /** 도전 과제 · 이벤트로 받는 소품 */
    data class Quest(val progress: Int?, val goal: Int?) : PupTry

    /** 가졌지만 이 단계 방에 놓을 자리가 없다 · 이미 놓여 있다 · 얻는 곳을 모른다 */
    data object Owned : PupTry
    data object Unknown : PupTry

    companion object {
        fun of(item: PupDecoItem?, look: PupLook, stage: Int, ball: Int): PupTry {
            if (item == null) return Unknown
            val spots = PupDecoCatalog.spotsFor(stage, item.code, item.placeKind)
            val empty = spots.firstOrNull { look.roomSlots[it] == null }
            return when {
                item.owned && (item.placed || look.spotOf(item.code) != null) -> Owned
                item.owned && empty != null -> Place(empty)
                item.owned && spots.isNotEmpty() -> {
                    val spot = spots.first()
                    look.roomSlots[spot]?.code?.let { Swap(spot, it) } ?: Place(spot)
                }
                item.owned -> Owned
                item.price != null -> Exchange(item.price, (item.price - ball).coerceAtLeast(0), empty)
                item.source4 == PupSource.QUEST || item.source4 == PupSource.EVENT || item.fromCode?.startsWith("Q_") == true ||
                    item.code == "TOY_BASKET" -> Quest(item.progress, item.fromN)
                else -> Unknown
            }
        }
    }
}

/** 이 소품을 받는 테마(테마 대표 소품이면) */
internal fun pupThemeOfProp(code: String): String? = PupDecoCatalog.THEME_PROP.entries.firstOrNull { it.value == code }?.key

/** 얻는 곳 한 줄(P-49 · P-50) — 모르면 null */
internal fun pupGetLine(context: Context, item: PupDecoItem): String? {
    if (item.owned) return null
    pupThemeOfProp(item.code)?.let { th -> pupNamed(context, "pup_theme_name_", th)?.let { return context.getString(R.string.pup_get_with_theme, it) } }
    if (item.code == "TOY_BASKET") return context.getString(R.string.pup_get_TOY_BASKET)
    item.price?.let { return context.getString(R.string.pup_theme_get_exchange, it) }
    if (item.fromCode == "SHOP") return context.getString(R.string.pup_deco_from_shop)
    return when (item.source4) {
        PupSource.QUEST -> context.getString(R.string.pup_deco_from_quest)
        PupSource.GIFT -> context.getString(R.string.pup_deco_from_gift)
        PupSource.EVENT -> context.getString(R.string.pup_deco_from_event)
        PupSource.RUN -> context.getString(R.string.pup_deco_from_run)
        PupSource.PICK -> context.getString(R.string.pup_theme_get_pick)
        null -> null
    }
}

private fun myDecoItems() = runCatching { ServiceLocator.pupDeco }.getOrNull()

/** P-49 친구 소품 카드(친구 방 아래 카드 자리) */
@Composable
internal fun PupFriendPropCard(code: String, fav: Boolean, onTry: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val deco = myDecoItems()
    val items by (deco?.items ?: kotlinx.coroutines.flow.MutableStateFlow(null)).collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { runCatching { deco?.refreshList() } }
    val item = items?.firstOrNull { it.code == code }
    val myName = ServiceLocator.pup.economy.collectAsStateWithLifecycle().value?.name
    val theme = pupThemeOfProp(code)
    Column(Modifier.fillMaxWidth().testTag("pup-friend-prop-$code")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            PupThingTile(code, 56.dp)
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(pupItemName(context, code).orEmpty(), color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                pupDoes(code)?.let { Text(stringResource(it), color = p.sub, fontSize = 13.sp) }
                if (fav) Text(stringResource(R.string.pup_friend_fav_card), color = p.text, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.testTag("pup-friend-prop-fav"))
                when {
                    item?.owned == true -> {
                        val line = if (!myName.isNullOrBlank()) pupJosa(context, context.getString(R.string.pup_friend_own, myName), myName)
                        else context.getString(R.string.pup_shop_owned)
                        Text(line, color = p.sub, fontSize = 13.sp, modifier = Modifier.testTag("pup-friend-prop-own"))
                    }
                    item != null -> pupGetLine(context, item)?.let { Text(it, color = p.sub, fontSize = 13.sp, modifier = Modifier.testTag("pup-friend-prop-get")) }
                }
            }
        }
        // 내 소품 목록에 없는 것(2차 · 서버 꺼짐)은 버튼 없이 보기만
        if (item != null) {
            Spacer(Modifier.height(14.dp))
            PupWideButton(
                stringResource(if (theme != null && !item.owned) R.string.pup_friend_theme_view else R.string.pup_friend_try),
                tag = "pup-friend-try", onClick = onTry,
            )
        }
    }
}

/** P-50 내 방에 놓아 보기 — 내 방에 이 소품을 놓은 모습 + 아래 시트 */
@Composable
internal fun PupTryRoom(code: String, onClose: () -> Unit, onQuests: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val deco = myDecoItems()
    val e: PupEconomy? by ServiceLocator.pup.economy.collectAsStateWithLifecycle()
    val items by (deco?.items ?: kotlinx.coroutines.flow.MutableStateFlow(null)).collectAsStateWithLifecycle()
    var busy by remember { mutableStateOf(false) }
    var toast by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(toast) { if (toast != null) { kotlinx.coroutines.delay(2_000); toast = null } }
    BackHandler(onBack = onClose)
    val me = e
    val look = me?.look
    if (me == null || look == null || deco == null) {
        Box(Modifier.fillMaxSize().background(p.page), contentAlignment = Alignment.Center) { com.stepup.android.ui.components.StepUpSpinner(color = p.blue) }
        return
    }
    val stage = me.stage.coerceIn(1, 7)
    val item = items?.firstOrNull { it.code == code }
    val decision = PupTry.of(item, look, stage, me.ball)
    val spot = when (decision) {
        is PupTry.Place -> decision.spot
        is PupTry.Swap -> decision.spot
        is PupTry.Exchange -> decision.spot
        else -> null
    } ?: PupDecoCatalog.spotsFor(stage, code, item?.placeKind).firstOrNull { look.roomSlots[it] == null }
    val preview = if (spot != null && look.spotOf(code) == null) look.copy(roomSlots = look.roomSlots + (spot to PupPlaced(code, 1))) else look
    val name = pupItemName(context, code).orEmpty()
    fun placed() { toast = pupJosa(context, context.getString(R.string.pup_theme_prop_placed, name), name) }
    fun place(at: String) {
        if (busy) return
        busy = true
        scope.launch {
            val r = deco.place(at, code, 1)
            busy = false
            if ((r as? PupCall.Ok)?.value?.ok == true) { placed(); deco.refreshList() } else toast = context.getString(R.string.pup_action_fail)
        }
    }
    fun exchange(at: String?) {
        if (busy) return
        busy = true
        scope.launch {
            val r = deco.exchange(code)
            val v = (r as? PupCall.Ok)?.value
            if (v?.ok == true) {
                // 교환대가 저절로 놓지 못했으면 보던 자리에
                if (v.got?.spot == null && at != null) deco.place(at, code, 1)
                toast = context.getString(R.string.pup_shop_got, name)
                deco.refreshList()
            } else toast = context.getString(R.string.pup_action_fail)
            busy = false
        }
    }
    Box(Modifier.fillMaxSize().background(p.stage(stage)).clickable(remember { MutableInteractionSource() }, null) {}.testTag("pup-try-room")) {
        PupRoomLayer(stage, StepUpColors.dark, night = false, items = PupRoomItems(bowl = me.bowl), extra = { shift ->
            PupDecoBackdrop(preview, stage, StepUpColors.dark, me.name, shift)
            PupDecoFront(preview, stage, shift, onProp = null)
        }) { m -> PupDog(stage, "idle_loop", m, loop = true) }
        PupHeader(null, onClose)
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(bottom = 260.dp), contentAlignment = Alignment.Center) { PupToast(toast) }
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().pupCard(p, 24.dp).navigationBarsPadding().padding(20.dp).testTag("pup-try-sheet"),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.pup_friend_try), color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
                PupTextButton("✕", Modifier.testTag("pup-try-close"), color = p.sub, onClick = onClose)
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                PupThingTile(code, 52.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(name, color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    pupDoes(code)?.let { Text(stringResource(it), color = p.sub, fontSize = 13.sp) }
                }
            }
            Spacer(Modifier.height(14.dp))
            when (decision) {
                is PupTry.Place, PupTry.Owned -> {
                    TryLine(stringResource(R.string.pup_shop_owned), null, "pup-try-owned")
                    PupWideButton(stringResource(R.string.pup_friend_try_place), enabled = decision is PupTry.Place, busy = busy, tag = "pup-try-place") {
                        (decision as? PupTry.Place)?.let { place(it.spot) }
                    }
                }
                is PupTry.Swap -> {
                    val other = pupItemName(context, decision.occupant).orEmpty()
                    Text(pupJosa(context, context.getString(R.string.pup_friend_try_full, other), other), color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.testTag("pup-try-full"))
                    Text(pupJosa(context, context.getString(R.string.pup_friend_try_full_s, other), other), color = p.sub, fontSize = 13.sp)
                    Spacer(Modifier.height(12.dp))
                    PupWideButton(pupJosa(context, context.getString(R.string.pup_friend_try_swap, other), other), busy = busy, tag = "pup-try-swap") { place(decision.spot) }
                }
                is PupTry.Exchange -> {
                    TryLine(if (decision.short > 0) stringResource(R.string.pup_friend_try_short, decision.short) else null,
                        stringResource(R.string.pup_shop_price, decision.price), "pup-try-short")
                    PupWideButton(stringResource(R.string.pup_friend_try_exchange), enabled = decision.short == 0, busy = busy, tag = "pup-try-exchange") {
                        exchange(spot)
                    }
                }
                is PupTry.Quest -> {
                    val progress = if (decision.progress != null && decision.goal != null && decision.goal > 0)
                        stringResource(R.string.pup_deco_progress, decision.progress.coerceAtMost(decision.goal), decision.goal) else null
                    TryLine(item?.let { pupGetLine(context, it) }, progress, "pup-try-quest-line")
                    PupWideButton(stringResource(R.string.pup_friend_try_quest), tag = "pup-try-quest", onClick = onQuests)
                }
                PupTry.Unknown -> item?.let { pupGetLine(context, it) }?.let { TryLine(it, null, "pup-try-get") }
            }
        }
    }
}

@Composable
private fun TryLine(left: String?, right: String?, tag: String) {
    val p = pupPalette()
    if (left == null && right == null) return
    Row(Modifier.fillMaxWidth().padding(bottom = 12.dp).testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Text(left.orEmpty(), color = p.sub, fontSize = 14.sp, modifier = Modifier.weight(1f))
        if (right != null) Text(right, color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFamily = NumberFont)
    }
}
