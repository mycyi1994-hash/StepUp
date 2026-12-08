package com.stepup.android.ui.screens.pup

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupGift
import com.stepup.android.domain.PupGiftOption
import com.stepup.android.domain.PupNameCheck
import com.stepup.android.domain.pupNameCheck
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.screens.gacha.GradeChip
import com.stepup.android.ui.screens.gacha.tierOf
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * 처음 시작(기획서 15 · 21장): P-23 새 바구니(두 번째부터) → P-03 첫 만남(닫힌 바구니 → 열림 · 첫 시즌만 선물 카드) →
 * P-04 이름 짓기 → P-05 졸업 선물 고르기 → P-06 선물 확인 시트 → pup_season_start. 짓다 만 이름은 기기에 둔다(15장).
 * 강아지 그림은 1단계 로티(hello · idle_loop) — 바구니 방은 1단계 방(room1).
 */
private enum class IntroStep { NEW, CLOSED, OPEN, NAME, GIFT }

/** 졸업 선물 카드 하나 */
internal data class GiftCard(val option: PupGiftOption, val title: Int, val sub: Int, val icon: PupIcon)

internal fun giftCards(e: PupEconomy): List<GiftCard> {
    val options = e.giftOptions.ifEmpty { listOf(PupGiftOption(PupGift.BOX, null, null), PupGiftOption(PupGift.PACK, null, null), PupGiftOption(PupGift.DECO, "CROWN", null)) }
    return options.map { o ->
        when (o.gift) {
            PupGift.BOX -> GiftCard(o, R.string.pup_gift_box_t, R.string.pup_gift_box_s, PupIcon.BOX)
            PupGift.PACK -> GiftCard(o, R.string.pup_gift_pack_t, R.string.pup_gift_pack_s, PupIcon.PACK)
            PupGift.DECO -> when {
                o.reward == null || o.reward.contains("CROWN") -> GiftCard(o, R.string.pup_gift_crown_t, R.string.pup_gift_crown_s, PupIcon.CROWN)
                o.reward.contains("FOOD") || o.reward.contains("NONE") -> GiftCard(o, R.string.pup_gift_deco_none_t, R.string.pup_gift_deco_none, PupIcon.FOOD)
                else -> GiftCard(o, R.string.pup_gift_set_t, R.string.pup_gift_set_s, PupIcon.SCARF)
            }
        }
    }
}

@Composable
fun PupIntroContent(e: PupEconomy, onBack: () -> Unit, onDone: () -> Unit) {
    val repo = ServiceLocator.pup
    val fx = LocalPupFx.current
    var step by rememberSaveable { mutableStateOf(if (e.seasonsDone > 0) IntroStep.NEW else IntroStep.CLOSED) }
    var name by rememberSaveable { mutableStateOf(repo.draftName.orEmpty()) }
    var nameError by remember { mutableStateOf<Int?>(null) }
    when (step) {
        IntroStep.NEW, IntroStep.CLOSED, IntroStep.OPEN -> PupBasketScreen(
            e, step, onBack,
            onNew = { fx.cue(PupCue.BASKET); step = IntroStep.CLOSED },
            onOpen = { step = IntroStep.OPEN },
            onName = { step = IntroStep.NAME },
        )
        IntroStep.NAME -> PupNameScreen(
            title = stringResource(R.string.pup_name_t), button = stringResource(R.string.pup_name_btn),
            initial = name, serverError = nameError, busy = false,
            onBack = { step = IntroStep.OPEN },
            onSave = { n -> name = n; repo.draftName = n; nameError = null; step = IntroStep.GIFT },
        )
        IntroStep.GIFT -> PupGiftScreen(
            e, name, onBack = { step = IntroStep.NAME },
            onRejectedName = { reason -> nameError = nameReason(reason); step = IntroStep.NAME },
            onDone = { fx.cue(PupCue.NAME); onDone() },
        )
    }
    LaunchedEffect(name) { if (name.isNotBlank()) repo.draftName = name }
}

internal fun nameReason(reason: String?): Int = when {
    reason == null -> R.string.pup_name_bad
    "long" in reason -> R.string.pup_name_long
    "char" in reason -> R.string.pup_name_char
    else -> R.string.pup_name_bad
}

