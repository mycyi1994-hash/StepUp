package com.stepup.android.ui.screens.access

import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.stepUpRim

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.settings.StripeLabel
import com.stepup.android.ui.screens.settings.StripedBlueCard
import com.stepup.android.ui.screens.settings.V3Group
import com.stepup.android.ui.screens.settings.V3Number
import com.stepup.android.ui.screens.settings.V3Tint
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.stepup.android.R
import com.stepup.android.core.AccessGate
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.AccessCodeRow
import com.stepup.android.data.remote.AccessStatusRow
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.FormField
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.SecondaryHeader
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.theme.StepUpDesign
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.filled.Close
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.screens.login.LoginContent
import com.stepup.android.ui.screens.login.LoginPhase

/**
 * 접속 코드 입력(서버 0079) — 비공개 베타 · 공개 베타에서 권한이 없는 사람에게만 보인다.
 *
 * 2026-10-29 핸드오프(StepUP_AccessCode_Modal_HANDOFF): 전체 화면이 아니라 로그인 화면([LoginContent]) 위 가운데 모달.
 * · X · 뒤로 가기는 모달만 닫는다 — 로그인 화면만 남고, 그 화면의 구글 버튼을 누르면 모달이 다시 뜬다(이미 로그인했으면 구글을 다시 열지 않는다).
 * · 모달 밖을 눌러서는 닫히지 않는다. 닫는다고 앱에 들어가지 않는다 — 들어가는 것은 서버가 코드를 받고 [AccessGate] 가 권한을 볼 때뿐.
 * · 확인 중에 닫으면 그 요청의 답은 버리고(화면을 바꾸지 않는다) 서버에 다시 묻는다(이미 받았을 수 있다).
 * 로그인 안 한 사람(예전 둘러보기)은 구글로 로그인부터.
 */
@Composable
fun AccessCodeScreen(
    status: AccessStatusRow,
    signedIn: Boolean,
    onGranted: () -> Unit,
    onSignOut: () -> Unit,
    redeem: suspend (String) -> ServerResult<com.stepup.android.data.remote.AccessRedeemRow> = { ServiceLocator.accessApi.redeem(it) },
    checkFailed: Boolean = false,
) {
    // 모달이 열렸는가 — 화면 상태일 뿐, 접속 권한(서버 · AccessGate)과 따로 둔다
    var open by rememberSaveable { mutableStateOf(true) }
    Box(Modifier.fillMaxSize().testTag("access-gate")) {
        LoginContent(phase = LoginPhase.Idle, notice = null, onSignIn = { open = true })
        if (open) {
            AccessCodeModal(
                status = status, signedIn = signedIn, redeem = redeem, onGranted = onGranted, onSignOut = onSignOut,
                checkFailed = checkFailed,
                onClose = { wasChecking ->
                    open = false
                    // 확인 중에 닫았다 — 서버가 이미 받았을 수 있으니 권한을 다시 묻는다(답에 따라 AccessGate 가 정한다)
                    if (wasChecking) onGranted()
                },
            )
        }
    }
}

