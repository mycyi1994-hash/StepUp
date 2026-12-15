package com.stepup.android.ui.screens.walk

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import com.airbnb.lottie.compose.LottieAnimation
import com.airbnb.lottie.compose.LottieCompositionSpec
import com.airbnb.lottie.compose.rememberLottieComposition
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.stepup.android.R
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.tier
import com.stepup.android.ui.components.MapTiles
import com.stepup.android.ui.components.RunStartWordmark
import com.stepup.android.ui.components.prewarmRunStartWordmark
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.TilePlan
import com.stepup.android.ui.components.label
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.items.durabilityPercent
import com.stepup.android.ui.screens.items.rememberShoeRules
import com.stepup.android.ui.screens.items.shoeName
import com.stepup.android.ui.theme.StepUpNumbers
import com.stepup.android.ui.theme.StepUpSans
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.components.joinSentences

/*
 * 자유러닝 시작 플로(2026-10-17 전달본 — docs/redesign/free-run-start-2026-10-17).
 *
 * 자유러닝 시작 → 신발 점검(SHOE_CHECK, 시트) → 출발 확인 창(출발할까요?) → 권한 · 위치 기능(PREPARING, 기존 안내)
 * → 러닝 기록 시작 + 3 · 2 · 1 · 0(COUNTDOWN) → StepUP!(LAUNCH) → 가운데에서 지도가 펼쳐짐(REVEAL) → 기존 자유 러닝 화면(RUNNING).
 * 기록은 연출 앞에서 켜고(2026-11-26) 연출은 그 위에 다 보인다(2026-12-01).
 * 카운트다운에는 스댕이 · 숫자 풍선만 둔다(2026-12-02 스댕이 판) — 제목 · 안내 · 취소 버튼은 없다. 기록 전 그만두기는 시스템 뒤로 가기.
 * 시간 · 거리 · 위치 · 일시정지 · 종료 · 신발 · 보상은 기존 러닝 서비스 그대로다 — 여기서는 시작 순간만 정한다.
 */

internal val StartNavy = Color(0xFF061B30)
private val StartAccent = Color(0xFF1450FF)
private val StartArcTip = Color(0xFF72A6FF)
private val StartRevealLead = Color(0xFF5287FF)
internal val StartGlow = Color(0x1F1450FF)

private val CheckBackdrop = Color(0xBA020B16)
private val CheckFace = Color(0xFF102940)
private val CheckEdge = Color(0xFF32516D)
private val CheckClose = Color(0xFFAAC0D8)
private val CheckSubtle = Color(0xFFA9C5E7)
private val CheckLabel = Color(0xFFAFC2DA)
private val CheckValue = Color(0xFF60D5EE)
private val CheckMeterTrack = Color(0xFF294663)
private val CheckMeterFill = Color(0xFF4ED2E8)
private val CheckReadyIcon = Color(0xFF61D6B6)
private val CheckReadyText = Color(0xFFADC4DA)
private val CheckWarnIcon = Color(0xFFFFC65C)
private val CheckWarnText = Color(0xFFFFE2A8)
private val CheckBack = Color(0xFFB5C6DA)
private val CheckFloor = Color(0x55436B8B)

private val CheckShape = RoundedCornerShape(25.dp)
private val CheckButtonShape = RoundedCornerShape(15.dp)

// ── 신발 점검(SHOE_CHECK) ───────────────────────────────────────────

/**
 * 출발 전 신발 점검 — 신고 있는 신발의 그림 · 등급 · 레벨 · 남은 내구도(실제 값). "이 신발로 출발"만 카운트다운으로 간다.
 * 돌아가기 · 닫기 · 뒤로는 아무것도 시작하지 않는다. 신발을 신지 않았으면 그 사실을 알리고(지금처럼 신발 없이도 달릴 수 있다)
 * "러닝 시작"으로 같은 흐름을 잇는다.
 * 버튼은 셋 — 이 신발로 출발 · 돌아가기 · 신발 교체(2026-10-26). 신발 교체나 신발 그림을 누르면 내 신발 목록이 열리고,
 * 신발은 1초 꾹 눌러야 골라진다(누르는 동안 줄이 차오르고 살짝 작아진다 — 스치듯 눌러 바뀌지 않게).
 */
@Composable
internal fun FreeRunShoeCheck(
    shoe: Sneaker?,
    shoes: List<Sneaker>,
    wearing: Boolean,
    onWear: (Long, (Boolean) -> Unit) -> Unit,
    onStart: () -> Unit,
    onCancel: () -> Unit,
    /** 다 닳은 신발의 "수리" — 이 신발의 수리 시트를 연다(null 이면 줄을 두지 않는다) */
    onRepair: ((Long) -> Unit)? = null,
    /** 이번 러닝에 고를 수 있는 아이템(가진 것만, 서버 0106) — 비어 있으면 줄을 두지 않는다 */
    runItems: List<com.stepup.android.domain.BagItem> = emptyList(),
    pickedItems: Set<com.stepup.android.domain.ItemKind> = emptySet(),
    onPickItem: (com.stepup.android.domain.ItemKind) -> Unit = {},
    /** 아이템 없이도 이미 켜진 적립 배수(보상 이벤트 · 24시간 부스터) — 이보다 크지 않은 배수 아이템은 고르지 못한다 */
    coveredRewardMult: Double = 1.0,
    /** 오늘 적립 한도(에너지)를 다 썼다 — 이 러닝은 적립이 없다는 한 줄(출발은 그대로 된다) */
    energyUsedUp: Boolean = false,
    /** 오늘 남은 에너지로 이 신발이 적립할 걸음([todayEarnableSteps]) — 모르면 null(신발 줄이 적립 분을 약속하지 않는다) */
    energySteps: Int? = null,
) {
    // 잠금 화면 덮개가 덮고 있으면 창을 띄우지 않는다(LockCover)
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    // 13차(2026-11-26 S-399) — 가운데 팝업 대신 아래에서 올라오는 시트(지도 판 위로). 닫기는 손잡이 · X
    com.stepup.android.ui.components.RunSheet(onDismiss = onCancel, closeTag = "run-shoe-check-close") {
        FreeRunShoeCheckContent(
            shoe, onStart, onCancel, shoes = shoes, wearing = wearing, onWear = onWear, onRepair = onRepair,
            runItems = runItems, pickedItems = pickedItems, onPickItem = onPickItem,
            coveredRewardMult = coveredRewardMult, energyUsedUp = energyUsedUp, energySteps = energySteps,
        )
    }
}

