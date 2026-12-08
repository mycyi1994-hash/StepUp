package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupAlbum
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupGift
import com.stepup.android.domain.PupGraduated
import com.stepup.android.domain.PupReward
import com.stepup.android.domain.PupRewardKind
import com.stepup.android.ui.screens.items.itemArt
import kotlinx.coroutines.launch
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/*
 * 성장 무대와 기록: 단계 오름(P-19) · 졸업(P-20) — 파란 무대, 자라는 길(P-37) · 이름 바꾸기(P-04) · 앨범(P-21).
 */

/** 졸업 무대가 떠 있는 동안 입구가 새 시즌 화면으로 바꾸지 않게 잡아 둔다 */
internal object PupStageHold {
    var graduating by mutableStateOf(false)
}

/** 보상 그림 — 아이템은 가방 그림, 상자는 상자 아이콘 */
@Composable
internal fun RewardArt(kind: PupRewardKind?, size: Dp) {
    when (kind) {
        is PupRewardKind.Item -> Image(painterResource(itemArt(kind.kind)), null, Modifier.size(size))
        is PupRewardKind.Box -> PupIconArt(PupIcon.BOX, size)
        null -> PupIconArt(PupIcon.GIFT, size)
    }
}

// ── P-19 단계 오름 ──

@Composable
internal fun PupStageUpScreen(e: PupEconomy, newRewards: List<PupReward>, onDone: () -> Unit) {
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val names = rewardNames()
    val stage = e.stage.coerceIn(1, 7)
    LaunchedEffect(stage) { fx.cue(PupCue.LEVEL_UP, stage); fx.haptic("levelup") }
    val reward = newRewards.firstOrNull { it.stage == stage } ?: newRewards.lastOrNull()
    val planned = e.rewards.firstOrNull { it.stage == stage }
    PupRayStage(Modifier.testTag("pup-stageup")) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.height(64.dp))
            Text(stringResource(R.string.pup_stageup_t, stringResource(pupStageName(stage))), color = Color.White, fontSize = 22.sp,
                fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                // 로티 뷰는 1080 캔버스 전체 — 단계마다 자세 높이가 달라 자세가 약 250dp 가 되게 뷰를 키운다(시안 P-19)
                val geo = PupStageGeo.of(stage)
                PupDog(stage, "levelup", Modifier.requiredSize((250f * geo.lottie / geo.poseH).dp), onMarker = { fx.marker(it, stage) })
            }
            val line = when {
                reward?.kind != null -> context.getString(R.string.pup_stageup_reward, names(reward.kind))
                e.accountNew && planned?.kind != null -> pupDateTime(context, e.accountReadyAt)?.let { context.getString(R.string.pup_wait_until, it) }
                else -> null
            }
            if (line != null) {
                Row(Modifier.fillMaxWidth().pupCard(pupPalette()).padding(16.dp).testTag("pup-stageup-reward"), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(56.dp).clip(RoundedCornerShape(14.dp)).background(pupPalette().fill), contentAlignment = Alignment.Center) {
                        RewardArt((reward ?: planned)?.kind, 40.dp)
                    }
                    Spacer(Modifier.width(14.dp))
                    Text(line, color = pupPalette().text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
                Spacer(Modifier.height(18.dp))
            }
            PupWhitePill(stringResource(R.string.pup_ok), tag = "pup-stageup-ok", onClick = onDone)
        }
    }
}

// ── P-20 졸업 ──

