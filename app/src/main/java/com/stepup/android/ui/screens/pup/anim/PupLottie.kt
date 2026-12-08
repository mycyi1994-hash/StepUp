package com.stepup.android.ui.screens.pup.anim

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.airbnb.lottie.LottieComposition
import com.airbnb.lottie.compose.LottieAnimation
import com.airbnb.lottie.compose.LottieConstants
import com.airbnb.lottie.compose.rememberLottieAnimatable
import com.stepup.android.ui.experience.LocalMotion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext

/**
 * 스댕이 로티 설정(화면이 넣는다). [soundLead] = pup_me.client.sound_lead(0 ~ 3, 기본 1),
 * [night] 면 밤 느림 × 0.85(성격 speed 위에 곱한다 — 기획서 23장).
 */
data class PupAnimConfig(val soundLead: Int = PupMarkerClock.DEFAULT_LEAD, val night: Boolean = false) {
    companion object { const val NIGHT_SLOW = 0.85f }
}

val LocalPupAnimConfig = staticCompositionLocalOf { PupAnimConfig() }

/** 입힌 소품 이름들(꾸미기 — [PupDress]). 비어 있으면 입히지 않는다 */
val LocalPupDress = staticCompositionLocalOf { emptyList<String>() }

/** 내 색(pup_me look.color — BLUE · SKY · MINT · YELLOW · PINK · PURPLE). 리본 · 소품 그림만 바꾼다([PupMyColor]) */
val LocalPupColor = staticCompositionLocalOf { PupMyColor.BASE }

/**
 * 스댕이 로티 한 동작(기획서 25.1 · 23장). [stage] 1 ~ 7, [action] 은 03_애니메이션 manifest 의 id
 * (idle_loop · eat · play · touch · levelup …). 그 단계 파일이 아직 없으면 가장 가까운 아래 단계 판,
 * 그것도 없으면 그 단계 idle_loop(25.10). [persona] 는 고른 성격(없으면 기본 파일).
 * [onMarker] 는 파일 marker(소리 · 진동 큐) 이름, [onEnd] 는 loop=false 일 때 한 번 끝났을 때.
 *
 * 이 파일은 공용 계약이다 — 구현은 애니메이션 갈래가 채운다. 서명은 바꾸지 않는다.
 *
 * 구현 메모:
 * - [onMarker] 로 오는 이름은 파일 그대로("sfx:PupCall.1:0", "hap:Card", "ui:card"). 때는 [PupMarkerClock] 규칙
 *   (소리는 sound_lead 프레임 먼저, 소리 · 진동은 3프레임 넘게 늦으면 버림, ui 는 늘). 소리 · 진동은
 *   `PupFxEngine.marker(이름)` 에 넘기면 난다(sound/PupFxEngine.kt).
 * - 클립이 끝나기 전에 바뀌면 아직 내지 않은 ui 사건(화면 이동 · 하트 · 발자국 빼고)을 차례대로 낸다(31.19.4).
 * - 모션 줄이기([reducedMotion] 또는 앱 · 기기 설정)면 정지 그림(보충 납품 st/p{k}_1 · 내 색 판 — [PupMyColor.stillPaths])을
 *   두고(입은 소품이 있으면 그것이 보이게 그 단계 idle_loop 첫 프레임) 소리 · 진동 marker 와 [onEnd] 는 클립 길이대로 시계로 낸다(25.8).
 *   로티를 읽는 동안에도 같은 정지 그림을 둔다.
 * - 성격 대기(idle_loop 의 성격 판 idle_p_*)는 첫 프레임이 이미 성격 자세라 넘어갈 때 3프레임(100ms) 겹쳐 바꾼다.
 * - 입힌 소품은 [LocalPupDress], 내 색은 [LocalPupColor], 밤 느림 · sound_lead 는 [LocalPupAnimConfig].
 */