/** [FreeRunShoeCheck] 의 화면(시트 안) — 시안 검사가 창 없이 그린다 */
@Composable
internal fun FreeRunShoeCheckContent(
    shoe: Sneaker?,
    onStart: () -> Unit,
    onCancel: () -> Unit,
    modifier: Modifier = Modifier,
    shoes: List<Sneaker> = emptyList(),
    wearing: Boolean = false,
    onWear: (Long, (Boolean) -> Unit) -> Unit = { _, _ -> },
    onRepair: ((Long) -> Unit)? = null,
    runItems: List<com.stepup.android.domain.BagItem> = emptyList(),
    pickedItems: Set<com.stepup.android.domain.ItemKind> = emptySet(),
    onPickItem: (com.stepup.android.domain.ItemKind) -> Unit = {},
    coveredRewardMult: Double = 1.0,
    energyUsedUp: Boolean = false,
    energySteps: Int? = null,
    /** 출발 확인 창을 처음부터 띄운다 — 화면 검사가 창을 찍을 때만 */
    confirmOpen: Boolean = false,
) {
    // 신발 교체(S-400)는 같은 시트 안에서 바뀐다. 뒤로 가기는 확인으로 돌아온다
    var picking by rememberSaveable { mutableStateOf(false) }
    // 출발 확인 창(2026-12-01 solo-03 ~ 06) — "이 신발로 출발"은 창을 띄우고, 창의 "출발"이 기록을 켠다
    var confirming by rememberSaveable { mutableStateOf(confirmOpen) }
    var pickFailed by remember { mutableStateOf(false) }
    val canChange = shoes.isNotEmpty()
    BackHandler(enabled = picking) { picking = false }
    val context = LocalContext.current
    // StepUP! 그림을 뒤에서 풀어 둔다(전환 중에 풀지 않게)
    LaunchedEffect(Unit) { prewarmRunStartWordmark(context) }
    // 출발은 한 번만 — 연타 · 겹친 누름에도 시작 요청은 하나다
    var fired by remember { mutableStateOf(false) }
    val ask = { if (!fired && !wearing) confirming = true }
    val go = {
        if (!fired) {
            fired = true
            confirming = false
            onStart()
        }
    }
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val motion = LocalMotion.current
    val rules = rememberShoeRules()
    // 이미 켜진 배수(보상 이벤트 · 24시간 부스터)와 같거나 작은 배수 아이템 — 서버는 큰 것 하나만 쓰므로 고르면 아이템만 사라진다
    fun covered(item: com.stepup.android.domain.BagItem): Boolean =
        item.kind.group == "REWARD" && coveredRewardMult > 1.0 && (item.value ?: 1.0) <= coveredRewardMult
    Column(modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag("run-shoe-check")) {
        if (picking) {
            // 3판(2026-12-01 12-shoe-pick) — 2열 카드, 1초 꾹 눌러 신는다(착용은 예전 그대로 onWear)
            ShoePickV3(
                shoes = shoes, current = shoe?.id, wearing = wearing, failed = pickFailed,
                onPick = { id ->
                    if (id == shoe?.id) {
                        picking = false
                    } else {
                        pickFailed = false
                        onWear(id) { worn -> if (worn) picking = false else pickFailed = true }
                    }
                },
                onBack = { picking = false },
            )
        } else {
            Text(
                stringResource(R.string.v13_check_title), color = c.label, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.padding(end = 40.dp).semantics { heading() }.testTag("run-shoe-check-title"),
            )
            Spacer(Modifier.height(16.dp))
            // 다 닳았는가 · 곧 닳는가 — 신발 수명과 오늘 에너지 가운데 먼저 끝나는 쪽(runCheckLine)
            val line = shoe?.let { runCheckLine(it, rules, energySteps) }
            val worn = line == ShoeCheckLine.WornOut || line == ShoeCheckLine.WornNoEnergy
            // 능력치 대격변(0130) — 손상된 신발은 100% 수리 전까지 적립이 없다: 출발을 막고 수리로. 0% 로 출발하면 손상될 수 있다고 한 줄
            val v5State = com.stepup.android.domain.StatV5Live.state.collectAsState().value
            val v5Shoe = shoe?.let { v5State?.shoe(it.id) }
            if (shoe != null) {
                // 파란 무대는 창이 위에 있는 동안 · 모션 줄이기 · 앱이 뒤일 때 멈춘다(decorative)
                SoloShoeStage(
                    shoe, animate = motion.decorative && !confirming,
                    onChange = if (canChange && !wearing) ({ picking = true }) else null,
                )
                Spacer(Modifier.height(12.dp))
                SoloStatCells(
                    shoe, rules, urgent = worn || line is ShoeCheckLine.Low,
                    onRepair = onRepair?.takeIf { !wearing }?.let { repair -> { repair(shoe.id) } },
                )
                // 적립 시간 한 줄 — 신발 수명과 오늘 에너지 가운데 먼저 끝나는 쪽 · 닳은 신발(runCheckLine). 손상은 아래 v5 줄이 알린다
                if (line != null && v5Shoe?.damaged != true) {
                    val urgent = worn || line is ShoeCheckLine.Low
                    Text(
                        shoeCheckLineText(line, rules), color = if (urgent) c.live else c.secondaryLabel, fontSize = 14.sp,
                        modifier = Modifier.padding(top = 10.dp)
                            .testTag(if (urgent) "run-shoe-check-low-durability" else "run-shoe-check-earn"),
                    )
                }
            } else {
                CheckNoShoe()
            }
            // 오늘 적립 한도를 다 썼다 — 출발은 그대로 된다
            if (energyUsedUp) CheckEnergyUsedUp()
            // 이번 러닝에 쓸 아이템(0106) — 배번 칸 셋, 눌러 고른다(같은 묶음은 하나만 — RunItemPicks)
            if (runItems.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                SoloItemTiles(runItems, pickedItems, onPickItem, enabled = !wearing, coveredRewardMult = coveredRewardMult)
            }
            Spacer(Modifier.height(16.dp))
            // 13차 S-424 · S-425 — 다 닳은 신발이면 주 버튼은 수리하기(값은 수리 창이 서버 견적으로), 아래 "그대로 출발"(출발은 막지 않는다)
            val wornOut = shoe != null && onRepair != null && com.stepup.android.ui.screens.items.repairable(shoe) && worn
            if (v5Shoe?.damaged == true || (wornOut && v5Shoe != null)) {
                Text(
                    stringResource(if (v5Shoe?.damaged == true) R.string.v5_damaged_line else R.string.v5_worn_warn),
                    color = c.live, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.fillMaxWidth().padding(bottom = 12.dp).testTag("run-shoe-check-v5-warn"),
                )
            }
            if (v5Shoe?.damaged == true && shoe != null) {
                com.stepup.android.ui.components.PrimaryButton(
                    stringResource(R.string.care_repair), { onRepair?.invoke(shoe.id) },
                    state = if (wearing || onRepair == null) com.stepup.android.ui.components.ButtonState.Disabled
                        else com.stepup.android.ui.components.ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().testTag("run-shoe-check-repair-primary"),
                    large = true,
                )
            } else if (wornOut && shoe != null && onRepair != null) {
                com.stepup.android.ui.components.PrimaryButton(
                    stringResource(R.string.care_repair), { onRepair(shoe.id) },
                    state = if (wearing) com.stepup.android.ui.components.ButtonState.Disabled else com.stepup.android.ui.components.ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().testTag("run-shoe-check-repair-primary"),
                    large = true,
                )
                Text(
                    stringResource(R.string.v13_check_go_anyway), color = c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = 8.dp).clip(RoundedCornerShape(12.dp))
                        .feedbackClickable(enabled = !wearing, role = androidx.compose.ui.semantics.Role.Button, onClick = ask)
                        .padding(vertical = 12.dp).testTag("run-shoe-check-go"),
                )
            } else {
                com.stepup.android.ui.components.PrimaryButton(
                    stringResource(if (shoe != null) R.string.run_free_check_go else R.string.home_start_run), ask,
                    state = if (wearing) com.stepup.android.ui.components.ButtonState.Disabled else com.stepup.android.ui.components.ButtonState.Idle,
                    modifier = Modifier.fillMaxWidth().testTag("run-shoe-check-go"),
                    large = true,
                )
            }
        }
    }
    if (confirming && !picking && !fired) {
        // 창에는 이번 출발에 실릴 아이템만(가진 것 · 지금 쓸모 있는 것) — 그림 · 이름만
        val applied = runItems.filter { it.kind in pickedItems && it.qty > 0 && !covered(it) }.map { it.kind }.sortedBy { it.ordinal }
        SoloStartConfirm(shoe, applied, onGo = go, onCancel = { confirming = false })
    }
}

