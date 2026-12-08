package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupButtons
import com.stepup.android.domain.PupClaimed
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupGift
import com.stepup.android.domain.PupGoTarget
import com.stepup.android.domain.PupPileCell
import com.stepup.android.domain.PupPill
import com.stepup.android.domain.PupReply
import com.stepup.android.domain.PupStatusLine
import com.stepup.android.data.repo.PupTapBatch
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * 키우기 방(P-07) — 방 · 머리 · 메뉴 줄 · 아래 카드(성장 줄 · 그릇 줄 · 행동 알약 둘), 그리고 그 위에 뜨는 것들:
 * 받기 결과 팝업(P-09) · 쌓인 공(P-10) · 밥 주기(P-11) · 놀아 주기(P-12) · 쓰다듬기(P-13) · 말풍선(P-14) · 밤(P-15) ·
 * 같이 산책(P-16) · 오늘 미션 시트(P-08) · 단계 오름(P-19) · 졸업(P-20) · 자라는 길(P-37) · 이름 바꾸기(P-04).
 * 숫자 · 판정은 모두 서버 값 — 화면은 [PupButtons] · [PupStatusLine] · [PupPileCell] 결정표로 무엇을 보일지만 고른다.
 */

private sealed interface RoomPopup {
    /** 받기 결과 — 제목 글 · 사료 · 공 */
    data class Got(val title: String, val food: Int, val ball: Int, val icons: List<PupIcon>) : RoomPopup
}

private enum class RoomSheet { MISSIONS, STAGES, RENAME }

/** 이 앱이 켜진 동안 오늘 이름을 불렀는가(하루 첫 방문 PupCall) */
internal object PupVisitMemo {
    var calledOn: String? = null
}

