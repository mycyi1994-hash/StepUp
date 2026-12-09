package com.stepup.android.ui.screens.community

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.GeoPoint
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpMap
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.delay

/*
 * 번개러닝 대기실(2026-12-01 flash-02 · flash-03) — 늘 랜선, 각자 있는 곳에서 같은 시각에.
 *
 *   머리: ← · "⚡ 번개러닝 / 소라님의 방" · 공유.
 *   전국 지도: 내 자리와 고른 거리(서버는 남의 자리를 보내지 않는다 — 자리를 모르는 사람은 그리지 않는다).
 *   파란 카드: 출발까지 남은 시간 · 막대 · 준비한 사람 얼굴 · "N/M 준비 완료".
 *   스댕이 트랙: 거리 배번 3 · 5 · 7 · 10km(누르면 그 거리로 — party_goal_set), 스댕이 말풍선 "5km 갈게요".
 *   주 버튼 "준비 완료". 3분 마감 경고 글은 두지 않는다 — 빠진 뒤에 "방에서 나왔어요" 창(flash-03).
 *   저절로 출발하는 방(autoStart)은 진행자 출발 버튼이 없다 — 서버가 출발 시각에 출발시킨다.
 */

/** 고를 수 있는 거리(km) — 서버 party_goal_set 과 같다 */
internal val FlashGoalKms = listOf(3, 5, 7, 10)

/** 대한민국이 한 화면에 들어오는 두 모서리 */
private val KoreaFocus = listOf(GeoPoint(34.6, 126.3), GeoPoint(38.0, 129.4))

private val ReadyGreen = Color(0xFF22B45A)

/**
 * 대기실 한 화면 — 상태 없이 그린다(화면 검사도 이것을 그린다).
 * [planFallback] 은 방에 정한 출발 시각이 아직 없을 때 쓰는 번개 글의 시각, [hostName] 은 방 이름("○○님의 방")에 쓰는 연 사람.
 */
@Composable
internal fun FlashLobbyV3(
    party: PartyState,
    hostName: String,
    planFallback: Long,
    here: GeoPoint?,
    onBack: () -> Unit,
    onShare: (() -> Unit)?,
    onReady: () -> Unit,
    onCancelReady: () -> Unit,
    onStart: () -> Unit,
    onGoal: (Int) -> Unit,
    onRetry: () -> Unit,
    onReconnect: () -> Unit,
    onLeave: () -> Unit,
    onOtherFlashes: () -> Unit,
    /** 머리의 "나가기" — 물은 뒤 방에서 나오고 번개 참여도 취소한다. null 이면 두지 않는다 */
    onExit: (() -> Unit)? = null,
    /** 화면 검사가 시각을 고정할 때 — null 이면 지금 */
    fixedNow: Long? = null,
) {
    val c = StepUpUi.colors
    val ticking by produceState(System.currentTimeMillis(), fixedNow) {
        if (fixedNow != null) return@produceState
        while (true) { value = System.currentTimeMillis(); delay(1_000) }
    }
    val now = fixedNow ?: ticking
    val me = party.members.firstOrNull { it.isMe }
    val kicked = party.problem == PartyProblem.REMOVED && party.readyTimeout
    val lobby = party.phase == PartyPhase.LOBBY || party.phase == PartyPhase.IDLE
    val canAct = lobby && party.inRoom && party.problem != PartyProblem.NETWORK
    Box(Modifier.fillMaxSize().background(c.background).testTag("party-lobby")) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            FlashLobbyHeader(hostName, onBack, onShare, onExit = onExit.takeIf { lobby && party.inRoom })
            Column(
                Modifier.fillMaxWidth().weight(1f).padding(horizontal = StepUpUi.Gutter),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                if (party.problem != null && !kicked) {
                    // 바로 연 번개(저절로 출발)는 출발한 뒤 새 대기실을 열지 않는다(서버 0132) — "새 대기실 열기"를 두지 않는다
                    ProblemNotice(party.problem, onRetry, onReconnect, onLeave, reopen = !party.autoStart)
                }
                FlashLobbyMap(party.members, here, Modifier.fillMaxWidth().weight(1f).heightIn(min = 180.dp))
                FlashCountdownCard(party, planFallback, now)
                FlashEarlyLine(party, now, lobby)
                FlashTrackScene(
                    goal = me?.goalKm,
                    enabled = canAct,
                    onGoal = onGoal,
                )
            }
            // 준비 마감 막대(0132 — 3분)는 뺐다(2026-12-09 사용자 "준비 전후로 선 하나가 위아래로 오간다 · 필요한가") — 빠지면 "방에서 나왔어요" 창
            Box(Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 14.dp, bottom = 12.dp)) {
                when {
                    !canAct -> Unit
                    // 거리를 고르기 전에는 준비하지 못한다(2026-12-09 사용자 "km 안 정하고도 준비 완료가 된다")
                    me?.ready != true && me?.goalKm == null -> PrimaryButton(
                        stringResource(R.string.flash_pick_km_first), onReady, Modifier.fillMaxWidth().testTag("party-ready"),
                        state = ButtonState.Disabled,
                    )
                    me?.ready != true -> PrimaryButton(
                        stringResource(R.string.tv3_ready), onReady, Modifier.fillMaxWidth().testTag("party-ready"),
                    )
                    !party.autoStart && party.isHost -> PrimaryButton(
                        if (party.partySize <= 1) stringResource(R.string.run_cr_start_alone)
                        else stringResource(R.string.run_cr_start_n, party.readyCount),
                        onStart, Modifier.fillMaxWidth().testTag("party-start"),
                    )
                    // 준비한 뒤 — 다시 누르면 준비를 푼다
                    party.autoStart -> PrimaryButton(
                        stringResource(R.string.tv3_ready), onCancelReady, Modifier.fillMaxWidth().testTag("party-cancel-ready"),
                        state = ButtonState.Done, tappableWhenDone = true,
                    )
                    else -> PrimaryButton(
                        stringResource(R.string.run_cr_waiting_start), onCancelReady, Modifier.fillMaxWidth().testTag("party-waiting"),
                        state = ButtonState.Waiting, tappableWhenDone = true,
                    )
                }
            }
        }
        if (kicked) FlashKickedOverlay(onOtherFlashes)
    }
}

