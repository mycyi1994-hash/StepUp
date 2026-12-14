package com.stepup.android.ui.screens.items

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.domain.BagItem
import com.stepup.android.domain.ItemKind
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.EmptyLine
import com.stepup.android.ui.components.ErrorNote
import com.stepup.android.ui.components.LargeTitle
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.StepUpSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Spacer
import com.stepup.android.domain.Bag
import androidx.compose.runtime.saveable.rememberSaveable
import com.stepup.android.domain.DrawKind
import com.stepup.android.ui.screens.gacha.DrawFlow
import com.stepup.android.ui.screens.gacha.DrawNotice
import com.stepup.android.ui.screens.gacha.DrawScreenState
import com.stepup.android.ui.screens.gacha.DrawViewModel
import com.stepup.android.ui.screens.gacha.premiumPanelShown
import com.stepup.android.ui.screens.gacha.shownIn

/**
 * 아이템 탭(2026-11-17, 서버 0106 · 3판 2026-12-01 함께 뛰기 리디자인 2차 items-01 ~ 08). 제목 "아이템", 어두운 머리 카드(가진 아이템 N개 ·
 * 밤 스댕이 · 전체 / 러닝 / 바로 / 상자), 3열 카드. 러닝 아이템(부스터 · 2배권 · 드링크)은 탭에서 쓰지 않는다 — 누르면 자세히 시트만
 * (고르는 것은 출발 전 확인). 바로 쓰는 것은 "쓰기"(쓰기 시트 → 다 찼어요), 상자는 "열기"(여는 장면 → 받은 신발).
 * 아이템 수 · 효과는 서버 가방(items_me), 상자는 뽑기 기회(draw_status — 일반 상자 = 무료 뽑기, 상급 상자 = 상급 뽑기)이고
 * 여는 것은 뽑기 화면과 같은 DrawViewModel(draw_free · premium_draw, 결과를 모르면 확인)이다.
 */