@Composable
private fun AccessCodeModal(
    status: AccessStatusRow,
    signedIn: Boolean,
    redeem: suspend (String) -> ServerResult<com.stepup.android.data.remote.AccessRedeemRow>,
    onGranted: () -> Unit,
    onSignOut: () -> Unit,
    onClose: (wasChecking: Boolean) -> Unit,
    checkFailed: Boolean = false,
) {
    val c = StepUpUi.colors
    val type = StepUpUi.type
    // 모달이 닫히면 이 범위가 끝나 확인 중인 요청의 늦은 답도 버려진다
    val scope = rememberCoroutineScope()
    var code by rememberSaveable { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<Int?>(null) }
    val canEnter = signedIn && !status.revoked
    // 잠금 화면 덮개가 덮고 있으면 창을 띄우지 않는다(LockCover)
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    Dialog(
        onDismissRequest = { onClose(busy) },
        properties = DialogProperties(
            dismissOnBackPress = true, dismissOnClickOutside = false,
            usePlatformDefaultWidth = false, decorFitsSystemWindows = false,
        ),
    ) {
        // 뒤 로그인 화면이 보이게 검정 32% 딤만(창의 기본 딤 대신)
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        SideEffect { window?.setDimAmount(0.32f) }
        Box(
            Modifier.fillMaxSize().safeDrawingPadding().imePadding().padding(horizontal = 24.dp, vertical = 16.dp),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier.widthIn(max = 440.dp).fillMaxWidth()
                    .clip(RoundedCornerShape(24.dp)).background(c.elevated)
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp)
                    .testTag("access-modal"),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(if (status.mode == "OPEN_BETA") R.string.access_title_open_beta else R.string.access_title_closed_beta),
                        style = type.section, color = c.label, modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    IconButton(onClick = { onClose(busy) }, modifier = Modifier.size(48.dp).testTag("access-close")) {
                        Icon(Icons.Filled.Close, stringResource(R.string.common_close), tint = c.secondaryLabel)
                    }
                }
                Spacer(Modifier.height(8.dp))
                Text(
                    stringResource(
                        when {
                            !signedIn -> R.string.access_body_sign_in
                            status.revoked -> R.string.access_body_revoked
                            status.mode == "OPEN_BETA" -> R.string.access_body_open_beta
                            else -> R.string.access_body_closed_beta
                        },
                    ),
                    style = type.body, color = c.secondaryLabel,
                )
                if (canEnter) {
                    Spacer(Modifier.height(20.dp))
                    FormField(
                        label = stringResource(R.string.access_code_label), value = code,
                        // 확인 중에는 바꾸지 않는다 · 고치면 앞 오류를 지운다
                        onValueChange = { v -> if (!busy) { code = pastedAccessCode(v).take(40); error = null } },
                        placeholder = "XXXX-XXXX", keyboardType = KeyboardType.Ascii,
                        modifier = Modifier.fillMaxWidth().testTag("access-code-field"),
                    )
                    error?.let {
                        Spacer(Modifier.height(8.dp))
                        Text(
                            stringResource(it), style = type.caption, color = c.live,
                            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("access-error"),
                        )
                    }
                    Spacer(Modifier.height(20.dp))
                    PrimaryButton(
                        text = stringResource(R.string.access_enter),
                        state = when {
                            busy -> ButtonState.Loading
                            code.count { it.isLetterOrDigit() } < 6 -> ButtonState.Disabled
                            else -> ButtonState.Idle
                        },
                        arrow = false,
                        onClick = {
                            if (busy) return@PrimaryButton
                            busy = true
                            scope.launch {
                                val r = redeem(code)
                                busy = false
                                when {
                                    r is ServerResult.Ok && r.value.ok -> onGranted()
                                    r is ServerResult.Ok -> error = errorText(r.value.error)
                                    else -> error = R.string.access_error_network
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth().testTag("access-enter"),
                    )
                } else {
                    Spacer(Modifier.height(20.dp))
                }
                Spacer(Modifier.height(4.dp))
                // 권한을 묻지 못했다 — 이미 들어온 사람이 연결 탓에 막히지 않게 조용히 다시 묻는다(주 버튼이 아닌 글자)
                if (signedIn && checkFailed) {
                    Box(
                        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                            .pressable(enabled = !busy, onClick = onGranted).testTag("access-check-again"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(stringResource(R.string.access_check_again), style = type.smallButton, color = c.secondaryLabel)
                    }
                }
                Box(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                        .pressable(enabled = !busy, onClick = onSignOut).testTag("access-sign-out"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        stringResource(if (signedIn) R.string.access_other_account else R.string.access_sign_in),
                        style = type.smallButton, color = c.secondaryLabel,
                    )
                }
            }
        }
    }
}

private val CODE_IN_TEXT = Regex("(?<![A-Za-z0-9])([A-Za-z0-9]{4})-([A-Za-z0-9]{4})(?![A-Za-z0-9])")
private val BARE_CODE_IN_TEXT = Regex("(?<![A-Za-z0-9])[A-Z0-9]{8}(?![A-Za-z0-9])")

/**
 * 공유받은 글 통째로 붙여 넣었을 때 코드만 꺼낸다 — 글 안에 XXXX-XXXX(또는 대문자 8자)가 있으면 그것.
 * 코드 글자(영문 · 숫자 · '-')만 쳤으면 그대로 둔다.
 */
internal fun pastedAccessCode(raw: String): String {
    val trimmed = raw.trim()
    if (trimmed.all { it.isLetterOrDigit() && it.code < 128 || it == '-' }) return raw
    CODE_IN_TEXT.find(raw)?.let { return it.value }
    return BARE_CODE_IN_TEXT.find(raw)?.value ?: raw
}

/** 코드 만들기 거절(서버 갈래) → 화면 문구. 모르는 갈래는 "지금은 만들 수 없어요" */
internal fun issueErrorText(error: String?): Int = when (error) {
    "daily_limit" -> R.string.beta_codes_limit
    "weekly_limit" -> R.string.beta_codes_week_limit
    else -> R.string.beta_codes_not_allowed
}

/**
 * 다음 코드를 만들 수 있는 때 — 코드를 만들 수 있는 사람이 지금 다 만들었고 서버가 시각을 줄 때만(0113).
 * 예전 서버 · 한도를 꺼 둔 때(다시 열리지 않는다)는 null.
 */
internal fun betaCodeNextAt(status: AccessStatusRow?): Instant? =
    status?.takeIf { it.canIssue && it.codesLeft <= 0 }?.let { serverInstant(it.nextAt) }

internal fun errorText(error: String?): Int = when (error) {
    "not_found" -> R.string.access_error_not_found
    "revoked" -> R.string.access_error_revoked
    "expired" -> R.string.access_error_expired
    "used_up" -> R.string.access_error_used_up
    "too_many" -> R.string.access_error_too_many
    "blocked" -> R.string.access_body_revoked
    else -> R.string.access_error_network
}

/**
 * 베타 초대 코드(2026-12-01 3판 — docs/redesign/profile-2026-12-01 17). 이번 주(지난 7일)에 만들 수 있는 수 · 다 만들었으면 다시 만들 수 있는 때 ·
 * 내가 만든 코드(보내기 · 썼어요 · 기한 지남 · 닫힘) · "코드 만들기". 한도 · 기한은 서버 값 그대로(앱이 세지 않는다).
 * 누가 썼는지는 서버도 앱에 주지 않는다.
 */
@Composable
fun BetaCodesScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var status by remember { mutableStateOf(AccessGate.state.value) }
    var codes by remember { mutableStateOf<List<AccessCodeRow>?>(null) }
    var failed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<Int?>(null) }
    suspend fun reload() {
        status = AccessGate.refresh(context)
        when (val r = ServiceLocator.accessApi.myCodes()) {
            is ServerResult.Ok -> { codes = r.value; failed = false }
            else -> failed = codes == null
        }
    }
    LaunchedEffect(Unit) { reload() }
    val nextAt = betaCodeNextAt(status)
    // 다음 자리가 열리는 때가 지나면 한 번 다시 묻는다 — 화면을 연 채로 기다려도 버튼이 살아나게(같은 시각이 다시 오면 또 묻지 않는다)
    LaunchedEffect(nextAt) {
        val wait = (nextAt ?: return@LaunchedEffect).toEpochMilli() - System.currentTimeMillis()
        if (wait > 0) {
            kotlinx.coroutines.delay(wait + 1_000L)
            reload()
        }
    }
    BetaCodesContent(
        status = status, codes = codes, failed = failed, busy = busy, message = message, onBack = onBack,
        onMake = {
            if (!busy) {
                busy = true
                message = null
                scope.launch {
                    when (val r = ServiceLocator.accessApi.issue()) {
                        is ServerResult.Ok -> if (r.value.code == null) message = issueErrorText(r.value.error)
                        else -> message = R.string.access_error_network
                    }
                    reload()
                    busy = false
                }
            }
        },
    )
}

