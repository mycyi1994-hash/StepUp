package com.stepup.android.ui.screens.settings

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.outlined.AccountBalanceWallet
import androidx.compose.material3.Icon
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.AccountDeletion
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.ui.components.BlueGroup
import com.stepup.android.ui.components.BlueGroupLabel
import com.stepup.android.ui.components.BlueNavRow
import com.stepup.android.ui.components.BlueNote
import com.stepup.android.ui.components.BluePage
import com.stepup.android.ui.components.BlueSheet
import com.stepup.android.ui.components.BlueSheetDivider
import com.stepup.android.ui.components.BlueStatusRow
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunButtonKind
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** WEB3 지갑 줄 — 실제 연결 여부(서버 draw_status 의 wallet_linked)만 보인다 */
enum class WalletLink { Checking, Linked, NotLinked, Unknown, SignedOut }

/** 계정 삭제 — 확인 · 처리 중 · 지우지 않음(확실) · 결과 모름 */
enum class DeleteStep { Closed, Confirm, Deleting, Failed, Unknown }

/**
 * 연결된 계정(설정 v1 11~15 → 파란 톤 v4 SET11~15 · 31~34).
 *
 * 로그인은 이 휴대폰의 로그인 상태(sessionHolder)만, WEB3 지갑은 서버가 아는 실제 연결만 보인다 — 연결 전이면 "연결하기"로
 * 뽑기 화면과 같은 웹 지갑 페이지를 연다. Health Connect 는 아직 없어 "준비 중". 탭 한 번으로 연결된 것처럼 꾸미지 않는다.
 *
 * 계정 삭제는 기존 서버 동작(account_delete) 그대로다. 서버가 지웠다고 답한 뒤에만 이 휴대폰의 로그인과 사본을 지우고
 * 로그인 전 첫 화면으로 간다. 지우지 않은 것이 확실하면(보내지 못함 · 거절) 확인 창에 다시 시도할 수 있게 알리고,
 * 보냈는데 응답을 못 받았으면 결과를 단정하지 않는다 — 자동으로 다시 보내지 않고 문의 길을 준다.
 */