@Composable
fun BagScreen(
    @Suppress("UNUSED_PARAMETER") onStartRun: () -> Unit = {},
    onOpenShoes: () -> Unit = {},
) {
    val items = ServiceLocator.itemsRepository
    val bag by items.bag.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var loading by remember { mutableStateOf(bag == null) }
    var failed by remember { mutableStateOf(false) }
    // 로그인하지 않아 못 읽었다 — "불러오기 실패 · 다시 시도"가 아니라 다시 로그인(2026-11-28 디자인 점검)
    var signIn by remember { mutableStateOf(false) }
    var filter by rememberSaveable { mutableStateOf(BagFilter.ALL) }
    var selected by remember { mutableStateOf<ItemKind?>(null) }
    // 시트가 쓰기 단계인가(카드의 "쓰기" · 자세히의 "쓰기") — 아니면 자세히
    var useStep by remember { mutableStateOf(false) }
    // 프리미엄 상자 열기 시트(긴급 퀘스트 — 0145)
    var questBox by remember { mutableStateOf(false) }
    var using by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    // 한 번 누른 사용 — 응답을 잃고 다시 눌러도 같은 번호면 서버가 한 번만 쓴다. 다른 아이템을 고르면 새 번호
    var request by remember { mutableStateOf<String?>(null) }
    // 쓴 뒤 "다 찼어요" 화면(items-05)
    var used by remember { mutableStateOf<ItemKind?>(null) }
    // 13차 S-441 — 끊겨 쓰지 못했으면 아래 알림 · 다시 시도(같은 요청 번호)
    var toast by remember { mutableStateOf<BagToast?>(null) }
    LaunchedEffect(toast) { if (toast != null) { kotlinx.coroutines.delay(if (toast?.retry != null) 6_000 else 3_000); toast = null } }

    suspend fun load() {
        loading = bag == null
        failed = false
        val result = items.refresh()
        loading = false
        failed = result !is ServerResult.Ok && bag == null
        signIn = failed && result is ServerResult.SignInRequired
    }
    LaunchedEffect(Unit) { load() }

    val shoe by ServiceLocator.sneakerRepository.equipped.collectAsStateWithLifecycle(initialValue = null)
    // 서버가 준 하루 에너지를 아직 받지 못했으면 null — 폰 기본값(10)으로 "남은 에너지"를 보이지 않는다(2026-11-22 경제 점검)
    val energy by ServiceLocator.stepRepository.energyKnown.collectAsStateWithLifecycle(initialValue = null)
    val energyMax by ServiceLocator.userPrefs.serverEnergyMax.collectAsStateWithLifecycle(initialValue = null)

    // 상자 = 뽑기 기회 — 뽑기 화면과 같은 규칙(서버 draw_status · 결과를 모르면 확인)
    val draw: DrawViewModel = androidx.lifecycle.viewmodel.compose.viewModel(factory = DrawViewModel.Factory)
    val drawState by draw.state.collectAsStateWithLifecycle()
    val drawFlow by draw.flow.collectAsStateWithLifecycle()
    val drawPending by draw.pending.collectAsStateWithLifecycle()
    val drawNotice by draw.notice.collectAsStateWithLifecycle()
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        draw.refresh()
        onPauseOrDispose { }
    }
    val web3 = com.stepup.android.BuildConfig.WEB3
    val drawStatus = (drawState as? DrawScreenState.Ready)?.status
    var opening by rememberSaveable { mutableStateOf<DrawKind?>(null) }

    val errFull = stringResource(R.string.bag_err_full)
    val errEnergy = stringResource(R.string.bag_err_no_energy)
    val errShoe = stringResource(R.string.bag_err_no_shoe)
    val errNone = stringResource(R.string.bag_err_none)
    val errGeneric = stringResource(R.string.bag_err_generic)
    val failedToast = stringResource(R.string.v13_bag_use_failed)

    val current = bag
    val boxCards = buildList {
        add(DrawKind.FREE)
        if (drawStatus != null && premiumPanelShown(web3, drawStatus, drawPending?.kind)) add(DrawKind.PREMIUM)
    }.map { kind ->
        BagCard.Box(
            kind = kind,
            qty = drawStatus?.shownLeft(kind, web3) ?: -1,
            canOpen = drawPending == null && drawStatus?.canDraw(kind, web3) == true,
            checking = drawPending?.kind == kind,
        )
    }
    val cards: List<BagCard>? = when {
        current != null -> ItemKind.entries.mapNotNull { kind ->
            val item = current.items.firstOrNull { it.kind == kind } ?: BagItem(kind, null, 0)
            // 프리미엄 상자(긴급 퀘스트 — 0145)는 가진 때만 칸이 생긴다
            if (kind.isBox && item.qty <= 0) return@mapNotNull null
            BagCard.Item(item, noShoe = kind == ItemKind.DURABILITY_RESET && shoe == null && item.qty > 0)
        } + boxCards
        // 못 읽었으면 칸만(수 "–", 누르지 못함)
        failed -> ItemKind.entries.filter { !it.isBox }.map { BagCard.Item(BagItem(it, null, -1)) } + boxCards
        else -> null
    }
    val total = current?.let { bag -> bag.total + boxCards.sumOf { it.qty.coerceAtLeast(0) } }
    val context = androidx.compose.ui.platform.LocalContext.current

    Box(Modifier.fillMaxSize().testTag("bag-screen")) {
        BagBodyV3(
            cards = cards, total = total, filter = filter, onFilter = { filter = it },
            onCard = { card ->
                when {
                    card is BagCard.Item && card.item.kind.isBox -> questBox = true
                    card is BagCard.Item -> { selected = card.item.kind; useStep = false; request = null; message = null }
                }
            },
            onAction = { card ->
                when (card) {
                    // 프리미엄 상자 — 쓰지 않고 연다(0145 quest_box_open)
                    is BagCard.Item -> if (card.item.kind.isBox) questBox = true
                    else { selected = card.item.kind; useStep = true; request = null; message = null }
                    is BagCard.Box -> {
                        // 장면을 닫은 뒤에 온 거절(시작 안 됨)이 남아 있으면 새로 연 장면이 바로 "멈춤"으로 뜬다 — 열 때 지운다
                        if (drawNotice is DrawNotice.NotStarted) draw.consumeNotice()
                        opening = card.kind
                    }
                }
            },
            onOpenShoes = onOpenShoes,
            loading = loading,
            bottomRoom = 28.dp,
            problem = if (current == null && failed && !loading) {
                {
                    // S-438 — 못 읽었다: 머리 아래 한 줄 + 다시 시도(로그인하지 않았으면 다시 로그인)
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = StepUpUi.TitleGutter).padding(top = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            stringResource(if (signIn) R.string.v13_bag_sign_in else R.string.v13_bag_load_failed),
                            style = StepUpUi.type.rowSubtitle, color = StepUpUi.colors.label,
                            modifier = Modifier.weight(1f).testTag(if (signIn) "bag-sign-in" else "bag-load-failed"),
                        )
                        Text(
                            stringResource(if (signIn) R.string.session_sign_in_again else R.string.bag_retry),
                            color = StepUpUi.colors.accentText, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clip(RoundedCornerShape(50)).background(StepUpUi.colors.fill)
                                .feedbackClickable(role = Role.Button, onClick = {
                                    if (signIn) scope.launch { runCatching { com.stepup.android.ui.components.returnToSignIn(context) } }
                                    else scope.launch { load() }
                                })
                                .padding(horizontal = 14.dp, vertical = 7.dp).testTag(if (signIn) "bag-sign-in-again" else "bag-retry"),
                        )
                    }
                }
            } else null,
            extra = {
                current?.event?.let { event -> EventLine(event.mult, event.endsAtMillis) }
                // 경험치 병(대격변 0131) — 5판이고 병이 있을 때만
                XpBottleCard(Modifier.padding(horizontal = StepUpUi.Gutter).padding(top = 10.dp))
            },
        )
        toast?.let { t ->
            BagToastBar(t, Modifier.align(Alignment.BottomCenter).padding(horizontal = StepUpUi.Gutter).padding(bottom = 14.dp)) {
                toast = null
                t.retry?.invoke()
            }
        }
    }

    if (questBox) {
        com.stepup.android.ui.screens.community.QuestBoxSheet(
            have = current?.qty(ItemKind.QUEST_BOX) ?: 0,
            onDismiss = { questBox = false },
            onOpened = { scope.launch { load() } },
        )
    }

    // ── 자세히 · 쓰기 시트 ──
    val pick = selected
    if (current != null && pick != null) {
        val qty = current.qty(pick)
        val value = current.value(pick)
        val close = { if (!using) { selected = null; message = null; useStep = false } }
        val worn = shoe
        val wornName = worn?.shoeName()
        val durability = worn?.let { (it.server?.durabilityPts ?: it.durability.toDouble()).coerceIn(0.0, 100.0) }
        val left = energy
        val max = energyMax
        com.stepup.android.ui.components.RunSheet(onDismiss = close, modifier = Modifier.testTag("bag-sheet"), dismissible = !using, showClose = false) {
            if (!useStep || pick.runPick) {
                val rows = when {
                    pick.runPick -> listOf(
                        stringResource(R.string.iv3_row_run) to stringResource(R.string.iv3_row_run_value),
                        stringResource(R.string.iv3_row_where) to stringResource(R.string.iv3_row_where_value),
                        stringResource(R.string.iv3_row_have) to stringResource(R.string.v13_bag_n, qty),
                    )
                    pick == ItemKind.DURABILITY_RESET -> listOfNotNull(
                        wornName?.let { stringResource(R.string.iv3_worn) to it },
                        durability?.let { stringResource(R.string.iv3_durability) to "${it.toInt()}%" },
                    )
                    else -> listOfNotNull(
                        left?.let { stringResource(R.string.iv3_row_energy) to energyText(it, max) },
                    )
                }
                BagDetailContent(
                    kind = pick, qty = qty, value = value, rows = rows,
                    action = if (pick.runPick) null else ({
                        val noShoe = pick == ItemKind.DURABILITY_RESET && worn == null && qty > 0
                        when {
                            noShoe -> PrimaryButton(
                                stringResource(R.string.v13_bag_pick_shoe), { selected = null; onOpenShoes() },
                                Modifier.fillMaxWidth().testTag("bag-pick-shoe"), arrow = false,
                            )
                            qty > 0 -> PrimaryButton(
                                stringResource(R.string.v12_bag_use), { useStep = true; message = null },
                                Modifier.fillMaxWidth().testTag("bag-detail-use"), arrow = false,
                            )
                            else -> PrimaryButton(
                                stringResource(R.string.iv3_none), {}, Modifier.fillMaxWidth().testTag("bag-detail-none"),
                                state = ButtonState.Disabled, arrow = false,
                            )
                        }
                    }),
                )
            } else {
                val durabilityItem = pick == ItemKind.DURABILITY_RESET
                BagUseContent(
                    kind = pick,
                    shoe = if (durabilityItem) worn else null,
                    shoeName = if (durabilityItem) wornName else null,
                    label = stringResource(if (durabilityItem) R.string.iv3_durability else R.string.iv3_row_energy),
                    valueText = if (durabilityItem) durability?.let { "${it.toInt()}%" } else left?.let { energyText(it, max) },
                    fraction = if (durabilityItem) durability?.let { (it / 100).toFloat() }
                        else if (left != null && max != null && max > 0) (left / max).toFloat() else null,
                    from = if (durabilityItem) durability?.let { "${it.toInt()}%" } else left?.let { formatValue(Math.round(it * 10) / 10.0) },
                    to = if (durabilityItem) "100%" else max?.let { formatValue(Math.round(it * 10) / 10.0) },
                    message = message,
                    using = using,
                    canUse = qty > 0 && (!durabilityItem || worn != null),
                    onClose = close,
                    onUse = {
                        if (!using) {
                            using = true
                            val id = request ?: UUID.randomUUID().toString().also { request = it }
                            val kind = pick
                            fun send(key: String) {
                                scope.launch {
                                    val result = items.use(kind, key, null)
                                    using = false
                                    when (result) {
                                        is ServerResult.Ok -> {
                                            request = null
                                            selected = null
                                            useStep = false
                                            message = null
                                            used = kind
                                            com.stepup.android.ui.experience.ExperienceEvents.emit(com.stepup.android.ui.experience.FeedbackCue.ItemUse)
                                        }
                                        is ServerResult.Rejected -> {
                                            request = null
                                            message = when {
                                                "가득" in result.reason -> errFull
                                                "에너지" in result.reason -> errEnergy
                                                "신발" in result.reason -> errShoe
                                                "없습니다" in result.reason -> errNone
                                                else -> errGeneric
                                            }
                                        }
                                        // 끊겼다 — 같은 번호로 다시 보내면 서버가 한 번만 쓴다
                                        else -> {
                                            selected = null
                                            useStep = false
                                            toast = BagToast(failedToast, retry = { using = true; send(key) })
                                        }
                                    }
                                }
                            }
                            send(id)
                        }
                    },
                )
            }
        }
    }

    // ── 다 찼어요(items-05) — 서버가 쓴 것을 확인한 뒤에만 ──
    used?.let { kind ->
        FullScreenLayer(onDismiss = { used = null }) {
            val durabilityItem = kind == ItemKind.DURABILITY_RESET
            BagUsedScreen(
                headline = stringResource(if (durabilityItem) R.string.iv3_used_durability else R.string.iv3_used_energy),
                big = if (durabilityItem) "100%" else energyMax?.let { formatValue(Math.round(it * 10) / 10.0) },
                sub = if (durabilityItem) shoe?.shoeName() else stringResource(R.string.iv3_row_energy),
                shoe = if (durabilityItem) shoe else null,
                kind = kind,
                onOk = { used = null },
            )
        }
    }

    // ── 상자 열기(items-06 · 07) ──
    opening?.let { kind ->
        val notice = drawNotice
        val phase: BoxPhase = when {
            notice is DrawNotice.NotStarted && notice.kind == kind -> BoxPhase.Stopped(drawStopText(notice.stop.shownIn(web3)))
            else -> when (val f = drawFlow) {
                is DrawFlow.Requesting -> BoxPhase.Opening
                is DrawFlow.Checking -> BoxPhase.Checking(busy = f.busy, unknown = f.tried && !f.busy)
                is DrawFlow.Opening -> BoxPhase.Result(f.result.shoe, f.result.shoe.shoeName(), canMore = false)
                is DrawFlow.Result -> BoxPhase.Result(
                    f.result.shoe, f.result.shoe.shoeName(),
                    canMore = drawPending == null && (f.result.left ?: 0) > 0 && drawStatus?.canDraw(f.result.kind, web3) == true,
                )
                else -> if (drawPending != null) BoxPhase.Checking(busy = false, unknown = false) else BoxPhase.Ready
            }
        }
        // 서버가 결과를 확인했다 — 뽑기 화면의 상자 열기 연출 대신 받은 카드로 바로
        LaunchedEffect(drawFlow) { if (drawFlow is DrawFlow.Opening) draw.finishOpening() }
        // 배치표(2026-11-26) 뽑기 순서 그대로 — 결과를 기다리는 동안 섞기(반복) → 결과가 오면 멈추고 뒤집기 → 등급 소리 하나
        val feedback = com.stepup.android.ui.experience.LocalFeedback.current
        val waiting = phase is BoxPhase.Opening || (phase as? BoxPhase.Checking)?.busy == true
        androidx.compose.runtime.DisposableEffect(waiting) {
            if (waiting) feedback?.play(com.stepup.android.ui.experience.FeedbackCue.DrawShuffle)
            onDispose { feedback?.stop(com.stepup.android.ui.experience.FeedbackCue.DrawShuffle) }
        }
        val revealed = (phase as? BoxPhase.Result)?.shoe
        LaunchedEffect(revealed?.id) {
            if (revealed == null) return@LaunchedEffect
            feedback?.play(com.stepup.android.ui.experience.FeedbackCue.DrawFlip)
            kotlinx.coroutines.delay(280)
            feedback?.play(com.stepup.android.ui.screens.gacha.revealCueOf(revealed.rarity))
        }
        val closeScene = {
            when (drawFlow) {
                is DrawFlow.Result, is DrawFlow.Opening -> draw.closeResult()
                is DrawFlow.Requesting, is DrawFlow.Checking -> draw.leaveFlow()
                else -> Unit
            }
            if (notice is DrawNotice.NotStarted) draw.consumeNotice()
            opening = null
        }
        FullScreenLayer(onDismiss = closeScene) {
            BoxOpenScene(
                kind = kind,
                left = drawStatus?.shownLeft(kind, web3) ?: 1,
                phase = phase,
                onOpen = { draw.draw(kind) },
                onCheck = { draw.checkPending() },
                onMore = { draw.draw(kind) },
                onClose = closeScene,
            )
        }
    }
}