/** 베타 초대 코드 화면 — 상태 없는 그림(화면 캡처 검사가 바로 그린다) */
@Composable
fun BetaCodesContent(
    status: AccessStatusRow?,
    codes: List<AccessCodeRow>?,
    failed: Boolean,
    busy: Boolean,
    message: Int?,
    onBack: () -> Unit = {},
    onMake: () -> Unit = {},
) {
    val c = StepUpUi.colors
    val left = status?.codesLeft ?: 0
    val nextAt = betaCodeNextAt(status)
    val nextPattern = stringResource(R.string.beta_codes_next_format)
    Column(Modifier.fillMaxSize().testTag("beta-codes")) {
        com.stepup.android.ui.components.BluePageHeader(
            stringResource(R.string.beta_codes_title), onBack, Modifier.padding(horizontal = StepUpUi.Gutter),
        )
        LazyColumn(
            Modifier.weight(1f).fillMaxWidth(),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = StepUpUi.Gutter, vertical = 8.dp),
        ) {
            item(key = "quota") {
                val s = status?.takeIf { it.canIssue }
                StripedBlueCard(Modifier.testTag("beta-codes-left")) {
                    Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 22.dp)) {
                        if (s == null) {
                            Text(
                                stringResource(R.string.beta_codes_not_allowed),
                                style = runTextStyle(17.sp, androidx.compose.ui.graphics.Color.White, FontWeight.Bold),
                            )
                        } else {
                            Text(stringResource(R.string.pv3_bc_week), style = runTextStyle(16.sp, StripeLabel, FontWeight.SemiBold))
                            V3Number(
                                left.toString(), stringResource(R.string.pv3_unit_count),
                                androidx.compose.ui.graphics.Color.White, androidx.compose.ui.graphics.Color.White, 64.sp, 22.sp,
                            )
                            // 다 만들었다 — 다시 만들 수 있는 때(서버 시각)
                            nextAt?.let { at ->
                                val whenText = at.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern(nextPattern))
                                Text(
                                    stringResource(R.string.pv3_bc_next, whenText), style = runTextStyle(15.sp, StripeLabel, FontWeight.SemiBold),
                                    modifier = Modifier.padding(top = 6.dp).testTag("beta-codes-next"),
                                )
                            }
                        }
                    }
                }
                message?.let {
                    Text(stringResource(it), style = StepUpUi.type.caption, color = c.live, modifier = Modifier.padding(top = 10.dp))
                }
                Text(
                    stringResource(R.string.pv3_bc_made), style = StepUpUi.type.section.copy(fontSize = 21.sp), color = c.label,
                    modifier = Modifier.padding(top = 22.dp, bottom = 10.dp, start = 4.dp),
                )
            }
            item(key = "codes") {
                when {
                    failed -> Text(stringResource(R.string.beta_codes_failed), style = StepUpUi.type.body, color = c.secondaryLabel)
                    codes?.isEmpty() == true -> Text(stringResource(R.string.beta_codes_empty), style = StepUpUi.type.body, color = c.secondaryLabel)
                    codes != null -> V3Group { codes.forEach { row -> BetaCodeRow(row) } }
                }
            }
        }
        PrimaryButton(
            text = stringResource(R.string.beta_codes_make),
            state = when {
                busy -> ButtonState.Loading
                status?.canIssue != true || left <= 0 -> ButtonState.Disabled
                else -> ButtonState.Idle
            },
            onClick = onMake,
            modifier = Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter, vertical = 16.dp).testTag("beta-codes-make"),
        )
    }
}