@Composable
fun ConnectedAccountsScreen(
    onBack: () -> Unit = {},
    onConnectWallet: () -> Unit = {},
    /** 지갑 주소 연결 줄 — LITE(블록체인 없음)는 끈다 */
    showWallet: Boolean = com.stepup.android.BuildConfig.WALLET_LINK,
    /**
     * LITE 설정에서 열었다(2026-12-01 라이트 점검) — 아래 삭제는 라이트 계정만 지운다(lite_account_delete — 라이트 기록 · 포인트 · 신발).
     * 프로 계정 · 로그인은 그대로다. 프로의 계정 삭제(모두 지움)는 프로 설정에만 있다. 지운 뒤 [onLiteDeleted]
     */
    lite: Boolean = false,
    onLiteDeleted: () -> Unit = {},
) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var reads by remember { mutableIntStateOf(0) }
    var signedIn by remember { mutableStateOf<Boolean?>(null) }
    var displayedOwner by remember { mutableStateOf<String?>(null) }
    // Deliberately do not restore a pending deletion across recreation.
    var deletionOwner by remember { mutableStateOf<String?>(null) }
    var pendingUnlock by remember { mutableStateOf<String?>(null) }
    // 이은 소셜 계정 — 이 폰의 로그인에 적힌 사용자(구글 로그인의 이메일). 본인 화면이라 가리지 않는다
    var account by remember { mutableStateOf<String?>(null) }
    var wallet by remember { mutableStateOf(WalletLink.Checking) }
    // 처음 연결하면 받을 선물 상급 뽑기 수(서버 draw_status gift_on_link, 연결 전에만 — 0137 선물로 들어온다)
    var walletGift by remember { mutableIntStateOf(0) }
    // 지갑 앱에서 연결하고 돌아오면(2026-10-18 지갑 고르기) 연결 상태를 다시 읽는다
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        if (wallet != WalletLink.Checking) reads++
        onPauseOrDispose { }
    }
    LaunchedEffect(reads) {
        val now = ServiceLocator.sessionHolder.isSignedIn()
        signedIn = now
        val user = if (now) runCatching { ServiceLocator.sessionHolder.currentUser() }.getOrNull() else null
        displayedOwner = user?.id
        account = if (now) socialAccountOf(user)?.let { linked ->
            // 카드 이름이 "Google" — 아래 줄은 이은 이메일(모르면 "로그인됨")
            linked.email ?: context.getString(R.string.pv3_google_signed_in)
        } else null
        wallet = when {
            !now -> WalletLink.SignedOut
            else -> when (val status = runCatching { ServiceLocator.economyApi.drawStatus() }.getOrNull()) {
                is ServerResult.Ok -> {
                    walletGift = if (status.value.walletLinked) 0 else status.value.giftOnLink.coerceAtLeast(0)
                    if (status.value.walletLinked) WalletLink.Linked else WalletLink.NotLinked
                }
                // 읽지 못했다 — 연결 안 됨으로 단정하지 않는다
                else -> WalletLink.Unknown
            }
        }
    }
    var step by remember { mutableStateOf(DeleteStep.Closed) }
    var contactOpen by remember { mutableStateOf(false) }
    // 로그아웃(2026-10-28) — 확인 창 · 처리 중
    var logoutOpen by remember { mutableStateOf(false) }
    var loggingOut by remember { mutableStateOf(false) }

    fun logout() {
        if (loggingOut) return
        loggingOut = true
        // 서버 기록은 그대로 — 이 폰의 로그인 · 사본만 지우고 로그인 첫 화면으로
        scope.launch { withContext(NonCancellable) { forgetAccountOnPhone(context) } }
    }

    fun deleteConfirmed(owner: String) {
        scope.launch {
            val outcome = try {
                ServiceLocator.server.deleteAccount(owner)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                AccountDeletion.Unknown
            }
            when (outcome) {
                AccountDeletion.Deleted -> {
                    // 로그인 표시를 지우는 순간 첫 화면이 로그인으로 바뀌며 이 화면이 닫히고, 이 코루틴도
                    // 함께 취소된다. 그 뒤에 지우면 앞 계정의 잔고 · 신발 · 키 · 몸무게가 남을 수 있다 —
                    // 폰에 남은 것을 취소되지 않게 먼저 다 지우고, 로그인 표시는 맨 마지막에 지운다.
                    // 서버 계정이 사라졌다 — 이 폰의 로그인 · 사본도 지운다
                    withContext(NonCancellable) { forgetAccountOnPhone(context) }
                    step = DeleteStep.Closed
                }
                AccountDeletion.NotDeleted -> step = DeleteStep.Failed
                AccountDeletion.Unknown -> step = DeleteStep.Unknown
            }
        }
    }

    val unlock = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val owner = pendingUnlock
        pendingUnlock = null
        if (owner != null && step == DeleteStep.Deleting) {
            if (result.resultCode == Activity.RESULT_OK && owner == deletionOwner) {
                deleteConfirmed(owner)
            } else {
                step = DeleteStep.Confirm
            }
        }
    }

    fun delete() {
        if (step == DeleteStep.Deleting) return
        // 인터넷이 없으면 보내지 않는다 — 처리되지 않은 것이 확실하다
        if (!hasNetwork(context)) {
            step = DeleteStep.Failed
            return
        }
        step = DeleteStep.Deleting
        if (lite) {
            // 라이트 계정만 — 여러 번 해도 같은 일이라, 답을 못 받았으면 지우지 못한 것으로 보이고 다시 누르게 한다
            scope.launch {
                val outcome = try {
                    com.stepup.android.data.repo.LiteRepository.shared.deleteAccount()
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    com.stepup.android.data.repo.LiteDeletion.Failed
                }
                if (outcome == com.stepup.android.data.repo.LiteDeletion.Deleted) {
                    step = DeleteStep.Closed
                    onLiteDeleted()
                } else {
                    step = DeleteStep.Failed
                }
            }
            return
        }
        val owner = deletionOwner
        if (owner.isNullOrBlank() || owner != displayedOwner) {
            step = DeleteStep.Failed
            return
        }
        val guard = context.getSystemService(KeyguardManager::class.java)
        if (guard?.isDeviceSecure == true) {
            try {
                // Also supports Android 8–10 without requiring a biometric enrollment.
                @Suppress("DEPRECATION")
                val intent = guard.createConfirmDeviceCredentialIntent(context.getString(R.string.set_delete_title), null)
                if (intent == null) {
                    step = DeleteStep.Failed
                    return
                }
                pendingUnlock = owner
                unlock.launch(intent)
            } catch (_: Exception) {
                pendingUnlock = null
                step = DeleteStep.Failed
            }
        } else {
            // No device lock. Only an interactive login on this phone counts as verification.
            scope.launch {
                if (ServiceLocator.sessionHolder.recentlySignedIn(owner)) {
                    deleteConfirmed(owner)
                } else {
                    step = DeleteStep.Failed
                }
            }
        }
    }

    ConnectedAccountsContent(
        signedIn = signedIn, account = account, wallet = wallet, walletGift = walletGift, step = step, contactOpen = contactOpen,
        onBack = onBack, onConnectWallet = onConnectWallet,
        onAskDelete = { deletionOwner = displayedOwner; step = DeleteStep.Confirm }, onDelete = ::delete,
        logoutOpen = logoutOpen, loggingOut = loggingOut,
        onAskLogout = { logoutOpen = true }, onLogout = ::logout,
        onCloseLogout = { if (!loggingOut) logoutOpen = false },
        onCloseDelete = {
            if (step != DeleteStep.Deleting) {
                val wasUnknown = step == DeleteStep.Unknown
                deletionOwner = null
                step = DeleteStep.Closed
                // 결과를 모른 채 닫으면 계정 상태를 다시 읽는다(다시 지우지는 않는다)
                if (wasUnknown) reads++
            }
        },
        onOpenContact = { contactOpen = true }, onCloseContact = { contactOpen = false },
        showWallet = showWallet,
        lite = lite,
    )
}

