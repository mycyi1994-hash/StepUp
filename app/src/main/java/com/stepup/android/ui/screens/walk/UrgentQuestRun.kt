package com.stepup.android.ui.screens.walk

import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.stepup.android.R
import com.stepup.android.data.remote.ChallengeResult
import com.stepup.android.data.repo.UrgentQuestStore
import com.stepup.android.domain.ItemKind
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestResult
import com.stepup.android.service.UrgentQuestAlert
import com.stepup.android.service.WalkSessionService
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.screens.community.QuestBar
import com.stepup.android.ui.screens.community.QuestBoxSheet
import com.stepup.android.ui.screens.community.QuestInk
import com.stepup.android.ui.screens.community.QuestRed
import com.stepup.android.ui.screens.community.QuestYellow
import com.stepup.android.ui.screens.community.questTitle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/*
 * 긴급 퀘스트 러닝(2026-12-14 시안 06 · 07, 서버 0146).
 * 퀘스트 러닝은 혼자 러닝이다(모임 표시 없음) — 서버가 출발 창(출발 2분 전 ~ 늦은 출발 끝)에 시작한 참여자의 러닝을 퀘스트 러닝으로 본다.
 * 앱도 같은 창으로 알아본다(UrgentQuestStore.questOf). 체력 · 신발 · SUP 는 서버가 되돌린다 — 달리는 중 신발 칸 · 챌린지 줄 · 결과의 SUP 칸은 두지 않는다.
 */

/** 지금 러닝이 긴급 퀘스트 러닝이면 그 퀘스트 */
@Composable
internal fun rememberQuestRun(): Pair<Long, UrgentQuest>? {
    val flow = remember {
        WalkSessionService.state.map { if (it.isActive && it.startedAt > 0L) it.startedAt else 0L }.distinctUntilChanged()
    }
    val start by flow.collectAsStateWithLifecycle(initialValue = 0L)
    val state by UrgentQuestStore.state.collectAsStateWithLifecycle()
    return remember(start, state) { UrgentQuestStore.questOf(start)?.let { start to it } }
}

/** 06 — 달리는 중 노란 카드: 남은 거리 · 순위 · 막대 · 검은 띠 "완주하면 랜덤 상자". 10초마다 거리를 알리고 순위를 받는다 */
@Composable
internal fun UrgentQuestRunCard(km: Double?, quest: UrgentQuest, modifier: Modifier = Modifier) {
    val liveKm by rememberUpdatedState(km ?: 0.0)
    var card by remember(quest.id) { mutableStateOf(quest) }
    LaunchedEffect(quest.id) {
        while (true) {
            (UrgentQuestStore.ping(liveKm) as? ChallengeResult.Ok)?.value?.let { card = it }
            delay(10_000)
        }
    }
    val target = quest.km
    val left = (target - (km ?: 0.0)).coerceAtLeast(0.0)
    val reached = left <= 0.0
    val shape = RoundedCornerShape(26.dp)
    Column(
        modifier.fillMaxWidth().clip(shape).border(3.dp, QuestYellow, shape).background(QuestYellow).testTag("urgent-run-card"),
    ) {
        Box(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 14.dp, bottom = 12.dp)) {
            Column(Modifier.fillMaxWidth(.68f)) {
                Text(
                    stringResource(if (reached) R.string.uq_run_done else R.string.uq_run_left),
                    color = QuestInk.copy(alpha = .75f), fontSize = 14.sp, fontWeight = FontWeight.Bold,
                )
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        if (reached) com.stepup.android.ui.screens.community.kmText(target) else "%.2f".format(left),
                        style = StepUpUi.type.numberStat.copy(fontSize = 44.sp, lineHeight = 46.sp), color = QuestInk,
                        modifier = Modifier.alignByBaseline().testTag("urgent-run-left"),
                    )
                    Spacer(Modifier.width(4.dp))
                    Text("km", color = QuestInk, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.alignByBaseline())
                }
                val rank = card.me?.rank
                if (rank != null) {
                    Text(
                        stringResource(R.string.uq_rank_of, rank, card.joined.coerceAtLeast(rank)),
                        color = QuestInk, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.testTag("urgent-run-rank"),
                    )
                }
            }
            Image(painterResource(R.drawable.quest_pup_clock), null, Modifier.align(Alignment.CenterEnd).size(88.dp))
        }
        Box(Modifier.padding(horizontal = 20.dp).padding(bottom = 14.dp)) {
            // 채운 몫이 왼쪽부터 — 남은 몫을 오른쪽 끝에 붙여 그리는 막대를 거꾸로 쓴다
            QuestBar(left = (1.0 - left / target.coerceAtLeast(.1)).toFloat(), track = Color(0xFFE2B52A), fill = QuestInk)
        }
        Row(
            Modifier.fillMaxWidth().background(QuestInk).padding(horizontal = 18.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)).background(QuestYellow), contentAlignment = Alignment.Center) {
                Text("?", color = QuestInk, fontSize = 14.sp, fontWeight = FontWeight.ExtraBold)
            }
            Spacer(Modifier.width(10.dp))
            Text(
                stringResource(if (reached) R.string.uq_run_keep_going else R.string.uq_run_box_line),
                color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold,
            )
        }
    }
}

