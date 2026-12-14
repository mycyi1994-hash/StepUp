package com.stepup.android.ui.screens.community

import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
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
import com.stepup.android.domain.QuestBoxOpen
import com.stepup.android.domain.UrgentQuest
import com.stepup.android.domain.UrgentQuestPhase
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.RunSheetText
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.ambientClock
import com.stepup.android.ui.components.ambientOn
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.screens.items.itemArt
import com.stepup.android.ui.screens.items.itemName
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID

/*
 * 긴급 퀘스트(2026-12-14 시안 「2_긴급퀘스트_최종」 02 ~ 05 · 08, 서버 0146) — 번개러닝 칸 맨 위.
 * 모집 중은 노란 카드(마감까지 · 줄어드는 막대 · 시계 든 스댕이 · 가장자리 사이렌), 참여하면 파란 카드(출발까지),
 * 마지막 1분은 검은 "마감 임박" 띠, 출발 뒤는 "참여 마감" 카드(달리는 사람 · 완주 · 참여). 카드가 곧 대기실이다 —
 * 시안의 "대기실 열기"는 두지 않았다(모집이 끝나는 분 00초에 이 폰이 저절로 출발한다 — UrgentQuestStartHost).
 * 시각 · 인원 · 순위는 서버 값. 남은 시간은 서버 시계와 이 폰 시계의 차이를 고쳐 1초마다 센다.
 * 시안 위의 알약 칩 줄(일반 번개 N · 긴급 퀘스트 07:48)은 두지 않았다 — 같은 알약 칩 줄은 쓰지 않는다(StepUpUi 규칙).
 */

internal val QuestYellow = Color(0xFFFDD043)
private val QuestYellowDeep = Color(0xFFE2B52A)
internal val QuestInk = Color(0xFF1B1F2B)
internal val QuestRed = Color(0xFFF0383F)

/** 번개러닝 칸이 그릴 긴급 퀘스트 — 서버가 열지 않았거나 지금 퀘스트가 없으면 null */
@Composable
internal fun rememberUrgentQuest(): UrgentQuest? {
    val state by UrgentQuestStore.state.collectAsStateWithLifecycle()
    // 칸이 보이는 동안만 묻는다 — 모집 중 15초, 마지막 1분 · 달리는 중 10초
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                runCatching { UrgentQuestStore.refresh() }
                val q = UrgentQuestStore.quest
                val phase = q?.phase(System.currentTimeMillis())
                delay(if (phase == UrgentQuestPhase.RECRUIT || phase == null) 15_000L else 10_000L)
            }
        }
    }
    return state?.takeIf { it.enabled }?.quest
}

/** 1초마다 흐르는 이 폰 시계 */
@Composable
internal fun questClock(): Long {
    val now by produceState(System.currentTimeMillis()) {
        while (true) { value = System.currentTimeMillis(); delay(1_000) }
    }
    return now
}

/**
 * 번개러닝 칸 맨 위 묶음 — 카드 · (모집 중) 완주 보상 칸 · (출발 뒤) 알림 줄. 카드를 누르면 자세히(03).
 * 참여 · 취소는 여기서 한다. 참여할 때 출발에 필요한 권한(걸음 · 정확한 위치 · 알림)을 함께 묻는다.
 */