@Composable
fun PupLottie(
    stage: Int,
    action: String,
    modifier: Modifier = Modifier,
    persona: String? = null,
    loop: Boolean = false,
    reducedMotion: Boolean = false,
    onMarker: (String) -> Unit = {},
    onEnd: () -> Unit = {},
) {
    val ctx = LocalContext.current.applicationContext
    val cfg = LocalPupAnimConfig.current
    val dress = LocalPupDress.current
    val color = LocalPupColor.current
    val reduced = reducedMotion || LocalMotion.current.reduced
    val installs by PupAssetStore.installs.collectAsState()
    val marker by rememberUpdatedState(onMarker)
    val end by rememberUpdatedState(onEnd)

    val index by produceState<PupAnimIndex?>(null) { value = withContext(Dispatchers.IO) { PupLottieLoader.index(ctx) } }
    val clips = remember(index, stage, action, persona, reduced, installs) {
        val i = index ?: return@remember null
        val avail = { f: String -> PupAssetStore.animAvailable(ctx, i, f) }
        val clip = i.resolve(stage, action, persona, avail) ?: return@remember null
        val still = if (reduced) i.resolve(stage, PupAnimIndex.IDLE, persona, avail) else null
        clip to still
    }
    val clip = clips?.first
    val comp by produceState<LottieComposition?>(null, clip?.file, stage, dress, color) {
        value = clip?.let { c -> withContext(Dispatchers.IO) { PupLottieLoader.load(ctx, c.file, c.stage, dress, color) } }
    }
    // 정지 그림 — 움직임 줄이기에서 입은 소품이 없으면 그림 한 장, 있으면 idle_loop 첫 프레임
    val stillStage = clips?.second?.stage ?: clip?.stage ?: stage
    val stillImage by produceState<ImageBitmap?>(null, stillStage, color, installs) {
        value = withContext(Dispatchers.IO) {
            PupMyColor.stillPaths(stillStage, color).firstNotNullOfOrNull { PupLottieLoader.bitmap(ctx, it) }?.asImageBitmap()
        }
    }
    val useStillImage = reduced && dress.isEmpty() && stillImage != null
    val stillComp by produceState<LottieComposition?>(null, clips?.second?.file, dress, color, useStillImage) {
        value = if (useStillImage) null else clips?.second?.let { c -> withContext(Dispatchers.IO) { PupLottieLoader.load(ctx, c.file, c.stage, dress, color) } }
    }
    val speed = (clip?.speed ?: 1f) * (if (cfg.night) PupAnimConfig.NIGHT_SLOW else 1f)
    val repeat = loop
    // 성격 대기로(에서) 넘어갈 때만 겹쳐 바꾼다
    var lastFile by remember { mutableStateOf<String?>(null) }
    val crossfade = isIdleP(clip?.file) || isIdleP(lastFile)
    SideEffect { lastFile = clip?.file }

    PupClip(
        comp = comp, shown = if (reduced) (if (useStillImage) null else stillComp ?: comp) else comp, still = reduced, speed = speed, loop = repeat,
        soundLead = cfg.soundLead, modifier = modifier, crossfade = crossfade,
        placeholder = stillImage?.takeIf { reduced || comp == null }?.let { img -> { PupStillImage(img, stillStage, Modifier.fillMaxSize()) } },
        onMarker = { marker(it) }, onEnd = { end() },
    )
}

private fun isIdleP(file: String?): Boolean = file?.substringAfterLast('/')?.startsWith("idle_p_") == true

/** 크로스페이드 길이 — 30fps 의 3프레임(성격대기 안내 「2 ~ 4프레임 겹쳐 넘기기」) */
private const val CROSSFADE_MS = 100

/**
 * 정지 그림을 로티 상자 안 그 단계 자리에 둔다 — 발(아래 가운데)이 로티 발 기준점(1080 상자의 540, 900),
 * 높이는 그 단계 포즈 높이(25.6.1 [com.stepup.android.ui.screens.pup.PupStageGeo] poseH / lottie).
 */
@Composable
private fun PupStillImage(img: ImageBitmap, stage: Int, modifier: Modifier) {
    val g = com.stepup.android.ui.screens.pup.PupStageGeo.of(stage)
    BoxWithConstraints(modifier) {
        val box = maxWidth
        val h = box * (g.poseH / g.lottie)
        val w = h * (img.width.toFloat() / img.height.coerceAtLeast(1))
        Image(
            img, null, contentScale = ContentScale.FillBounds,
            modifier = Modifier.wrapContentSize(Alignment.TopStart, unbounded = true)
                .offset(x = box * FOOT_X - w / 2, y = box * FOOT_Y - h).requiredSize(w, h),
        )
    }
}

private const val FOOT_X = 540f / 1080f
private const val FOOT_Y = 900f / 1080f

/**
 * 효과 로티(fx_ball_hop · fx_kibble_pour … — anim/index.json fx). marker 가 없는 파일이라 cues.json frame_cues 의
 * 큐를 여기서 붙여 [onMarker] 로 낸다([FX_CUES]). 모션 줄이기면 그리지 않고 큐 · [onEnd] 만(25.8 — 150ms 페이드는 화면 몫).
 */
@Composable
fun PupFxLottie(
    name: String,
    modifier: Modifier = Modifier,
    variant: String? = null,
    reducedMotion: Boolean = false,
    onMarker: (String) -> Unit = {},
    onEnd: () -> Unit = {},
) {
    val ctx = LocalContext.current.applicationContext
    val cfg = LocalPupAnimConfig.current
    val reduced = reducedMotion || LocalMotion.current.reduced
    val marker by rememberUpdatedState(onMarker)
    val end by rememberUpdatedState(onEnd)
    val comp by produceState<LottieComposition?>(null, name) { value = withContext(Dispatchers.IO) { PupLottieLoader.loadFx(ctx, name) } }
    val cues = remember(name, variant) { fxCues(name, variant) }
    PupClip(
        comp = comp, shown = if (reduced) null else comp, still = reduced, speed = 1f, loop = false,
        soundLead = cfg.soundLead, modifier = modifier, extraMarkers = cues, onMarker = { marker(it) }, onEnd = { end() },
    )
}