/** 신발 그림 — 카드 안쪽 여백까지 조금 넓혀(좌우 12dp) 그림자 위에 놓는다. 그림의 보이는 부분만 맞춘다 */
@Composable
private fun CheckShoe(shoe: Sneaker, onClick: (() -> Unit)?) {
    Box(
        Modifier.padding(top = 10.dp, bottom = 3.dp).bleed(12.dp).height(174.dp)
            .then(if (onClick != null) Modifier.clip(RoundedCornerShape(18.dp)).feedbackClickable(onClick = onClick) else Modifier)
            .drawBehind {
                val rx = size.width * 0.45f
                val ry = size.height * 0.10f
                val c = Offset(size.width / 2f, size.height * 0.91f)
                scale(rx / ry, 1f, pivot = c) {
                    drawCircle(Brush.radialGradient(listOf(CheckFloor, Color.Transparent), center = c, radius = ry), radius = ry, center = c)
                }
            }
            .testTag("run-shoe-check-art"),
    ) {
        ShoeArtThumbnail(
            shoe, Modifier.align(Alignment.TopCenter).padding(top = 13.dp).fillMaxWidth(0.83f).height(139.dp),
            failedTint = CheckSubtle, sample = ShoeArtFull,
        )
    }
}


/** 이 앱이 배터리 최적화(절전) 대상인가 — 그러면 폰에 따라(삼성 · 샤오미 등) 화면이 꺼진 뒤 위치 · 걸음이 늦게 오거나 끊긴다 */
internal fun batteryRestricted(context: android.content.Context): Boolean =
    runCatching {
        val pm = context.getSystemService(android.content.Context.POWER_SERVICE) as android.os.PowerManager
        pm.isIgnoringBatteryOptimizations(context.packageName).not()
    }.getOrDefault(false)

/**
 * 배터리 안내(2026-11-26 테스터 "화면을 띄운 상태에서 껐더니 측정이 안 됐다 · 백그라운드 설정 문제 같다") — 절전 대상이면
 * "화면을 꺼도 끊기지 않게 배터리 사용을 「제한 없음」으로" 한 줄과 "설정 열기"(앱 정보 › 배터리). 앱으로 돌아오면 다시 읽어,
 * 바꿨으면 줄이 사라진다. 출발을 막지 않는다. 예외 요청 권한(REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)은 쓰지 않는다(Play 정책).
 */
/**
 * 배터리 안내(13차 — 처음 한 번, 출발 전 신발 확인 앞에서). 이 앱이 절전 대상일 때만 뜬다: "화면을 꺼도 기록이 끊기지 않게 배터리 사용을
 * 「제한 없음」으로" + "설정 열기"(앱 정보) · "다음에". 어느 쪽이든 다시 띄우지 않는다. 출발을 막지 않는다 — 닫으면 [onDone] 으로 이어진다.
 * 예외 요청 권한(REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)은 쓰지 않는다(Play 정책).
 */
@Composable
internal fun BatteryOnceSheet(onDone: () -> Unit) {
    val context = LocalContext.current
    val c = com.stepup.android.ui.components.StepUpUi.colors
    com.stepup.android.ui.components.RunSheet(onDismiss = onDone, modifier = Modifier.testTag("run-battery-sheet")) {
        Text(stringResource(R.string.v13_battery_title), color = c.label, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
            modifier = Modifier.padding(end = 40.dp).semantics { heading() })
        Spacer(Modifier.height(8.dp))
        Text(stringResource(R.string.run_battery_hint), color = c.secondaryLabel, fontSize = 15.sp)
        Spacer(Modifier.height(20.dp))
        com.stepup.android.ui.components.PrimaryButton(
            stringResource(R.string.run_battery_open), {
                com.stepup.android.core.ExternalIntents.openAppSettings(context)
                onDone()
            }, arrow = false, modifier = Modifier.fillMaxWidth().testTag("run-battery-open"),
        )
        Text(
            stringResource(R.string.v13_battery_later), color = c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 6.dp).clip(RoundedCornerShape(10.dp))
                .feedbackClickable(onClick = onDone).padding(horizontal = 16.dp, vertical = 12.dp).testTag("run-battery-later"),
        )
    }
}

/** 오늘 적립 한도를 다 썼다 — 이 러닝은 적립이 없다(기록은 남는다). 경고 줄과 같은 모양, 버튼은 더하지 않는다 */
@Composable
private fun CheckEnergyUsedUp() {
    // 시트는 흰(어두운 테마는 남색) 면 — 글자는 화면 색으로
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Row(Modifier.fillMaxWidth().padding(top = 12.dp).testTag("run-shoe-check-energy-empty"), verticalAlignment = Alignment.Top) {
        Icon(Icons.Outlined.Warning, contentDescription = null, tint = c.live, modifier = Modifier.padding(top = 2.dp).size(15.dp))
        Spacer(Modifier.width(8.dp))
        Text(stringResource(R.string.run_check_energy_empty), style = checkText(13.sp, c.live))
    }
}

