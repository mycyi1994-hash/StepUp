package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.repo.PupDecoRepository
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupDecoCatalog.Group
import com.stepup.android.domain.PupDecoItem
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupLook
import com.stepup.android.domain.PupPlaced
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupSource
import com.stepup.android.domain.PupWorn
import com.stepup.android.ui.screens.pup.anim.LocalPupColor
import com.stepup.android.ui.screens.pup.anim.LocalPupDress
import com.stepup.android.ui.theme.NumberFont
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.launch

/*
 * P-24 꾸미기 시트(기획서 14.16 · 21.4) + P-40 테마 칸. 위는 고른 것을 입힌 방 미리보기, 아래는 흰 시트(스댕이 · 방 · 테마 · 바꾸기).
 * 버튼은 늘 하나(고른 것의 동사 — 고른 것이 없으면 꺼짐), 왜 못 하는지는 버튼 위 한 줄. 가졌는지 · 값 · 진척은 서버 값.
 */

enum class DecoTab { DOG, ROOM, THEME, SHOP }

private sealed interface DecoPick {
    data class Item(val item: PupDecoItem) : DecoPick
    data class RoomColor(val code: String) : DecoPick
    data class Theme(val code: String) : DecoPick
}

private sealed interface DecoDialog {
    data object Photo : DecoDialog
    data object Calendar : DecoDialog
    data class Memento(val code: String) : DecoDialog
}