/**
 * 07 — 결과 화면의 긴급 퀘스트 칸: 완주 · 순위 · 상자(노란 판) · 더한 러너 경험치 · "상자 열기".
 * 결과는 서버가 러닝을 받은 뒤에만 안다 — 그때까지 "기록 확인 중". 서버가 이 러닝을 퀘스트로 보지 않았으면(창 밖 · 참여 전) [onNotQuest].
 */
@Composable
internal fun UrgentQuestResultBlock(startedAt: Long, quest: UrgentQuest, onNotQuest: () -> Unit) {
    val c = StepUpUi.colors
    var result by remember(startedAt) { mutableStateOf<UrgentQuestResult?>(null) }
    var box by remember { mutableStateOf(false) }
    val giveUp by rememberUpdatedState(onNotQuest)
    LaunchedEffect(startedAt) {
        // 러닝을 올리는 데 보통 몇 초 — 3초마다 2분까지
        repeat(40) {
            val r = UrgentQuestStore.result(startedAt)
            if (r?.quest == true) {
                result = r
                runCatching { UrgentQuestStore.refresh() }
                return@LaunchedEffect
            }
            delay(3_000)
        }
        giveUp()
    }
    val r = result
    Column(Modifier.fillMaxWidth().padding(top = 18.dp).testTag("urgent-result")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).clip(CircleShape).background(QuestRed))
            Spacer(Modifier.width(8.dp))
            Text(questTitle(quest.km), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                when {
                    r == null -> stringResource(R.string.uq_result_checking)
                    r.done -> stringResource(R.string.uq_result_done)
                    else -> stringResource(R.string.uq_result_not_done)
                },
                color = c.label, fontSize = if (r?.done == true) 40.sp else 24.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.weight(1f).testTag("urgent-result-title"),
            )
            if (r?.done == true && r.rank != null) {
                Text(stringResource(R.string.uq_rank_of, r.rank, r.total.coerceAtLeast(r.rank)),
                    style = StepUpUi.type.numberStat.copy(fontSize = 30.sp), color = c.label, modifier = Modifier.testTag("urgent-result-rank"))
            }
        }
        Spacer(Modifier.height(12.dp))
        Box(
            Modifier.fillMaxWidth().height(170.dp).clip(RoundedCornerShape(24.dp)).background(QuestYellow),
            contentAlignment = Alignment.Center,
        ) {
            Image(
                painterResource(if (r == null || r.done) R.drawable.quest_box else R.drawable.quest_pup_sad), null,
                Modifier.fillMaxWidth(if (r == null || r.done) .66f else .4f),
            )
        }
        if (r != null && r.xpSteps > 0) {
            Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.uq_runner_xp_bonus), color = c.secondaryLabel, fontSize = 15.sp, modifier = Modifier.weight(1f))
                Text("+%,d".format(r.xpSteps), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.testTag("urgent-result-xp"))
            }
        }
        if (r != null && r.box) {
            Spacer(Modifier.height(10.dp))
            PrimaryButton(stringResource(R.string.uq_open_box), { box = true }, Modifier.fillMaxWidth().testTag("urgent-result-open"), arrow = false)
        }
    }
    if (box) {
        val bag by com.stepup.android.core.ServiceLocator.itemsRepository.bag.collectAsStateWithLifecycle()
        LaunchedEffect(Unit) { runCatching { com.stepup.android.core.ServiceLocator.itemsRepository.refresh() } }
        QuestBoxSheet(
            have = bag?.qty(ItemKind.QUEST_BOX)?.coerceAtLeast(1) ?: 1,
            onDismiss = { box = false },
            onOpened = {},
        )
    }
}

/**
 * 긴급 퀘스트 출발 — 앱 화면(MainScaffold)이 늘 맡는다(크루 출발 PartyRunStartHost 와 같은 까닭).
 * 참여한 퀘스트의 모집이 끝나는 분 00초에 혼자 러닝을 켠다 — 그 6초 전부터 출발 연출(CrewLaunch, 방 번호 자리에 −퀘스트 번호).
 * 앱이 앞에 있을 때만 본다(뒤에서는 러닝을 켤 수 없다 — 그때는 출발 알람 · 서버 푸시가 부른다). 늦은 출발 창 안에 돌아오면 그때 켠다.
 * 마지막 1분에는 10초마다 서버에 "보고 있다"를 알린다(ping) — 서버가 출발 푸시를 앱을 보고 있는 사람에게 보내지 않게.
 * 다른 러닝이 이미 돌고 있으면(퀘스트 창 밖에서 시작한 것) 함께 출발하지 못했다고 한 줄 알린다.
 */