/** 신발을 신지 않았다 — 지금처럼 신발 없이도 달릴 수 있다. 그 사실만 알린다 */
@Composable
private fun CheckNoShoe() {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    Column(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp).testTag("run-shoe-check-none")) {
        Text(stringResource(R.string.home_no_shoe_title), style = checkText(17.sp, c.label, FontWeight.SemiBold))
        Spacer(Modifier.height(8.dp))
        Text(stringResource(R.string.home_no_shoe_body), style = checkText(14.sp, c.secondaryLabel))
    }
}

/** 점검 카드의 보조 버튼(돌아가기 · 신발 교체) — 같은 크기 */
@Composable
private fun CheckSecondaryButton(text: String, onClick: () -> Unit, tag: String, modifier: Modifier, outlined: Boolean = false) {
    Box(
        modifier.heightIn(min = 50.dp).clip(CheckButtonShape)
            .then(if (outlined) Modifier.border(1.dp, CheckEdge, CheckButtonShape) else Modifier)
            .feedbackClickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 6.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = checkText(14.sp, if (outlined) Color.White else CheckBack, FontWeight.Medium), maxLines = 2,
            overflow = TextOverflow.Ellipsis)
    }
}

/**
 * 신발 고르기 — 내 신발 목록. 신발은 1초 꾹 눌러야 골라진다: 누르는 동안 줄이 왼쪽부터 파랗게 차고 살짝 작아지며,
 * 다 차면 진동과 함께 그 신발을 신는다(신발 탭과 같은 착용 — 서버가 바뀐 것을 확인한 뒤 점검으로 돌아온다).
 * 짧게 누르면 아무것도 바뀌지 않고 "1초 꾹 눌러 골라요"가 한 번 흔들린다.
 */

@Composable
private fun ShoePickList(
    shoes: List<Sneaker>,
    current: Long?,
    wearing: Boolean,
    failed: Boolean,
    onPick: (Long) -> Unit,
    onBack: () -> Unit,
) {
    var nudge by remember { mutableIntStateOf(0) }
    val shake = remember { Animatable(0f) }
    LaunchedEffect(nudge) {
        if (nudge > 0) {
            for (x in listOf(6f, -5f, 3f, 0f)) shake.animateTo(x, tween(55))
        }
    }
    Text(
        stringResource(R.string.run_shoe_pick_title),
        style = checkText(22.sp, Color.White, FontWeight.Bold, 1.33f, (-0.036).em),
        modifier = Modifier.padding(end = 36.dp).semantics { heading() }.testTag("run-shoe-pick-title"),
    )
    Spacer(Modifier.height(4.dp))
    Text(
        stringResource(if (failed) R.string.run_shoe_pick_failed else R.string.run_shoe_pick_hint),
        style = checkText(13.sp, if (failed) CheckWarnText else CheckSubtle),
        modifier = Modifier.graphicsLayer { translationX = shake.value * density }
            .semantics { liveRegion = LiveRegionMode.Polite }.testTag("run-shoe-pick-hint"),
    )
    Spacer(Modifier.height(14.dp))
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (item in shoes) {
            ShoePickRow(
                shoe = item, worn = item.id == current, enabled = !wearing,
                onPick = { onPick(item.id) }, onTap = { nudge++ },
            )
        }
    }
    CheckSecondaryButton(
        stringResource(R.string.run_free_check_back), onBack, "run-shoe-pick-back",
        Modifier.padding(top = 16.dp).fillMaxWidth(),
    )
}

/** 신발 한 줄 — 그림 · 이름 · 등급 · 레벨 · 남은 내구도. 1초 꾹 눌러 고른다 */
@Composable
private fun ShoePickRow(shoe: Sneaker, worn: Boolean, enabled: Boolean, onPick: () -> Unit, onTap: () -> Unit) {
    val view = LocalView.current
    val reduced = LocalMotion.current.reduced
    val progress = remember { Animatable(0f) }
    val pick by rememberUpdatedState(onPick)
    val tap by rememberUpdatedState(onTap)
    val shape = RoundedCornerShape(16.dp)
    val name = shoe.shoeName()
    val grade = stringResource(R.string.run_free_check_grade_level, shoe.tier.label(), shoe.level)
    val points = durabilityPercent(shoe)
    val holdLabel = stringResource(R.string.run_shoe_pick_hint)
    androidx.compose.runtime.LaunchedEffect(enabled) { if (!enabled) progress.snapTo(0f) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp)
            .graphicsLayer {
                val k = if (reduced) 1f else 1f - 0.035f * progress.value
                scaleX = k
                scaleY = k
            }
            .clip(shape)
            .background(if (worn) CheckEdge.copy(alpha = .55f) else Color(0x14FFFFFF), shape)
            .border(1.dp, if (worn) StartArcTip else CheckEdge, shape)
            .drawBehind { drawRect(StartAccent.copy(alpha = .45f), size = size.copy(width = size.width * progress.value)) }
            .semantics(mergeDescendants = true) {
                role = androidx.compose.ui.semantics.Role.Button
                contentDescription = "$name, $grade"
                onClick(label = holdLabel) { tap(); true }
                if (enabled) onLongClick(label = name) { pick(); true }
            }
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                detectTapGestures(onPress = {
                    view.performHapticFeedback(android.view.HapticFeedbackConstants.VIRTUAL_KEY)
                    var done = false
                    val job = scope.launch {
                        progress.animateTo(1f, tween(PICK_HOLD_MS, easing = androidx.compose.animation.core.LinearEasing))
                        done = true
                        view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
                        pick()
                    }
                    tryAwaitRelease()
                    if (!done) {
                        job.cancel()
                        scope.launch { progress.animateTo(0f, tween(180)) }
                        tap()
                    } else {
                        scope.launch { progress.animateTo(0f, tween(250)) }
                    }
                })
            }
            .padding(horizontal = 10.dp, vertical = 8.dp)
            .testTag("run-shoe-pick-${shoe.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ShoeArtThumbnail(shoe, Modifier.size(width = 64.dp, height = 48.dp), failedTint = CheckSubtle)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(name, style = checkText(15.sp, Color.White, FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(grade, style = checkText(12.sp, CheckSubtle), maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            if (worn) {
                Text(stringResource(R.string.run_shoe_pick_wearing), style = checkText(11.sp, StartArcTip, FontWeight.SemiBold), maxLines = 1)
            }
            Text("$points%", style = TextStyle(fontFamily = StepUpNumbers, fontWeight = FontWeight.SemiBold, fontSize = 17.sp,
                color = CheckValue, fontFeatureSettings = "tnum"))
        }
    }
}

/** 신발을 고르는 데 누르고 있어야 하는 시간(ms) — 2026-10-26 사용자 "1초 꾹" */
private const val PICK_HOLD_MS = 1_000

private fun checkText(
    size: androidx.compose.ui.unit.TextUnit,
    color: Color,
    weight: FontWeight = FontWeight.Normal,
    height: Float = 1.45f,
    spacing: androidx.compose.ui.unit.TextUnit = (-0.01).em,
) = TextStyle(fontFamily = StepUpSans, fontWeight = weight, fontSize = size, color = color, lineHeight = height.em, letterSpacing = spacing)