@Composable
fun PupDecoSheet(e: PupEconomy, look: PupLook, repo: PupDecoRepository, onClose: () -> Unit, onPersona: () -> Unit, startTab: DecoTab = DecoTab.DOG) {
    val p = pupPalette()
    val dark = StepUpColors.dark
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val scope = rememberCoroutineScope()
    val items by repo.items.collectAsStateWithLifecycle()
    val stage = e.stage.coerceIn(1, 7)
    var tab by remember { mutableStateOf(startTab) }
    var pick by remember { mutableStateOf<DecoPick?>(null) }
    var chip by remember { mutableStateOf(1) }
    var spot by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var toast by remember { mutableStateOf<String?>(null) }
    var dialog by remember { mutableStateOf<DecoDialog?>(null) }
    LaunchedEffect(toast) { if (toast != null) { kotlinx.coroutines.delay(2_000); toast = null } }
    LaunchedEffect(Unit) { fx.duck(true) }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { fx.duck(false) } }
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    val list = items.orEmpty().filter { it.phase != "2" }

    fun send(call: suspend () -> PupCall<PupReply>, ok: (PupReply) -> Unit) {
        if (busy) return
        busy = true
        scope.launch {
            val r = call()
            busy = false
            when {
                r is PupCall.Ok && r.value.ok -> ok(r.value)
                r is PupCall.Ok && r.value.reason == "short" -> {
                    val price = (pick as? DecoPick.Item)?.item?.price ?: 0
                    toast = context.getString(R.string.pup_shop_short, (price - (r.value.view?.ball ?: e.ball)).coerceAtLeast(1)); fx.haptic("error")
                }
                r is PupCall.Ok && r.value.reason == "lv1" -> { toast = context.getString(R.string.pup_deco_lv1); fx.haptic("error") }
                else -> { toast = context.getString(if (tab == DecoTab.THEME) R.string.pup_theme_fail else R.string.pup_save_fail); fx.haptic("error") }
            }
        }
    }

    // ── 고른 것으로 무엇을 할지 ──
    val sel = pick
    val target: String? = (sel as? DecoPick.Item)?.item?.takeIf { it.prop }?.let { it ->
        val spots = PupDecoCatalog.spotsFor(stage, it.code, it.placeKind)
        spot?.takeIf { s -> s in spots } ?: spots.firstOrNull { s -> look.roomSlots[s] == null } ?: spots.firstOrNull()
    }
    val action = decoAction(e, look, sel, chip, target, stage)

    // 미리보기 — 고른 것을 입히고 놓은 모습
    val preview = previewLook(look, sel, chip, target)
    Box(Modifier.fillMaxSize().background(p.scrim.copy(alpha = .0f)).testTag("pup-deco")) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxWidth().weight(1f).background(p.stage(stage))) {
                PupRoomPreview(Modifier.fillMaxSize(), stage = stage) {
                    PupRoomLayer(
                        stage = stage, dark = dark, night = false, items = PupRoomItems(bowl = e.bowl),
                        backdrop = { shift -> PupDecoBackdrop(preview, stage, dark, e.name, shift) },
                        front = { shift ->
                            PupDecoFront(preview, stage, shift, onProp = null, selectedSpot = if (tab == DecoTab.ROOM) (target ?: spot) else null,
                                onSpot = if (tab == DecoTab.ROOM) { id -> spot = if (spot == id) null else id } else null)
                        },
                    ) { m -> CompositionLocalProvider(LocalPupDress provides preview.dress, LocalPupColor provides preview.color) { PupDog(stage, "idle_loop", m, loop = true) } }
                }
            }
            Column(
                Modifier.fillMaxWidth().height(560.dp).clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp)).background(p.sheet)
                    .clickable(remember { MutableInteractionSource() }, null) {}.navigationBarsPadding().padding(horizontal = 20.dp),
            ) {
                Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp).size(36.dp, 4.dp).clip(CircleShape).background(p.faint.copy(alpha = .5f)))
                Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.pup_deco_t), color = p.text, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
                    if (tab == DecoTab.SHOP) BallWallet(e.ball)
                    else Text(
                        stringResource(R.string.pup_photo_btn), color = p.sub, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.clip(RoundedCornerShape(12.dp)).clickable {
                            if (stage in look.photoStages) dialog = DecoDialog.Photo
                            else send({ repo.photo() }) { toast = context.getString(R.string.pup_photo_saved); fx.cue(PupCue.CLAIM) }
                        }.padding(horizontal = 8.dp, vertical = 6.dp).testTag("pup-deco-photo"),
                    )
                    Spacer(Modifier.width(10.dp))
                    Box(Modifier.size(36.dp).clip(CircleShape).background(p.fill).clickable(onClick = onClose).testTag("pup-deco-close"), contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.Close, null, tint = p.sub, modifier = Modifier.size(20.dp))
                    }
                }
                Segment(tab) { tab = it; pick = null; spot = null }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 14.dp)) {
                    when (tab) {
                        DecoTab.DOG -> DogTab(e, look, list, sel, chip, onColor = { c ->
                            if (stage < 2) toast = context.getString(R.string.pup_color_lv1)
                            else send({ repo.color(c) }) { fx.cue(PupCue.DRESS); fx.haptic("place") }
                        }, onPick = { it2, c -> pick = it2; chip = c })
                        DecoTab.ROOM -> RoomTab(e, look, list, sel, chip, spot, onPick = { pk, c -> pick = pk; chip = c },
                            onCalendar = { dialog = DecoDialog.Calendar }, onMemento = { dialog = DecoDialog.Memento(it) })
                        DecoTab.THEME -> ThemeTab(look, list, sel) { pick = it }
                        DecoTab.SHOP -> ShopTab(list, sel, e.ball) { pick = DecoPick.Item(it); chip = 1 }
                    }
                    if (tab == DecoTab.DOG) PersonaRow(look, stage, onPersona)
                    Spacer(Modifier.height(12.dp))
                }
                action.line?.let { Text(it, color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag("pup-deco-line")) }
                PupWideButton(
                    action.label ?: stringResource(when (tab) { DecoTab.THEME -> R.string.pup_theme_apply; DecoTab.DOG -> R.string.pup_deco_put_head; else -> R.string.pup_deco_put_room }),
                    enabled = action.run != null, busy = busy, tag = "pup-deco-go",
                    modifier = Modifier.padding(bottom = 16.dp),
                ) {
                    val run = action.run ?: return@PupWideButton
                    send({ run(repo) }) { r ->
                        action.done?.let { toast = it(context, r) }
                        fx.cue(if (sel is DecoPick.Item && sel.item.wear) PupCue.DRESS else PupCue.PLACE); fx.haptic("place")
                    }
                }
            }
        }
        Box(Modifier.align(Alignment.Center), contentAlignment = Alignment.Center) { PupToast(toast) }
        when (val d = dialog) {
            DecoDialog.Photo -> PupCardPopup(
                icons = emptyList(), title = stringResource(R.string.pup_photo_replace_t), line = null,
                primary = stringResource(R.string.pup_photo_replace_ok),
                onPrimary = { dialog = null; send({ repo.photo() }) { toast = context.getString(R.string.pup_photo_saved); fx.cue(PupCue.CLAIM) } },
                secondary = stringResource(R.string.pup_photo_replace_no), onSecondary = { dialog = null }, tag = "pup-photo-replace",
            )
            DecoDialog.Calendar -> PupCalendarSheet(look) { dialog = null }
            is DecoDialog.Memento -> PupMementoCard(d.code, look) { dialog = null }
            null -> Unit
        }
    }
}

