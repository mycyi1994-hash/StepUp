package com.stepup.android.ui.screens.rewards

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import androidx.compose.foundation.background
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.BuildConfig
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.domain.WalletApp
import com.stepup.android.domain.WalletLinkRequest
import com.stepup.android.domain.shortWalletAddress
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.RunCard
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import kotlinx.coroutines.launch

/** 지갑 고르기 창의 단계 */
enum class WalletPickPhase { Pick, Busy, Opened, Copied, Checking, NotYet, Linked, SignIn, Offline, NeedsMfa, Failed }

/**
 * WEB3 지갑 연결(2026-10-18) — GIWA Wallet(맨 위, 준비 중) · MetaMask · OKX Wallet · Rabby Wallet.
 *
 * 지갑을 고르면 서버에서 10분짜리 일회용 확인 번호를 받아 연결 페이지를 그 지갑 앱 안의 브라우저로 연다(서명 한 번).
 * 앱으로 돌아오면 서버에 연결 여부를 다시 물어 붙은 것을 본 뒤에만 "연결했어요"라고 한다.
 * 이미 붙은 지갑을 바꾸는 것(2단계 인증)은 웹 지갑 페이지에서 한다.
 */
@Composable
fun WalletConnectSheet(onDismiss: () -> Unit, onLinked: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var phase by rememberSaveable { mutableStateOf(WalletPickPhase.Pick) }
    var picked by rememberSaveable { mutableStateOf<WalletApp?>(null) }
    // 붙은 지갑 주소(줄인 것) — 서버(my_wallet)가 준 것만. 모르는 지갑이 붙었으면 알아챌 수 있게 "연결했어요"에 보인다
    var linkedAddress by rememberSaveable { mutableStateOf<String?>(null) }

    fun check() {
        phase = WalletPickPhase.Checking
        scope.launch {
            phase = when (val status = ServiceLocator.economyApi.drawStatus()) {
                is ServerResult.Ok -> if (status.value.walletLinked) WalletPickPhase.Linked.also { onLinked() } else WalletPickPhase.NotYet
                is ServerResult.SignInRequired -> WalletPickPhase.SignIn
                else -> WalletPickPhase.Offline
            }
            if (phase == WalletPickPhase.Linked) {
                linkedAddress = (ServiceLocator.economyApi.myWalletAddress() as? ServerResult.Ok)?.value?.let(::shortWalletAddress)
            }
        }
    }

    fun start(app: WalletApp) {
        picked = app
        phase = WalletPickPhase.Busy
        scope.launch {
            phase = when (val reply = ServiceLocator.economyApi.walletLinkChallenge()) {
                is ServerResult.Ok -> {
                    val page = WalletLinkRequest.parse(reply.value)?.pageUrl(BuildConfig.WALLET_LINK_URL)
                    if (page == null) WalletPickPhase.Failed else openWallet(context, app, page)
                }
                is ServerResult.SignInRequired -> WalletPickPhase.SignIn
                is ServerResult.Rejected -> if ("2단계" in reply.reason) WalletPickPhase.NeedsMfa else WalletPickPhase.Failed
                is ServerResult.Retry -> WalletPickPhase.Offline
            }
        }
    }

    // 처음 연결 선물(상급 뽑기 N회) — 블록체인 판에서 서버가 아직 연결한 적이 없다고 할 때만(draw_status gift_on_link). 못 읽으면 칸이 없다
    val firstGift by androidx.compose.runtime.produceState<Int?>(null) {
        if (!BuildConfig.WEB3) return@produceState
        value = runCatching {
            (ServiceLocator.economyApi.drawStatus() as? ServerResult.Ok)?.value?.takeIf { !it.walletLinked }?.giftOnLink
        }.getOrNull()
    }

    // 지갑 앱에 갔다가(멈춤) 돌아오면(다시 시작) 서버에 묻는다 — 지갑 앱을 열자마자는 묻지 않는다
    var leftApp by rememberSaveable { mutableStateOf(false) }
    val lifecycle = androidx.lifecycle.compose.LocalLifecycleOwner.current.lifecycle
    androidx.compose.runtime.DisposableEffect(lifecycle) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            when (event) {
                androidx.lifecycle.Lifecycle.Event.ON_PAUSE ->
                    if (phase == WalletPickPhase.Opened || phase == WalletPickPhase.Copied) leftApp = true
                androidx.lifecycle.Lifecycle.Event.ON_RESUME -> if (leftApp) {
                    leftApp = false
                    check()
                }
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("wallet-connect-sheet")) {
        when (phase) {
            WalletPickPhase.Pick, WalletPickPhase.Busy -> {
                WalletPickContent(
                    gift = firstGift,
                    apps = WalletApp.shown(BuildConfig.WEB3),
                    busy = if (phase == WalletPickPhase.Busy) picked else null,
                    enabled = phase == WalletPickPhase.Pick,
                    onPick = { start(it) },
                )
            }
            WalletPickPhase.Opened, WalletPickPhase.Copied, WalletPickPhase.Checking, WalletPickPhase.NotYet -> {
                val name = picked?.let { walletName(it) }.orEmpty()
                RunSheetText(
                    stringResource(R.string.wc_waiting_title, name),
                    body = stringResource(
                        when (phase) {
                            WalletPickPhase.Copied -> R.string.wc_copied_body
                            WalletPickPhase.NotYet -> R.string.wc_not_yet_body
                            else -> R.string.wc_waiting_body
                        },
                        name,
                    ),
                )
                Spacer(Modifier.height(16.dp))
                RunButton(stringResource(R.string.wc_check), { check() }, Modifier.fillMaxWidth().testTag("wallet-connect-check"),
                    busy = phase == WalletPickPhase.Checking, enabled = phase != WalletPickPhase.Checking)
                Spacer(Modifier.height(10.dp))
                RunButton(stringResource(R.string.wc_other_wallet), { phase = WalletPickPhase.Pick }, Modifier.fillMaxWidth(),
                    kind = RunButtonKind.Secondary)
            }
            WalletPickPhase.Linked -> {
                RunSheetText(stringResource(R.string.wc_linked_title), body = stringResource(R.string.wc_linked_body))
                linkedAddress?.let { address ->
                    Spacer(Modifier.height(12.dp))
                    androidx.compose.material3.Text(
                        stringResource(R.string.wc_linked_address, address),
                        style = runTextStyle(13.sp, runTone().label),
                        modifier = Modifier.fillMaxWidth().testTag("wallet-connect-address"),
                    )
                }
                Spacer(Modifier.height(16.dp))
                RunButton(stringResource(R.string.wc_done), onDismiss, Modifier.fillMaxWidth().testTag("wallet-connect-done"))
            }
            else -> {
                RunSheetText(
                    stringResource(R.string.wc_error_title),
                    body = stringResource(
                        when (phase) {
                            WalletPickPhase.SignIn -> R.string.wc_error_sign_in
                            WalletPickPhase.Offline -> R.string.wc_error_offline
                            WalletPickPhase.NeedsMfa -> R.string.wc_error_mfa
                            else -> R.string.wc_error_failed
                        },
                    ),
                )
                Spacer(Modifier.height(16.dp))
                RunButton(stringResource(R.string.wc_back), { phase = WalletPickPhase.Pick }, Modifier.fillMaxWidth())
            }
        }
    }
}