/** 부모의 안쪽 여백 밖으로 좌우 [by] 만큼 넓힌다(시안의 margin: 0 -12px) */
private fun Modifier.bleed(by: Dp): Modifier = layout { measurable, constraints ->
    val extra = (by.roundToPx() * 2)
    val width = (constraints.maxWidth + extra).coerceAtLeast(0)
    val placeable = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
    layout(constraints.maxWidth, placeable.height) { placeable.place(-by.roundToPx(), 0) }
}

// ── 3 · 2 · 1 · 0 → StepUP! → 지도 펼침 ─────────────────────────────

/**
 * 시퀀스 하나의 주인 — 단조 증가 시간(화면 프레임 시계)으로 COUNTDOWN → LAUNCH → REVEAL 을 한 번에 몬다.
 *
 * - 시각은 앱이 화면에 있을 때만 흐른다. 멈췄다 돌아오면 그 자리부터 잇는다(백그라운드에서 러닝 서비스를 켜지 않는다 —
 *   안드로이드 12+ 가 막는다). 화면을 돌려도 시각 · 시작 요청을 기억해 다시 세거나 두 번 시작하지 않는다.
 * - 러닝 기록은 이 화면이 뜨는 순간(출발 확인 창의 "출발"을 누른 순간) 한 번만 [onStartSession] 으로 시작한다(2026-11-26 — 예전엔 3·2·1 뒤 펼침에서).
 *   연출은 그 위에 3 · 2 · 1 · 0 부터 다 보이고(2026-12-01 — [FreeRunStartMotion.RECORD_AT]), 러닝이 실제로 켜진 것을 본 뒤에 지도를 펼친다.
 *   연출 도중 앱을 떠났다 돌아오면 숫자를 이어 세지 않고 StepUP! 부터([FreeRunStartMotion.afterAway]) — 기록은 그동안에도 돌았다.
 *   시작이 거절되면(끝나지 않은 러닝 · 저장 공간) · 오래 켜지지 않으면 [onFailed] — 기존 안내로 돌아간다.
 * - 기록 전 시스템 뒤로 가기는 [onCancel](아무것도 시작하지 않는다). 시작을 요청한 뒤로는 연출을 건너뛰어 바로 펼치고,
 *   펼친 뒤의 뒤로 가기는 기존 러닝 화면의 규칙(일시정지)을 따른다.
 * - 이미 달리는 러닝이 있으면(되살린 러닝 · 알림에서 켠 러닝) 카운트다운을 보이지 않고 바로 [onFinished].
 * - 3-2-1 동안 위치를 미리 찾고(러닝 서비스가 이어 받는다) 지금 자리의 지도 타일을 받아 둔다 — 어느 것도 기다리지 않는다.
 */
@Composable
internal fun FreeRunStartSequence(
    sessionActive: Boolean,
    startRefusals: Int,
    onStartSession: () -> Boolean,
    onFinished: () -> Unit,
    onFailed: () -> Unit,
    onCancel: () -> Unit,
) {
    val motion = LocalMotion.current
    // 시작할 때의 모션 설정으로 끝까지 — 도중에 바뀌어도 한 흐름이다
    val reduced = rememberSaveable { motion.reduced }
    var clock by rememberSaveable { mutableLongStateOf(FreeRunStartMotion.RECORD_AT) }
    var requestedAt by rememberSaveable { mutableLongStateOf(-1L) }
    var refusalsAtRequest by rememberSaveable { mutableIntStateOf(0) }
    var revealAt by rememberSaveable { mutableLongStateOf(-1L) }
    val active by rememberUpdatedState(sessionActive)
    val refusals by rememberUpdatedState(startRefusals)
    val start by rememberUpdatedState(onStartSession)
    val finished by rememberUpdatedState(onFinished)
    val failed by rememberUpdatedState(onFailed)
    val lifecycle = LocalLifecycleOwner.current.lifecycle

    LaunchedEffect(Unit) {
        if (active && requestedAt < 0) {
            finished()
            return@LaunchedEffect
        }
        // 누른 순간 기록을 켠다 — 이 화면은 "이 신발로 출발"을 누른 바로 뒤라 앱이 앞에 있다(러닝 서비스를 켤 수 있다).
        // 그 뒤로 화면을 끄거나 다른 앱으로 넘어가도 기록은 이어진다. 연출은 앱이 보일 때만 나아간다
        if (requestedAt < 0) {
            requestedAt = clock
            refusalsAtRequest = refusals
            if (!start()) {
                failed()
                return@LaunchedEffect
            }
        }
        var last = withFrameNanos { it }
        var away = false
        while (true) {
            val now = withFrameNanos { it }
            val step = ((now - last) / 1_000_000L).coerceIn(0L, FreeRunStartMotion.MAX_FRAME_MS)
            last = now
            if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                away = true
                continue
            }
            if (away) {
                away = false
                clock = FreeRunStartMotion.afterAway(clock)
            }
            clock += step
            when {
                revealAt < 0 -> when {
                    active && clock >= FreeRunStartMotion.REVEAL_AT -> revealAt = clock
                    refusals != refusalsAtRequest || clock - requestedAt >= FreeRunStartMotion.START_TIMEOUT_MS -> {
                        failed()
                        return@LaunchedEffect
                    }
                }
                clock - revealAt >= FreeRunStartMotion.revealDuration(reduced) -> {
                    finished()
                    return@LaunchedEffect
                }
            }
        }
    }
    // 기록 전 — 시작 취소(아무것도 시작하지 않는다)
    BackHandler(enabled = requestedAt < 0) { onCancel() }
    // 시작을 요청한 뒤 펼침이 끝날 때까지 — 화면을 닫지 않는다. 러닝이 이미 켜졌으면 3·2·1 을 건너뛰어 바로 펼친다
    // (연출 위에서 뒤로 가기가 아래 러닝을 멈추면 "3 · 2 · 1 · StepUP!" 뒤에 멈춘 러닝이 드러났다). 펼친 뒤로는 러닝 화면의 규칙(일시정지)
    BackHandler(enabled = requestedAt >= 0) {
        if (sessionActive && revealAt < 0) clock = maxOf(clock, FreeRunStartMotion.REVEAL_AT)
    }

    // 지금 자리를 미리 찾고 그 둘레 지도 타일을 받아 둔다 — 펼친 지도가 바로 그려지게(기다리지 않는다)
    val here = rememberCurrentLocation(enabled = !sessionActive)
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val window = LocalWindowInfo.current.containerSize
    val latestHere by rememberUpdatedState(here)
    LaunchedEffect(Unit) {
        // 처음 자리를 안 순간 한 번 — 펼친 뒤 위치 받기를 멈춰도(러닝 서비스가 이어 받는다) 받던 타일은 끝까지 받는다
        val center = snapshotFlow { latestHere }.filterNotNull().first()
        // 러닝 화면 지도는 화면 위쪽 약 70%(아래는 기록 판)
        runCatching { prefetchRunMapTiles(context, center, window.width, (window.height * 0.7f).toInt(), density) }
    }

    FreeRunStartStage(
        clock = { clock },
        revealSince = { if (revealAt >= 0) clock - revealAt else null },
        reduced = reduced,
    )
}