@Composable
internal fun UrgentQuestSection(
    quest: UrgentQuest,
    now: Long,
    onJoinRequest: () -> Unit,
    /** 자세히 시트가 열렸는가 — 아래 "참여했어요" 줄도 이것을 연다 */
    detailState: MutableState<Boolean> = rememberSaveable { mutableStateOf(false) },
) {
    var detail by detailState
    var boxInfo by rememberSaveable { mutableStateOf(false) }
    val phase = quest.phase(now)
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        UrgentQuestCard(quest, now, onClick = { detail = true })
        when (phase) {
            UrgentQuestPhase.RECRUIT, UrgentQuestPhase.LAST_MINUTE -> QuestRewardRow(onClick = { boxInfo = true })
            else -> QuestNotifyRow()
        }
    }
    if (detail) {
        UrgentQuestDetailSheet(quest, now, onDismiss = { detail = false }, onJoin = { detail = false; onJoinRequest() })
    }
    if (boxInfo) {
        RunSheet(onDismiss = { boxInfo = false }, modifier = Modifier.testTag("urgent-box-info")) {
            Image(painterResource(R.drawable.quest_box), null, Modifier.fillMaxWidth().height(150.dp).padding(vertical = 8.dp))
            RunSheetText(stringResource(R.string.uq_box_name), body = stringResource(R.string.uq_box_effect))
        }
    }
}

/** 참여하기 — 권한을 묻고(거절해도 참여는 한다 — 출발 때 다시 묻는다) 서버에 참여를 적는다 */
@Composable
internal fun rememberQuestJoin(): Pair<Boolean, () -> Unit> {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    val closed = stringResource(R.string.uq_join_closed)
    val failed = stringResource(R.string.uq_join_failed)
    val busyRoom = stringResource(R.string.uq_join_busy_room)
    val busyFlash = stringResource(R.string.uq_join_busy_flash)
    val join: () -> Unit = {
        if (!busy) {
            busy = true
            scope.launch {
                when (val r = UrgentQuestStore.join(true)) {
                    is ChallengeResult.Ok -> com.stepup.android.service.UrgentQuestAlert.schedule(context, r.value)
                    // 서버(0147) 까닭은 아는 것만 앱 글로 — 다른 함께 뛰기와 겹침
                    is ChallengeResult.Refused -> Toast.makeText(
                        context,
                        when {
                            r.reason.contains("모집") -> closed
                            r.reason.contains("대기실") -> busyRoom
                            r.reason.contains("번개러닝") -> busyFlash
                            else -> failed
                        },
                        Toast.LENGTH_LONG,
                    ).show()
                    else -> Toast.makeText(context, failed, Toast.LENGTH_SHORT).show()
                }
                busy = false
            }
        }
    }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { join() }
    return busy to {
        val missing = partyRunPermissions(context)
        if (missing.isEmpty()) join() else launcher.launch(missing)
    }
}

// ── 카드 ────────────────────────────────────────────────────────────