/** 이은 소셜 계정 — 로그인은 구글뿐이다(SupabaseAuth 의 provider google). [email] 을 모르면 null("Google"만) */
data class SocialAccount(val email: String?)

/**
 * 이 폰의 로그인 사용자 → 이은 소셜 계정("Google · user@email"). 익명 계정(구글을 붙이기 전) · 사용자를 모르면 null(설명 줄을 두지 않는다).
 * 본인 화면이라 이메일을 가리지 않는다.
 */
fun socialAccountOf(user: com.stepup.android.data.remote.AuthUser?): SocialAccount? {
    if (user == null || user.isAnonymous) return null
    return SocialAccount(user.email?.trim()?.takeIf { it.isNotEmpty() })
}

@Composable
fun ConnectedAccountsContent(
    signedIn: Boolean?,
    wallet: WalletLink,
    /** 이은 소셜 계정("Google · user@email") — 모르면 null */
    account: String? = null,
    /** 처음 연결하면 받을 선물 상급 뽑기 수(서버 값) — 있으면 연결 전 줄이 그것을 말한다 */
    walletGift: Int = 0,
    step: DeleteStep = DeleteStep.Closed,
    contactOpen: Boolean = false,
    onBack: () -> Unit = {},
    onConnectWallet: () -> Unit = {},
    onAskDelete: () -> Unit = {},
    onDelete: () -> Unit = {},
    onCloseDelete: () -> Unit = {},
    onOpenContact: () -> Unit = {},
    onCloseContact: () -> Unit = {},
    logoutOpen: Boolean = false,
    loggingOut: Boolean = false,
    onAskLogout: () -> Unit = {},
    onLogout: () -> Unit = {},
    onCloseLogout: () -> Unit = {},
    showWallet: Boolean = com.stepup.android.BuildConfig.WALLET_LINK,
    /** LITE — 삭제 줄 · 확인 창이 라이트 계정만 지우는 것으로 바뀐다 */
    lite: Boolean = false,
) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Column(Modifier.fillMaxSize().padding(horizontal = com.stepup.android.ui.components.RunSpec.Gutter)) {
        com.stepup.android.ui.components.BluePageHeader(stringResource(R.string.set_connected), onBack)
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(top = 8.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            // 소셜 계정은 읽기 전용 — 이 휴대폰의 로그인 상태만
            AccountCard(
                leading = { GoogleMark() },
                title = if (signedIn == true && account != null) "Google" else stringResource(R.string.set_social_account),
                subtitle = account?.takeIf { signedIn == true },
                modifier = Modifier.semantics(mergeDescendants = true) {}.testTag("connected-social"),
                trailing = {
                    when (signedIn) {
                        true -> V3Chip(stringResource(R.string.set_wallet_linked), V3Tint.Green)
                        null -> V3Chip(stringResource(R.string.set_checking), V3Tint.Gray)
                        false -> V3Chip(stringResource(R.string.set_not_connected), V3Tint.Amber)
                    }
                },
            )
            // 지갑 주소 연결은 모든 판에(WALLET_LINK, 2026-10-29) — 스토어 판도 서명으로 계정에 잇기만 한다
            if (showWallet) {
                val canConnect = wallet == WalletLink.NotLinked || wallet == WalletLink.Unknown
                AccountCard(
                    leading = { V3IconTile(Icons.Outlined.AccountBalanceWallet, V3Tint.Amber, size = 56.dp) },
                    title = stringResource(R.string.set_web3_wallet),
                    subtitle = if (wallet == WalletLink.Linked) null
                    else if (wallet == WalletLink.NotLinked && walletGift > 0) stringResource(R.string.wl_web3_unlinked, walletGift)
                    else stringResource(
                        when (wallet) {
                            WalletLink.Linked -> R.string.set_wallet_linked
                            WalletLink.Checking -> R.string.set_checking
                            WalletLink.NotLinked -> R.string.set_wallet_connect
                            WalletLink.Unknown -> R.string.set_wallet_unknown
                            WalletLink.SignedOut -> R.string.set_not_connected
                        },
                    ),
                    // SET33 · SET34 — 연결 전이거나 서버에서 읽지 못했으면 지갑 고르기로(탭만으로 연결됨을 보이지 않는다)
                    onClick = if (canConnect) onConnectWallet else null,
                    modifier = Modifier.testTag("connected-wallet"),
                    trailing = if (wallet == WalletLink.Linked) ({ V3Chip(stringResource(R.string.set_wallet_linked), V3Tint.Green) }) else null,
                )
            }
            // 건강 앱 연결은 아직 없다 — 쓸 수 없는 줄("준비 중")을 두지 않는다(2026-10-26)
        }
        // 로그인이 확인된 사람에게만 — 확인 중이거나 로그인 전이면 숨긴다
        if (signedIn == true) {
            Column(Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                V3OutlinedButton(stringResource(R.string.set_logout), onAskLogout, Modifier.testTag("connected-logout"))
                Box(
                    Modifier.padding(top = 6.dp).heightIn(min = 48.dp).fillMaxWidth()
                        .feedbackClickable(role = Role.Button, onClick = onAskDelete).testTag("connected-delete"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        stringResource(if (lite) R.string.lsh_delete_row else R.string.set_delete_account),
                        style = runTextStyle(17.sp, Color(0xFFE5484D), FontWeight.Bold),
                    )
                }
            }
        }
    }

    when (step) {
        DeleteStep.Confirm, DeleteStep.Deleting, DeleteStep.Failed ->
            if (lite) LiteDeleteSheet(step, onDelete, onCloseDelete) else DeleteAccountSheet(step, onDelete, onCloseDelete)
        DeleteStep.Unknown -> DeleteUnknownSheet(onContact = onOpenContact, onClose = onCloseDelete)
        DeleteStep.Closed -> Unit
    }
    if (contactOpen) ContactSheet(onDismiss = onCloseContact)
    if (logoutOpen) LogoutSheet(loggingOut, onLogout, onCloseLogout)
}