/**
 * 3·2·1·0 → StepUP! → 지도 펼침의 그림 — 시각만 받아 그린다(상태 없음). [clock] 은 3 이 보인 때부터(ms),
 * [revealSince] 는 지도 펼침이 시작된 때부터(ms, 아직이면 null). 시안 검사가 같은 그림을 고정 시각으로 찍는다.
 *
 * 2026-12-02 스댕이 판(안 C — 사용자 "스댕이 느낌 강하게, 새로"): 밤 트랙의 출발선에 스댕이(Lottie)가 서서 풍선 끈을 잡고,
 * 숫자는 풍선에 크게(숫자마다 새 풍선이 톡 부풀고 둥실 흔들린다). 0 다음 풍선이 터지며 꽃가루 · StepUP! 워드마크 · 스댕이 폴짝,
 * 펼침은 지도가 위에서 비스듬히 덮어 내려오고(선행 파랑 · 강조 파랑 · 러닝 화면 순) 스댕이는 오른쪽으로 달려 나간다.
 * 풍선이 빠지는 300ms 동안 StepUP! 겹이 같은 시작점에서 들어온다 — 둘 다 없는 프레임이 없다. 장면은 두 테마 모두 같은 밤 트랙이다.
 */
@Composable
internal fun FreeRunStartStage(
    clock: () -> Long,
    revealSince: () -> Long?,
    reduced: Boolean,
    modifier: Modifier = Modifier,
) {
    // 기억해 둔 계산이 처음 받은 시계에 묶이지 않게 — 시계(함수)가 바뀌면 그 시계로 다시 센다(시각을 고정해 찍는 검사가 장면마다 새 시계를 준다)
    val currentClock by rememberUpdatedState(clock)
    val currentReveal by rememberUpdatedState(revealSince)
    val digit by remember { derivedStateOf { FreeRunStartMotion.digitAt(currentClock()) } }
    val launched by remember { derivedStateOf { currentClock() >= FreeRunStartMotion.LAUNCH_AT } }
    val countGone by remember { derivedStateOf { currentClock() >= FreeRunStartMotion.LAUNCH_AT + FreeRunStartMotion.LAUNCH_MS } }
    val happy by remember { derivedStateOf { FreeRunStartMotion.pup(currentClock(), currentReveal(), reduced).happy } }
    val wordmark = stringResource(R.string.run_free_start_wordmark)
    val context = LocalContext.current
    val photo = remember(context) { com.stepup.android.ui.screens.home.RunPhotos.decode(context, START_PHOTO) }
    val idleClip by rememberLottieComposition(LottieCompositionSpec.Asset(START_PUP_IDLE))
    val touchClip by rememberLottieComposition(LottieCompositionSpec.Asset(START_PUP_TOUCH))
    BoxWithConstraints(
        modifier.fillMaxSize()
            .graphicsLayer {
                compositingStrategy = CompositingStrategy.Offscreen
                // 모션 감소 — 지도는 덮어 내려오지 않고 200ms 교차 페이드(아래의 러닝 화면이 드러난다)
                alpha = if (reduced) {
                    revealSince()?.let { 1f - (it.toFloat() / FreeRunStartMotion.REDUCED_FADE_MS).coerceIn(0f, 1f) } ?: 1f
                } else {
                    1f
                }
            }
            .drawWithContent {
                drawContent()
                if (reduced) return@drawWithContent
                val since = revealSince() ?: return@drawWithContent
                val extra = 12.dp.toPx()
                val band = 14.dp.toPx()
                // 경계 가까이만 — 러닝 화면 경계 아래로 강조 파랑 · 선행 파랑 띠가 앞서 간 만큼(띠마다 최대 [band]) 붙어 내려온다
                fun edge(layer: FreeRunStartMotion.Layer, x: Float) =
                    FreeRunStartMotion.wipeEdge(FreeRunStartMotion.revealFraction(layer, since), x, size.width, size.height, extra)
                fun cover(at: (Float) -> Float): Path = Path().apply {
                    moveTo(-extra, -extra)
                    lineTo(size.width + extra, -extra)
                    lineTo(size.width + extra, at(size.width))
                    lineTo(-extra, at(0f))
                    close()
                }
                fun screen(x: Float) = edge(FreeRunStartMotion.Layer.SCREEN, x)
                fun accent(x: Float) = screen(x) + (edge(FreeRunStartMotion.Layer.ACCENT, x) - screen(x)).coerceIn(0f, band)
                fun lead(x: Float) = accent(x) + (edge(FreeRunStartMotion.Layer.LEAD, x) - edge(FreeRunStartMotion.Layer.ACCENT, x)).coerceIn(0f, band)
                drawPath(cover(::lead), StartRevealLead)
                drawPath(cover(::accent), StartAccent)
                // 러닝 화면 층 — 이 판에 구멍을 내 아래(이미 기록 중인 러닝 화면)를 드러낸다
                drawPath(cover(::screen), Color.Black, blendMode = BlendMode.Clear)
            }
            // 연출 동안 아래 화면을 누르지 않게 막는다
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent() } }
            .testTag("run-start-sequence"),
    ) {
        val w = maxWidth
        val h = maxHeight
        // 자리 — 393 × 852 시안: 출발선 76% · 풍선 가운데 31% · 스댕이 키 약 165dp
        val lineY = h * 0.76f
        val pupH = minOf(w * 0.42f, h * 0.2f)
        val pupBox = pupH * (PUP_LOTTIE_SIZE / PUP_ART_HEIGHT)
        val balloonW = minOf(w * 0.5f, h * 0.27f, 210.dp)
        val balloonH = balloonW * 1.15f
        val balloonY = h * 0.31f
        val density = LocalDensity.current

        // 바탕 — 밤 트랙 사진(없으면 남색), 위쪽은 살짝 눌러 풍선 · 로고가 떠 보이게
        Canvas(Modifier.fillMaxSize()) {
            drawRect(StartNavy)
            if (photo != null) {
                val scale = maxOf(size.width / photo.width, size.height / photo.height)
                val dw = photo.width * scale
                val dh = photo.height * scale
                drawImage(
                    photo,
                    dstOffset = IntOffset(((size.width - dw) / 2f).toInt(), ((size.height - dh) / 2f).toInt()),
                    dstSize = IntSize(dw.toInt(), dh.toInt()),
                    filterQuality = FilterQuality.Medium,
                )
            }
            drawRect(Brush.verticalGradient(0f to StartNavy.copy(alpha = 0.45f), 0.55f to StartNavy.copy(alpha = 0f)))
            // 출발선 — 흰 · 검정 체크 한 줄
            val cell = 16.dp.toPx()
            val top = lineY.toPx()
            drawRect(Color.White, Offset(0f, top), Size(size.width, cell))
            var x = cell
            while (x < size.width) {
                drawRect(StartLineInk, Offset(x, top), Size(cell, cell))
                x += cell * 2
            }
        }

        // 풍선 끈 — 풍선 매듭에서 스댕이 머리 위까지(풍선이 흔들리고 스댕이가 콩 뛰면 따라 움직인다). 풍선과 함께 빠진다
        if (!countGone) Canvas(Modifier.fillMaxSize()) {
            val t = clock()
            val look = FreeRunStartMotion.balloon(t, reduced)
            val exit = FreeRunStartMotion.countExit(t - FreeRunStartMotion.LAUNCH_AT, reduced)
            val pup = FreeRunStartMotion.pup(t, revealSince(), reduced)
            val half = balloonH.toPx() / 2f
            val tilt = Math.toRadians(look.tilt.toDouble())
            val knot = Offset(
                size.width / 2f - (kotlin.math.sin(tilt) * half * 0.8f).toFloat(),
                balloonY.toPx() + look.dy.dp.toPx() + (kotlin.math.cos(tilt) * half).toFloat(),
            )
            val paw = Offset(size.width / 2f, (lineY - pupH * 0.97f).toPx() - pup.hop * pupH.toPx())
            val sag = Offset((knot.x + paw.x) / 2f + 6.dp.toPx(), (knot.y + paw.y) / 2f)
            drawPath(
                Path().apply { moveTo(knot.x, knot.y); quadraticTo(sag.x, sag.y, paw.x, paw.y) },
                Color.White.copy(alpha = 0.85f * exit.alpha),
                style = Stroke(1.5.dp.toPx()),
            )
        }

        // 숫자 풍선 — 다 빠진 뒤로는 그리지 않는다(투명한 숫자를 화면 읽기가 "0"으로 읽지 않게)
        if (!countGone) {
            val tone = balloonTone(digit)
            val numberStyle = with(density) {
                TextStyle(
                    fontFamily = StepUpNumbers, fontWeight = FontWeight.ExtraBold,
                    fontSize = (balloonH * 0.56f).toSp(), lineHeight = 1.em, color = Color.White,
                    fontFeatureSettings = "tnum", platformStyle = PlatformTextStyle(includeFontPadding = false),
                    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.Both),
                )
            }
            Box(
                Modifier.offset(x = (w - balloonW) / 2, y = balloonY - balloonH / 2).size(balloonW, balloonH)
                    .graphicsLayer {
                        val t = clock()
                        val look = FreeRunStartMotion.balloon(t, reduced)
                        val exit = FreeRunStartMotion.countExit(t - FreeRunStartMotion.LAUNCH_AT, reduced)
                        alpha = look.alpha * exit.alpha
                        translationY = look.dy.dp.toPx()
                        scaleX = look.scale * exit.scale
                        scaleY = look.scale * exit.scale
                        rotationZ = look.tilt
                        // 매듭 쪽을 축으로 부풀고 흔들린다
                        transformOrigin = TransformOrigin(0.5f, 0.9f)
                    }
                    .testTag("run-start-balloon"),
            ) {
                Canvas(Modifier.fillMaxSize()) { drawBalloon(tone) }
                Text(
                    digit.toString(), style = numberStyle, maxLines = 1, softWrap = false,
                    modifier = Modifier.align(Alignment.Center).offset(y = (-4).dp)
                        .wrapContentWidth(unbounded = true)
                        .semantics { liveRegion = LiveRegionMode.Polite }
                        .testTag("run-countdown-digit"),
                )
            }
        }

        // 꽃가루 — 풍선이 터진 자리에서 퍼져 떨어진다(모션 감소면 없다)
        if (!reduced && launched) Canvas(Modifier.fillMaxSize()) {
            val p = FreeRunStartMotion.confetti(clock(), false) ?: return@Canvas
            drawConfetti(Offset(size.width / 2f, balloonY.toPx()), p)
        }

        // StepUP — 실제 워드마크 그림(투명한 겹, 카드 · 테두리 없음). 풍선이 있던 높이에
        val groupWidth = minOf(w - 48.dp, 296.dp)
        Row(
            Modifier.align(Alignment.TopCenter).offset(y = balloonY - 41.dp).width(groupWidth).height(82.dp)
                .graphicsLayer {
                    val since = revealSince()
                    val look = if (since != null) {
                        FreeRunStartMotion.wordmarkExit(since, reduced)
                    } else {
                        FreeRunStartMotion.wordmarkEnter(clock() - FreeRunStartMotion.LAUNCH_AT, reduced)
                    }
                    alpha = look.alpha
                    translationX = look.dx.dp.toPx()
                    scaleX = look.scale
                    scaleY = look.scale
                }
                .semantics {
                    if (launched) {
                        contentDescription = wordmark
                        liveRegion = LiveRegionMode.Polite
                    }
                }
                .testTag("run-start-wordmark"),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // 워드마크 그림만(2026-10-18 사용자 "UP 옆 흰 일직선 줄 — 없애")
            RunStartWordmark(groupWidth)
        }

        // 스댕이 — 발끝이 출발선 위. 숫자 동안 가만히(숨쉬기) 숫자마다 콩, StepUP! 와 함께 신난 얼굴로 폴짝, 펼침에서 오른쪽으로 쌩
        LottieAnimation(
            composition = if (happy) touchClip ?: idleClip else idleClip,
            progress = { FreeRunStartMotion.pup(clock(), revealSince(), reduced).frame },
            modifier = Modifier
                .offset(
                    x = w / 2 - pupBox * (PUP_LOTTIE_FOOT_X / PUP_LOTTIE_SIZE),
                    y = lineY + 2.dp - pupBox * (PUP_LOTTIE_FOOT_Y / PUP_LOTTIE_SIZE),
                )
                .size(pupBox)
                .graphicsLayer {
                    val look = FreeRunStartMotion.pup(clock(), revealSince(), reduced)
                    alpha = look.alpha
                    translationY = -look.hop * pupH.toPx()
                    translationX = look.dash * (w / 2 + pupBox / 2).toPx()
                    scaleX = look.scaleX
                    scaleY = look.scaleY
                    rotationZ = look.tilt
                    // 발끝을 축으로 쪼그리고 늘어난다
                    transformOrigin = TransformOrigin(PUP_LOTTIE_FOOT_X / PUP_LOTTIE_SIZE, PUP_LOTTIE_FOOT_Y / PUP_LOTTIE_SIZE)
                }
                .testTag("run-start-pup"),
        )
    }
}