// ── P-23 · P-03 바구니 ──

@Composable
private fun PupBasketScreen(e: PupEconomy, step: IntroStep, onBack: () -> Unit, onNew: () -> Unit, onOpen: () -> Unit, onName: () -> Unit) {
    val p = pupPalette()
    val fx = LocalPupFx.current
    val motion = LocalMotion.current
    val scope = rememberCoroutineScope()
    val shake = remember { Animatable(0f) }
    var opening by remember { mutableStateOf(false) }
    val context = LocalContext.current
    // 앞 강아지 이름(P-23 「보리는 앨범에서 …」)
    val prevName by produceState<String?>(null, e.seasonsDone) {
        if (e.seasonsDone > 0) value = (ServiceLocator.pup.album() as? PupCall.Ok)?.value?.seasons?.firstOrNull { it.graduatedAt != null }?.name
    }
    fun open() {
        if (opening || step != IntroStep.CLOSED) return
        opening = true
        fx.cue(PupCue.BASKET)
        scope.launch {
            if (motion.decorative) repeat(3) { shake.animateTo(6f, tween(70)); shake.animateTo(-6f, tween(70)) }
            shake.animateTo(0f, tween(60))
            fx.cue(PupCue.HELLO_BABY, 1)
            onOpen()
            if (e.seasonsDone == 0) { delay(600); fx.cue(PupCue.CLAIM) }
        }
    }
    LaunchedEffect(step) { if (step == IntroStep.CLOSED) opening = false }
    Box(Modifier.fillMaxSize().background(p.stage(1)).testTag("pup-intro-${step.name.lowercase()}")) {
        // 바구니 그림(보충 납품 start/) — 닫힌 · 새 바구니 · 만남(room1_meet 위에 스댕이, 그 위에 앞 담요 meet_front)
        val dark = StepUpColors.dark
        PupRoomLayer(
            stage = 1, dark = dark, night = false, items = PupRoomItems(),
            room = { shift -> IntroBasketRoom(step, dark, shake.value, shift) },
            front = { shift ->
                if (step == IntroStep.OPEN) {
                    IntroBox(IntroArt.DOG_X, IntroArt.DOG_Y, IntroArt.DOG, IntroArt.DOG, shift) {
                        PupDog(1, "hello", Modifier.fillMaxSize(), onMarker = { fx.marker(it, 1) })
                    }
                    IntroBox(IntroArt.FRONT_X, IntroArt.FRONT_Y, IntroArt.FRONT_W, IntroArt.FRONT_H, shift) {
                        PupImage(arrayOf("assets/pup/p14/start/meet_front${if (dark) "_d" else ""}.png", "assets/pup/p14/start/meet_front.png"), Modifier.fillMaxSize(),
                            androidx.compose.ui.layout.ContentScale.FillBounds)
                    }
                }
                if (step == IntroStep.CLOSED) {
                    IntroBox(IntroArt.TAP_X, IntroArt.TAP_Y, IntroArt.TAP_W, IntroArt.TAP_H, shift) {
                        Box(Modifier.fillMaxSize().testTag("pup-dog").clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null, onClick = ::open))
                    }
                }
            },
        ) { }
        PupHeader(null, onBack, onPhoto = true)
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val (title, sub) = when (step) {
                IntroStep.NEW -> stringResource(R.string.pup_new_t) to prevName?.let { pupJosa(context, context.getString(R.string.pup_new_s, it), it) }
                IntroStep.CLOSED -> (if (e.seasonsDone > 0) stringResource(R.string.pup_box_nth_t, e.seasonsDone + 1) else stringResource(R.string.pup_box_t)) to
                    stringResource(R.string.pup_box_s)
                else -> stringResource(R.string.pup_meet_t) to stringResource(R.string.pup_meet_s)
            }
            Text(title, color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            if (sub != null) Text(sub, color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
            Spacer(Modifier.height(22.dp))
            if (step == IntroStep.OPEN && e.seasonsDone == 0) {
                Row(Modifier.fillMaxWidth().pupCard(p).padding(16.dp).testTag("pup-meet-gift"), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(56.dp).clip(RoundedCornerShape(14.dp)).background(p.fill), contentAlignment = Alignment.Center) {
                        Box { PupIconArt(PupIcon.FOOD, 34.dp, Modifier.offset(x = (-6).dp)); PupIconArt(PupIcon.BALL, 22.dp, Modifier.align(Alignment.BottomEnd).offset(x = 8.dp)) }
                    }
                    Spacer(Modifier.width(14.dp))
                    Text(stringResource(R.string.pup_meet_gift), color = p.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
                Spacer(Modifier.height(22.dp))
            }
            when (step) {
                IntroStep.NEW -> PupWideButton(stringResource(R.string.pup_new_btn), tag = "pup-new-btn", onClick = onNew)
                IntroStep.CLOSED -> PupWideButton(stringResource(R.string.pup_box_open), blue = false, tag = "pup-box-open", onClick = ::open)
                else -> PupWideButton(stringResource(R.string.pup_meet_btn), tag = "pup-meet-btn", onClick = onName)
            }
        }
    }
}

/**
 * 처음 바구니 판(412dp 판 좌표). 바구니 그림(2508px 정사각)은 시안 P-03 처럼 바구니가 화면 가운데에 크게 오게
 * 큰 방보다 당겨 둔다(1px = 0.3242dp). 앞 담요 meet_front 는 그림의 (360, 1375)px 자리(만남 그림과 맞대어 잰 값),
 * 스댕이(1단계 로티 상자)는 바구니 안 — 발이 앞 담요 위 끝에 가려지게.
 */
private object IntroArt {
    const val PX = 0.3242f
    const val LEFT = -45f
    const val TOP = -40f
    const val SIZE = 2508f * PX
    const val FRONT_X = LEFT + 360f * PX
    const val FRONT_Y = TOP + 1375f * PX
    const val FRONT_W = 891f * PX
    const val FRONT_H = 325f * PX
    const val DOG = 287f
    const val DOG_X = 46.5f
    const val DOG_Y = 171f
    const val TAP_X = LEFT + 293f * PX
    const val TAP_Y = TOP + 1130f * PX
    const val TAP_W = (1259f - 293f) * PX
    const val TAP_H = (1688f - 1130f) * PX
}

@Composable
private fun IntroBasketRoom(step: IntroStep, dark: Boolean, shake: Float, shift: androidx.compose.ui.unit.Dp) {
    val name = when (step) { IntroStep.CLOSED -> "room1_closed"; IntroStep.NEW -> "room1_new"; else -> "room1_meet" }
    val d = if (dark) "_d" else ""
    IntroBox(IntroArt.LEFT, IntroArt.TOP, IntroArt.SIZE, IntroArt.SIZE, shift) {
        // 열 때 바구니가 꼼지락 — 그림을 좌우로 살짝 흔든다(움직임 줄이기면 shake 0)
        PupImage(
            arrayOf("assets/pup/p14/start/$name$d.jpg", "assets/pup/p14/start/$name.jpg", *pupRoomPaths(1, dark)),
            Modifier.fillMaxSize().offset(x = (shake * .5f).dp), androidx.compose.ui.layout.ContentScale.Crop,
        )
    }
}

/** 판 좌표 상자 — 화면보다 커도 줄이지 않는다 */
@Composable
private fun IntroBox(x: Float, y: Float, w: Float, h: Float, shift: androidx.compose.ui.unit.Dp, content: @Composable () -> Unit) {
    Box(
        Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).offset(x = x.dp + shift, y = y.dp).requiredSize(w.dp, h.dp),
    ) { content() }
}