/** 로그아웃 확인(2026-10-28) — 이 휴대폰에서만 나가고, 계정 · 기록은 서버에 그대로 */
@Composable
private fun LogoutSheet(busy: Boolean, onLogout: () -> Unit, onDismiss: () -> Unit) {
    val t = runTone()
    BlueSheet(
        title = stringResource(R.string.set_logout_title), onDismiss = onDismiss,
        dismissible = !busy, showClose = !busy, modifier = Modifier.testTag("logout-sheet"),
        actions = {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                RunButton(stringResource(R.string.set_cancel), onDismiss, Modifier.weight(1f), kind = RunButtonKind.Secondary)
                RunButton(stringResource(R.string.set_logout), onLogout, Modifier.weight(1f).testTag("logout-confirm"), busy = busy)
            }
        },
    ) {
        Text(stringResource(R.string.set_logout_body), style = runTextStyle(16.sp, t.label, FontWeight.Medium, 1.5f))
    }
}

/**
 * 계정 삭제 확인(SET13) · 처리 중(SET14) · 확정 실패(SET31 r2). 서버에서 지워지는 것과 이 휴대폰에 남는 것을 나눠 알린다.
 * 실패해도 삭제 범위 · 크루장 이전 · 되돌릴 수 없음 · 휴대폰 기록 안내를 그대로 두고 아래에 실패 안내를 더한다.
 */