/** 버튼 하나(글 · 할 일 · 성공 토스트) + 버튼 위 한 줄 */
private class DecoAction(
    val label: String?,
    val line: String?,
    val run: (suspend (PupDecoRepository) -> PupCall<PupReply>)?,
    val done: ((android.content.Context, PupReply) -> String?)? = null,
)

@Composable
private fun decoAction(e: PupEconomy, look: PupLook, sel: DecoPick?, chip: Int, target: String?, stage: Int): DecoAction {
    val context = LocalContext.current
    fun s(id: Int, vararg a: Any) = context.getString(id, *a)
    return when (sel) {
        null -> DecoAction(null, null, null)
        is DecoPick.RoomColor -> when {
            sel.code == look.roomColor -> DecoAction(s(R.string.pup_roomcolor_put), s(R.string.pup_roomcolor_on), null)
            else -> DecoAction(s(R.string.pup_roomcolor_put), null, { it.roomColor(sel.code) })
        }
        is DecoPick.Theme -> {
            val it0 = sel.code
            DecoAction(s(R.string.pup_theme_apply), if (it0 == look.roomTheme) s(R.string.pup_theme_using) else null,
                if (it0 == look.roomTheme) null else { r -> r.theme(it0) })
        }
        is DecoPick.Item -> {
            val item = sel.item
            when {
                // 교환대 칸에서 고른 것(값이 있고 아직 없음)
                !item.owned && item.price != null -> {
                    val short = item.price - e.ball
                    if (short > 0) DecoAction(s(R.string.pup_shop_btn), s(R.string.pup_shop_short, short), null)
                    else DecoAction(s(R.string.pup_shop_btn), null, { it.exchange(item.code) }) { c, r ->
                        val name = (r.got?.code ?: item.code).let { code -> pupItemName(code)?.let(c::getString) ?: code }
                        if (item.roomColor) c.getString(R.string.pup_roomcolor_got, name) else c.getString(R.string.pup_shop_got, name)
                    }
                }
                item.wear -> {
                    val slot = item.slot.lowercase()
                    val verb = s(when (item.slot) { "HEAD" -> R.string.pup_deco_put_head; "FACE" -> R.string.pup_deco_put_face; else -> R.string.pup_deco_put_neck })
                    val worn = look.wear[slot]
                    when {
                        stage < 2 -> DecoAction(verb, s(R.string.pup_deco_lv1), null)
                        !item.owned -> DecoAction(verb, null, null)
                        worn?.code == item.code && worn.color == chip -> DecoAction(s(R.string.pup_deco_off), null, { it.wear(item.slot, null, 1) })
                        else -> DecoAction(verb, null, { it.wear(item.slot, item.code, chip) })
                    }
                }
                item.prop -> {
                    val placedAt = look.spotOf(item.code)
                    val verb = s(when {
                        target == "bowl_mat" -> R.string.pup_deco_put_room
                        target?.startsWith("wall") == true -> R.string.pup_deco_put_wall
                        target?.startsWith("shelf") == true -> R.string.pup_deco_put_shelf
                        else -> R.string.pup_deco_put_room
                    })
                    when {
                        placedAt != null && (target == null || target == placedAt) -> DecoAction(s(R.string.pup_deco_down), null, { it.place(placedAt, null, 1) })
                        !item.owned -> DecoAction(verb, null, null)
                        target == null -> DecoAction(verb, s(R.string.pup_slot_none), null)
                        item.code == "GRAD_FRAME" -> DecoAction(verb, null, { it.placeFrame(target, e.seasonsDone.coerceAtLeast(1)) })
                        else -> DecoAction(verb, null, { it.place(target, item.code, chip) })
                    }
                }
                else -> DecoAction(null, null, null)
            }
        }
    }
}

private fun previewLook(look: PupLook, sel: DecoPick?, chip: Int, target: String?): PupLook = when (sel) {
    is DecoPick.RoomColor -> look.copy(roomColor = sel.code)
    is DecoPick.Theme -> look.copy(roomTheme = sel.code)
    is DecoPick.Item -> when {
        sel.item.wear -> look.copy(wear = look.wear + (sel.item.slot.lowercase() to PupWorn(sel.item.code, chip)))
        sel.item.prop && target != null && look.spotOf(sel.item.code) == null ->
            look.copy(roomSlots = look.roomSlots + (target to PupPlaced(sel.item.code, chip)))
        else -> look
    }
    null -> look
}

