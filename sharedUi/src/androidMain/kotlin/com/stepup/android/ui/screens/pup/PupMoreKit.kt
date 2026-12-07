package com.stepup.android.ui.screens.pup

import android.annotation.SuppressLint
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.PupMoreApi
import com.stepup.android.data.repo.PupMoreRepository
import com.stepup.android.domain.PupGive
import com.stepup.android.ui.theme.NumberFont

/*
 * 1-b · 1-b+ 화면들이 함께 쓰는 것: 저장소 한 곳 · 보상 칩(사료 · 공 · 소품 그림) · 소품 그림 경로 · 이름 찾기 · 작은 받기 버튼 · 그림 팝업.
 */

/** 1-b · 1-b+ 저장소(ServiceLocator 를 넓히지 않고 처음 쓸 때 만든다) */
object PupMore {
    @kotlin.concurrent.Volatile private var repo: PupMoreRepository? = null

    val repository: PupMoreRepository
        get() = repo ?: synchronized(this) {
            repo ?: PupMoreRepository(PupMoreApi(AppServices.server), onChanged = { AppServices.pup.refresh() }).also { repo = it }
        }

    fun useForTest(r: PupMoreRepository?) { repo = r }
}

/** 소품 · 꾸미기 · 기념품 코드 → 납품 그림 경로(없으면 빈 목록 — 그림 대신 아이콘) */
internal fun pupThingArt(code: String): Array<String> = when (code) {
    "MEM_1K" -> arrayOf("out/pupF_deco/tiles7/MEM_1K.png", "assets/pup/p14/room/items/pawframe.png")
    "MEM_5K" -> arrayOf("assets/pup/p14/room/items/medal5.png")
    "MEM_10K" -> arrayOf("assets/pup/p14/room/items/medal10.png")
    "MEM_HALF" -> arrayOf("assets/pup/p14/room/items/trophy.png", "assets/pup/p14/record/trophy_room.png")
    "MEM_100K" -> arrayOf("assets/pup/p14/room/items/medal100.png")
    "DOGHOUSE" -> arrayOf("out/pupF_deco/tiles7/DOGHOUSE.png", "assets/pup/p14/room/items/house.png")
    "RUG" -> arrayOf("out/pupF_deco/tiles7/RUG.png", "assets/pup/p14/room/items/cushion.png")
    else -> arrayOf("out/pupF_deco/tiles7/$code.png", "out/pupF_deco/tiles8/$code.png", "assets/pup/p14/newitems/$code.png")
}

/** 이름 키(pup_item_<코드> · pup_theme_name_<코드> — 꾸미기 · 테마 갈래가 넣는다)를 찾아 읽는다. 없으면 null */
@SuppressLint("DiscouragedApi")
internal fun pupNamed(context: Context, prefix: String, code: String?): String? {
    if (code.isNullOrBlank()) return null
    val id = context.resources.getIdentifier(prefix + code, "string", context.packageName)
    return if (id != 0) com.stepup.android.ui.components.stringNow(id) else null
}

internal fun pupItemName(context: Context, code: String?): String? = when (code) {
    null -> null
    "MEM_1K" -> com.stepup.android.ui.components.stringNow(Res.string.pup_mem_1k)
    "MEM_5K" -> com.stepup.android.ui.components.stringNow(Res.string.pup_mem_5k)
    "MEM_10K" -> com.stepup.android.ui.components.stringNow(Res.string.pup_mem_10k)
    "MEM_HALF" -> com.stepup.android.ui.components.stringNow(Res.string.pup_mem_half)
    "MEM_100K" -> com.stepup.android.ui.components.stringNow(Res.string.pup_mem_100k)
    else -> pupNamed(context, "pup_item_", code) ?: pupNamed(context, "pup_theme_name_", code) ?: pupNamed(context, "pup_roomcolor_", code)
}

/** 소품 그림 한 칸(흰 둥근 칸 위) — 그림이 없으면 선물 아이콘 */
@Composable
internal fun PupThingTile(code: String, size: Dp, modifier: Modifier = Modifier, dim: Boolean = false, framed: Boolean = true) {
    val p = pupPalette()
    Box(
        modifier.size(size).then(if (framed) Modifier.clip(RoundedCornerShape(size * .28f)).background(p.fill) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        val inner = if (framed) size * .8f else size
        Box(Modifier.size(inner).then(if (dim) Modifier.dimmed() else Modifier), contentAlignment = Alignment.Center) {
            PupImage(pupThingArt(code), Modifier.fillMaxSize()) { PupIconArt(PupIcon.GIFT, inner * .7f, dim = dim) }
        }
    }
}

private fun Modifier.dimmed(): Modifier = this.then(Modifier.greyed())

/** 보상 칩 — 사료 · 공은 그림 + 숫자, 소품은 그림 한 칸 */
@Composable
internal fun PupGiveChips(gives: List<PupGive>, modifier: Modifier = Modifier, dim: Boolean = false, thing: Dp = 40.dp) {
    val p = pupPalette()
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        val food = PupGive.food(gives)
        val ball = PupGive.ball(gives)
        if (food > 0) Row(verticalAlignment = Alignment.CenterVertically) {
            PupIconArt(PupIcon.FOOD, 20.dp, dim = dim); Spacer(Modifier.width(4.dp))
            Text("$food", color = if (dim) p.faint else p.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = NumberFont)
        }
        if (ball > 0) Row(verticalAlignment = Alignment.CenterVertically) {
            PupIconArt(PupIcon.BALL, 20.dp, dim = dim); Spacer(Modifier.width(4.dp))
            Text("$ball", color = if (dim) p.faint else p.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = NumberFont)
        }
        gives.filterIsInstance<PupGive.Thing>().forEach { PupThingTile(it.code, thing, dim = dim) }
        gives.filterIsInstance<PupGive.Other>().forEach { o ->
            PupIconArt(if (o.raw.startsWith("BOX")) PupIcon.BOX else PupIcon.GIFT, 24.dp, dim = dim)
        }
    }
}