@Composable
private fun DeleteAccountSheet(step: DeleteStep, onDelete: () -> Unit, onDismiss: () -> Unit) {
    val t = runTone()
    val deleting = step == DeleteStep.Deleting
    BlueSheet(
        title = stringResource(R.string.set_delete_title), onDismiss = onDismiss,
        dismissible = !deleting, showClose = !deleting, modifier = Modifier.testTag("delete-sheet"),
        actions = {
            if (deleting) {
                // 타이머로 끝내지 않는다 — 서버의 확정 답(지움 · 지우지 않음 · 모름)을 기다린다
                RunButton(stringResource(R.string.set_deleting), {}, Modifier.testTag("delete-busy"), busy = true)
            } else {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RunButton(stringResource(R.string.set_cancel), onDismiss, Modifier.weight(1f), kind = RunButtonKind.Secondary)
                    RunButton(stringResource(R.string.set_delete_action), onDelete, Modifier.weight(1f).testTag("delete-confirm"),
                        kind = RunButtonKind.Danger)
                }
            }
        },
    ) {
        Text(stringResource(R.string.set_delete_heading), style = runTextStyle(18.sp, t.label, FontWeight.Bold))
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            listOf(R.string.set_delete_item_runs, R.string.set_delete_item_sup, R.string.set_delete_item_places).forEach {
                Text(stringResource(it), style = runTextStyle(17.sp, t.text, FontWeight.Medium))
            }
        }
        Text(stringResource(R.string.set_delete_crew_leader), style = runTextStyle(15.sp, t.label, FontWeight.Medium, 1.45f))
        // 계정과 연결이 끊긴 뒤 남는 정보도 삭제 전에 알린다
        Text(stringResource(R.string.set_delete_crew_chat), style = runTextStyle(15.sp, t.label, FontWeight.Medium, 1.45f))
        BlueSheetDivider()
        Text(stringResource(R.string.set_delete_cannot_undo), style = runTextStyle(17.sp, t.dangerText, FontWeight.Bold))
        Text(stringResource(R.string.set_delete_auth_notice), style = runTextStyle(15.sp, t.label, FontWeight.Medium, 1.45f))
        Text(stringResource(R.string.set_delete_phone_note), style = runTextStyle(15.sp, t.text.copy(alpha = 0.9f), FontWeight.Medium, 1.45f))
        if (step == DeleteStep.Failed) {
            Text(
                stringResource(R.string.set_delete_failed), style = runTextStyle(16.sp, t.dangerText, FontWeight.Bold, 1.45f),
                modifier = Modifier.padding(top = 6.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("delete-failed"),
            )
        }
    }
}

/**
 * LITE 계정만 지우기 확인(2026-12-01 라이트 점검) — 라이트 기록 · 포인트 · 신발이 지워지고 PRO 계정은 그대로라는 한 문장.
 * 지우기는 여러 번 해도 같은 일이라 결과를 모르는 창(SET15)은 두지 않는다 — 못 받았으면 실패로 알리고 다시 누르게 한다
 */