// ── 칸들 ──

@Composable
private fun Segment(tab: DecoTab, onTab: (DecoTab) -> Unit) {
    val p = pupPalette()
    Row(Modifier.clip(RoundedCornerShape(24.dp)).background(p.fill).padding(4.dp)) {
        DecoTab.entries.forEach { t ->
            val on = t == tab
            Box(
                Modifier.height(40.dp).clip(RoundedCornerShape(20.dp)).background(if (on) p.card else Color.Transparent)
                    .clickable { onTab(t) }.padding(horizontal = 18.dp).testTag("pup-deco-tab-${t.name.lowercase()}"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    stringResource(when (t) { DecoTab.DOG -> R.string.pup_deco_dog; DecoTab.ROOM -> R.string.pup_deco_room; DecoTab.THEME -> R.string.pup_deco_theme; DecoTab.SHOP -> R.string.pup_deco_shop }),
                    color = if (on) p.text else p.sub, fontSize = 16.sp, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.SemiBold,
                )
            }
        }
    }
}

@Composable
private fun Header(id: Int) {
    val p = pupPalette()
    Text(stringResource(id), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(top = 10.dp, bottom = 10.dp))
}

@Composable
private fun DogTab(e: PupEconomy, look: PupLook, list: List<PupDecoItem>, sel: DecoPick?, chip: Int, onColor: (String) -> Unit, onPick: (DecoPick, Int) -> Unit) {
    val p = pupPalette()
    val stage = e.stage.coerceIn(1, 7)
    Header(R.string.pup_color_t)
    Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        PupDecoCatalog.MY_COLORS.forEach { (code, hex) ->
            val on = look.color == code
            val name = stringResource(pupColorName(code))
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { onColor(code) }.semantics { contentDescription = name }.testTag("pup-color-$code")) {
                Box(
                    Modifier.size(40.dp).clip(CircleShape).border(if (on) 2.5.dp else 0.dp, if (on) p.text else Color.Transparent, CircleShape)
                        .padding(if (on) 4.dp else 0.dp).clip(CircleShape).background(Color(hex).copy(alpha = if (stage < 2) .4f else 1f)),
                )
                Text(name, color = if (on) p.text else p.sub, fontSize = 12.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, modifier = Modifier.padding(top = 4.dp))
            }
        }
    }
    Text(stringResource(if (stage < 2) R.string.pup_color_lv1 else R.string.pup_color_s), color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(bottom = 6.dp))
    val groups = listOf(Group.HEAD to R.string.pup_deco_head, Group.FACE to R.string.pup_deco_face, Group.NECK to R.string.pup_deco_neck)
    val any = groups.any { (g, _) -> list.any { PupDecoCatalog.groupOf(it) == g } }
    if (!any) Text(stringResource(R.string.pup_deco_empty), color = p.sub, fontSize = 14.sp, modifier = Modifier.padding(vertical = 20.dp))
    groups.forEach { (g, title) ->
        val rows = list.filter { PupDecoCatalog.groupOf(it) == g }
        if (rows.isEmpty()) return@forEach
        Header(title)
        ItemGrid(rows, sel, chip, onPick, status = { item ->
            val worn = look.wear[item.slot.lowercase()]?.takeIf { it.code == item.code }
            if (worn != null) stringResource(R.string.pup_deco_on) else null
        })
    }
}