/** 출발 연출의 스댕이(Lottie 4단계) · 바탕 사진 — [com.stepup.android.ui.components.prewarmRunStartWordmark] 가 미리 푼다 */
internal const val START_PUP_IDLE = "pup/lv4/idle_loop.json"
internal const val START_PUP_TOUCH = "pup/lv4/touch.json"
internal const val START_PHOTO = "01-blue-track"

/** Lottie 판(1080 정사각) 안의 스댕이 — 발끝 자리 · 4단계 스댕이 키(스댕이 방과 같은 값) */
private const val PUP_LOTTIE_SIZE = 1080f
private const val PUP_LOTTIE_FOOT_X = 540f
private const val PUP_LOTTIE_FOOT_Y = 900f
private const val PUP_ART_HEIGHT = 520f

private val StartLineInk = Color(0xFF121826)

/** 풍선 색 — 몸 · 그늘. 3 분홍 · 2 보라 · 1 파랑 · 0 분홍 */
private class BalloonTone(val body: Color, val shade: Color)

private val BalloonPink = BalloonTone(Color(0xFFF68FA0), Color(0xFFE47C90))
private val BalloonViolet = BalloonTone(Color(0xFF9A7BF2), Color(0xFF8566E2))
private val BalloonBlue = BalloonTone(Color(0xFF2A56E8), Color(0xFF2048D4))