/** 번개 방을 연 뒤 이만큼 지나면 모두 준비했을 때 바로 출발한다(서버 0136 flash_early_start_sec) */
internal const val FLASH_EARLY_START_MS = 180_000L

/**
 * 연 지 3분이 안 된 저절로 출발하는 번개 방 — 혼자면 "3분이 지나면 혼자서도 출발할 수 있어요", 여럿이면 "모두 준비하면 3분이 지나자마자 출발해요".
 * 3분이 지나면 숨긴다(그때부터 모두 준비하면 서버가 바로 출발시킨다)
 */
@Composable
private fun FlashEarlyLine(party: PartyState, now: Long, lobby: Boolean) {
    val opened = party.roomCreatedAt
    if (!lobby || !party.autoStart || party.crewId != null || opened <= 0L) return
    if (party.serverNow(now) - opened >= FLASH_EARLY_START_MS) return
    Text(
        stringResource(if (party.partySize <= 1) R.string.tb2_flash_solo_soon else R.string.tb2_flash_early_soon),
        style = StepUpUi.type.caption, color = StepUpUi.colors.secondaryLabel,
        modifier = Modifier.fillMaxWidth().testTag("flash-lobby-early"),
    )
}

/** 머리 — 뒤로 · "⚡ 번개러닝 / ○○님의 방" · 공유 */
@Composable
private fun FlashLobbyHeader(hostName: String, onBack: () -> Unit, onShare: (() -> Unit)?, onExit: (() -> Unit)? = null) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LobbyCircle(Icons.AutoMirrored.Rounded.ArrowBack, stringResource(R.string.cd_back), onBack, Modifier.testTag("party-back"))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Bolt, null, tint = Color(0xFFFFB020), modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(3.dp))
                Text(stringResource(R.string.tv3_flash_label), style = StepUpUi.type.caption.copy(fontSize = 14.sp, fontWeight = FontWeight.Bold),
                    color = c.accentText)
            }
            Text(
                if (hostName.isNotBlank()) stringResource(R.string.tv3_room_title, hostName) else stringResource(R.string.tv3_flash_label),
                style = StepUpUi.type.section.copy(fontSize = 22.sp), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("crew-title"),
            )
        }
        if (onExit != null) {
            // 나가기 — 글자 알약(뒤로 가기 화살표만으로는 나가는 줄 몰랐다, 2026-12-09)
            Text(
                stringResource(R.string.flash_exit), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp), color = c.label, maxLines = 1,
                modifier = Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(50)).background(c.fill)
                    .stepUpRim(RoundedCornerShape(50), RimKind.Control).pressable(onClick = onExit)
                    .padding(horizontal = 16.dp, vertical = 12.dp).testTag("party-exit"),
            )
            if (onShare != null) Spacer(Modifier.width(8.dp))
        }
        if (onShare != null) {
            LobbyCircle(Icons.Outlined.IosShare, stringResource(R.string.flash_invite), onShare, Modifier.testTag("party-share"))
        }
    }
}