@Composable
internal fun PupGraduateScreen(e: PupEconomy, onDone: () -> Unit) {
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val scope = rememberCoroutineScope()
    val repo = ServiceLocator.pup
    var result by remember { mutableStateOf<PupGraduated?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val name = e.name.orEmpty()
    LaunchedEffect(Unit) { PupStageHold.graduating = true; fx.cue(PupCue.GRADUATE, 7); fx.haptic("graduate") }
    // 뒤로 나가도 다음 방문이 새 시즌 길로 가게
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { PupStageHold.graduating = false } }
    fun take() {
        busy = true; failed = false
        scope.launch {
            val r = repo.graduate()
            busy = false
            val v = (r as? PupCall.Ok)?.value
            when {
                v?.ok == true -> { result = v.graduated ?: PupGraduated(e.gift, e.giftRewardPlanned, true, false); fx.cue(PupCue.GIFT) }
                v?.reason == "done" -> result = PupGraduated(e.gift, e.giftRewardPlanned, true, false)
                else -> { failed = true; fx.haptic("error") }
            }
        }
    }
    PupRayStage(Modifier.testTag("pup-graduate")) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.height(64.dp))
            Text(pupJosa(context, context.getString(R.string.pup_grad_t, name), name), color = Color.White, fontSize = 22.sp,
                fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            val got = result
            if (got == null) Text(stringResource(R.string.pup_grad_s), color = Color.White.copy(alpha = .85f), fontSize = 15.sp, modifier = Modifier.padding(top = 4.dp))
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    // 로티 뷰는 1080 캔버스 전체 — 자세는 그 절반쯤이라 뷰를 크게(시안 P-20 의 강아지 크기)
                    PupDog(7, if (got == null) "gift" else "idle_loop", Modifier.requiredSize(if (got == null) 500.dp else 420.dp), loop = got != null,
                        onMarker = { fx.marker(it, 7) })
                }
            }
            if (got != null) {
                val (t, s, icon) = graduateCard(context, got)
                Column(Modifier.fillMaxWidth().pupCard(pupPalette()).padding(20.dp).testTag("pup-graduate-card"), horizontalAlignment = Alignment.CenterHorizontally) {
                    PupIconArt(icon, 72.dp)
                    Spacer(Modifier.height(12.dp))
                    Text(t, color = pupPalette().text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
                    Text(s, color = pupPalette().sub, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
                }
                Spacer(Modifier.height(18.dp))
                PupWhitePill(stringResource(R.string.pup_grad_album), tag = "pup-graduate-album") { PupStageHold.graduating = false; onDone() }
            } else {
                if (failed) Text(stringResource(R.string.pup_action_fail), color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(bottom = 10.dp))
                PupWhitePill(stringResource(R.string.pup_grad_btn), busy = busy, tag = "pup-graduate-take", onClick = ::take)
            }
        }
    }
}

private fun graduateCard(context: android.content.Context, g: PupGraduated): Triple<String, String, PupIcon> {
    if (g.substituted) {
        val giftName = when (g.gift) {
            PupGift.BOX -> context.getString(R.string.pup_gift_box_t)
            PupGift.PACK -> context.getString(R.string.pup_gift_pack_t)
            else -> context.getString(if (g.reward?.contains("CROWN") != false) R.string.pup_gift_crown_t else R.string.pup_gift_set_t)
        }
        return Triple(context.getString(R.string.pup_grad_sub_t), context.getString(R.string.pup_grad_sub_s, giftName), PupIcon.FOOD)
    }
    return when (g.gift) {
        PupGift.BOX -> Triple(context.getString(R.string.pup_grad_box_t), context.getString(R.string.pup_grad_box_s), PupIcon.BOX)
        PupGift.PACK -> Triple(context.getString(R.string.pup_grad_pack_t), context.getString(R.string.pup_grad_pack_s), PupIcon.PACK)
        else -> if (g.reward == null || g.reward.contains("CROWN")) {
            Triple(context.getString(R.string.pup_grad_crown_t), context.getString(R.string.pup_grad_crown_s), PupIcon.CROWN)
        } else {
            Triple(context.getString(R.string.pup_grad_set_t), context.getString(R.string.pup_grad_set_s), PupIcon.SCARF)
        }
    }
}

// ── P-37 자라는 길 ──