/**
 * 서버 시각(timestamptz) — PostgREST 는 "2026-11-17T10:00:00+00:00" 처럼 시차를 붙여 보낸다. 안드로이드 13 이하의
 * `Instant.parse` 는 "Z" 만 읽어 날짜가 비었다(점검 2026-11-17 #21) — 시차 붙은 모양을 먼저 읽고, 못 읽으면 "Z" 모양으로.
 */
internal fun serverInstant(iso: String?): Instant? {
    val text = iso?.trim()?.takeIf { it.isNotEmpty() } ?: return null
    return runCatching { java.time.OffsetDateTime.parse(text).toInstant() }.getOrNull()
        ?: runCatching { Instant.parse(text) }.getOrNull()
}

@Composable
private fun BetaCodeRow(row: AccessCodeRow) {
    val c = StepUpUi.colors
    val open = row.status == "OPEN"
    val day = DateTimeFormatter.ofPattern(stringResource(R.string.beta_codes_date))
    fun fmt(iso: String?) = serverInstant(iso)?.atZone(ZoneId.systemDefault())?.format(day)
    // 테스트 판(debug · qa)은 테스트 APK 받기 주소, 스토어 판은 홈페이지 — 스토어 앱이 밖의 APK 를 나누지 않게
    val host = com.stepup.android.core.InviteLinks.HOST
    val appLink = if (com.stepup.android.BuildConfig.BUILD_TYPE == "debug" || com.stepup.android.BuildConfig.BUILD_TYPE == "qa") {
        "https://" + host + "/downloads/StepUp-MVP.apk"
    } else {
        "https://" + host
    }
    val share = stringResource(R.string.beta_code_share_text, row.code, appLink)
    var sharing by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 84.dp).padding(start = 20.dp, end = 16.dp, top = 14.dp, bottom = 14.dp)
            .testTag("beta-code-" + row.code),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                row.code, style = StepUpUi.type.numberStat.copy(fontSize = 24.sp, lineHeight = 28.sp, letterSpacing = .06.em),
                color = if (open) c.label else c.secondaryLabel, maxLines = 1,
            )
            fmt(row.createdAt)?.let {
                Text(it, style = runTextStyle(15.sp, c.tertiaryLabel, FontWeight.Medium), modifier = Modifier.padding(top = 2.dp))
            }
        }
        if (open) {
            Box(
                Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(50)).background(V3Tint.Blue.face())
                    .feedbackClickable(role = androidx.compose.ui.semantics.Role.Button, onClick = { sharing = true })
                    .padding(horizontal = 18.dp).testTag("beta-code-share-" + row.code),
                contentAlignment = Alignment.Center,
            ) {
                Text(stringResource(R.string.pv3_bc_send), style = runTextStyle(16.sp, V3Tint.Blue.tint(), FontWeight.Bold))
            }
            if (sharing) {
                val cardTitle = stringResource(R.string.v13_code_card_title)
                val until = stringResource(R.string.beta_code_open, fmt(row.expiresAt) ?: "")
                com.stepup.android.ui.components.StepUpShareSheet(
                    options = listOf(
                        com.stepup.android.ui.components.ShareCardOption("code", stringResource(R.string.beta_code_share)) { ctx ->
                            com.stepup.android.ui.components.ShareCards.invite(ctx, cardTitle, row.code, listOf(until), row.code)
                        },
                    ),
                    text = share, fileName = "StepUp-code-" + row.code, onDismiss = { sharing = false },
                    title = stringResource(R.string.v13_code_share_title), link = appLink,
                )
            }
        } else {
            Text(
                stringResource(
                    when (row.status) {
                        "USED" -> R.string.pv3_bc_used
                        "EXPIRED" -> R.string.pv3_bc_expired
                        else -> R.string.pv3_bc_closed
                    },
                ),
                style = runTextStyle(16.sp, c.tertiaryLabel, FontWeight.SemiBold),
            )
        }
    }
}