@Composable
private fun LobbyCircle(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(
        modifier.size(52.dp).clip(CircleShape).background(c.fill).stepUpRim(CircleShape, RimKind.Control)
            .pressable(onClick = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { Icon(icon, null, tint = c.label, modifier = Modifier.size(24.dp)) }
}

/** 전국 지도 — 내 자리 · 고른 거리. 자리를 모르는 사람은 그리지 않는다 */
@Composable
private fun FlashLobbyMap(members: List<PartyMember>, here: GeoPoint?, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(26.dp)
    val measurer = rememberTextMeasurer()
    val meWord = stringResource(R.string.tv3_me)
    val label = stringResource(R.string.tv3_map_cd)
    // 같은 칸에 있는 사람은 조금씩 비켜 그린다
    val pins = remember(members, here) {
        val seen = HashMap<String, Int>()
        members.mapNotNull { m ->
            val point = m.point ?: here.takeIf { m.isMe } ?: return@mapNotNull null
            val key = "%.2f,%.2f".format(java.util.Locale.ROOT, point.lat, point.lng)
            val n = seen.getOrDefault(key, 0).also { seen[key] = it + 1 }
            Triple(m, point, n)
        }
    }
    val labelStyle = TextStyle(fontFamily = com.stepup.android.ui.theme.StepUpSans, fontSize = 13.sp, fontWeight = FontWeight.Bold)
    val dark = StepUpColors.dark
    Box(
        modifier.clip(shape).background(c.mapBackground).stepUpRim(shape, RimKind.Surface)
            .semantics { contentDescription = label }.testTag("flash-lobby-map"),
    ) {
        StepUpMap(focus = KoreaFocus, modifier = Modifier.fillMaxSize(), seed = 1132, zooms = 5..8, magnify = 1.35f) { plan ->
            // 얼굴을 모두 그린 뒤 이름표를 그린다 — 뒤에 그린 얼굴이 앞사람 이름표를 덮지 않게
            pins.forEach { (m, point, n) ->
                val at = plan.toScreen(point) + Offset(n * 18.dp.toPx(), n * 10.dp.toPx())
                val r = 19.dp.toPx()
                val ring = when {
                    m.isMe -> c.primary
                    m.ready -> ReadyGreen
                    else -> Color.White
                }
                drawCircle(Color.Black.copy(alpha = .18f), r + 3.dp.toPx(), at + Offset(0f, 2.dp.toPx()))
                drawCircle(ring, r + 3.dp.toPx(), at)
                drawCircle(faceColor(m.id), r, at)
                // 사람 모양 — 머리 · 어깨
                drawCircle(Color.White, r * .32f, at + Offset(0f, -r * .2f))
                drawArc(
                    Color.White, 180f, 180f, useCenter = true,
                    topLeft = at + Offset(-r * .58f, r * .2f), size = Size(r * 1.16f, r * 1.0f),
                )
            }
            pins.forEach { (m, point, n) ->
                val at = plan.toScreen(point) + Offset(n * 18.dp.toPx(), n * 10.dp.toPx())
                val r = 19.dp.toPx()
                val goal = m.goalKm
                val name = if (m.isMe) meWord else m.name.ifBlank { "" }
                val text = when {
                    goal != null -> "$name ${goal}km"
                    else -> name
                }.trim()
                if (text.isNotEmpty()) {
                    val laid = measurer.measure(text, labelStyle.copy(color = if (m.ready && !m.isMe) (if (dark) Color(0xFF7BE3A0) else Color(0xFF167A3C)) else c.label))
                    val w = laid.size.width + 16.dp.toPx()
                    val h = laid.size.height + 6.dp.toPx()
                    val top = at + Offset(-w / 2, r + 7.dp.toPx())
                    drawRoundRect(if (dark) Color(0xE6101828) else Color(0xF2FFFFFF), top, Size(w, h), CornerRadius(h / 2, h / 2))
                    drawText(laid, topLeft = top + Offset(8.dp.toPx(), 3.dp.toPx()))
                }
            }
        }
    }
}

/** 파란 남은 시간 카드 — "07:42 뒤 출발" · 막대 · 준비한 사람 얼굴 · "3/6 준비 완료" */
@Composable
private fun FlashCountdownCard(party: PartyState, planFallback: Long, now: Long) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(26.dp)
    val plan = party.planAtLocal.takeIf { it > 0 } ?: planFallback
    // 남은 시간은 서버 시계로 — 폰 시계가 틀려도 0 이 될 때 서버가 출발시킨다
    val left = party.msToPlan(now, plan)
    val opened = party.roomCreatedAt.takeIf { it in 1 until plan } ?: (plan - 10 * 60_000L)
    val fraction = if (plan > 0 && plan > opened) ((party.serverNow(now) - opened).toFloat() / (plan - opened)).coerceIn(0f, 1f) else 0f
    val ready = party.members.filter { it.ready }
    Column(
        Modifier.fillMaxWidth().clip(shape).background(c.primary).stepUpRim(shape, RimKind.Primary)
            .drawBehind {
                val gap = 30.dp.toPx()
                var x = -size.height
                while (x < size.width + size.height) {
                    drawLine(Color.White.copy(alpha = .06f), Offset(x, size.height), Offset(x + size.height * .6f, 0f), strokeWidth = 11.dp.toPx())
                    x += gap
                }
            }
            .padding(horizontal = 22.dp, vertical = 18.dp)
            .testTag("flash-lobby-countdown"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.Bottom) {
                val clock = if (left > 0) clockLeft(left) else null
                when {
                    clock != null -> {
                        Text(clock, style = StepUpUi.type.numberPoster.copy(fontSize = 58.sp), color = Color.White, maxLines = 1,
                            modifier = Modifier.alignByBaseline().testTag("flash-lobby-left"))
                        Spacer(Modifier.width(8.dp))
                        Text(stringResource(R.string.tv3_to_go), style = StepUpUi.type.rowTitle.copy(fontSize = 18.sp), color = Color.White,
                            maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline())
                    }
                    left > 0 -> Text(com.stepup.android.ui.screens.home.whenText(plan), style = StepUpUi.type.section.copy(fontSize = 26.sp),
                        color = Color.White, maxLines = 1)
                    plan > 0 -> Text(stringResource(R.string.tv3_starting_now), style = StepUpUi.type.section.copy(fontSize = 26.sp),
                        color = Color.White, maxLines = 1)
                }
            }
            FaceStack(ready.map { it.id }, size = 30.dp, max = 3, ring = c.primary)
        }
        // 막대와 준비 수 — 좁은 화면 · 큰 글자에서도 남은 시간이 한 줄로 남게 아래 줄에 둔다
        Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (plan > 0) {
                    Box(
                        Modifier.fillMaxWidth(.9f).height(7.dp).clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = .3f)),
                    ) {
                        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction).clip(RoundedCornerShape(50)).background(Color.White))
                    }
                }
            }
            Text(
                stringResource(R.string.tv3_ready_count, party.readyCount, party.partySize.coerceAtLeast(party.readyCount)),
                style = StepUpUi.type.smallButton.copy(fontSize = 14.sp), color = Color.White, maxLines = 1,
                modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = .18f))
                    .padding(horizontal = 12.dp, vertical = 5.dp).testTag("flash-lobby-ready-count"),
            )
        }
    }
}