@Composable
fun PupRoomScreen(e: PupEconomy, nav: PupNav) {
    val repo = ServiceLocator.pup
    val context = LocalContext.current
    val p = pupPalette()
    val dark = StepUpColors.dark
    val fx = LocalPupFx.current
    val extras = LocalPupRoomExtras.current
    val scope = rememberCoroutineScope()
    val online = rememberOnline()
    val offline = !online
    var busy by remember { mutableStateOf(false) }
    var popup by remember { mutableStateOf<RoomPopup?>(null) }
    var sheet by remember { mutableStateOf<RoomSheet?>(null) }
    var toast by remember { mutableStateOf<String?>(null) }
    var action by remember { mutableStateOf<String?>(null) }
    var walked by remember { mutableStateOf(false) }
    // 같이 산책 연출이 끝나면 방 바닥에 발자국(P-16) · 게이지 50% 장면은 이 방문에 한 번
    var pawPrints by remember { mutableStateOf(false) }
    var halfShown by remember { mutableStateOf(false) }
    var nightSettled by remember { mutableStateOf(false) }
    var stageUp by remember { mutableStateOf<PupReply?>(null) }
    var graduating by remember { mutableStateOf(false) }
    var bubble by remember { mutableStateOf<String?>(null) }
    var bubbles by remember { mutableIntStateOf(0) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val lines = remember(context) { PupLines.load(context) }
    val stage = e.stage.coerceAtLeast(1)
    val name = e.name.orEmpty()

    fun say(text: String) { toast = text }
    fun bubbleFor(sit: PupSit) {
        if (bubbles >= PupLines.PER_VISIT || lines == null) return
        lines.pick(stage, sit, (now / 1000).toInt() + bubbles)?.let { bubble = it; bubbles++ }
    }
    fun fail(r: PupCall<PupReply>) {
        when (r) {
            PupCall.Failed -> say(context.getString(if (offline) R.string.pup_offline else R.string.pup_action_fail))
            is PupCall.Ok -> if (!r.value.ok) say(context.getString(R.string.pup_action_fail))
            else -> Unit
        }
        fx.haptic("error")
    }

    // 시계(쌓인 공 카운트다운)
    LaunchedEffect(Unit) { while (true) { now = System.currentTimeMillis(); delay(1_000) } }
    LaunchedEffect(toast) { if (toast != null) { delay(2_000); toast = null } }
    LaunchedEffect(bubble) { if (bubble != null) { delay(PupLines.SHOWN_MS); bubble = null } }
    LaunchedEffect(action) {
        val a = action ?: return@LaunchedEffect
        // 장면 클립은 끝 프레임(onEnd)에서 끝낸다 — 그림이 없거나 늦으면 이 시간에
        delay(if (a in PupScene.CLIPS) PupScene.MAX_MS else 1_800)
        if (action == a) { action = null; if (a in PupScene.WALK) pawPrints = true }
    }
    LaunchedEffect(e.night) {
        if (!e.night) { nightSettled = false; return@LaunchedEffect }
        // 잠드는 클립(sleep)을 받지 못했으면 끝 신호가 오지 않는다 — 그때는 잠시 뒤 잠든 채로
        delay(6_000); nightSettled = true
    }
    // 그림 미리 받기 · 배경음
    LaunchedEffect(stage, e.gauge.pct, e.client.assetsVersion, e.persona) { pupSyncAssets(context, e) }
    LaunchedEffect(stage, e.night) { fx.room(stage, e.night) }
    DisposableEffect(Unit) { onDispose { fx.room(null, false) } }
    LaunchedEffect(popup, sheet) { fx.duck(popup != null || sheet != null) }
    // 들어올 때 한 번: 방문 알리기(같이 산책 · 쓰다듬은 날) · 하루 첫 부름 · 말풍선
    LaunchedEffect(Unit) {
        val today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul")).toString()
        if (PupVisitMemo.calledOn != today) { PupVisitMemo.calledOn = today; fx.cue(PupCue.CALL, stage) }
        val r = repo.visit()
        val w = (r as? PupCall.Ok)?.value?.walked
        if (w != null) {
            walked = true
            // P-16: 2단계는 걷기 연출, 3단계부터 러닝이면 달려 들어옴(zoom) — 1단계는 문장만
            PupScene.walkClip(stage, w.run)?.let { action = it }
            fx.cue(PupCue.WALKED, stage)
        }
        val v = repo.economy.value ?: e
        PupLines.entrySit(v.night, w != null, 0, v.mood == com.stepup.android.domain.PupMood.HUNGRY && v.food > 0,
            java.time.LocalTime.now(java.time.ZoneId.of("Asia/Seoul")).hour)?.let { bubbleFor(it) }
        if ((r as? PupCall.Ok)?.value?.stageUp == true) stageUp = r.value
    }
    // 게이지 50% 작은 장면(0143 half) — 덮인 것 · 다른 동작이 없을 때 한 번, 말풍선 + 로티 한 번, 본 뒤 pup_half_seen
    val halfReady = e.half?.takeIf { it.ready && it.stage == stage && !e.night }
    LaunchedEffect(halfReady, action, popup, sheet, stageUp, graduating) {
        if (halfReady == null || halfShown || action != null || popup != null || sheet != null || stageUp != null || graduating) return@LaunchedEffect
        delay(1_500)
        halfShown = true
        action = PupScene.halfClip(stage)
        bubble = context.getString(PupScene.halfLine(stage))
        runCatching { PupMore.repository.halfSeen(stage) }
    }

    // ── 행동 ──
    val eatBatch = remember { PupTapBatch() }
    val playBatch = remember { PupTapBatch() }
    fun claim(code: String, day: String? = null) {
        if (busy) return
        busy = true
        scope.launch {
            val r = repo.claim(code, day)
            busy = false
            val v = (r as? PupCall.Ok)?.value
            if (v == null || !v.ok) return@launch fail(r)
            val got = v.claimed
            val food = got.sumOf { it.food }
            val ball = got.sumOf { it.ball }
            when (code) {
                "PILE" -> { fx.cue(PupCue.BALL_PICK); popup = RoomPopup.Got(context.getString(R.string.pup_got_pile, ball), 0, 0, listOf(PupIcon.BALL)) }
                "ATTEND" -> { fx.cue(PupCue.CLAIM); popup = RoomPopup.Got(context.getString(R.string.pup_got_attend), food, ball, icons(food, ball)) }
                else -> { fx.cue(PupCue.CLAIM); popup = RoomPopup.Got(context.getString(if (day != null) R.string.pup_got_yesterday_t else R.string.pup_got_both_t), food, ball, icons(food, ball)) }
            }
        }
    }
    fun claimAll() {
        if (busy) return
        busy = true
        scope.launch {
            val r = repo.claimAll()
            busy = false
            val v = (r as? PupCall.Ok)?.value
            if (v == null || !v.ok) return@launch fail(r)
            val food = v.claimed.sumOf(PupClaimed::food)
            val ball = v.claimed.sumOf(PupClaimed::ball)
            sheet = null
            fx.cue(PupCue.CLAIM); fx.haptic("claim")
            popup = RoomPopup.Got(context.getString(R.string.pup_got_both_t), food, ball, icons(food, ball))
        }
    }
    fun eat() {
        val cur = repo.economy.value ?: e
        if (cur.food <= 0) { sheet = RoomSheet.MISSIONS; say(context.getString(R.string.pup_no_food)); return }
        if (cur.bowl >= 5) { say(context.getString(R.string.pup_eat_full_toast)); return }
        action = "eat"
        if (!eatBatch.tap()) return
        scope.launch {
            delay(eatBatch.windowMs)
            val n = eatBatch.drain().coerceAtMost(cur.food).coerceAtLeast(1)
            busy = true
            val r = repo.eat(n)
            busy = false
            val v = (r as? PupCall.Ok)?.value
            if (v == null || !v.ok) {
                if (v?.reason == "full") say(context.getString(R.string.pup_eat_full_toast)) else fail(r)
                return@launch
            }
            fx.cue(PupCue.KIBBLE, stage); fx.haptic("eat")
            bubbleFor(PupSit.FED)
        }
    }
    fun play() {
        val cur = repo.economy.value ?: e
        if (cur.ball <= 0) { sheet = RoomSheet.MISSIONS; say(context.getString(R.string.pup_no_ball)); return }
        action = "play"
        if (!playBatch.tap()) return
        scope.launch {
            delay(playBatch.windowMs)
            val n = playBatch.drain().coerceAtMost(cur.ball).coerceAtLeast(1)
            busy = true
            val r = repo.play(n)
            busy = false
            val v = (r as? PupCall.Ok)?.value
            if (v == null || !v.ok) return@launch fail(r)
            fx.haptic("play")
            if (v.stageUp) { fx.cue(PupCue.GROW, stage); stageUp = v } else bubbleFor(PupSit.PLAY)
        }
    }
    fun go(target: PupGoTarget) {
        sheet = null
        if (target == PupGoTarget.RUN || target == PupGoTarget.TOGETHER) fx.cue(PupCue.LEASH)
        when (target) {
            PupGoTarget.RUN -> nav.run()
            PupGoTarget.TOGETHER -> nav.together()
            PupGoTarget.HOME_STEPS -> nav.homeSteps()
            PupGoTarget.SHOES -> nav.shoes()
        }
    }
    fun pill(kind: PupPill.Kind) {
        when (kind) {
            PupPill.Kind.EAT, PupPill.Kind.EAT_NONE -> eat()
            PupPill.Kind.EAT_FULL -> say(context.getString(R.string.pup_eat_full_toast))
            PupPill.Kind.PLAY, PupPill.Kind.PLAY_NONE -> play()
            PupPill.Kind.PLAY_CAP -> Unit
            PupPill.Kind.GO_RUN -> go(PupGoTarget.RUN)
            PupPill.Kind.GRADUATE -> graduating = true
        }
    }
    fun pet() {
        val cur = repo.economy.value ?: e
        repo.petted()
        fx.cue(if (cur.night) PupCue.TOUCH_PLAIN else PupCue.TOUCH, stage); fx.haptic("pet")
        if (!cur.night) action = "touch"
        extras.onTouch?.invoke()
    }

    // ── 그리기 ──
    val propClip = extras.dogClip.takeIf { action == null && !e.night }
    // 밤(P-15 · 14.12): 잠자리로 가서 sleep → sleep_loop. 동작(같이 산책 · 버튼)이 있으면 그 자리에서
    val inBed = e.night && action == null
    val dogAction = action?.let { dogClip(it, stage) } ?: propClip ?: if (e.night) (if (nightSettled) "sleep_loop" else "sleep") else "idle_loop"
    val covered = popup != null || sheet != null || stageUp != null || graduating || action != null
    LaunchedEffect(covered) { extras.onCovered?.invoke(covered) }
    val dogDesc = context.getString(R.string.pup_a11y_pup, context.getString(pupStageName(e.stage)), name)
    Box(Modifier.fillMaxSize().testTag("pup-room")) {
        Box(Modifier.fillMaxSize().then(if (offline) Modifier.greyed() else Modifier)) {
            PupRoomLayer(
                stage = stage, dark = dark, night = e.night,
                items = PupRoomItems(bowl = e.bowl, floorBalls = e.pile.readyNow, attendGift = !e.attendClaimed, graduateBox = e.readyToGraduate),
                onGift = { claim("ATTEND") }, onBalls = { claim("PILE") }, onBox = { graduating = true }, onDog = ::pet,
                extra = { shift -> extras.layer?.invoke(shift) },
                backdrop = { shift -> extras.backdrop?.invoke(shift) },
                front = { shift ->
                    extras.front?.invoke(shift)
                    PupSceneFx(stage, shift, hearts = action == "zoom", paws = pawPrints, onPawsEnd = { pawPrints = false })
                    if (e.night) PupMoon(shift)
                },
            ) { m ->
                PupDog(stage, dogAction, m.then(if (inBed) Modifier.pupInBed(stage) else Modifier).semantics { contentDescription = dogDesc },
                    loop = action == null && propClip == null && (!e.night || nightSettled),
                    onMarker = { if (propClip != null) fx.marker(it, stage, extras.autonomous) else fx.marker(it, stage) },
                    onEnd = {
                        val a = action
                        when {
                            propClip != null -> extras.onDogEnd?.invoke()
                            a != null && a in PupScene.CLIPS -> { action = null; if (a in PupScene.WALK) pawPrints = true }
                            a == null && e.night -> nightSettled = true
                        }
                    })
            }
        }
        Column(Modifier.fillMaxWidth()) {
            PupHeader(stringResource(R.string.pup_title), nav.back, onPhoto = true, right = stringResource(R.string.pup_album), onRight = nav.album)
            PupMenuRow(e, now, extras, onPile = { claim("PILE") }, onAttend = { claim("ATTEND") }, onMissions = { sheet = RoomSheet.MISSIONS })
        }
        bubble?.takeIf { popup == null && sheet == null && stageUp == null }?.let {
            PupBubble(it, Modifier.align(Alignment.TopCenter).offset(y = 236.dp)) { bubble = null }
        }
        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth()) {
            Box(Modifier.fillMaxWidth().padding(bottom = 10.dp), contentAlignment = Alignment.Center) { PupToast(toast) }
            PupBottomCard(
                e, offline = offline, busy = busy, walked = walked,
                onGiftSlot = { fx.cue(PupCue.TAP); say(pupJosa(context, context.getString(R.string.pup_gift_slot_s, name), name)) },
                onName = { sheet = RoomSheet.STAGES },
                onPill = ::pill,
            )
        }
        when (val pop = popup) {
            is RoomPopup.Got -> {
                val after = repo.economy.value ?: e
                val next = PupButtons.of(after).let { b -> listOfNotNull(b.eat, b.play).firstOrNull { it.blue } }
                PupCardPopup(
                    icons = pop.icons, title = pop.title, line = gotLine(context, pop.food, pop.ball),
                    primary = next?.let { context.getString(pillTitle(it.kind)) } ?: context.getString(R.string.pup_ok),
                    onPrimary = { popup = null; next?.let { pill(it.kind) } },
                    secondary = if (next != null) context.getString(R.string.pup_close) else null,
                    onSecondary = { popup = null }, tag = "pup-got",
                )
            }
            null -> Unit
        }
        when (sheet) {
            RoomSheet.MISSIONS -> PupMissionSheet(e, now, busy, onClose = { sheet = null }, onClaim = ::claim, onClaimAll = ::claimAll, onGo = ::go)
            RoomSheet.STAGES -> PupStagesSheet(e, onClose = { sheet = null }, onRename = { sheet = RoomSheet.RENAME })
            RoomSheet.RENAME -> PupRenameScreen(e, onBack = { sheet = RoomSheet.STAGES }, onDone = { sheet = null })
            null -> Unit
        }
        extras.overlay?.invoke()
        stageUp?.let { r ->
            PupStageUpScreen(r.view ?: e, r.newRewards, onDone = { stageUp = null; bubbleFor(PupSit.LEVELUP) })
        }
        if (graduating) PupGraduateScreen(e, onDone = { graduating = false })
    }
}