/** 오늘 에너지 — "2.1 / 10"(최대치를 모르면 남은 것만). 둘 다 서버 값 */
private fun energyText(left: Double, max: Double?): String {
    val l = formatValue(Math.round(left * 10) / 10.0)
    return if (max != null && max > 0) "$l / ${formatValue(Math.round(max * 10) / 10.0)}" else l
}

@Composable
private fun drawStopText(stop: com.stepup.android.ui.screens.gacha.DrawStop): String = stringResource(
    when (stop) {
        com.stepup.android.ui.screens.gacha.DrawStop.Network -> R.string.dv2_stop_network
        com.stepup.android.ui.screens.gacha.DrawStop.NoFree -> R.string.dv2_stop_no_free
        com.stepup.android.ui.screens.gacha.DrawStop.NoPremium -> R.string.dv2_stop_no_premium
        com.stepup.android.ui.screens.gacha.DrawStop.Wallet -> R.string.dv2_stop_wallet
        com.stepup.android.ui.screens.gacha.DrawStop.MintLimit -> R.string.toast_mint_limit
        com.stepup.android.ui.screens.gacha.DrawStop.ChainPaused -> R.string.draw_chain_paused
        com.stepup.android.ui.screens.gacha.DrawStop.SignIn -> R.string.dv2_stop_sign_in
        com.stepup.android.ui.screens.gacha.DrawStop.Other -> R.string.dv2_stop_other
    },
)