/** 02 · 04 · 05 · 08 — 때에 따라 한 장 */
@Composable
internal fun UrgentQuestCard(quest: UrgentQuest, now: Long, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val phase = quest.phase(now)
    val shape = RoundedCornerShape(28.dp)
    val on = ambientOn()
    when (phase) {
        UrgentQuestPhase.RECRUIT, UrgentQuestPhase.LAST_MINUTE -> {
            val last = phase == UrgentQuestPhase.LAST_MINUTE
            val joined = quest.isJoined
            // 마지막 1분은 테두리가 노랑과 빨강 사이를 오간다(번지는 빛 대신)
            val pulse by ambientClock(on && last, 900, "urgent-pulse")
            val rim = if (last) lerp(QuestYellow, QuestRed, (kotlin.math.sin(pulse * 2 * Math.PI).toFloat() + 1f) / 2f) else QuestYellow
            Box(modifier.fillMaxWidth().testTag(if (joined) "urgent-card-joined" else if (last) "urgent-card-last" else "urgent-card")) {
                Column(
                    Modifier.fillMaxWidth().padding(top = 18.dp).clip(shape).border(3.dp, rim, shape)
                        .background(Color.White).pressable(onClick = onClick),
                ) {
                    if (last && !joined) {
                        Row(
                            Modifier.fillMaxWidth().background(QuestInk).padding(horizontal = 22.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(Modifier.size(10.dp).clip(CircleShape).background(QuestRed))
                            Spacer(Modifier.width(8.dp))
                            Text(stringResource(R.string.uq_last_minute), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold)
                        }
                    }
                    val top = if (joined) StepUpUi.colors.primary else QuestYellow
                    val ink = if (joined) Color.White else QuestInk
                    Box(Modifier.fillMaxWidth().background(top).padding(start = 22.dp, end = 14.dp, top = 18.dp, bottom = 20.dp)) {
                        Column(Modifier.fillMaxWidth(.66f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (joined) {
                                    // 참여한 것이 한눈에 — 흰 알약 안 체크 · "참여했어요"
                                    Row(
                                        Modifier.clip(RoundedCornerShape(50)).background(Color.White)
                                            .padding(start = 8.dp, end = 14.dp, top = 6.dp, bottom = 6.dp).testTag("urgent-joined-pill"),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Box(Modifier.size(24.dp).clip(CircleShape).background(StepUpUi.colors.primary), contentAlignment = Alignment.Center) {
                                            Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(17.dp))
                                        }
                                        Spacer(Modifier.width(7.dp))
                                        Text(stringResource(R.string.uq_joined), color = StepUpUi.colors.primary, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                                    }
                                } else if (!last) {
                                    Box(Modifier.size(9.dp).clip(CircleShape).background(QuestRed))
                                    Spacer(Modifier.width(7.dp))
                                    Text(stringResource(R.string.uq_until_close), color = ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                            if (joined || last) {
                                Spacer(Modifier.height(if (joined) 10.dp else 0.dp))
                                Text(
                                    stringResource(if (joined) R.string.uq_until_start else R.string.uq_left),
                                    color = ink.copy(alpha = if (joined) .78f else 1f), fontSize = 15.sp, fontWeight = FontWeight.Bold,
                                )
                            }
                            Text(
                                clockLeft(quest.startLocal - now) ?: "—",
                                style = StepUpUi.type.numberHero.copy(fontSize = 70.sp, lineHeight = 72.sp), color = ink, maxLines = 1,
                                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("urgent-clock"),
                            )
                        }
                        Image(
                            painterResource(if (joined) R.drawable.quest_pup_run else if (last) R.drawable.quest_pup_sweat else R.drawable.quest_pup_clock),
                            null, Modifier.align(Alignment.CenterEnd).size(120.dp),
                        )
                    }
                    // 줄어드는 막대 — 연 때부터 출발까지
                    Box(Modifier.fillMaxWidth().background(top).padding(start = 22.dp, end = 22.dp, bottom = 22.dp)) {
                        QuestBar(
                            left = quest.recruitLeft(now),
                            track = if (joined) Color.White.copy(alpha = .28f) else QuestYellowDeep,
                            fill = if (joined) Color.White else QuestInk,
                        )
                    }
                    QuestStrip(quest)
                }
                QuestSiren(fast = last, modifier = Modifier.align(Alignment.TopEnd).padding(end = 30.dp))
            }
        }
        UrgentQuestPhase.RUNNING, UrgentQuestPhase.ENDED -> AfterStartCard(quest, now, phase == UrgentQuestPhase.ENDED, onClick, modifier)
    }
}

/** 08 — 출발 뒤: 검은 띠 "참여 마감" · 달리는 사람 · 완주 · 참여 · 잠든 스댕이. 끝났으면 완주한 사람 */
@Composable
private fun AfterStartCard(quest: UrgentQuest, now: Long, ended: Boolean, onClick: () -> Unit, modifier: Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(28.dp)
    // 참여했고 아직 퀘스트 러닝을 올리지 않은 사람 — "참여 마감" · 우는 스댕이 대신 진행 중(탈락처럼 보였다 — 2026-12-14 사용자).
    // 출발을 놓쳤으면(늦은 출발 창이 지났고 이 폰이 퀘스트 러닝을 켜지 않음) 진행 중이 아니다
    val ranHere = com.stepup.android.data.repo.UrgentQuestStore.ranLocally(quest.id)
    val mine = !ended && quest.stillMine(now, ranHere)
    val doneNow = !ended && quest.me?.done == true
    Column(
        modifier.fillMaxWidth().clip(shape).background(if (c.dark) c.card else Color.White).stepUpRim(shape, RimKind.Surface)
            .pressable(onClick = onClick).testTag(if (ended) "urgent-card-ended" else if (mine) "urgent-card-mine" else "urgent-card-closed"),
    ) {
        Row(Modifier.fillMaxWidth().background(if (mine || doneNow) c.primary else QuestInk).padding(horizontal = 22.dp, vertical = 12.dp)) {
            Text(
                stringResource(
                    when {
                        ended -> R.string.uq_ended
                        mine -> R.string.uq_in_progress
                        doneNow -> R.string.uq_me_done
                        else -> R.string.uq_closed
                    },
                ),
                color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold,
            )
        }
        Box(Modifier.fillMaxWidth().padding(start = 22.dp, end = 14.dp, top = 16.dp, bottom = 20.dp)) {
            Column(Modifier.fillMaxWidth(.7f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(10.dp).clip(CircleShape).background(QuestRed))
                    Spacer(Modifier.width(8.dp))
                    Text(questTitle(quest.km), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                }
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        "${if (ended) quest.finished else quest.running}",
                        style = StepUpUi.type.numberHero.copy(fontSize = 72.sp, lineHeight = 74.sp), color = c.label, maxLines = 1,
                        modifier = Modifier.alignByBaseline().testTag("urgent-big-count"),
                    )
                    Spacer(Modifier.width(8.dp))
                    Text(
                        stringResource(if (ended) R.string.uq_finished_suffix else R.string.uq_running_suffix),
                        color = c.label, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.alignByBaseline(),
                    )
                }
            }
            Image(painterResource(if (mine || quest.me?.done == true) R.drawable.quest_pup_run else R.drawable.quest_pup_sad), null, Modifier.align(Alignment.TopEnd).size(110.dp))
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.uq_finished_joined, quest.finished, quest.joined),
                color = c.label, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f).testTag("urgent-counts"),
            )
            FaceStack((0 until quest.joined.coerceAtMost(4)).map { "uq-${quest.id}-$it" }, size = 28.dp)
        }
        Spacer(Modifier.height(12.dp))
        Box(Modifier.padding(horizontal = 22.dp)) {
            QuestBar(
                left = if (quest.joined <= 0) 0f else quest.finished.toFloat() / quest.joined,
                track = c.fillSecondary, fill = c.primary,
            )
        }
        // 내 몫 — 완주 · 순위 · 늦은 출발
        val me = quest.me
        if (me != null) {
            Spacer(Modifier.height(14.dp))
            Text(
                when {
                    me.done && me.rank != null -> stringResource(R.string.uq_me_done_rank, me.rank, quest.joined)
                    me.done -> stringResource(R.string.uq_me_done)
                    me.recorded -> stringResource(R.string.uq_me_not_done)
                    quest.canStartLate(now) && !ranHere -> stringResource(R.string.uq_me_late, clockLeft(quest.lateUntilLocal - now) ?: "")
                    !mine && !ranHere && !ended -> stringResource(R.string.uq_me_missed)
                    else -> stringResource(R.string.uq_me_joined)
                },
                color = c.secondaryLabel, fontSize = 14.sp, modifier = Modifier.padding(horizontal = 22.dp).testTag("urgent-me"),
            )
            // 저절로 출발하지 못했고(권한 · 다른 러닝 · 앱이 꺼져 있었음) 아직 늦은 출발 시간이면 손으로 출발
            val running = com.stepup.android.service.WalkSessionService.state.collectAsStateWithLifecycle().value.isActive
            if (!me.recorded && !running && !ranHere && quest.canStartLate(now)) {
                Spacer(Modifier.height(14.dp))
                PrimaryButton(
                    stringResource(R.string.uq_start_now), { com.stepup.android.ui.screens.walk.requestQuestStart() },
                    Modifier.fillMaxWidth().padding(horizontal = 22.dp).testTag("urgent-start-now"),
                )
            }
        }
        Spacer(Modifier.height(20.dp))
    }
}