// ── P-04 이름 짓기 · 바꾸기 ──

@Composable
internal fun PupNameScreen(
    title: String,
    button: String,
    initial: String,
    serverError: Int?,
    busy: Boolean,
    onBack: () -> Unit,
    onSave: (String) -> Unit,
    stage: Int = 1,
) {
    val p = pupPalette()
    var text by rememberSaveable { mutableStateOf(initial) }
    var shownServerError by remember(serverError) { mutableStateOf(serverError) }
    val check = pupNameCheck(text)
    val count = text.trim().let { it.codePointCount(0, it.length) }
    val error = when (check) {
        PupNameCheck.LONG -> R.string.pup_name_long
        PupNameCheck.CHAR -> R.string.pup_name_char
        else -> shownServerError
    }
    val ok = check == PupNameCheck.OK && shownServerError == null
    Column(Modifier.fillMaxSize().background(p.page).imePadding().testTag("pup-name-screen")) {
        PupHeader(null, onBack)
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(180.dp)) { PupDog(stage, "idle_loop", Modifier.fillMaxSize(), loop = true) }
            Spacer(Modifier.height(12.dp))
            Text(title, color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
            Spacer(Modifier.height(16.dp))
            Row(
                Modifier.fillMaxWidth().height(56.dp).clip(RoundedCornerShape(16.dp)).background(p.card)
                    .border(2.dp, if (error != null) p.error else p.blue, RoundedCornerShape(16.dp)).padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    if (text.isEmpty()) Text(stringResource(R.string.pup_name_hint), color = p.faint, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                    BasicTextField(
                        text, { text = it.take(24); shownServerError = null },
                        singleLine = true,
                        textStyle = TextStyle(color = p.text, fontSize = 18.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center),
                        cursorBrush = SolidColor(p.blue),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { if (ok && !busy) onSave(text.trim()) }),
                        modifier = Modifier.fillMaxWidth().testTag("pup-name-input"),
                    )
                }
                Text(stringResource(R.string.pup_name_count, count), color = if (count > 8) p.error else p.sub, fontSize = 13.sp)
            }
            if (error != null) {
                Text(stringResource(error), color = p.error, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp).testTag("pup-name-error"))
            }
        }
        Box(Modifier.navigationBarsPadding().padding(20.dp)) {
            PupWideButton(button, enabled = ok, busy = busy, tag = "pup-name-save") { onSave(text.trim()) }
        }
    }
}