/** 앱 머리 · 하단 탭까지 덮는 한 장(다 찼어요 · 상자 열기). 잠금 화면 덮개가 덮고 있으면 띄우지 않는다(LockCover) */
@Composable
private fun FullScreenLayer(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    if (com.stepup.android.ui.components.LockCover.hidesWindows()) return
    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Box(Modifier.fillMaxSize()) { content() }
    }
}

/** 보상 이벤트 한 줄(13차 S-437) — "⚡ 11월 30일까지 러닝 보상 ×1.5". 운영자가 연 이벤트가 켜져 있을 때만(0106) */
@Composable
private fun EventLine(mult: Double, endsAt: Long) {
    val pattern = stringResource(R.string.v13_bag_event_date)
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val until = remember(endsAt, pattern, locale) {
        DateTimeFormatter.ofPattern(pattern, locale).format(Instant.ofEpochMilli(endsAt).atZone(ZoneId.systemDefault()))
    }
    Row(
        Modifier.padding(horizontal = StepUpUi.TitleGutter).padding(top = 4.dp).testTag("bag-event"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(androidx.compose.material.icons.Icons.Filled.Bolt, null, tint = StepUpUi.colors.accentText, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.v13_bag_event, until, formatValue(mult)), color = StepUpUi.colors.accentText,
            fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 4.dp))
    }
}