@Composable
private fun LiteDeleteSheet(step: DeleteStep, onDelete: () -> Unit, onDismiss: () -> Unit) {
    val t = runTone()
    val deleting = step == DeleteStep.Deleting
    BlueSheet(
        title = stringResource(R.string.lsh_delete_title), onDismiss = onDismiss,
        dismissible = !deleting, showClose = !deleting, modifier = Modifier.testTag("lite-delete-sheet"),
        actions = {
            if (deleting) {
                RunButton(stringResource(R.string.set_deleting), {}, Modifier.testTag("delete-busy"), busy = true)
            } else {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RunButton(stringResource(R.string.set_cancel), onDismiss, Modifier.weight(1f), kind = RunButtonKind.Secondary)
                    RunButton(stringResource(R.string.lsh_delete_action), onDelete, Modifier.weight(1f).testTag("lite-delete-confirm"),
                        kind = RunButtonKind.Danger)
                }
            }
        },
    ) {
        Text(stringResource(R.string.lsh_delete_body), style = runTextStyle(17.sp, t.label, FontWeight.Medium, 1.5f))
        if (step == DeleteStep.Failed) {
            Text(
                stringResource(R.string.lsh_delete_failed), style = runTextStyle(16.sp, t.dangerText, FontWeight.Bold, 1.45f),
                modifier = Modifier.padding(top = 6.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("lite-delete-failed"),
            )
        }
    }
}

/** 삭제 결과 미확인(SET15) — 완료나 실패로 단정하지 않고, 같은 요청을 자동으로 다시 보내지 않는다 */
@Composable
private fun DeleteUnknownSheet(onContact: () -> Unit, onClose: () -> Unit) {
    val t = runTone()
    BlueSheet(
        title = stringResource(R.string.set_delete_unknown_title), onDismiss = onClose, modifier = Modifier.testTag("delete-unknown"),
        centered = true,
        actions = {
            RunButton(stringResource(R.string.set_contact_options), onContact, Modifier.testTag("delete-unknown-contact"))
            RunButton(stringResource(R.string.set_close), onClose, kind = RunButtonKind.Secondary)
        },
    ) {
        Text(stringResource(R.string.set_delete_unknown_heading), style = runTextStyle(16.sp, t.label, FontWeight.SemiBold),
            textAlign = TextAlign.Center)
        Text(stringResource(R.string.set_delete_unknown_body), style = runTextStyle(16.sp, t.label, FontWeight.Medium, 1.55f),
            textAlign = TextAlign.Center)
    }
}

/**
 * 이 폰에서 계정을 잊는다 — 계정 삭제(서버가 지운 뒤) · 로그아웃(2026-10-28) 둘 다.
 * 로그인 표시를 지우는 순간 첫 화면이 로그인으로 바뀌며 화면이 닫히고 부른 코루틴도 함께 취소된다 —
 * NonCancellable 안에서 부르고, 앞 계정의 잔고 · 신발 · 키 · 몸무게가 남지 않게 로그인 표시는 맨 마지막에 지운다.
 * 서버 기록은 건드리지 않는다(로그아웃은 같은 계정으로 다시 들어오면 그대로다).
 */
