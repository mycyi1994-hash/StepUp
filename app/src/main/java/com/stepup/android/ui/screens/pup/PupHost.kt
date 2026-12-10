package com.stepup.android.ui.screens.pup

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.ui.components.StepUpSpinner
import com.stepup.android.ui.theme.StepUpColors

/*
 * 스댕이 키우기 입구 판단(기획서 25.2 · P-01 · P-30 ~ P-33 · P-36).
 * 서버가 새 경제(0140)를 켰으면(economy) 키우기 방 · 처음 시작, 0140 이 없거나(PGRST202 · 404) 새 경제를 껐으면 0129 화면(PupScreen),
 * 로그아웃이면 로그인 안내, 읽지 못했으면 다시 시도, 서버가 스댕이를 껐으면 쉬는 중.
 */

/** 스댕이 화면에서 나갈 곳 — StepUpRoot 가 채운다 */
data class PupNav(
    val back: () -> Unit,
    val intro: () -> Unit,
    val introDone: () -> Unit,
    val album: () -> Unit,
    val run: () -> Unit,
    val together: () -> Unit,
    val homeSteps: () -> Unit,
    val shoes: () -> Unit,
)

/** 꾸미기 · 도전 과제 · 이번 주 도장 · 친구 방(1-b, C 갈래)이 키우기 방에 끼울 자리 — 없으면 그 칸을 숨긴다 */
data class PupRoomExtras(
    val onQuests: (() -> Unit)? = null,
    val questDot: Boolean = false,
    val onDeco: (() -> Unit)? = null,
    val decoDot: Boolean = false,
    /** 방 그림 위 층(꾸미기 · 테마 · 소품) — 판 좌표 이동값을 받는다 */
    val layer: (@Composable (shift: androidx.compose.ui.unit.Dp) -> Unit)? = null,
    /** 시트 자리(도장 · 도전 과제 · 꾸미기 시트를 그 갈래가 띄운다) */
    val overlay: (@Composable () -> Unit)? = null,
    /** 방 그림 바로 위(살아 있는 물건 아래) — 방 테마 · 방 색 · 뒤 소품(30.1 · 14.4) */
    val backdrop: (@Composable (shift: androidx.compose.ui.unit.Dp) -> Unit)? = null,
    /** 강아지 앞 — 앞에 놓인 소품 · 소품 누르는 곳 */
    val front: (@Composable (shift: androidx.compose.ui.unit.Dp) -> Unit)? = null,
    /** 소품 행동(30.3 · 30.6) 동안 강아지가 할 클립 — null 이면 방이 고른 클립 */
    val dogClip: String? = null,
    /** [dogClip] 이 스스로 한 행동이다(소리를 autonomous 길로) */
    val autonomous: Boolean = false,
    /** [dogClip] 한 번이 끝났다 */
    val onDogEnd: (() -> Unit)? = null,
    /** 강아지를 만졌다(자율 행동 멈춤 시계를 처음부터) */
    val onTouch: (() -> Unit)? = null,
    /** 방 위에 팝업 · 시트 · 연출이 떠 있는가(떠 있으면 자율 행동을 쉰다) */
    val onCovered: ((Boolean) -> Unit)? = null,
    /** 오늘 미션 시트 맨 아래 줄(이번 주 도장 입구) — 미션 시트를 닫는 함수를 받는다 */
    val missionFooter: (@Composable (close: () -> Unit) -> Unit)? = null,
)

val LocalPupRoomExtras = androidx.compose.runtime.staticCompositionLocalOf { PupRoomExtras() }

private enum class HostLoad { LOADING, READY, SIGN_IN, FAILED }

@Composable
fun PupHost(nav: PupNav) {
    val repo = ServiceLocator.pup
    val state by repo.state.collectAsStateWithLifecycle()
    val economy by repo.economy.collectAsStateWithLifecycle()
    val missing by repo.missing.collectAsStateWithLifecycle()
    val economyMissing by repo.economyMissing.collectAsStateWithLifecycle()
    var load by remember { mutableStateOf(if (state != null) HostLoad.READY else HostLoad.LOADING) }
    var reload by remember { mutableIntStateOf(0) }
    var retrying by remember { mutableStateOf(false) }
    LaunchedEffect(reload) {
        load = when (repo.refresh()) {
            is PupCall.Ok, PupCall.Missing -> HostLoad.READY
            PupCall.SignIn -> HostLoad.SIGN_IN
            PupCall.Failed -> if (repo.state.value != null) HostLoad.READY else HostLoad.FAILED
        }
        retrying = false
    }
    val e = economy
    when {
        load == HostLoad.SIGN_IN -> PupStatusScreen(nav.back, PupStatus.SIGN_IN) { nav.back() }
        load == HostLoad.FAILED -> PupStatusScreen(nav.back, PupStatus.FAILED, busy = retrying) { retrying = true; reload++ }
        load == HostLoad.LOADING -> PupLoadingScreen(nav.back)
        e != null && e.economy && !e.holdout -> PupFxProvider(night = e.night, soundLead = e.client.soundLead, stage = e.stage) {
            // 꾸미기(C1)가 바깥 — 도전 · 도장(C2)이 그 값을 이어 받아 더한다
            if (e.needSeason && !PupStageHold.graduating) PupIntroContent(e, onBack = nav.back, onDone = {}) else PupDecoRoom(e) { PupMoreRoom(e) { PupRoomScreen(e, nav) } }
        }
        // 0140 이 없다 · 새 경제를 껐다 → 0129 화면(P-36)
        missing || economyMissing || state?.on == true -> PupScreen(onBack = nav.back)
        else -> PupStatusScreen(nav.back, PupStatus.OFF) { nav.back() }
    }
}