/**
 * 지갑 고르기(2026-12-01 리디자인 19) — 제목 · (처음 연결 선물 — 블록체인 판에서 서버가 줄 때만) · 지갑 2 × 2 칸.
 * 시트 안의 몸 — 화면 확인(캡처)도 이것을 그린다.
 */
@Composable
internal fun WalletPickContent(gift: Int?, apps: List<WalletApp>, busy: WalletApp?, enabled: Boolean, onPick: (WalletApp) -> Unit) {
    RunSheetText(stringResource(R.string.wc_title))
    if (gift != null && gift > 0) {
        Spacer(Modifier.height(16.dp))
        FirstLinkCard(gift)
    }
    Spacer(Modifier.height(16.dp))
    WalletTiles(apps = apps, busy = busy, enabled = enabled, onPick = onPick)
    Spacer(Modifier.height(8.dp))
}

/** 처음 연결 선물 카드 — 보라 점무늬에 상급 상자 · "처음 연결하면 / 상급 뽑기 N회" */
@Composable
private fun FirstLinkCard(gift: Int) {
    val shape = RoundedCornerShape(26.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 88.dp).then(com.stepup.android.ui.screens.gacha.violetDotsModifier(shape))
            .padding(horizontal = 18.dp, vertical = 12.dp).semantics(mergeDescendants = true) {}.testTag("wallet-first-gift"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        com.stepup.android.ui.screens.gacha.PremiumBoxArt(Modifier.width(110.dp))
        Spacer(Modifier.width(14.dp))
        Column {
            androidx.compose.material3.Text(
                stringResource(R.string.draw_blue_on_first_link), style = runTextStyle(15.sp, Color.White.copy(alpha = .85f), FontWeight.SemiBold),
            )
            com.stepup.android.ui.screens.gacha.NumText(
                stringResource(R.string.sb_premium_n, gift), 26.sp, Color.White, unitSize = 22.sp,
            )
        }
    }
}