internal suspend fun forgetAccountOnPhone(context: Context) {
    // 달리는 중이면 먼저 끝낸다 — 로그인 화면에는 러닝을 멈출 곳이 없다
    if (com.stepup.android.service.WalkSessionService.state.value.isActive) {
        com.stepup.android.service.WalkSessionService.stop(context)
    }
    // 이 폰의 푸시 주소를 이 계정에서 뗀다 — 로그인이 남아 있을 때(서버가 누구의 주소인지 안다). 잠깐만 기다리고 실패해도 넘어간다
    runCatching { ServiceLocator.pushRegistrar.unregister() }
    // 출발 전인 긴급 퀘스트 참여도 취소한다 — 로그아웃한 계정이 참여 인원에 남지 않게(잠깐만 기다린다)
    runCatching { kotlinx.coroutines.withTimeoutOrNull(4_000L) { com.stepup.android.data.repo.UrgentQuestStore.leaveBeforeSignOut() } }
    runCatching { ServiceLocator.userPrefs.clearPartyShareConsent() }
    ServiceLocator.sessionHolder.signOut()
    // 앞 계정의 잔고 · 신발 사본도 이 폰에서 지운다
    ServiceLocator.economySync.clearLocal()
    // 앞 계정의 가방(아이템 개수) · 출발 전에 고르다 만 아이템도 — 다음 계정의 아이템 탭에 앞 계정 것이 보이지 않게
    ServiceLocator.itemsRepository.clear()
    // 이 폰의 하루 걸음을 다음 계정에도 처음부터 다시 올리게
    runCatching { ServiceLocator.dailyStepsUploader.forget() }
    runCatching { ServiceLocator.shoeRules.forgetAccount() }
    // 러너 레벨 · 알릴 것도 — 다음 계정의 내 정보에 앞 계정의 레벨이 보이지 않게
    runCatching { ServiceLocator.runnerLevel.forgetAccount() }
    // 쓰다 둔 동네 이야기와 숨긴 글 목록도 지운다
    ServiceLocator.userPrefs.clearStoryData()
    // 쓰다 둔 크루 만들기 초안(사진 파일 포함) · 크루 채팅의 쓰다 만 공지도 지운다
    ServiceLocator.userPrefs.clearCrewData()
    runCatching { java.io.File(context.filesDir, "crew_drafts").deleteRecursively() }
    // 이 폰에 들고 있던 크루 채팅 대화 · 받은 사진도 지운다
    runCatching { ServiceLocator.crewChat.clearAll() }
    // 첫 설정에서 적은 키 · 몸무게 · 목표도 이 폰에서 지운다(서버에는 애초에 없다)
    ServiceLocator.userPrefs.setBodyProfile(com.stepup.android.domain.BodyProfile())
    ServiceLocator.userPrefs.clearGoalAttempts()
    ServiceLocator.userPrefs.clearShoeNicknames()
    // 프로필 이름도 — 다음 계정의 서버 이름으로 올라가지 않게(서버의 이 계정 이름은 그대로)
    ServiceLocator.userPrefs.setNickname("")
    ServiceLocator.userPrefs.setNicknameSynced(null)
    // 프로필 사진도 — 다음 계정에 앞 계정의 사진이 보이지 않게
    runCatching { java.io.File(context.filesDir, com.stepup.android.data.prefs.UserPrefs.AVATAR_FILE).delete() }
    ServiceLocator.userPrefs.clearAvatar()
    // 업적 최고값(계정마다)도 이 폰에서 지운다
    ServiceLocator.userPrefs.clearAchievementBest()
    ServiceLocator.userPrefs.setRunExperience(null)
    // 접속 코드 권한 사본도 지운다 — 다음 계정이 앞 계정의 권한을 들고 있지 않게
    com.stepup.android.core.AccessGate.forget(context)
    // 이 폰의 로그인도 지운다 — 첫 화면(로그인)으로 돌아간다
    ServiceLocator.userPrefs.setLoginMethod("")
}

private fun hasNetwork(context: Context): Boolean {
    val manager = context.getSystemService(ConnectivityManager::class.java) ?: return true
    val capabilities = manager.getNetworkCapabilities(manager.activeNetwork) ?: return false
    return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
}

/** 계정 카드 — 왼쪽 표시 · 이름 · 한 줄 · 오른쪽 칩(또는 누를 수 있으면 ">") */
@Composable
private fun AccountCard(
    leading: @Composable () -> Unit,
    title: String,
    subtitle: String?,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Row(
        modifier.fillMaxWidth().v3Card(v3Face(), v3Edge())
            .then(if (onClick != null) Modifier.feedbackClickable(role = Role.Button, onClick = onClick) else Modifier)
            .heightIn(min = 96.dp).padding(horizontal = 18.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        leading()
        Column(Modifier.weight(1f)) {
            Text(title, style = runTextStyle(20.sp, c.label, FontWeight.Bold), maxLines = 1)
            if (subtitle != null) {
                Text(subtitle, style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.Medium), maxLines = 2,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
        }
        when {
            trailing != null -> trailing()
            onClick != null -> Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(24.dp))
        }
    }
}

/** 구글 표시 — 흰 원 안 파란 G(글자 그림 — 로고 파일이 없다) */
@Composable
private fun GoogleMark() {
    Box(
        Modifier.size(56.dp).clip(androidx.compose.foundation.shape.CircleShape).background(Color.White)
            .border(1.dp, Color(0xFFE3E6EC), androidx.compose.foundation.shape.CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Text("G", style = runTextStyle(26.sp, Color(0xFF4285F4), FontWeight.ExtraBold))
    }
}