@Composable
internal fun PupStagesSheet(e: PupEconomy, onClose: () -> Unit, onRename: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    // 불러오는 중(P37_loading) — 단계 기록이 아직 없으면 한 번 다시 읽는 동안 빈 줄
    var loading by remember { mutableStateOf(e.stage > 0 && e.stagesReached.isEmpty()) }
    LaunchedEffect(Unit) {
        if (loading) { runCatching { ServiceLocator.pup.refresh() }; loading = false }
    }
    PupSheet(stringResource(R.string.pup_stages_t), onClose, tag = "pup-stages") {
        Row(Modifier.fillMaxWidth().clickable(onClick = onRename).padding(vertical = 10.dp).testTag("pup-rename"), verticalAlignment = Alignment.CenterVertically) {
            Text(e.name.orEmpty(), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            Icon(Icons.Outlined.Edit, stringResource(R.string.pup_rename_t), tint = p.sub, modifier = Modifier.size(22.dp))
        }
        HorizontalDivider(color = p.fill)
        if (loading) {
            Column(Modifier.padding(top = 6.dp).testTag("pup-stages-loading")) { repeat(7) { StageSkeleton() } }
            return@PupSheet
        }
        // 가입 24시간 전(P37_wait) — 받을 단계 선물이 있는 지금 단계 줄 아래에 한 줄
        val waitLine = if (e.accountNew) pupDateTime(context, e.accountReadyAt)?.let { stringResource(R.string.pup_wait_until, it) } else null
        Column(Modifier.heightIn(max = 560.dp).verticalScroll(rememberScrollState()).padding(top = 6.dp)) {
            for (k in 1..7) {
                val reached = e.stagesReached.firstOrNull { it.stage == k }
                val current = k == e.stage
                val met = reached != null || k <= e.stage
                val known = met || k == e.stage + 1
                val reward = e.rewards.firstOrNull { it.stage == k }
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(RoundedCornerShape(16.dp))
                        .then(if (current) Modifier.border(2.dp, p.blue, RoundedCornerShape(16.dp)) else Modifier)
                        .padding(horizontal = 10.dp, vertical = 8.dp).testTag("pup-stage-$k"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
                        // 아직 만나지 않은 단계는 회색 실루엣(시안 P-37)
                        PupDog(k, "idle_loop", Modifier.fillMaxSize().then(if (met) Modifier else Modifier.pupSilhouette(p.fill)).testTag(if (met) "pup-stage-dog-$k" else "pup-stage-shadow-$k"))
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(if (known) stringResource(pupStageName(k)) else "?", color = if (known) p.text else p.faint, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                        val sub = when {
                            current && waitLine != null && reward?.kind != null && !reward.got -> waitLine
                            else -> reached?.let { r -> pupDate(context, r.at)?.let { stringResource(R.string.pup_stages_reached, it) } }
                        }
                        sub?.let { Text(it, color = p.sub, fontSize = 13.sp, modifier = if (it == waitLine) Modifier.testTag("pup-stages-wait") else Modifier) }
                    }
                    if (reward?.kind != null) Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) { RewardArt(reward.kind, 34.dp) }
                    else if (k == 7) PupIconArt(giftIcon(e.gift), 34.dp)
                }
            }
            // 지금 단계에 받을 선물이 없으면(1단계 등) 맨 아래에 한 줄
            val shownInRow = e.rewards.firstOrNull { it.stage == e.stage }?.let { it.kind != null && !it.got } == true
            if (waitLine != null && !shownInRow) {
                Text(waitLine, color = p.sub, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp).testTag("pup-stages-wait"))
            }
        }
    }
}

@Composable
private fun StageSkeleton() {
    val p = pupPalette()
    Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(p.fill))
        Spacer(Modifier.width(14.dp))
        Box(Modifier.weight(1f).height(14.dp).clip(RoundedCornerShape(7.dp)).background(p.fill))
        Spacer(Modifier.width(40.dp))
        Box(Modifier.size(32.dp).clip(RoundedCornerShape(10.dp)).background(p.fill))
    }
}

/** 그린 것을 한 색 실루엣으로(투명한 곳은 그대로) */
internal fun Modifier.pupSilhouette(color: Color): Modifier = drawWithContent {
    val paint = androidx.compose.ui.graphics.Paint().apply {
        colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(color, androidx.compose.ui.graphics.BlendMode.SrcIn)
    }
    drawIntoCanvas { canvas ->
        canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), paint)
        drawContent()
        canvas.restore()
    }
}

// ── P-04 이름 바꾸기 ──

@Composable
internal fun PupRenameScreen(e: PupEconomy, onBack: () -> Unit, onDone: () -> Unit) {
    val repo = ServiceLocator.pup
    val fx = LocalPupFx.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<Int?>(null) }
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    Box(Modifier.fillMaxSize().testTag("pup-rename-screen")) {
        PupNameScreen(
            title = stringResource(R.string.pup_rename_t), button = stringResource(R.string.pup_rename_btn),
            initial = e.name.orEmpty(), serverError = error, busy = busy, stage = e.stage.coerceAtLeast(1),
            onBack = onBack,
            onSave = { n ->
                busy = true
                scope.launch {
                    val r = repo.rename(n)
                    busy = false
                    val v = (r as? PupCall.Ok)?.value
                    when {
                        v?.ok == true -> { fx.cue(PupCue.NAME); onDone() }
                        v != null -> { error = nameReason(v.reason) }
                        else -> { error = R.string.pup_save_fail }
                    }
                }
            },
        )
    }
}