private fun icons(food: Int, ball: Int): List<PupIcon> = buildList {
    if (food > 0) add(PupIcon.FOOD)
    if (ball > 0) add(PupIcon.BALL)
    if (isEmpty()) add(PupIcon.BALL)
}

/** 「사료 N개, 공 M개」 — 0개는 뺀다 */
internal fun gotLine(context: android.content.Context, food: Int, ball: Int): String? = when {
    food > 0 && ball > 0 -> context.getString(R.string.pup_got_reward, food, ball)
    food > 0 -> context.getString(R.string.pup_got_food, food)
    ball > 0 -> context.getString(R.string.pup_pill_pile, ball)
    else -> null
}

/** 동작 → 그 단계의 로티 이름(23장): 1단계는 젖병 · 쓰다듬는 놀이, 5단계부터 공 놀이 큰 판 */
internal fun dogClip(action: String, stage: Int): String = when (action) {
    "play" -> when {
        stage <= 1 -> "play_lv1"
        stage <= 4 -> "play"
        else -> "play_p"
    }
    else -> action
}

internal fun pillTitle(kind: PupPill.Kind): Int = when (kind) {
    PupPill.Kind.EAT, PupPill.Kind.EAT_NONE -> R.string.pup_eat
    PupPill.Kind.EAT_FULL -> R.string.pup_eat_full
    PupPill.Kind.PLAY, PupPill.Kind.PLAY_NONE -> R.string.pup_play
    PupPill.Kind.PLAY_CAP -> R.string.pup_play_cap
    PupPill.Kind.GO_RUN -> R.string.pup_play_go_run
    PupPill.Kind.GRADUATE -> R.string.pup_grad_btn
}