/** 작은 파란 받기 알약(시트 줄 끝) */
@Composable
internal fun PupClaimPill(text: String, busy: Boolean, tag: String, onClick: () -> Unit) {
    val p = pupPalette()
    Box(
        Modifier.clip(RoundedCornerShape(18.dp)).background(p.blue).clickable(enabled = !busy, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 8.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold) }
}

/** 회색 글자 알약(놀러 가기 · 다시 보기) */
@Composable
internal fun PupGreyPill(text: String, tag: String, dark: Boolean = false, onClick: () -> Unit) {
    val p = pupPalette()
    Box(
        Modifier.clip(RoundedCornerShape(18.dp)).background(p.fill).clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = if (dark) p.sub else p.text, fontSize = 14.sp, fontWeight = FontWeight.Bold) }
}

/** 진척 막대(남색 채움, 6dp) */
@Composable
internal fun PupThinBar(pct: Float, modifier: Modifier = Modifier) {
    val p = pupPalette()
    val fillColor = if (p.dark) Color(0xFF8E9AB3) else Color(0xFF3B4660)
    Box(modifier.height(6.dp).clip(CircleShape).background(p.track)) {
        Box(Modifier.fillMaxWidth(pct.coerceIn(0f, 1f)).height(6.dp).clip(CircleShape).background(fillColor))
    }
}

/** 발도장(이번 주 도장 칸) */
@Composable
internal fun PupPaw(size: Dp, color: Color, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val w = this.size.width
        drawCircle(color, w * .22f, Offset(w * .5f, w * .64f))
        drawCircle(color, w * .1f, Offset(w * .26f, w * .4f))
        drawCircle(color, w * .1f, Offset(w * .42f, w * .26f))
        drawCircle(color, w * .1f, Offset(w * .58f, w * .26f))
        drawCircle(color, w * .1f, Offset(w * .74f, w * .4f))
    }
}

/** 받은 것 팝업(P-18 목도리 받기 · 도장 받기) — 위 그림 · 제목 · 한 줄 · 주 버튼 · 닫기 */
@Composable
internal fun PupThingPopup(
    art: @Composable () -> Unit,
    title: String,
    line: String?,
    primary: String,
    onPrimary: () -> Unit,
    secondary: String?,
    onSecondary: () -> Unit,
    tag: String,
) {
    val p = pupPalette()
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    Box(Modifier.fillMaxSize().background(p.scrim).clickable(remember { MutableInteractionSource() }, null, onClick = onSecondary)) {
        Column(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp).fillMaxWidth()
                .clip(RoundedCornerShape(22.dp)).background(p.card).border(1.dp, p.cardRim, RoundedCornerShape(22.dp))
                .clickable(remember { MutableInteractionSource() }, null) {}
                .padding(20.dp).testTag(tag),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            art()
            Spacer(Modifier.height(14.dp))
            Text(title, color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            if (line != null) {
                Spacer(Modifier.height(4.dp))
                Text(line, color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center)
            }
            Spacer(Modifier.height(18.dp))
            PupWideButton(primary, tag = "$tag-ok", onClick = onPrimary)
            if (secondary != null) {
                Spacer(Modifier.height(4.dp))
                PupTextButton(secondary, onClick = onSecondary)
            }
        }
    }
}

/** 받은 것 그림 — 소품이면 그 그림, 아니면 사료 · 공 아이콘 */
@Composable
internal fun PupGiveArt(gives: List<PupGive>) {
    val thing = gives.filterIsInstance<PupGive.Thing>().firstOrNull()
    if (thing != null) {
        PupThingTile(thing.code, 72.dp, framed = false)
        return
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (PupGive.food(gives) > 0) PupIconArt(PupIcon.FOOD, 64.dp)
        if (PupGive.ball(gives) > 0 || PupGive.food(gives) <= 0) PupIconArt(PupIcon.BALL, 64.dp)
    }
}

/** 받은 것 제목 — 소품이면 「목도리 1개를 받았어요」, 아니면 「사료 N개, 공 M개」 */
internal fun pupGiveTitle(context: Context, gives: List<PupGive>): String {
    val thing = gives.filterIsInstance<PupGive.Thing>().firstOrNull()
    val name = thing?.let { pupItemName(context, it.code) }
    if (name != null) return com.stepup.android.ui.components.stringNow(Res.string.pup_got_item, name)
    return gotLine(context, PupGive.food(gives), PupGive.ball(gives)) ?: com.stepup.android.ui.components.stringNow(Res.string.pup_got_both_t)
}