/** 처음 시작 길(Routes.PUP_INTRO) — 키우기 방에서 새 시즌으로 올 때 */
@Composable
fun PupIntroFlow(nav: PupNav) {
    val e by ServiceLocator.pup.economy.collectAsStateWithLifecycle()
    val now = e
    if (now == null) PupLoadingScreen(nav.back) else PupFxProvider(night = now.night, soundLead = now.client.soundLead, stage = now.stage) { PupIntroContent(now, onBack = nav.back, onDone = nav.introDone) }
    LaunchedEffect(now?.needSeason) { if (now != null && !now.needSeason) nav.introDone() }
}

enum class PupStatus { SIGN_IN, FAILED, OFF }

/** P-30 · P-31 · P-32 — 방 그림(흐리게) 위 아래 카드 한 장 */
@Composable
fun PupStatusScreen(onBack: () -> Unit, status: PupStatus, busy: Boolean = false, onAction: () -> Unit) {
    val p = pupPalette()
    val dark = StepUpColors.dark
    Box(Modifier.fillMaxSize().testTag("pup-status-${status.name.lowercase()}")) {
        val grey = status == PupStatus.FAILED
        Box(Modifier.fillMaxSize().then(if (grey) Modifier.greyed() else Modifier)) {
            PupRoomLayer(stage = 1, dark = dark, night = false, items = PupRoomItems()) { m ->
                if (status != PupStatus.FAILED) PupDog(1, if (status == PupStatus.OFF) "sleep_loop" else "idle_loop", m, loop = true)
            }
        }
        PupHeader(stringResource(R.string.pup_title), onBack, onPhoto = true)
        Column(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp).fillMaxWidth()
                .pupCard(p).padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val (title, sub, button, blue) = when (status) {
                PupStatus.SIGN_IN -> Quad(R.string.pup_signin_t, null, R.string.pup_signin_btn, true)
                PupStatus.FAILED -> Quad(R.string.pup_load_fail, null, R.string.pup_retry, false)
                PupStatus.OFF -> Quad(R.string.pup_off_t, R.string.pup_off_s, R.string.pup_ok, true)
            }
            Text(stringResource(title), color = p.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
            if (sub != null) Text(stringResource(sub), color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
            PupSpacer(18.dp)
            PupWideButton(stringResource(button), blue = blue, busy = busy, tag = "pup-status-action", onClick = onAction)
        }
    }
}

private data class Quad(val a: Int, val b: Int?, val c: Int, val d: Boolean)

/** P-07 불러오는 중 — 방 바탕에 빈 카드 · 돌림 */
@Composable
fun PupLoadingScreen(onBack: () -> Unit) {
    val p = pupPalette()
    Box(Modifier.fillMaxSize().testTag("pup-loading")) {
        PupRoomLayer(stage = 1, dark = StepUpColors.dark, night = false, items = PupRoomItems()) { }
        PupHeader(stringResource(R.string.pup_title), onBack, onPhoto = true)
        Box(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 20.dp).padding(bottom = 24.dp).fillMaxWidth()
                .pupCard(p).padding(40.dp),
            contentAlignment = Alignment.Center,
        ) { StepUpSpinner(Modifier.padding(4.dp), color = p.blue) }
    }
}

/** 흑백 · 옅게(불러오기 실패 · 인터넷 끊김) */
fun Modifier.greyed(): Modifier = this.drawWithGrey()

private fun Modifier.drawWithGrey(): Modifier = this.drawWithContent {
    val paint = androidx.compose.ui.graphics.Paint().apply {
        colorFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })
        alpha = .8f
    }
    drawContext.canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), paint)
    drawContent()
    drawContext.canvas.restore()
}

/** 인터넷이 되는가(시스템 망 상태 — 처음엔 지금 값) */
@Composable
fun rememberOnline(): Boolean {
    LocalPupOnline.current?.let { return it }
    val context = LocalContext.current
    var online by remember { mutableStateOf(isOnline(context)) }
    DisposableEffect(context) {
        val manager = context.getSystemService(ConnectivityManager::class.java)
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) { online = true }
            override fun onLost(network: Network) { online = isOnline(context) }
        }
        runCatching { manager?.registerDefaultNetworkCallback(callback) }
        onDispose { runCatching { manager?.unregisterNetworkCallback(callback) } }
    }
    return online
}

/** 연결 상태를 정해 둘 때(화면 캡처 · 기기 검사) — null 이면 폰의 연결을 본다 */
val LocalPupOnline = androidx.compose.runtime.staticCompositionLocalOf<Boolean?> { null }

private fun isOnline(context: Context): Boolean {
    val manager = context.getSystemService(ConnectivityManager::class.java) ?: return true
    val network = manager.activeNetwork ?: return false
    val caps = runCatching { manager.getNetworkCapabilities(network) }.getOrNull() ?: return true
    return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
}

/**
 * pup_me · pup_visit 답이 바뀔 때마다(방이 보이는 동안) 그림 묶음을 맞춘다(25.10) — 지금 단계 묶음, 게이지 70% 넘으면 다음 단계, 고른 성격.
 * 받는 판(client.assets_version)은 애니메이션 갈래의 PupAssetStore 가 받는 문으로 먼저 알린다(합칠 때 setAssetsVersion 한 줄이 여기 앞에 든다).
 */
internal fun pupSyncAssets(context: Context, e: com.stepup.android.domain.PupEconomy) {
    com.stepup.android.ui.screens.pup.anim.PupAssetStore.setAssetsVersion(context, e.client.assetsVersion)
    com.stepup.android.ui.screens.pup.anim.PupAssetStore.ensure(context, e.stage.coerceIn(1, 7), e.gauge.pct, e.persona)
}