private fun balloonTone(digit: Int): BalloonTone = when (digit) {
    2 -> BalloonViolet
    1 -> BalloonBlue
    else -> BalloonPink
}

/** 풍선 하나 — 오른쪽 아래 그늘 · 왼쪽 위 빛 · 아래 매듭. 숫자는 위에 따로 쓴다 */
private fun DrawScope.drawBalloon(tone: BalloonTone) {
    val knot = 8.dp.toPx()
    val body = Size(size.width, size.height - knot)
    drawOval(tone.shade, Offset.Zero, body)
    drawOval(tone.body, Offset.Zero, Size(body.width * 0.93f, body.height * 0.94f))
    rotate(-28f, pivot = Offset(body.width * 0.27f, body.height * 0.2f)) {
        drawOval(Color.White.copy(alpha = 0.3f), Offset(body.width * 0.2f, body.height * 0.1f), Size(body.width * 0.14f, body.height * 0.2f))
    }
    val cx = size.width / 2f
    drawPath(
        Path().apply {
            moveTo(cx, body.height - 2.dp.toPx())
            lineTo(cx + knot * 0.75f, size.height)
            lineTo(cx - knot * 0.75f, size.height)
            close()
        },
        tone.shade,
    )
}

private val ConfettiColors = listOf(
    Color(0xFFF68FA0), Color(0xFFFFD66B), Color(0xFF8AB4FF), Color.White, Color(0xFFB9A3FF),
)

/** 꽃가루 36조각 — 정해 둔 흩어짐(매번 같은 그림)으로 터져 오르다 떨어지고, 끝 30% 에서 흐려진다. 다섯째마다 하트 */
private fun DrawScope.drawConfetti(origin: Offset, p: Float) {
    val sec = p * FreeRunStartMotion.CONFETTI_MS / 1000f
    val fade = if (p < 0.7f) 1f else 1f - (p - 0.7f) / 0.3f
    val dp = density
    for (i in 0 until CONFETTI_COUNT) {
        val r1 = noise(i, 1)
        val r2 = noise(i, 2)
        val r3 = noise(i, 3)
        val angle = Math.toRadians(-90.0 + (r1 - 0.5) * 170.0)
        val speed = (260f + 420f * r2) * dp
        val x = origin.x + (kotlin.math.cos(angle) * speed).toFloat() * sec
        val y = origin.y + (kotlin.math.sin(angle) * speed).toFloat() * sec + 0.5f * CONFETTI_GRAVITY * dp * sec * sec
        if (i % 5 == 4) {
            drawHeart(Offset(x, y), 8f * dp, ConfettiColors[0].copy(alpha = fade))
        } else {
            rotate((r3 * 360f) + sec * (if (i % 2 == 0) 540f else -420f), pivot = Offset(x, y)) {
                drawRoundRect(
                    ConfettiColors[i % ConfettiColors.size].copy(alpha = fade),
                    Offset(x - 4.5f * dp, y - 8f * dp), Size(9f * dp, 16f * dp), CornerRadius(3f * dp),
                )
            }
        }
    }
}

private fun DrawScope.drawHeart(c: Offset, r: Float, color: Color) {
    drawPath(
        Path().apply {
            moveTo(c.x, c.y + r)
            cubicTo(c.x - r * 1.6f, c.y - r * 0.1f, c.x - r * 0.9f, c.y - r * 1.4f, c.x, c.y - r * 0.5f)
            cubicTo(c.x + r * 0.9f, c.y - r * 1.4f, c.x + r * 1.6f, c.y - r * 0.1f, c.x, c.y + r)
            close()
        },
        color,
    )
}

private const val CONFETTI_COUNT = 36
private const val CONFETTI_GRAVITY = 1_400f

/** 조각마다 늘 같은 0..1 값 — 꽃가루가 프레임마다 흔들리지 않게 */
private fun noise(i: Int, salt: Int): Float {
    val v = kotlin.math.sin((i * 12.9898 + salt * 78.233) * 43.758) * 43_758.5453
    return (v - kotlin.math.floor(v)).toFloat()
}

/**
 * 펼칠 지도의 타일을 미리 받는다 — 러닝 화면 지도(지금 자리 한가운데, 따라가기 줌)와 같은 계획. 끝나기를 기다리는 곳은 없다.
 * 받은 타일은 지도 캐시(메모리 · 디스크)에 남고, 펼친 지도가 그대로 쓴다. 못 받은 칸은 지도가 늘 하던 대로 다시 받는다.
 */
internal suspend fun prefetchRunMapTiles(context: Context, here: GeoPoint, widthPx: Int, heightPx: Int, density: Float) {
    if (widthPx <= 0 || heightPx <= 0) return
    val plan = TilePlan.of(listOf(here), widthPx, heightPx, density, zooms = MapTiles.FOLLOW_ZOOMS)
    val wanted = buildList {
        for (ty in plan.minTileY..plan.maxTileY) {
            for (tx in plan.minTileX..plan.maxTileX) add(plan.wrapX(tx) to ty)
        }
    }.take(MapTiles.MAX_TILES)
    for (chunk in wanted.chunked(4)) {
        coroutineScope { chunk.map { (tx, ty) -> async { MapTiles.load(context, plan.zoom, tx, ty) } }.awaitAll() }
    }
}