// ── P-21 앨범 ──

@Composable
fun PupAlbumScreen(onBack: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val repo = ServiceLocator.pup
    val e by repo.economy.collectAsStateWithLifecycle()
    var album by remember { mutableStateOf<PupAlbum?>(null) }
    var failed by remember { mutableStateOf(false) }
    var reload by remember { mutableIntStateOf(0) }
    LaunchedEffect(reload) {
        failed = false
        when (val r = repo.album()) {
            is PupCall.Ok -> album = r.value
            else -> failed = true
        }
    }
    Column(Modifier.fillMaxSize().background(p.page).testTag("pup-album-screen")) {
        PupHeader(stringResource(R.string.pup_album), onBack)
        val a = album
        when {
            a == null && failed -> Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                Text(stringResource(R.string.pup_load_fail), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(16.dp))
                PupWideButton(stringResource(R.string.pup_retry), blue = false, tag = "pup-album-retry") { reload++ }
            }
            a == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { com.stepup.android.ui.components.StepUpSpinner(color = p.blue) }
            else -> Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding()) {
                // 배지(1 · 3 · 5마리)
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    listOf(1 to R.string.pup_badge_1, 3 to R.string.pup_badge_3, 5 to R.string.pup_badge_5).forEach { (n, label) ->
                        val on = a.seasonsDone >= n
                        Column(Modifier.weight(1f).pupCard(p, 16.dp).padding(vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            PupIconArt(PupIcon.MEDAL, 36.dp, dim = !on)
                            Text(stringResource(label), color = if (on) p.text else p.faint, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
                val now = e
                if (now != null && !now.needSeason) {
                    AlbumCard(stringResource(R.string.pup_album_now), now.name.orEmpty(), now.stage.coerceIn(1, 7), emptyList())
                }
                val done = a.seasons.filter { it.graduatedAt != null }
                if (done.isEmpty()) {
                    Text(stringResource(R.string.pup_album_empty), color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 40.dp).testTag("pup-album-empty"))
                }
                done.forEachIndexed { i, s ->
                    val days = runCatching {
                        val from = java.time.LocalDate.parse(s.startedAt!!.take(10))
                        val to = java.time.LocalDate.parse(s.graduatedAt!!.take(10))
                        (java.time.temporal.ChronoUnit.DAYS.between(from, to) + 1).toString()
                    }.getOrNull()
                    AlbumCard(
                        stringResource(R.string.pup_album_nth, done.size - i), s.name.orEmpty(), 7,
                        listOfNotNull(
                            days?.let { stringResource(R.string.pup_album_days) to it },
                            s.giftReward?.let { stringResource(R.string.pup_album_gift) to giftRewardName(context, it) },
                            stringResource(R.string.pup_album_plays) to s.plays.toString(),
                            stringResource(R.string.pup_album_pets) to s.petDays.toString(),
                        ),
                    )
                }
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}

private fun giftRewardName(context: android.content.Context, reward: String): String = when {
    reward.contains("BOX") -> context.getString(R.string.pup_gift_box_t)
    reward.contains("PACK") -> context.getString(R.string.pup_gift_pack_t)
    reward.contains("CROWN") -> context.getString(R.string.pup_gift_crown_t)
    reward.contains("FOOD") -> context.getString(R.string.pup_gift_deco_none_t)
    else -> context.getString(R.string.pup_gift_set_t)
}

@Composable
private fun AlbumCard(label: String, name: String, stage: Int, rows: List<Pair<String, String>>) {
    val p = pupPalette()
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).pupCard(p, 18.dp).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(84.dp).clip(RoundedCornerShape(14.dp)).background(p.stage(stage))) { PupDog(stage, "idle_loop", Modifier.fillMaxSize()) }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(label, color = p.sub, fontSize = 13.sp)
            Text(name, color = p.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            rows.forEach { (k, v) ->
                Row(Modifier.fillMaxWidth().padding(top = 2.dp)) {
                    Text(k, color = p.sub, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text(v, color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}