/** 카드 아래 흰 띠 — "3km 긴급 퀘스트" · 얼굴 · N명 참여 */
@Composable
private fun QuestStrip(quest: UrgentQuest) {
    Row(
        Modifier.fillMaxWidth().background(Color.White).padding(horizontal = 22.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            questTitle(quest.km), color = QuestInk, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).semantics { heading() },
        )
        Column(horizontalAlignment = Alignment.End) {
            FaceStack((0 until quest.joined.coerceIn(0, 3)).map { "uq-${quest.id}-$it" }, size = 26.dp, ring = Color.White)
            Text(stringResource(R.string.uq_people_joined, quest.joined), color = Color(0xFF5B6170), fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("urgent-joined-count"))
        }
    }
}

/** 둥근 막대 — [left] 몫만 채운다(오른쪽 끝에 붙여 왼쪽으로 줄어든다) */
@Composable
internal fun QuestBar(left: Float, track: Color, fill: Color, height: Dp = 9.dp) {
    Canvas(Modifier.fillMaxWidth().height(height)) {
        val r = CornerRadius(size.height / 2, size.height / 2)
        drawRoundRect(track, cornerRadius = r)
        val w = size.width * left.coerceIn(0f, 1f)
        if (w > 0f) drawRoundRect(fill, topLeft = Offset(size.width - w, 0f), size = Size(w, size.height), cornerRadius = r)
    }
}