@Composable
fun UrgentQuestStartHost(onRunStarted: () -> Unit) {
    val context = LocalContext.current
    val goRun by rememberUpdatedState(onRunStarted)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val blocked = stringResource(R.string.uq_start_blocked)
    val startFailed = stringResource(R.string.run_start_failed)
    var pendingStart by remember { mutableStateOf<Long?>(null) }
    val scope = rememberCoroutineScope()

    val start: (Long) -> Unit = { questId ->
        QuestRunStart.mark(questId)
        val refusals = WalkSessionService.startRefusals.value
        WalkSessionService.start(context)
        UrgentQuestAlert.dismiss(context)
        pendingStart = questId
        scope.launch {
            val ok = withTimeoutOrNull(10_000L) {
                combine(WalkSessionService.state, WalkSessionService.startRefusals) { run, refused ->
                    when {
                        run.isActive -> true
                        refused != refusals -> false
                        else -> null
                    }
                }.filterNotNull().first()
            }
            pendingStart = null
            if (ok == true || WalkSessionService.state.value.isActive) {
                UrgentQuestStore.markRan(questId)
                goRun()
            }
            else Toast.makeText(context, startFailed, Toast.LENGTH_LONG).show()
        }
    }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        val q = UrgentQuestStore.quest ?: return@rememberLauncherForActivityResult
        val now = System.currentTimeMillis()
        if (StepPermissions.hasActivityRecognition(context) && StepPermissions.hasPreciseLocation(context) && q.canStartLate(now)) start(q.id)
        else Toast.makeText(context, startFailed, Toast.LENGTH_LONG).show()
    }

    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            var lastRefresh = 0L
            var lastPing = 0L
            while (true) {
                val now = System.currentTimeMillis()
                val q = UrgentQuestStore.quest
                if (q != null && q.isJoined && QuestRunStart.handled != q.id && !UrgentQuestStore.ranLocally(q.id)) {
                    val toStart = q.startLocal - now
                    // 출발 무렵에는 자주 다시 읽는다(서버가 거두었는지 · 참여 인원)
                    if (toStart in -60_000L..90_000L && now - lastRefresh > 10_000L) {
                        lastRefresh = now
                        runCatching { UrgentQuestStore.refresh() }
                    }
                    if (toStart in 0L..60_000L && now - lastPing > 10_000L) {
                        lastPing = now
                        runCatching { UrgentQuestStore.ping(0.0) }
                    }
                    if (toStart in 0L..6_000L && !WalkSessionService.state.value.isActive) {
                        com.stepup.android.ui.components.prewarmRunStartWordmark(context)
                        CrewLaunch.begin(-q.id, q.startLocal)
                    }
                    if (q.canStartLate(now) && pendingStart == null) {
                        val run = WalkSessionService.state.value
                        when {
                            // 이미 퀘스트 창 안에서 시작한 러닝이 있다(손으로 켰다 · 되살렸다) — 그 러닝이 퀘스트 러닝이다
                            run.isActive && UrgentQuestStore.isQuestRun(run.startedAt) -> {
                                QuestRunStart.mark(q.id)
                                UrgentQuestStore.markRan(q.id)
                            }
                            run.isActive -> {
                                QuestRunStart.mark(q.id)
                                CrewLaunch.end(-q.id)
                                Toast.makeText(context, blocked, Toast.LENGTH_LONG).show()
                            }
                            else -> {
                                val missing = com.stepup.android.ui.screens.community.partyStartPermissions(context)
                                if (missing.isEmpty()) start(q.id)
                                else {
                                    QuestRunStart.mark(q.id)
                                    CrewLaunch.end(-q.id)
                                    launcher.launch(missing)
                                }
                            }
                        }
                    }
                }
                delay(500)
            }
        }
    }
}

/** 긴급 퀘스트 카드의 "지금 출발하기" — 저절로 출발하지 못한 퀘스트를 다시 켜 보게 한다(앱 맨 위 [UrgentQuestStartHost] 가 켠다) */
internal fun requestQuestStart() = QuestRunStart.retry()

/** 이미 러닝을 켠(켜려 한) 퀘스트 — 앱이 살아 있는 동안 */
private object QuestRunStart {
    @Volatile var handled: Long? = null
        private set

    fun mark(questId: Long) {
        handled = questId
    }

    fun retry() {
        handled = null
    }
}