/** 지갑 칸 2 × 2 — 로고 · 이름. 준비 중인 지갑은 흐리게 · "준비 중" 칩(누를 수 없다), 여는 중이면 도는 표시 */
@Composable
private fun WalletTiles(apps: List<WalletApp>, busy: WalletApp?, enabled: Boolean, onPick: (WalletApp) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        apps.chunked(2).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                row.forEach { app -> WalletTile(app, busy == app, enabled && app.ready, { onPick(app) }, Modifier.weight(1f)) }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun WalletTile(app: WalletApp, busy: Boolean, enabled: Boolean, onClick: () -> Unit, modifier: Modifier) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Box(
        modifier.heightIn(min = 112.dp).clip(shape).background(c.fillSecondary)
            .then(if (enabled) Modifier.feedbackClickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick) else Modifier)
            .testTag("wallet-option-${app.key}"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.padding(vertical = 14.dp).alpha(if (app.ready) 1f else .45f),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            WalletLogo(app, 56.dp)
            Spacer(Modifier.height(10.dp))
            androidx.compose.material3.Text(walletName(app), style = runTextStyle(17.sp, c.label, FontWeight.SemiBold), maxLines = 1)
        }
        when {
            !app.ready -> androidx.compose.material3.Text(
                stringResource(R.string.wc_soon),
                style = runTextStyle(12.sp, c.secondaryLabel, FontWeight.Bold),
                modifier = Modifier.align(Alignment.TopEnd).padding(10.dp).clip(RoundedCornerShape(50)).background(c.card)
                    .padding(horizontal = 10.dp, vertical = 4.dp).testTag("wallet-option-${app.key}-soon"),
            )
            busy -> androidx.compose.material3.CircularProgressIndicator(
                Modifier.align(Alignment.TopEnd).padding(12.dp).size(20.dp), strokeWidth = 2.dp, color = c.primary,
            )
        }
    }
}

@Composable
private fun walletName(app: WalletApp): String = stringResource(
    when (app) {
        WalletApp.GIWA -> R.string.wc_giwa
        WalletApp.METAMASK -> R.string.wc_metamask
        WalletApp.OKX -> R.string.wc_okx
        WalletApp.RABBY -> R.string.wc_rabby
    },
)

internal fun walletLogoRes(app: WalletApp): Int = when (app) {
    WalletApp.GIWA -> R.drawable.wallet_logo_giwa
    WalletApp.METAMASK -> R.drawable.wallet_logo_metamask
    WalletApp.OKX -> R.drawable.wallet_logo_okx
    WalletApp.RABBY -> R.drawable.wallet_logo_rabby
}

/** 지갑 로고 타일 — GIWA 기호는 흰 그림이라 남색 칸, OKX 는 검은 칸, 나머지는 흰 칸 */
@Composable
internal fun WalletLogo(app: WalletApp, size: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier) {
    val bg = when (app) {
        WalletApp.GIWA -> Color(0xFF1B2433)
        WalletApp.OKX -> Color.Black
        else -> Color.White
    }
    Box(modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(bg), contentAlignment = Alignment.Center) {
        androidx.compose.foundation.Image(
            androidx.compose.ui.res.painterResource(walletLogoRes(app)), contentDescription = null,
            modifier = Modifier.size(if (app == WalletApp.OKX) size else size * 0.72f),
        )
    }
}

/**
 * 지갑 앱을 연다 — 앱 안 브라우저로 바로 여는 링크가 있으면 그것, 없으면(Rabby) 연결 페이지 주소를 복사하고 앱을 연다.
 * 앱이 없으면 플레이 스토어로.
 *
 * 연결 페이지 주소에는 일회용 확인 번호가 들어 있다(2026-11-22 보안 점검) — 바로 여는 링크는 그 지갑 앱에만 보내고(패키지를 정한다 —
 * okx:// · 같은 주소를 받겠다는 다른 앱이 가로채지 않게, 그 앱이 없으면 플레이 스토어로), 복사한 링크는 민감한 값으로 표시한다
 * (클립보드 미리보기 · 기록에 보이지 않게).
 */
internal fun openWallet(context: Context, app: WalletApp, page: String): WalletPickPhase {
    fun view(url: String, pkg: String? = null): Boolean = try {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (pkg != null) intent.setPackage(pkg)
        context.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
    fun store(): WalletPickPhase {
        app.storeUrl()?.let { view(it) }
        return WalletPickPhase.Pick
    }
    val pkg = app.packageName ?: return WalletPickPhase.Failed
    val direct = app.openUrl(page)
    if (direct != null) return if (view(direct, pkg)) WalletPickPhase.Opened else store()
    val launch = context.packageManager.getLaunchIntentForPackage(pkg) ?: return store()
    (context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager)
        ?.setPrimaryClip(sensitiveClip(page))
    return try {
        context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        WalletPickPhase.Copied
    } catch (_: ActivityNotFoundException) {
        store()
    }
}

/** 클립보드에 넣을 민감한 글(연결 링크) — 안드로이드 13+ 는 미리보기에서 가린다, 그 아래는 같은 이름의 값을 읽는 키보드 · 기기가 가린다 */
private fun sensitiveClip(text: String): ClipData = ClipData.newPlainText("STEPUP", text).apply {
    description.extras = PersistableBundle().apply {
        putBoolean(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) ClipDescription.EXTRA_IS_SENSITIVE else "android.content.extra.IS_SENSITIVE",
            true,
        )
    }
}