/** 빨간 사이렌 — 둘레 빛줄이 깜빡인다(1.8초, 마지막 1분은 0.9초). 모션 줄이기면 줄은 켜진 채 가만히 */
@Composable
internal fun QuestSiren(fast: Boolean, modifier: Modifier = Modifier, size: Dp = 52.dp) {
    val on = ambientOn()
    val t by ambientClock(on, if (fast) 900 else 1_800, "urgent-siren")
    val lit = !on || t < .5f
    Canvas(modifier.size(size, size * .9f)) {
        val w = this.size.width
        val h = this.size.height
        // 받침
        drawRoundRect(QuestInk, topLeft = Offset(w * .22f, h * .78f), size = Size(w * .56f, h * .2f), cornerRadius = CornerRadius(h * .06f))
        // 둥근 머리
        drawRoundRect(QuestRed, topLeft = Offset(w * .28f, h * .24f), size = Size(w * .44f, h * .6f),
            cornerRadius = CornerRadius(w * .22f, w * .22f))
        drawRoundRect(Color.White.copy(alpha = .85f), topLeft = Offset(w * .4f, h * .34f), size = Size(w * .08f, h * .22f),
            cornerRadius = CornerRadius(w * .04f))
        if (lit) {
            val ray = Color(0xFFFF6B5A)
            val sw = w * .045f
            drawLine(ray, Offset(w * .12f, h * .3f), Offset(w * .2f, h * .38f), sw, StrokeCap.Round)
            drawLine(ray, Offset(w * .05f, h * .56f), Offset(w * .16f, h * .56f), sw, StrokeCap.Round)
            drawLine(ray, Offset(w * .88f, h * .3f), Offset(w * .8f, h * .38f), sw, StrokeCap.Round)
            drawLine(ray, Offset(w * .95f, h * .56f), Offset(w * .84f, h * .56f), sw, StrokeCap.Round)
        }
    }
}

/** 모집 중 — 완주 보상 칸(상자 그림 · 완주 보상 · 랜덤 상자 ›) */
@Composable
private fun QuestRewardRow(onClick: () -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(26.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(if (c.dark) c.card else Color.White).stepUpRim(shape, RimKind.Surface)
            .pressable(onClick = onClick).padding(horizontal = 16.dp, vertical = 14.dp).testTag("urgent-reward"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(painterResource(R.drawable.quest_box), null, Modifier.width(104.dp).height(60.dp))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.uq_reward_label), color = c.secondaryLabel, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Text(stringResource(R.string.uq_reward_box), color = c.label, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold)
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = c.tertiaryLabel, modifier = Modifier.size(24.dp))
    }
}