internal fun statusText(line: PupStatusLine): Int = when (line) {
    PupStatusLine.OFFLINE -> R.string.pup_offline
    PupStatusLine.GROWN -> R.string.pup_mood_grown
    PupStatusLine.NIGHT -> R.string.pup_mood_night
    PupStatusLine.WALKED -> R.string.pup_mood_walked
    PupStatusLine.BASE -> R.string.pup_mood_base
    PupStatusLine.CAP -> R.string.pup_mood_cap
    PupStatusLine.TOMORROW -> R.string.pup_mood_tomorrow
    PupStatusLine.EMPTY -> R.string.pup_mood_empty
    PupStatusLine.FULL -> R.string.pup_mood_full
    PupStatusLine.HUNGRY -> R.string.pup_mood_hungry
}

internal fun giftIcon(gift: PupGift?): PupIcon = when (gift) {
    PupGift.PACK -> PupIcon.PACK
    PupGift.DECO -> PupIcon.CROWN
    else -> PupIcon.GIFT
}

// ── 메뉴 줄(48 흰 칸 · 아이콘 32 · 글 13) ──

@Composable
private fun PupMenuRow(e: PupEconomy, now: Long, extras: PupRoomExtras, onPile: () -> Unit, onAttend: () -> Unit, onMissions: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
        when (val pile = PupPileCell.of(e, now)) {
            is PupPileCell.Ready -> MenuCell(PupIcon.BALL, stringResource(R.string.pup_pill_pile, pile.n), null, false, "pup-menu-pile", onPile)
            is PupPileCell.Wait -> MenuCell(PupIcon.BALL, stringResource(R.string.pup_next_ball), pupClock(pile.leftMs), false, "pup-menu-pile", null, dim = false)
            PupPileCell.Done -> MenuCell(PupIcon.BALL, stringResource(R.string.pup_pile_done), null, false, "pup-menu-pile", null, dim = true)
        }
        MenuCell(PupIcon.GIFT, stringResource(R.string.pup_pill_attend), null, false, "pup-menu-attend",
            if (e.attendClaimed) null else onAttend, dim = e.attendClaimed)
        MenuCell(PupIcon.CLIPBOARD, stringResource(R.string.pup_pill_missions), null, e.missionDot, "pup-menu-missions", onMissions)
        extras.onQuests?.let { MenuCell(PupIcon.MEDAL, stringResource(R.string.pup_pill_quests), null, extras.questDot, "pup-menu-quests", it) }
        extras.onDeco?.let { MenuCell(PupIcon.SCARF, stringResource(R.string.pup_pill_deco), null, extras.decoDot, "pup-menu-deco", it) }
    }
}