/** 효과 로티 큐(cues.json frame_cues — 효과 파일에는 marker 가 없다). [variant] "pick"(받기) · "spawn"(바닥 공 등장) */
fun fxCues(name: String, variant: String?): List<Pair<Float, String>> = when (name) {
    "fx_kibble_pour" -> listOf(0f to "sfx:PupKibble:0")
    "fx_ball_hop" -> if (variant == "spawn") listOf(4f to "sfx:PupBallBounce:0", 9f to "sfx:PupBallBounce:-3.1")
        else listOf(4f to "sfx:PupBallPick:0", 4f to "hap:BallPick")
    "fx_stamp_paw" -> listOf(4f to "sfx:PupStamp:0", 4f to "hap:Stamp")
    "fx_light_burst" -> listOf(5f to "ui:swapLayer")
    else -> emptyList()
}

@Composable
private fun PupClip(
    comp: LottieComposition?,
    shown: LottieComposition?,
    still: Boolean,
    speed: Float,
    loop: Boolean,
    soundLead: Int,
    modifier: Modifier,
    extraMarkers: List<Pair<Float, String>> = emptyList(),
    crossfade: Boolean = false,
    placeholder: (@Composable () -> Unit)? = null,
    onMarker: (String) -> Unit,
    onEnd: () -> Unit,
) {
    val anim = rememberLottieAnimatable()
    val clock = remember(comp, extraMarkers, soundLead) {
        comp?.let { c -> PupMarkerClock(c.markers.map { it.startFrame to it.name } + extraMarkers, soundLead) }
    }
    // 끝나기 전에 바뀌면 남은 상태 ui 사건
    DisposableEffect(clock) {
        onDispose { clock?.pendingUi()?.forEach(onMarker) }
    }
    if (comp != null && clock != null) {
        if (still) {
            LaunchedEffect(comp, clock) {
                val fps = comp.frameRate.coerceAtLeast(1f)
                val frames = comp.durationFrames
                val start = comp.startFrame
                do {
                    clock.reset()
                    val t0 = System.nanoTime()
                    while (isActive) {
                        val f = start + (System.nanoTime() - t0) / 1e9f * fps * speed
                        clock.advance(f.coerceAtMost(start + frames)).forEach(onMarker)
                        if (f >= start + frames) break
                        delay(FRAME_MS)
                    }
                } while (loop && isActive)
                onEnd()
            }
        } else {
            LaunchedEffect(comp, clock) {
                var lastIteration = -1
                snapshotFlow { anim.iteration to anim.progress }.collect { (it, p) ->
                    if (anim.composition !== comp) return@collect
                    if (it != lastIteration) { clock.reset(); lastIteration = it }
                    clock.advance(comp.getFrameForProgress(p)).forEach(onMarker)
                }
            }
            LaunchedEffect(comp) {
                anim.animate(
                    comp,
                    iterations = if (loop) LottieConstants.IterateForever else 1,
                    speed = speed,
                    ignoreSystemAnimationsDisabled = true,
                )
                clock.advance(comp.endFrame).forEach(onMarker)
                onEnd()
            }
        }
    }
    // 겹쳐 바꾸기 — 바뀌기 직전 그림을 그 자리에 두고 100ms 동안 지운다
    var lastShown by remember { mutableStateOf<LottieComposition?>(null) }
    val lastProgress = remember { floatArrayOf(0f) }
    var fadeFrom by remember { mutableStateOf<Pair<LottieComposition, Float>?>(null) }
    val fade = remember { Animatable(0f) }
    LaunchedEffect(shown) {
        val before = lastShown
        lastShown = shown
        if (crossfade && before != null && shown != null && before !== shown) {
            fadeFrom = before to lastProgress[0]
            fade.snapTo(1f)
            fade.animateTo(0f, tween(CROSSFADE_MS))
            fadeFrom = null
        }
    }
    if (shown != null) {
        Box(modifier) {
            LottieAnimation(
                composition = shown,
                progress = { (if (still) 0f else anim.progress).also { if (shown === lastShown) lastProgress[0] = it } },
                modifier = Modifier.fillMaxSize(),
            )
            fadeFrom?.let { (c, p) -> LottieAnimation(composition = c, progress = { p }, modifier = Modifier.fillMaxSize().alpha(fade.value)) }
        }
    } else if (placeholder != null) {
        Box(modifier) { placeholder() }
    } else Box(modifier)
}

private const val FRAME_MS = 16L