/** 출발 뒤 — 긴급 퀘스트 알림 켜기 · 끄기(서버 notify_prefs.urgent_quest) */
@Composable
private fun QuestNotifyRow() {
    val c = StepUpUi.colors
    val state by UrgentQuestStore.state.collectAsStateWithLifecycle()
    val notify = state?.notify ?: true
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(26.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(if (c.dark) c.card else Color.White).stepUpRim(shape, RimKind.Surface)
            .pressable(enabled = !busy, role = Role.Switch, onClick = {
                busy = true
                scope.launch { UrgentQuestStore.setNotify(!notify); busy = false }
            })
            .semantics { toggleableState = ToggleableState(notify) }
            .heightIn(min = 72.dp).padding(horizontal = 22.dp).testTag("urgent-notify"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(R.string.uq_notify), color = c.label, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        QuestSwitchFace(notify)
    }
}

@Composable
internal fun QuestSwitchFace(on: Boolean) {
    val c = StepUpUi.colors
    Box(
        Modifier.size(width = 58.dp, height = 34.dp).clip(RoundedCornerShape(50)).background(if (on) c.primary else c.fillSecondary).padding(4.dp),
    ) {
        Box(Modifier.size(26.dp).align(if (on) Alignment.CenterEnd else Alignment.CenterStart).clip(CircleShape).background(Color.White))
    }
}

// ── 자세히(03) ──────────────────────────────────────────────────────

@Composable
private fun UrgentQuestDetailSheet(quest: UrgentQuest, now: Long, onDismiss: () -> Unit, onJoin: () -> Unit) {
    val c = StepUpUi.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var leaving by remember { mutableStateOf(false) }
    val failed = stringResource(R.string.uq_join_failed)
    RunSheet(onDismiss = onDismiss, modifier = Modifier.testTag("urgent-detail")) {
        // 줄 표 대신 상자 그림 · 제목 · 두 문장
        Image(painterResource(R.drawable.quest_box), null, Modifier.fillMaxWidth().height(120.dp).padding(vertical = 4.dp))
        RunSheetText(questTitle(quest.km))
        Spacer(Modifier.height(10.dp))
        Text(
            stringResource(R.string.uq_detail_body, questStartText(quest), quest.limitMin, kmText(quest.km)),
            color = c.label, fontSize = 17.sp, lineHeight = 25.sp, modifier = Modifier.testTag("urgent-detail-body"),
        )
        Spacer(Modifier.height(6.dp))
        Text(stringResource(R.string.uq_detail_free), color = c.secondaryLabel, fontSize = 15.sp)
        if (quest.isJoined) {
            Spacer(Modifier.height(16.dp))
            QuestJoinedLine(quest)
        }
        Spacer(Modifier.height(14.dp))
        val phase = quest.phase(now)
        val recruiting = phase == UrgentQuestPhase.RECRUIT || phase == UrgentQuestPhase.LAST_MINUTE
        when {
            recruiting && !quest.isJoined ->
                PrimaryButton(stringResource(R.string.uq_join), onJoin, Modifier.fillMaxWidth().testTag("urgent-detail-join"))
            recruiting && quest.isJoined -> PrimaryButton(
                stringResource(R.string.uq_leave), {
                    if (!leaving) {
                        leaving = true
                        scope.launch {
                            val r = UrgentQuestStore.join(false)
                            leaving = false
                            if (r is ChallengeResult.Ok) {
                                com.stepup.android.service.UrgentQuestAlert.cancel(context)
                                onDismiss()
                            } else Toast.makeText(context, failed, Toast.LENGTH_SHORT).show()
                        }
                    }
                },
                Modifier.fillMaxWidth().testTag("urgent-detail-leave"), arrow = false,
                state = if (leaving) ButtonState.Loading else ButtonState.Idle,
            )
            else -> Unit
        }
    }
}

// ── 프리미엄 상자 열기 ──────────────────────────────────────────────

/**
 * 프리미엄 상자(0146 quest_box_open) — 상자 그림 · "상자 열기" → 나온 아이템 · 러너 경험치. 남았으면 "하나 더 열기".
 * 요청 번호는 열 때마다 새로, 답을 잃었으면 같은 번호로 다시(서버가 처음 결과를 다시 준다 — 상자 하나만 줄어든다).
 */
@Composable
internal fun QuestBoxSheet(have: Int, onDismiss: () -> Unit, onOpened: () -> Unit) {
    val c = StepUpUi.colors
    val scope = rememberCoroutineScope()
    var request by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
    var busy by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<QuestBoxOpen?>(null) }
    var failed by remember { mutableStateOf<String?>(null) }
    var left by remember { mutableStateOf(have) }
    val noBox = stringResource(R.string.uq_box_none)
    val tryAgain = stringResource(R.string.uq_box_failed)
    val open: () -> Unit = {
        if (!busy) {
            busy = true
            failed = null
            scope.launch {
                when (val r = UrgentQuestStore.openBox(request)) {
                    is ChallengeResult.Ok -> {
                        result = r.value
                        left = r.value.left
                        request = UUID.randomUUID().toString()
                        onOpened()
                    }
                    // 상자가 없다 — 같은 번호로 다시 보내도 같다. 새 번호로
                    is ChallengeResult.Refused -> { failed = noBox; request = UUID.randomUUID().toString() }
                    else -> failed = tryAgain
                }
                busy = false
            }
        }
    }
    RunSheet(onDismiss = { if (!busy) onDismiss() }, modifier = Modifier.testTag("quest-box-sheet")) {
        val got = result
        RunSheetText(stringResource(R.string.uq_box_name))
        Spacer(Modifier.height(10.dp))
        Box(
            Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(24.dp)).background(QuestYellow),
            contentAlignment = Alignment.Center,
        ) {
            if (got == null) {
                Image(painterResource(R.drawable.quest_box), null, Modifier.fillMaxWidth(.72f))
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    got.items.mapNotNull { (k, q) -> ItemKind.of(k)?.let { it to q } }.forEach { (kind, qty) ->
                        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.testTag("quest-box-item-${kind.id}")) {
                            Image(painterResource(itemArt(kind)), null, Modifier.size(84.dp))
                            Text(if (qty > 1) "${itemName(kind)} ×$qty" else itemName(kind), color = QuestInk, fontSize = 14.sp,
                                fontWeight = FontWeight.Bold, maxLines = 1)
                        }
                    }
                }
            }
        }
        if (got != null && got.xpSteps > 0) {
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.uq_runner_xp), color = c.secondaryLabel, fontSize = 16.sp, modifier = Modifier.weight(1f))
                Text("+%,d".format(got.xpSteps), color = c.label, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.testTag("quest-box-xp"))
            }
        }
        failed?.let {
            Text(it, color = c.secondaryLabel, fontSize = 14.sp, modifier = Modifier.padding(top = 10.dp).testTag("quest-box-failed"))
        }
        Spacer(Modifier.height(16.dp))
        when {
            got == null || left > 0 -> PrimaryButton(
                if (got == null) stringResource(R.string.uq_open_box) else stringResource(R.string.uq_open_another, left),
                open, Modifier.fillMaxWidth().testTag("quest-box-open"), arrow = false,
                state = if (busy) ButtonState.Loading else if (left <= 0 && got == null) ButtonState.Disabled else ButtonState.Idle,
            )
            else -> PrimaryButton(stringResource(R.string.common_close), onDismiss, Modifier.fillMaxWidth().testTag("quest-box-done"), arrow = false)
        }
    }
}