// ── P-05 졸업 선물 고르기 · P-06 확인 시트 ──

@Composable
private fun PupGiftScreen(e: PupEconomy, name: String, onBack: () -> Unit, onRejectedName: (String?) -> Unit, onDone: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val repo = ServiceLocator.pup
    val scope = rememberCoroutineScope()
    val cards = remember(e) { giftCards(e) }
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    var confirm by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }
    var odds by remember { mutableStateOf(false) }
    // 서버가 box_days 로 거절하면 그 카드를 고를 수 있는 날(box_ready_at)까지 잠근다
    var boxReadyAt by remember { mutableStateOf<String?>(null) }
    val chosen = cards.firstOrNull { it.option.gift.name == picked }
    Box(Modifier.fillMaxSize().background(p.page).testTag("pup-gift-screen")) {
        Column(Modifier.fillMaxSize()) {
            PupHeader(null, onBack)
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {
                Text(stringResource(R.string.pup_gift_t), color = p.text, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold)
                Text(pupJosa(context, context.getString(R.string.pup_gift_s, name), name), color = p.sub, fontSize = 14.sp, modifier = Modifier.padding(top = 4.dp, bottom = 16.dp))
                cards.forEach { c ->
                    val lockedUntil = c.option.lockedUntil ?: boxReadyAt?.takeIf { c.option.gift == PupGift.BOX }
                    val locked = lockedUntil != null
                    val selected = picked == c.option.gift.name
                    Row(
                        Modifier.fillMaxWidth().padding(bottom = 12.dp).clip(RoundedCornerShape(18.dp)).background(p.card)
                            .border(if (selected) 2.dp else 1.dp, if (selected) p.blue else p.cardRim, RoundedCornerShape(18.dp))
                            .clickable(enabled = !locked) { picked = c.option.gift.name }.padding(16.dp).testTag("pup-gift-${c.option.gift.name.lowercase()}"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(56.dp).clip(RoundedCornerShape(14.dp)).background(p.fill), contentAlignment = Alignment.Center) { PupIconArt(c.icon, 40.dp, dim = locked) }
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Text(stringResource(c.title), color = if (locked) p.sub else p.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                            Text(stringResource(c.sub), color = p.sub, fontSize = 13.sp)
                            if (lockedUntil != null) Text(stringResource(R.string.pup_gift_locked, pupDate(context, lockedUntil) ?: lockedUntil), color = p.sub, fontSize = 12.sp,
                                modifier = Modifier.testTag("pup-gift-locked"))
                            if (c.option.gift == PupGift.BOX) {
                                Text(stringResource(R.string.pup_gift_odds) + " ›", color = p.text, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                    modifier = Modifier.padding(top = 6.dp).clickable { odds = true }.testTag("pup-gift-odds"))
                            }
                        }
                        Box(
                            Modifier.size(24.dp).clip(CircleShape).background(if (selected) p.blue else Color.Transparent)
                                .border(if (selected) 0.dp else 1.5.dp, p.faint, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (selected) Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(16.dp))
                            else if (locked) Icon(Icons.Rounded.Lock, null, tint = p.faint, modifier = Modifier.size(14.dp))
                        }
                    }
                }
            }
            Box(Modifier.navigationBarsPadding().padding(20.dp)) {
                PupWideButton(stringResource(R.string.pup_gift_btn), enabled = chosen != null, tag = "pup-gift-btn") { saveFailed = false; confirm = true }
            }
        }
        if (confirm && chosen != null) {
            PupSheet(null, { if (!saving) confirm = false }, tag = "pup-gift-confirm") {
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    PupIconArt(chosen.icon, 72.dp)
                    Spacer(Modifier.height(12.dp))
                    Text(stringResource(R.string.pup_gift_confirm_t), color = p.text, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold)
                    Text(
                        stringResource(if (saveFailed) R.string.pup_save_fail else R.string.pup_gift_confirm_s),
                        color = if (saveFailed) p.error else p.sub, fontSize = 13.sp, modifier = Modifier.padding(top = 4.dp, bottom = 18.dp),
                    )
                    PupWideButton(stringResource(R.string.pup_gift_confirm_ok), busy = saving, tag = "pup-gift-confirm-ok") {
                        saving = true; saveFailed = false
                        scope.launch {
                            val r = repo.seasonStart(name, chosen.option.gift.name)
                            saving = false
                            val v = (r as? PupCall.Ok)?.value
                            when {
                                v?.ok == true -> { confirm = false; onDone() }
                                v?.reason == "box_days" -> {
                                    // 고른 상급 상자는 아직 — 카드를 잠그고 고른 것을 푼다(날짜는 서버 값, 없으면 저장 실패 글)
                                    val at = v.boxReadyAt ?: v.view?.giftOptions?.firstOrNull { it.gift == PupGift.BOX }?.lockedUntil
                                    if (at != null) { boxReadyAt = at; picked = null; confirm = false } else saveFailed = true
                                }
                                v != null && v.reason?.contains("name") == true -> { confirm = false; onRejectedName(v.reason) }
                                else -> saveFailed = true
                            }
                        }
                    }
                    PupTextButton(stringResource(R.string.pup_gift_confirm_back)) { if (!saving) confirm = false }
                }
            }
        }
        if (odds) PupOddsSheet { odds = false }
    }
}

/** 상급 상자 안 확률(뽑기 확률 표 그대로 — 0077 draw_odds 의 PREMIUM). 읽지 못하면 줄을 두지 않는다 */
@Composable
private fun PupOddsSheet(onClose: () -> Unit) {
    val p = pupPalette()
    val odds by produceState<com.stepup.android.domain.DrawOdds?>(null) {
        value = runCatching { (ServiceLocator.economyApi.drawOdds() as? ServerResult.Ok)?.value }.getOrNull()
    }
    PupSheet(stringResource(R.string.pup_gift_box_t), onClose, tag = "pup-odds") {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(vertical = 8.dp)) {
            odds?.premium?.forEach { (rarity, permille) ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    GradeChip(tierOf(rarity))
                    Spacer(Modifier.weight(1f))
                    Text(com.stepup.android.domain.DrawOdds.percent(permille) + "%", color = p.text, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}