/** 아래 알림 한 줄 — [retry] 가 있으면 오른쪽 "다시 시도" */
internal data class BagToast(val text: String, val retry: (() -> Unit)? = null)

@Composable
private fun BagToastBar(toast: BagToast, modifier: Modifier, onAction: () -> Unit) {
    com.stepup.android.ui.experience.ToastCue(toast)
    val c = StepUpUi.colors
    Row(
        modifier.fillMaxWidth().heightIn(min = 52.dp).clip(RoundedCornerShape(14.dp)).background(c.elevated)
            .border(1.dp, c.separator, RoundedCornerShape(14.dp)).padding(horizontal = 16.dp, vertical = 8.dp)
            .semantics { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite }.testTag("bag-toast"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(toast.text, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        if (toast.retry != null) {
            Text(stringResource(R.string.bag_retry), color = c.accentText, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(RoundedCornerShape(8.dp)).feedbackClickable(role = Role.Button, onClick = onAction)
                    .padding(6.dp).testTag("bag-toast-retry"))
        }
    }
}

/**
 * 아이템 칸 — 그림 · 이름 · 효과 · 개수. 그림이 어두운 바탕에 맞춰 그려져 칸은 두 테마 모두 어두운 남색이다(시안 D 와 같다).
 * 개수가 0 이면 흐리게(고를 수는 있다 — 설명을 보려고).
 */
@Composable
internal fun ItemTile(item: BagItem, selected: Boolean, tall: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(22.dp)
    val glow = itemGlow(item.kind)
    Box(
        modifier
            .heightIn(min = if (tall) 166.dp else 150.dp)
            .clip(shape)
            .background(Brush.verticalGradient(listOf(Color(0xFF141C32), Color(0xFF080C18))))
            .background(Brush.radialGradient(listOf(glow.copy(alpha = if (selected) .55f else .32f), Color.Transparent)))
            .border(if (selected) 2.dp else 1.dp, if (selected) Color(0xFF6C9BFF) else Color(0x33FFFFFF), shape)
            .feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics { this.selected = selected }
            .testTag("bag-item-${item.kind.id}"),
    ) {
        Column(
            Modifier.fillMaxSize().padding(start = 6.dp, end = 6.dp, top = 6.dp, bottom = 10.dp).alpha(if (item.qty > 0) 1f else .5f),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Image(
                painterResource(itemArt(item.kind)), contentDescription = null,
                modifier = Modifier.fillMaxWidth(if (tall) .82f else .9f).aspectRatio(1f),
            )
            Text(
                itemName(item.kind), color = Color.White, textAlign = TextAlign.Center, maxLines = 2,
                style = StepUpUi.type.rowTitle.copy(fontSize = if (tall) 15.sp else 13.5.sp, lineHeight = if (tall) 19.sp else 17.sp),
            )
            Text(
                effectText(item.kind, item.value), color = glow.copy(alpha = 1f).let { lighten(it) }, textAlign = TextAlign.Center,
                style = StepUpUi.type.caption.copy(fontWeight = FontWeight.Bold, fontSize = 12.sp), maxLines = 1,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        Text(
            stringResource(R.string.item_qty, item.qty),
            color = Color.White, style = StepUpUi.type.numberRow.copy(fontSize = 17.sp),
            modifier = Modifier.align(Alignment.TopEnd).padding(8.dp)
                .clip(RoundedCornerShape(12.dp)).background(Color(0x8C000000)).padding(horizontal = 8.dp, vertical = 3.dp),
        )
        if (selected) {
            Box(
                Modifier.align(Alignment.TopStart).padding(8.dp).size(24.dp).clip(CircleShape).background(Color.White),
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.Filled.Check, contentDescription = null, tint = Color(0xFF1B5BF0), modifier = Modifier.size(15.dp)) }
        }
    }
}

internal fun itemArt(kind: ItemKind): Int = when (kind) {
    ItemKind.RUN_BOOSTER -> R.drawable.item_run_booster
    ItemKind.REWARD_DOUBLE -> R.drawable.item_reward_double
    ItemKind.ENERGY_DRINK -> R.drawable.item_energy_drink
    ItemKind.DURABILITY_RESET -> R.drawable.item_durability_reset
    ItemKind.ENERGY_RESET -> R.drawable.item_energy_reset
    ItemKind.QUEST_BOX -> R.drawable.quest_box
}

private fun itemGlow(kind: ItemKind): Color = when (kind) {
    ItemKind.RUN_BOOSTER -> Color(0xFFAAF03C)
    ItemKind.REWARD_DOUBLE -> Color(0xFFFFBE3C)
    ItemKind.ENERGY_DRINK -> Color(0xFF2882FF)
    ItemKind.DURABILITY_RESET -> Color(0xFFFF5050)
    ItemKind.ENERGY_RESET -> Color(0xFF5A78FF)
    ItemKind.QUEST_BOX -> Color(0xFFFDD043)
}

/** 효과 글자색 — 빛 색을 밝게(어두운 칸 위에서 읽히게) */
private fun lighten(c: Color): Color = Color(
    red = c.red + (1f - c.red) * .45f, green = c.green + (1f - c.green) * .45f, blue = c.blue + (1f - c.blue) * .45f,
)

@Composable
internal fun itemName(kind: ItemKind): String = stringResource(
    when (kind) {
        ItemKind.RUN_BOOSTER -> R.string.item_name_run_booster
        ItemKind.REWARD_DOUBLE -> R.string.item_name_reward_double
        ItemKind.ENERGY_DRINK -> R.string.item_name_energy_drink
        ItemKind.DURABILITY_RESET -> R.string.item_name_durability_reset
        ItemKind.ENERGY_RESET -> R.string.item_name_energy_reset
        ItemKind.QUEST_BOX -> R.string.item_name_quest_box
    },
)

/** 효과 한 줄 — 배수 · 비율은 서버 값(value)으로. 값이 없으면 기본 문구만 */
@Composable
internal fun effectText(kind: ItemKind, value: Double?): String = when (kind) {
    ItemKind.RUN_BOOSTER, ItemKind.REWARD_DOUBLE -> stringResource(R.string.item_effect_reward, formatValue(value ?: if (kind == ItemKind.REWARD_DOUBLE) 2.0 else 1.5))
    ItemKind.ENERGY_DRINK -> stringResource(R.string.item_effect_energy, ((value ?: .5) * 100).toInt())
    ItemKind.DURABILITY_RESET -> stringResource(R.string.item_effect_durability)
    ItemKind.ENERGY_RESET -> stringResource(R.string.item_effect_energy_reset)
    ItemKind.QUEST_BOX -> stringResource(R.string.uq_box_effect)
}

/** 1.5 → "1.5", 2.0 → "2" */
internal fun formatValue(v: Double): String =
    if (v == Math.floor(v)) v.toLong().toString() else String.format(java.util.Locale.US, "%.1f", v).trimEnd('0').trimEnd('.')