// ── 글 ──────────────────────────────────────────────────────────────

/** "3km 긴급 퀘스트" */
/** 출발 시각 "HH:mm"(이 폰의 시간대) */
internal fun questStartText(quest: UrgentQuest): String =
    Instant.ofEpochMilli(quest.startLocal).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("HH:mm"))

/** 체크 · "참여했어요. HH:mm에 저절로 출발해요" — 자세히 시트 안 */
@Composable
private fun QuestJoinedLine(quest: UrgentQuest) {
    val c = StepUpUi.colors
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("urgent-detail-joined")) {
        Box(Modifier.size(24.dp).clip(CircleShape).background(c.primary), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(17.dp))
        }
        Spacer(Modifier.width(10.dp))
        Text(stringResource(R.string.uq_joined_bar, questStartText(quest)), color = c.accentText, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    }
}

/**
 * 번개러닝 칸 아래 — 모집 중이고 참여했으면 주 버튼 자리에 "참여했어요. HH:mm에 저절로 출발해요"(누르면 자세히 — 취소는 거기서).
 * 참여했는지 바로 알게 — 이 자리가 "번개러닝 열기"로 바뀌면 참여가 됐는지 헷갈렸다(2026-12-14 사용자).
 */
@Composable
internal fun QuestJoinedBar(quest: UrgentQuest, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    Row(
        modifier.fillMaxWidth().heightIn(min = 66.dp).clip(shape).background(c.primary.copy(alpha = if (c.dark) .22f else .12f))
            .border(2.dp, c.primary, shape).pressable(onClick = onClick).padding(horizontal = 20.dp).testTag("urgent-joined-bar"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(28.dp).clip(CircleShape).background(c.primary), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(19.dp))
        }
        Spacer(Modifier.width(12.dp))
        Text(
            stringResource(R.string.uq_joined_bar, questStartText(quest)), color = c.label, fontSize = 17.sp,
            fontWeight = FontWeight.ExtraBold, maxLines = 2, modifier = Modifier.weight(1f),
        )
    }
}