@Composable
private fun RoomTab(
    e: PupEconomy, look: PupLook, list: List<PupDecoItem>, sel: DecoPick?, chip: Int, spot: String?,
    onPick: (DecoPick, Int) -> Unit, onCalendar: () -> Unit, onMemento: (String) -> Unit,
) {
    val p = pupPalette()
    val stage = e.stage.coerceIn(1, 7)
    Header(R.string.pup_roomcolor_t)
    Text(stringResource(R.string.pup_roomcolor_s), color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(bottom = 8.dp))
    PupDecoCatalog.ROOM_COLORS.entries.chunked(3).forEach { row ->
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(bottom = 14.dp)) {
            row.forEach { (code, pair) ->
                val owned = code == "TH_BASE" || list.any { it.code == code && it.owned }
                val on = (sel as? DecoPick.RoomColor)?.code == code
                val name = pupItemName(code)?.let { stringResource(it) } ?: code
                val price = list.firstOrNull { it.code == code }?.price
                Column(Modifier.weight(1f).clickable { onPick(DecoPick.RoomColor(code), 1) }.semantics { contentDescription = name }.testTag("pup-roomcolor-$code")) {
                    Box(
                        Modifier.fillMaxWidth().aspectRatio(1.6f).clip(RoundedCornerShape(16.dp)).background(p.fill)
                            .border(if (on) 2.5.dp else 0.dp, if (on) p.blue else Color.Transparent, RoundedCornerShape(16.dp)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(Modifier.fillMaxHeight().aspectRatio(1f).padding(10.dp).clip(RoundedCornerShape(10.dp))) {
                            Box(Modifier.fillMaxWidth().weight(1f).background(Color(pair?.first ?: 0xFFF3ECE4)))
                            Box(Modifier.fillMaxWidth().weight(1f).background(Color(pair?.second ?: 0xFFE9D9C6)))
                        }
                    }
                    Text(name, color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp))
                    when {
                        code == look.roomColor -> Text(stringResource(R.string.pup_roomcolor_on), color = p.sub, fontSize = 13.sp)
                        !owned && price != null -> PriceLine(price, dim = false)
                    }
                }
            }
            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
    val accept = spot?.let { s -> { it: PupDecoItem -> PupDecoCatalog.accepts(stage, s, it.code, it.placeKind) } } ?: { _: PupDecoItem -> true }
    val groups = listOf(Group.FLOOR to R.string.pup_deco_floor, Group.SHELF to R.string.pup_deco_shelf, Group.WALL to R.string.pup_deco_wall, Group.MEMENTO to R.string.pup_deco_memento)
    val rows0 = list.filter { it.prop && accept(it) }
    if (rows0.isEmpty()) Text(stringResource(if (spot != null) R.string.pup_slot_none else R.string.pup_deco_empty), color = p.sub, fontSize = 14.sp, modifier = Modifier.padding(vertical = 20.dp))
    groups.forEach { (g, title) ->
        val rows = rows0.filter { PupDecoCatalog.groupOf(it) == g }
        if (rows.isEmpty()) return@forEach
        Header(title)
        ItemGrid(rows, sel, chip, onPick = { pk, c ->
            onPick(pk, c)
            val code = (pk as? DecoPick.Item)?.item?.code
            if (code == "CAL" && (sel as? DecoPick.Item)?.item?.code == "CAL") onCalendar()
            if (code != null && code.startsWith("MEM_") && (sel as? DecoPick.Item)?.item?.code == code) onMemento(code)
        }, status = { item -> if (look.spotOf(item.code) != null) stringResource(R.string.pup_deco_placed) else null })
    }
}

@Composable
private fun ThemeTab(look: PupLook, list: List<PupDecoItem>, sel: DecoPick?, onPick: (DecoPick) -> Unit) {
    val p = pupPalette()
    val dark = StepUpColors.dark
    val themes = PupDecoCatalog.THEMES.filter { code -> code == "RT_BASE" || list.any { it.code == code } }
    if (look.themePickReady) Text(stringResource(R.string.pup_theme_pick_hint), color = p.blue, fontSize = 14.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(bottom = 8.dp))
    themes.chunked(2).forEach { pair ->
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(bottom = 14.dp)) {
            pair.forEach { code ->
                val item = list.firstOrNull { it.code == code }
                val owned = code == "RT_BASE" || item?.owned == true
                val on = (sel as? DecoPick.Theme)?.code == code
                Column(Modifier.weight(1f).clickable { onPick(DecoPick.Theme(code)) }.testTag("pup-theme-$code")) {
                    Box(
                        Modifier.fillMaxWidth().aspectRatio(720f / 400f).clip(RoundedCornerShape(16.dp))
                            .border(if (on) 2.5.dp else 1.dp, if (on) p.text else p.cardRim, RoundedCornerShape(16.dp)),
                    ) {
                        val rels = if (code == "RT_BASE") arrayOf("assets/pup/p14/themeset/RT_BASE/room3${if (dark) "_d" else ""}.webp", *pupRoomPaths(3, dark))
                        else pupThemeRoomBand(code, 3, dark, withProp = true)
                        PupImage(rels, Modifier.fillMaxSize(), ContentScale.Crop) { Box(Modifier.fillMaxSize().background(p.fill)) }
                        val badge = when {
                            code == look.roomTheme -> stringResource(R.string.pup_theme_now)
                            owned -> null
                            item?.price != null -> stringResource(R.string.pup_shop_price, item.price)
                            item?.fromCode?.startsWith("EV_") == true -> stringResource(R.string.pup_deco_from_event)
                            else -> null
                        }
                        if (badge != null) Text(badge, color = p.text, fontSize = 13.sp, fontWeight = FontWeight.ExtraBold,
                            modifier = Modifier.padding(8.dp).clip(RoundedCornerShape(12.dp)).background(p.card.copy(alpha = .92f)).padding(horizontal = 10.dp, vertical = 4.dp))
                    }
                    Text(pupThemeName(code)?.let { stringResource(it) } ?: code, color = p.text, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(top = 8.dp))
                    pupThemeDesc(code)?.let { Text(stringResource(it), color = p.sub, fontSize = 13.sp) }
                    if (!owned) {
                        val why = when {
                            item?.fromCode == "PICK3" -> if (look.themePickReady) R.string.pup_theme_pick_hint else R.string.pup_theme_get_pick
                            item?.fromCode?.startsWith("Q_") == true -> R.string.pup_theme_get_quest
                            item?.fromCode?.startsWith("EV_") == true -> R.string.pup_theme_get_event
                            else -> null
                        }
                        if (why != null) Text(stringResource(why), color = p.faint, fontSize = 12.sp)
                        else if (item?.price != null) Text(stringResource(R.string.pup_theme_get_exchange, item.price), color = p.faint, fontSize = 12.sp)
                    }
                }
            }
            if (pair.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

@Composable
private fun ShopTab(list: List<PupDecoItem>, sel: DecoPick?, ball: Int, onPick: (PupDecoItem) -> Unit) {
    val p = pupPalette()
    val rows = list.filter { it.shop && it.price != null }
    if (rows.isEmpty()) { Text(stringResource(R.string.pup_deco_empty), color = p.sub, fontSize = 14.sp, modifier = Modifier.padding(vertical = 20.dp)); return }
    rows.chunked(3).forEach { row ->
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(bottom = 14.dp)) {
            row.forEach { item ->
                val on = (sel as? DecoPick.Item)?.item?.code == item.code
                Column(Modifier.weight(1f).clickable { onPick(item) }.testTag("pup-shop-${item.code}")) {
                    Tile(item, on, 1)
                    ItemName(item)
                    if (item.owned) Text(stringResource(R.string.pup_shop_owned), color = p.sub, fontSize = 13.sp)
                    else PriceLine(item.price ?: 0, dim = (item.price ?: 0) > ball)
                }
            }
            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun ItemGrid(rows: List<PupDecoItem>, sel: DecoPick?, chip: Int, onPick: (DecoPick, Int) -> Unit, status: @Composable (PupDecoItem) -> String?) {
    val p = pupPalette()
    rows.chunked(3).forEach { row ->
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(bottom = 14.dp)) {
            row.forEach { item ->
                val on = (sel as? DecoPick.Item)?.item?.code == item.code
                Column(Modifier.weight(1f)) {
                    Box(Modifier.clickable { onPick(DecoPick.Item(item), if (on) chip else 1) }.testTag("pup-deco-${item.code}")) { Tile(item, on, if (on) chip else 1) }
                    ItemName(item)
                    val st = status(item)
                    when {
                        st != null -> Text(st, color = p.sub, fontSize = 13.sp)
                        !item.owned && item.price != null -> PriceLine(item.price, dim = false)
                        !item.owned -> item.source4?.let { src ->
                            Text(stringResource(when (src) {
                                PupSource.QUEST -> R.string.pup_deco_from_quest
                                PupSource.GIFT -> R.string.pup_deco_from_gift
                                PupSource.EVENT -> R.string.pup_deco_from_event
                                PupSource.RUN -> R.string.pup_deco_from_run
                                PupSource.PICK -> R.string.pup_theme_get_pick
                            }), color = p.sub, fontSize = 13.sp, maxLines = 2)
                        }
                        else -> pupDoes(item.code)?.takeIf { on }?.let { Text(stringResource(it), color = p.sub, fontSize = 12.sp, maxLines = 2) }
                    }
                    // 색 칩(가진 것만, 고른 칸 아래)
                    if (on && item.owned && item.colors.size > 1) {
                        val chipsName = stringResource(R.string.pup_deco_colors)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 6.dp).semantics { contentDescription = chipsName }) {
                            item.colors.forEachIndexed { i, c ->
                                val cOn = chip == i + 1
                                Box(
                                    Modifier.size(28.dp).clip(CircleShape).border(if (cOn) 2.dp else 0.dp, if (cOn) p.text else Color.Transparent, CircleShape)
                                        .padding(if (cOn) 3.dp else 0.dp).clip(CircleShape).background(chipColor(c))
                                        .clickable { onPick(DecoPick.Item(item), i + 1) }.testTag("pup-chip-${item.code}-${i + 1}"),
                                )
                            }
                        }
                    }
                }
            }
            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

private fun chipColor(name: String): Color = when (name) {
    "GOLD" -> Color(0xFFE3C46B)
    "BASE" -> Color(0xFFD9D9D9)
    else -> Color(PupDecoCatalog.MY_COLORS[name] ?: 0xFFD9D9D9)
}

@Composable
private fun Tile(item: PupDecoItem, on: Boolean, chip: Int) {
    val p = pupPalette()
    Box(
        Modifier.fillMaxWidth().aspectRatio(1.6f).clip(RoundedCornerShape(16.dp)).background(p.fill)
            .border(if (on) 2.5.dp else 0.dp, if (on) p.blue else Color.Transparent, RoundedCornerShape(16.dp)),
        contentAlignment = Alignment.Center,
    ) {
        val pair = if (item.roomColor) PupDecoCatalog.ROOM_COLORS[item.code] else null
        if (pair != null) {
            // 방 색은 그림이 없다 — 벽 · 바닥 두 색 칸으로
            Column(Modifier.fillMaxSize().padding(14.dp).clip(RoundedCornerShape(10.dp))) {
                Box(Modifier.fillMaxWidth().weight(1f).background(Color(pair.first)))
                Box(Modifier.fillMaxWidth().weight(1f).background(Color(pair.second)))
            }
            return@Box
        }
        val c = if (chip > 1) "_c$chip" else ""
        val rels = if (item.theme) pupThemeRoomBand(item.code, 3, StepUpColors.dark, withProp = true)
        else arrayOf("assets/pup/p14/newitems/${item.code}$c.png", "out/pupF_deco/tiles7/${item.code}.png", *pupPropArt(item.code, chip))
        PupImage(rels, Modifier.fillMaxSize().padding(if (item.theme) 0.dp else 10.dp), if (item.theme) ContentScale.Crop else ContentScale.Fit)
        if (!item.owned && item.progress != null && item.fromN != null && item.fromN > 0) {
            Text(stringResource(R.string.pup_deco_progress, item.progress, item.fromN), color = p.sub, fontFamily = NumberFont, fontSize = 14.sp,
                modifier = Modifier.align(Alignment.BottomEnd).padding(8.dp))
        }
    }
}

@Composable
private fun ItemName(item: PupDecoItem) {
    val p = pupPalette()
    Text(pupItemName(item.code)?.let { stringResource(it) } ?: "", color = p.text, fontSize = 15.sp, fontWeight = FontWeight.Bold,
        maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp))
}

@Composable
private fun PriceLine(price: Int, dim: Boolean) {
    val p = pupPalette()
    Row(verticalAlignment = Alignment.CenterVertically) {
        PupIconArt(PupIcon.BALL, 20.dp)
        Spacer(Modifier.width(4.dp))
        Text(price.toString(), color = if (dim) p.faint else p.text, fontFamily = NumberFont, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun BallWallet(ball: Int) {
    val p = pupPalette()
    Row(Modifier.clip(RoundedCornerShape(16.dp)).background(p.fill).padding(horizontal = 10.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        PupIconArt(PupIcon.BALL, 20.dp)
        Spacer(Modifier.width(4.dp))
        Text(ball.toString(), color = p.text, fontFamily = NumberFont, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("pup-deco-balls"))
    }
}

/** 성격 줄(P-37 — 스댕이 칸 맨 아래) · 좋아하는 소품 */
@Composable
private fun PersonaRow(look: PupLook, stage: Int, onPersona: () -> Unit) {
    val p = pupPalette()
    Row(Modifier.fillMaxWidth().padding(top = 14.dp).clip(RoundedCornerShape(16.dp)).background(p.fill).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
        look.persona?.let { PupPersonaTile(it, stage, 44.dp, Modifier.padding(end = 12.dp)) }
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.pup_persona_row), color = p.sub, fontSize = 13.sp)
            Text(look.persona?.let { stringResource(pupPersonaName(it)) } ?: stringResource(R.string.pup_persona_none), color = p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            val fav = look.favProp?.let { pupItemName(it) }
            Text(
                if (fav != null) stringResource(R.string.pup_fav_label) + " " + stringResource(fav) else stringResource(R.string.pup_fav_none),
                color = p.sub, fontSize = 13.sp,
            )
        }
        Text(stringResource(R.string.pup_persona_change), color = p.blue, fontSize = 15.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(RoundedCornerShape(12.dp)).clickable(onClick = onPersona).padding(8.dp).testTag("pup-persona-change"))
    }
}

/** 발도장 달력(14.13) — 밥을 준 날 */
@Composable
fun PupCalendarSheet(look: PupLook, onClose: () -> Unit) {
    val p = pupPalette()
    PupSheet(stringResource(R.string.pup_cal_t), onClose, "pup-cal") {
        Text(stringResource(R.string.pup_cal_s), color = p.sub, fontSize = 14.sp)
        PupSpacer(14.dp)
        // 칸 = 이번 시즌 함께한 날(7열), 밥을 준 날에 갈색 발도장. 달 · 날짜 · 요일은 두지 않는다(14.13)
        val fed = look.calFed.toSet()
        val days = look.calDays.coerceAtLeast(fed.maxOrNull()?.plus(1) ?: 0)
        (0 until (days + 6) / 7).forEach { w ->
            Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                (0..6).forEach { d ->
                    val n = w * 7 + d
                    Box(Modifier.weight(1f).aspectRatio(1f).clip(RoundedCornerShape(10.dp)).background(if (n < days) p.fill else Color.Transparent), contentAlignment = Alignment.Center) {
                        // 발도장은 갈색 그림(보충 납품 cal_paw_brown — 이미 갈색이라 물들이지 않는다).
                        // 그 그림이 없으면 같은 발 그림을 갈색(#A88C76)으로 물들인다
                        if (n < days && n in fed) {
                            val brown = rememberPupImage("out/pupF_deco/cal_paw_brown@3x.png", "out/pupF_deco/cal_paw_brown.png").value
                            val paw = if (brown == null) rememberPupImage("assets/pup/p14/record/calendar_paw.png").value else null
                            if (brown != null) androidx.compose.foundation.Image(brown, null, Modifier.fillMaxSize().padding(6.dp))
                            else if (paw != null) androidx.compose.foundation.Image(paw, null, Modifier.fillMaxSize().padding(6.dp),
                                colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(Color(0xFFA88C76)))
                            else Box(Modifier.size(18.dp).clip(CircleShape).background(Color(0xFFA88C76)))
                        }
                    }
                }
            }
        }
        PupSpacer(6.dp)
        Text(stringResource(R.string.pup_cal_n, look.calFed.size), color = Color(0xFFA88C76), fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.testTag("pup-cal-n"))
    }
}

/** 기념품 카드(14.12) — 그림 · 이름 · 처음 넘은 거리 */
@Composable
fun PupMementoCard(code: String, look: PupLook, onClose: () -> Unit) {
    val p = pupPalette()
    PupSheet(null, onClose, "pup-mem") {
        PupImage(pupPropArt(code, 1), Modifier.fillMaxWidth().height(160.dp))
        PupSpacer(12.dp)
        Text(pupItemName(code)?.let { stringResource(it) } ?: "", color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold,
            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        look.mem[code]?.let { m ->
            PupSpacer(8.dp)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.Bottom) {
                Text(stringResource(R.string.pup_mem_first), color = p.sub, fontSize = 14.sp)
                Spacer(Modifier.width(8.dp))
                Text("%.1f".format(java.util.Locale.ROOT, m / 1000.0), color = p.text, fontFamily = NumberFont, fontSize = 24.sp, fontWeight = FontWeight.SemiBold)
                Text("km", color = p.sub, fontFamily = NumberFont, fontSize = 14.sp, modifier = Modifier.padding(start = 2.dp, bottom = 3.dp))
            }
        }
        PupSpacer(16.dp)
        PupWideButton(stringResource(R.string.pup_ok), tag = "pup-mem-ok", onClick = onClose)
    }
}