@Composable
private fun MenuCell(icon: PupIcon, label: String, sub: String?, dot: Boolean, tag: String, onClick: (() -> Unit)?, dim: Boolean = false) {
    val p = pupPalette()
    Column(
        Modifier.width(68.dp).clip(RoundedCornerShape(12.dp)).then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box {
            Box(Modifier.pupTile(p, 48.dp), contentAlignment = Alignment.Center) { PupIconArt(icon, 32.dp, dim = dim) }
            if (dot) Box(Modifier.align(Alignment.TopEnd).offset(x = 3.dp, y = (-3).dp).size(9.dp).clip(CircleShape).background(p.blue))
        }
        Spacer(Modifier.size(4.dp))
        PupFitText(label, if (dim) p.sub else p.text, 13.sp, FontWeight.Bold, min = 9.sp, align = TextAlign.Center)
        if (sub != null) Text(sub, color = p.text, fontSize = 11.sp, fontFamily = com.stepup.android.ui.theme.NumberFont)
    }
}

// ── 아래 카드 ──

@Composable
internal fun PupBottomCard(
    e: PupEconomy,
    offline: Boolean,
    busy: Boolean,
    walked: Boolean,
    onGiftSlot: () -> Unit,
    onName: () -> Unit,
    onPill: (PupPill.Kind) -> Unit,
) {
    val p = pupPalette()
    val context = LocalContext.current
    Column(
        Modifier.navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp).fillMaxWidth()
            .pupCard(p).padding(18.dp).testTag("pup-card"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(64.dp).clip(RoundedCornerShape(16.dp)).background(p.fill).clickable(onClick = onGiftSlot).testTag("pup-gift-slot"), contentAlignment = Alignment.Center) {
                PupIconArt(giftIcon(e.gift), 44.dp)
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                val title = if (e.stage <= 0) stringResource(R.string.pup_stage0_play)
                else stringResource(pupStageName(e.stage)) + " " + e.name.orEmpty()
                Text(title.trim(), color = p.text, fontSize = 20.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.clickable(onClick = onName).testTag("pup-name"))
                Spacer(Modifier.size(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PupGaugeBar(e.gauge.pct, Modifier.weight(1f).semantics { contentDescription = context.getString(R.string.pup_a11y_gauge, e.gauge.pct) })
                    Spacer(Modifier.width(12.dp))
                    PupPercent(e.gauge.pct, p.text)
                }
            }
        }
        Spacer(Modifier.size(12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            PupBowls(e.bowl, Modifier.semantics { contentDescription = context.getString(R.string.pup_a11y_bowl, e.bowl) })
            Spacer(Modifier.width(10.dp))
            StatusText(stringResource(statusText(PupStatusLine.of(e, offline, walked))), p.sub)
        }
        if (e.accountNew) {
            pupDateTime(context, e.accountReadyAt)?.let {
                Spacer(Modifier.size(6.dp))
                Text(stringResource(R.string.pup_wait_until, it), color = p.sub, fontSize = 13.sp)
            }
        }
        Spacer(Modifier.size(14.dp))
        val b = PupButtons.of(e, offline, busy)
        if (b.eat == null) {
            PupWideButton(stringResource(R.string.pup_grad_btn), enabled = b.play.enabled, tag = "pup-pill-graduate") { onPill(b.play.kind) }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                PillOf(b.eat, e, Modifier.weight(1f), onPill)
                PillOf(b.play, e, Modifier.weight(1f), onPill)
            }
        }
    }
}

@Composable
private fun PillOf(pill: PupPill, e: PupEconomy, modifier: Modifier, onPill: (PupPill.Kind) -> Unit) {
    val sub = when (pill.kind) {
        PupPill.Kind.EAT, PupPill.Kind.EAT_NONE, PupPill.Kind.EAT_FULL -> stringResource(R.string.pup_eat_sub, e.food)
        PupPill.Kind.PLAY, PupPill.Kind.PLAY_NONE -> stringResource(R.string.pup_play_sub, e.ball)
        else -> null
    }
    val icon = when (pill.kind) {
        PupPill.Kind.EAT, PupPill.Kind.EAT_NONE, PupPill.Kind.EAT_FULL -> PupIcon.FOOD
        PupPill.Kind.GO_RUN -> null
        else -> PupIcon.BALL
    }
    PupPillButton(stringResource(pillTitle(pill.kind)), sub, icon, pill.blue, pill.enabled, modifier, tag = "pup-pill-${pill.kind.name.lowercase()}") {
        onPill(pill.kind)
    }
}

@Composable
private fun StatusText(text: String, color: androidx.compose.ui.graphics.Color) =
    Text(text, color = color, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("pup-status"))