@Composable
internal fun questTitle(km: Double): String = stringResource(R.string.uq_title, kmText(km))

/** 3.0 → "3", 2.5 → "2.5" */
internal fun kmText(km: Double): String =
    if (km == Math.floor(km)) km.toLong().toString() else String.format(java.util.Locale.ROOT, "%.1f", km)

/** 번개러닝 칸 아래 주 버튼을 "참여하기"로 바꿀 때 — 모집 중이고 아직 참여하지 않았다 */
internal fun questWantsJoin(quest: UrgentQuest?, now: Long): Boolean {
    val phase = quest?.phase(now) ?: return false
    return !quest.isJoined && (phase == UrgentQuestPhase.RECRUIT || phase == UrgentQuestPhase.LAST_MINUTE)
}

/** 설정 › 알림의 「긴급 퀘스트 알림」 줄 — 서버가 긴급 퀘스트를 켠 사람(TEST · ON)에게만. 끄면 열림 푸시를 받지 않는다(출발 알람은 참여한 사람만) */
@Composable
fun UrgentQuestNotifySettingRow(modifier: Modifier = Modifier, enabled: Boolean = true) {
    val now by UrgentQuestStore.state.collectAsStateWithLifecycle()
    val n = now?.takeIf { it.enabled } ?: return
    val scope = rememberCoroutineScope()
    var on by remember(n.notify) { mutableStateOf(n.notify) }
    com.stepup.android.ui.screens.settings.V3SwitchRow(
        stringResource(R.string.uq_notify_setting_t), stringResource(R.string.uq_notify_setting_s),
        on, { v -> on = v; scope.launch { if (!UrgentQuestStore.setNotify(v)) on = !v } }, modifier.testTag("notif-urgent-quest"), enabled,
    )
}