/**
 * 스댕이 트랙 — 그림 위 스댕이 얼굴 · 말풍선, 아래 거리 배번 넷. 고른 배번은 파랗게, 말풍선은 "5km 갈게요".
 * 고르기 전에는 "오늘은 몇 km?"
 */
@Composable
private fun FlashTrackScene(goal: Int?, enabled: Boolean, onGoal: (Int) -> Unit) {
    val c = StepUpUi.colors
    val dark = StepUpColors.dark
    val shape = RoundedCornerShape(26.dp)
    val art = if (dark) R.drawable.home_pup_night else R.drawable.home_pup_track
    Box(Modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface).testTag("flash-lobby-track")) {
        // 배경은 같은 그림의 트랙(낮) · 밤하늘(밤) 쪽 — 스댕이는 위 동그라미에만 보이게 비켜 자른다
        Image(
            painterResource(art), null,
            Modifier.matchParentSize().graphicsLayer {
                if (!dark) { scaleX = 1.3f; scaleY = 1.3f; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(.5f, 1f) }
            },
            contentScale = ContentScale.Crop, alignment = BiasAlignment(0f, if (dark) -.78f else 1f),
        )
        Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 18.dp, bottom = 16.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                // 스댕이 얼굴 — 같은 그림을 얼굴 쪽으로 당겨 동그랗게
                Box(Modifier.size(70.dp).clip(CircleShape).background(Color.White).padding(3.dp).clip(CircleShape)) {
                    Image(
                        painterResource(art), null,
                        Modifier.fillMaxSize().graphicsLayer { scaleX = 2.3f; scaleY = 2.3f },
                        contentScale = ContentScale.Crop, alignment = BiasAlignment(0f, if (dark) .12f else .06f),
                    )
                }
                Spacer(Modifier.width(10.dp))
                Text(
                    if (goal != null) stringResource(R.string.tv3_going, goal) else stringResource(R.string.tv3_pick_km),
                    style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = Color(0xFF1C3FAF), maxLines = 1,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.White).padding(horizontal = 16.dp, vertical = 9.dp)
                        .testTag("flash-lobby-bubble"),
                )
            }
            Spacer(Modifier.height(14.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                FlashGoalKms.forEach { km ->
                    GoalBib(km, picked = goal == km, enabled = enabled, onClick = { onGoal(km) }, modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

/** 배번 한 장 — 위 두 핀 구멍, 큰 숫자, km. 고르면 파란 면 · 아래 두꺼운 그림자 */
@Composable
private fun GoalBib(km: Int, picked: Boolean, enabled: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val face = if (picked) c.primary else Color.White
    val edge = if (picked) Color(0xFF1C3FAF) else Color(0xFFCBD3E1)
    val ink = if (picked) Color.White else Color(0xFF10192C)
    val shape = RoundedCornerShape(14.dp)
    val unit = stringResource(R.string.tv3_km)
    Box(
        modifier.heightIn(min = 76.dp).clip(shape).background(edge).padding(bottom = 4.dp).clip(shape).background(face)
            .pressable(enabled = enabled, role = Role.RadioButton, cue = com.stepup.android.ui.experience.FeedbackCue.Select, onClick = onClick)
            .semantics { selected = picked; contentDescription = "$km$unit" }
            .testTag("flash-goal-$km"),
    ) {
        Box(Modifier.align(Alignment.TopStart).padding(7.dp).size(5.dp).clip(CircleShape).background(if (picked) Color.White.copy(alpha = .6f) else Color(0xFFB7C0CE)))
        Box(Modifier.align(Alignment.TopEnd).padding(7.dp).size(5.dp).clip(CircleShape).background(if (picked) Color.White.copy(alpha = .6f) else Color(0xFFB7C0CE)))
        Column(Modifier.align(Alignment.Center).padding(top = 8.dp, bottom = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text("$km", style = StepUpUi.type.numberRow.copy(fontSize = 30.sp), color = ink, textAlign = TextAlign.Center)
            Text(unit, style = StepUpUi.type.caption.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), color = ink.copy(alpha = .8f))
        }
    }
}

/** 준비 마감으로 방에서 빠졌다(flash-03) — 가운데 창: 잠든 스댕이 · "방에서 나왔어요" · 한 줄 · "다른 번개러닝 보기" */
@Composable
private fun FlashKickedOverlay(onOther: () -> Unit) {
    val c = StepUpUi.colors
    BackHandler(onBack = onOther)
    Box(
        Modifier.fillMaxSize().background(Color(0x8C0A1020)).pressable(role = null, onClick = {}).testTag("flash-kicked"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.padding(horizontal = 24.dp).widthIn(max = 400.dp).fillMaxWidth().clip(RoundedCornerShape(30.dp)).background(c.card)
                .stepUpRim(RoundedCornerShape(30.dp), RimKind.Surface).padding(start = 24.dp, end = 24.dp, top = 28.dp, bottom = 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(
                Modifier.size(132.dp).clip(CircleShape).background(Color.White).padding(5.dp).clip(CircleShape)
                    .background(Color(0xFFFCE9D8)),
            ) {
                Image(
                    painterResource(R.drawable.pup_soon_cushion), null, Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop, alignment = BiasAlignment(.72f, 0f),
                )
            }
            Spacer(Modifier.height(18.dp))
            Text(stringResource(R.string.tv3_kicked_title), style = StepUpUi.type.section.copy(fontSize = 23.sp), color = c.label,
                textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            Spacer(Modifier.height(8.dp))
            Text(stringResource(R.string.tv3_kicked_body), style = StepUpUi.type.body.copy(fontSize = 15.sp), color = c.secondaryLabel,
                textAlign = TextAlign.Center)
            Spacer(Modifier.height(22.dp))
            PrimaryButton(
                stringResource(R.string.tv3_kicked_other), onOther, Modifier.fillMaxWidth().testTag("flash-kicked-other"), arrow = false,
            )
        }
    }
}
