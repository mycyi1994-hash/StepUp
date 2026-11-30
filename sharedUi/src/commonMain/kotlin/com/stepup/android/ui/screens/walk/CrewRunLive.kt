package com.stepup.android.ui.screens.walk

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.OpenInFull
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.PeopleAlt
import androidx.compose.material.icons.outlined.LinkOff
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.CrewRunMath
import com.stepup.android.data.repo.PartyMember
import com.stepup.android.data.repo.PartyProblem
import com.stepup.android.data.repo.PartyState
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.feedbackClickable

/*
 * 크루 달리기 v2 — 달리는 중(CR09) · 함께 달리는 사람(CR10) · 내 러닝 일시정지(CR11) · 내 러닝 종료(CR12) · 연결 끊김(CR18).
 *
 * 위에서부터 크루 이름 머리("참여 n명")와 "크루 달리기" 배지, (띠 한 줄), 밝은 실제 지도 카드(내 경로 · 위치를 공유한 사람),
 * 같이 달리는 사람 줄, 거리 | 시간 | 평균 페이스 카드, 내 목표 진행률 카드(러닝 정보 ›), 일시정지 | 종료(2026-10-16 크루 전달본).
 * 예상 보상 · 내구도는 정상 화면에 두지 않는다 — 러닝 정보(E03)가 지금 값을 보인다.
 *
 * 다른 사람이 달리는지 멈췄는지는 서버가 알려 주지 않는다 — "참여 n명"만 적고 "모두 달리는 중"이라 하지 않는다.
 * 내 일시정지는 내 기록만 멈춘다. 연결이 끊기거나 방이 닫히면 옛 명단 · 위치를 지금 것처럼 보이지 않는다(내 기록은 이어진다).
 * 공동 목표 · 팀 점수는 없다 — 목표는 내 목표뿐이다.
 */

// ── 판단(화면 밖에서 검사한다 — CrewRunTest) ───────────────────────

/** 크루 달리기 중 방과의 연결 — 명단 · 다른 사람 위치를 보일지 정한다 */
enum class CrewLink {
    /** 같이 뛰는 방과 이어져 있다 */
    Linked,

    /** 서버에 잠시 닿지 못한다(CR18) — 다시 물으면 풀린다 */
    Offline,

    /** 진행자가 마쳐 방이 닫혔다 — 더 묻지 않는다. 내 러닝은 내가 멈출 때까지 */
    Closed,

    /** 이 러닝의 방과 끊겼다 — 앱이 다시 켜졌거나(되살린 러닝) 방에서 빠졌다 · 로그인이 풀렸다 */
    Detached,
}

/** [crewId] 는 이 러닝을 연 크루(출발할 때 적은 값) — 지금 방이 다른 크루 · 번개면 이 러닝의 방이 아니다 */
fun crewLink(party: PartyState, crewId: String): CrewLink = when {
    !party.isActive || party.flashPostId != null || (crewId.isNotBlank() && party.crewId != crewId) -> CrewLink.Detached
    party.roomClosed -> CrewLink.Closed
    party.problem == PartyProblem.REMOVED || party.problem == PartyProblem.SIGN_IN -> CrewLink.Detached
    party.networkProblem -> CrewLink.Offline
    else -> CrewLink.Linked
}

/** 지도에 올릴 다른 사람 — 이어져 있는 동안, 위치 공유를 켰고 좌표가 있는 사람만. 공유하지 않는 사람은 줄에만 있다 */
fun crewPins(party: PartyState, link: CrewLink): List<PartyMember> =
    if (link != CrewLink.Linked) emptyList() else party.members.filter { !it.isMe && it.sharing && it.point != null }

/** 마칠 때 무슨 일이 생기나 — 진행자가 마치면 방이 닫힌다(서버 party_finish), 참가자는 방에서 나온다(party_leave) */
enum class CrewEnd { Host, Member, Alone }

fun crewEnd(party: PartyState, link: CrewLink): CrewEnd = when {
    link != CrewLink.Linked && link != CrewLink.Offline -> CrewEnd.Alone
    party.members.count { !it.isMe } == 0 -> CrewEnd.Alone
    party.isHost -> CrewEnd.Host
    else -> CrewEnd.Member
}

/**
 * 마칠까요 시트의 안내 한 줄 — 끝나지 않은 사람이 나와 한 사람뿐이면([endsOther]) "내가 마치면 그 사람의 크루 러닝도 끝나요",
 * 아니면 역할대로(진행자: 각자 휴대폰에서 이어진다 · 참가자: 다른 참가자의 러닝은 그대로 이어진다).
 */
fun crewEndNote(end: CrewEnd, endsOther: Boolean): org.jetbrains.compose.resources.StringResource = when {
    endsOther -> Res.string.run_crew_end_last_note
    end == CrewEnd.Host -> Res.string.run_crew_end_host_note
    else -> Res.string.run_crew_end_member_note
}

/** 내가 마치면 다른 사람의 크루 러닝도 끝나는가 — 서버가 센 "끝나지 않은 참가자"가 나와 한 사람뿐이고 내 참여가 아직 끝나지 않았을 때 */
fun crewEndsOther(live: com.stepup.android.domain.CrewRunLive?): Boolean =
    live != null && live.state != com.stepup.android.domain.CrewRunState.ENDED && live.notEnded == 2

// ── 달리는 중 ──────────────────────────────────────────────────────

/** 크루 달리기 화면의 때 — 달리는 중(일시정지 포함) · 기록 저장 중 · 저장 실패(기록은 서비스에 그대로, 같은 러닝으로 다시 저장) */
enum class CrewLiveMode { Live, Saving, Failed }

@Immutable
data class CrewLiveUi(
    val crewName: String,
    /** 이어져 있을 때의 명단(나 포함) — 아니면 비어 있다 */
    val members: List<PartyMember>,
    val link: CrewLink,
    val paused: Boolean,
    /** "1.56" · 위치 없이 기록하면 "—" */
    val distance: String,
    val time: String,
    val pace: String,
    val goalKm: Double,
    /** 내 목표 진행(0..1) — 거리를 모르면 null */
    val goalFraction: Float?,
    /** 크루 체력(0070) — 크루 러닝이 아니거나 아직 모르면 null */
    val pool: CrewLivePool? = null,
    /**
     * 마지막 한 사람 — 함께 달리던 사람이 모두 마쳐 내 크루 러닝도 곧 끝난다. 그때까지 남은 초(2026-11-18). 그런 러닝이 아니면 null
     */
    val aloneLeftSec: Int? = null,
    /** 끝나지 않은 참가자가 나뿐이다(서버가 센 값) — "내 기록은 계속돼요"라고 적지 않는다(곧 끝나거나, 혼자 남았다) */
    val lastOne: Boolean = false,
)

/**
 * 달리는 중 공용 체력(서버 0071) — 오늘 크루 체력 남은 / 총량 · 비율 · 20% 아래 · 다 씀, 지금 쓰는 사람 수(크루 전체),
 * 인원 보너스 판정(2분 전 확인 중 · 확정 · 없음) · 레벨 보너스 · 내 인증 · 일시정지. 값은 서버가 준 그대로(남은 양만 보간)
 */
@Immutable
data class CrewLivePool(
    val remaining: String,
    val total: String,
    val fraction: Float,
    val low: Boolean,
    val empty: Boolean,
    val runners: Int,
    val status: com.stepup.android.domain.CrewBonusStatus,
    /** 확인까지 남은 시간("1:12") — 확인 중일 때만 */
    val checkLeft: String?,
    val bonusCount: Int,
    val bonusPercent: String,
    val levelPercent: String,
    val paused: Boolean,
)

/**
 * 크루 달리기 중 화면 — 상태 없이 그린다. [problemBand] 는 지도 위 노란 띠(위치 · 측정 문제 — 자유 러닝과 같은 띠).
 * [onPrimary] 는 일시정지 · 다시 달리기, [onFinish] 는 종료(멈추고 묻는다), [onDetails] 는 러닝 정보(E03 — 예상 보상 · 내구도).
 */
@Composable
fun CrewRunLive(
    ui: CrewLiveUi,
    map: @Composable BoxScope.() -> Unit,
    onPrimary: () -> Unit,
    onFinish: () -> Unit,
    onTogether: () -> Unit,
    onDetails: () -> Unit,
    onExpandMap: (() -> Unit)?,
    onReconnect: () -> Unit,
    modifier: Modifier = Modifier,
    mode: CrewLiveMode = CrewLiveMode.Live,
    problemBand: (@Composable () -> Unit)? = null,
) {
    val c = crewColors()
    val t = runTone()
    BoxWithConstraints(modifier.fillMaxSize().background(c.screen).testTag("run-live")) {
        val compact = maxHeight < 640.dp
        val gap = if (compact) 8.dp else 12.dp
        Column(Modifier.fillMaxSize()) {
            CrewHeader(
                title = ui.crewName,
                subtitle = when (ui.link) {
                    CrewLink.Linked -> stringResource(Res.string.run_cr_joined, ui.members.size.coerceAtLeast(1))
                    CrewLink.Offline -> stringResource(Res.string.run_crew_checking)
                    CrewLink.Closed -> stringResource(Res.string.run_crew_room_closed_sub)
                    CrewLink.Detached -> stringResource(Res.string.run_crew_detached_sub)
                },
                dot = when (ui.link) {
                    CrewLink.Linked -> c.live
                    CrewLink.Offline -> c.muted
                    else -> null
                },
                modifier = Modifier.statusBarsPadding(),
            )
            // 띠 한 줄 — 지도 카드와 같은 여백 · 둥근 모서리
            val band = Modifier.padding(horizontal = 16.dp).padding(bottom = 8.dp).clip(RoundedCornerShape(12.dp))
            when {
                mode == CrewLiveMode.Failed ->
                    CrewBand(stringResource(Res.string.run_free_save_failed), Icons.Filled.Warning, "run-save-error", band)
                mode == CrewLiveMode.Saving -> Unit
                // 마지막 한 사람 — 곧 내 크루 러닝도 끝난다. 다른 띠(연결 · 방 닫힘 · 체력)보다 먼저 알린다
                ui.aloneLeftSec != null ->
                    CrewBand(stringResource(Res.string.crew_alone_band, ui.aloneLeftSec), Icons.Filled.Warning, "run-crew-alone", band)
                ui.link == CrewLink.Offline ->
                    CrewBand(stringResource(Res.string.run_crew_offline_band), Icons.Outlined.WifiOff, "run-crew-offline", band)
                // 혼자 남았으면 "내 기록은 계속돼요"를 붙이지 않는다 — 마지막 한 사람은 곧 끝난다
                ui.link == CrewLink.Closed -> CrewBand(
                    stringResource(if (ui.lastOne) Res.string.run_crew_closed_band_last else Res.string.run_crew_closed_band),
                    Icons.Outlined.PeopleAlt, "run-crew-closed", band,
                )
                ui.link == CrewLink.Detached ->
                    CrewBand(stringResource(Res.string.run_crew_detached_band), Icons.Outlined.LinkOff, "run-crew-detached", band)
                // 공용 체력을 다 썼다(0071) — 적립만 멈추고 기록은 이어진다. 일시정지한 동안은 일시정지 띠가 맡는다(기록이 멈춰 있다)
                ui.pool?.empty == true && !ui.paused ->
                    CrewBand(stringResource(Res.string.crew_live_pool_empty), Icons.Filled.Warning, "run-crew-pool-empty", band)
                ui.paused -> CrewBand(stringResource(Res.string.run_crew_paused_band), Icons.Filled.Pause, "run-crew-others", band)
            }
            // 지도 카드 — 남는 높이를 모두 쓴다(버튼 · 기록은 늘 화면 안). 밝은 실제 지도 그대로(어두운 덧칠 없음)
            val shape = RoundedCornerShape(16.dp)
            Box(
                Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp).clip(shape).background(t.inset)
                    .border(1.dp, c.line, shape).clipToBounds(),
            ) {
                CompositionLocalProvider(LocalMapTone provides CrewBrightMap) {
                    Box(Modifier.fillMaxSize().testTag("run-live-map"), content = map)
                }
                if (problemBand != null) {
                    Box(Modifier.fillMaxWidth().padding(horizontal = 10.dp).padding(top = 10.dp)) { problemBand() }
                }
                if (onExpandMap != null) {
                    FreeMapButton(
                        Icons.Filled.OpenInFull, stringResource(Res.string.run_map_expand), "run-map-expand", onExpandMap,
                        Modifier.align(Alignment.BottomEnd).padding(10.dp),
                    )
                }
            }
            Column(
                Modifier.fillMaxWidth().background(c.screen).navigationBarsPadding()
                    .padding(horizontal = 16.dp).padding(top = gap, bottom = gap),
            ) {
                when (ui.link) {
                    CrewLink.Linked -> CrewRoster(ui.members, onTogether, compact = compact)
                    CrewLink.Offline -> CrewNote(stringResource(Res.string.run_crew_offline_note), tag = "run-crew-offline-card")
                    CrewLink.Closed -> CrewNote(stringResource(Res.string.run_crew_closed_note), tag = "run-crew-closed-note")
                    CrewLink.Detached -> CrewNote(stringResource(Res.string.run_crew_detached_note), icon = Icons.Outlined.LinkOff,
                        tag = "run-crew-detached-note")
                }
                Spacer(Modifier.height(gap))
                ui.pool?.let { pool ->
                    CrewPoolBar(pool)
                    Spacer(Modifier.height(gap))
                }
                CrewCard(padding = 12.dp) {
                    Spacer(Modifier.height(if (compact) 2.dp else 6.dp))
                    CrewStatsRow(ui.distance, ui.time, ui.pace, if (compact) 24.sp else 28.sp, center = true)
                    Spacer(Modifier.height(if (compact) 2.dp else 6.dp))
                }
                Spacer(Modifier.height(if (compact) 6.dp else 8.dp))
                // 러닝 정보(E03)는 달리는 동안에만 — 저장 중 · 저장 실패에는 열 것이 없다
                CrewGoal(ui.goalKm, ui.goalFraction, onDetails.takeIf { mode == CrewLiveMode.Live })
                Spacer(Modifier.height(gap))
                when (mode) {
                    // 기록 저장 중 — 버튼 하나(누를 수 없음). 보상을 기다리는 것이 아니다
                    CrewLiveMode.Saving -> FreeRunButton(
                        stringResource(Res.string.run_saving_title), {}, Modifier.fillMaxWidth().testTag("run-primary-action"),
                        kind = FreeButtonKind.Secondary, enabled = false, busy = true,
                    )
                    // 저장 실패 — 기록은 이 휴대폰에 그대로 있다. 같은 러닝으로 다시 저장한다
                    CrewLiveMode.Failed -> {
                        Text(stringResource(Res.string.run_free_save_kept), style = runTextStyle(13.sp, c.label, FontWeight.Medium),
                            modifier = Modifier.padding(bottom = 8.dp).testTag("run-save-kept"))
                        FreeRunButton(stringResource(Res.string.runflow_save_again), onPrimary, Modifier.fillMaxWidth().testTag("run-primary-action"))
                    }
                    // 일시정지 · 다시 달리기가 주 행동, 종료는 보조
                    CrewLiveMode.Live -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        FreeRunButton(
                            stringResource(if (ui.paused) Res.string.run_free_resume else Res.string.run_pause), onPrimary,
                            Modifier.weight(1.15f).testTag("run-primary-action"),
                            icon = if (ui.paused) Icons.Filled.PlayArrow else Icons.Filled.Pause,
                        )
                        FreeRunButton(
                            stringResource(Res.string.run_free_stop), onFinish, Modifier.weight(1f).testTag("run-finish"),
                            kind = FreeButtonKind.Secondary, stopMark = true,
                        )
                    }
                }
                if (mode == CrewLiveMode.Live && ui.link == CrewLink.Offline) {
                    CrewTextAction(
                        stringResource(Res.string.run_crew_reconnect_again), onReconnect,
                        Modifier.fillMaxWidth().testTag("run-crew-reconnect"), center = true,
                    )
                }
            }
        }
    }
}

/** 공용 체력 한 줄 — "공용 체력" · 막대 · "612 / 816", 아래에 인원 보너스 판정(또는 일시정지 · 얼마 남지 않음) · 지금 쓰는 사람 수 */
@Composable
private fun CrewPoolBar(pool: CrewLivePool) {
    val together = com.stepup.android.ui.screens.items.rememberShoeRules().together.let { it.fromServer && it.active }
    val c = crewColors()
    val t = runTone()
    val tint = when {
        pool.empty -> t.errorIcon
        pool.low -> t.warnIcon
        else -> c.ready
    }
    Column(Modifier.fillMaxWidth().testTag("run-crew-pool")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(Res.string.crew_live_pool), style = runTextStyle(14.sp, c.label, FontWeight.SemiBold))
            Spacer(Modifier.width(10.dp))
            Box(Modifier.weight(1f).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.goalTrack)) {
                Box(Modifier.fillMaxWidth(pool.fraction).height(8.dp).clip(RoundedCornerShape(4.dp)).background(tint))
            }
            Spacer(Modifier.width(10.dp))
            Text(
                stringResource(Res.string.crew_run_pool_value, pool.remaining, pool.total), style = runTextStyle(14.sp, tint, FontWeight.Bold),
                modifier = Modifier.testTag("run-crew-pool-left"),
            )
        }
        Spacer(Modifier.height(4.dp))
        Text(
            when {
                pool.paused -> stringResource(Res.string.crew_live_paused)
                pool.low -> stringResource(Res.string.crew_live_pool_low)
                // 함께 달린 사람만 세는 규칙(0120)이면 인원은 올린 뒤 정해진다 — 2분 판정은 없다
                pool.status == com.stepup.android.domain.CrewBonusStatus.PENDING && together ->
                    stringResource(Res.string.tb_live_counting, pool.levelPercent)
                pool.status == com.stepup.android.domain.CrewBonusStatus.PENDING ->
                    pool.checkLeft?.let { stringResource(Res.string.crew_live_checking, it) } ?: stringResource(Res.string.crew_live_checking_now)
                pool.status == com.stepup.android.domain.CrewBonusStatus.CONFIRMED && pool.bonusCount >= 2 ->
                    stringResource(Res.string.crew_live_bonus, pool.bonusCount, pool.bonusPercent, pool.levelPercent)
                else -> stringResource(Res.string.crew_live_bonus_none, pool.levelPercent)
            },
            style = runTextStyle(13.sp, if (pool.low) t.warnIcon else c.muted, FontWeight.Medium),
            modifier = Modifier.testTag("run-crew-headcount"),
        )
        Text(
            stringResource(Res.string.crew_live_runners, pool.runners),
            style = runTextStyle(12.sp, c.muted, FontWeight.Medium), modifier = Modifier.testTag("run-crew-runners"),
        )
    }
}

/**
 * 인원 보너스 확정 — 출발 2분 뒤 한 번. 함께 출발한 인원이 모두 들었으면 "N명, 인원 보너스 확정", 일부만이면 "보너스 인원은 N명",
 * 2명보다 적거나 확인할 수 없으면 "인원 보너스가 없어요". 인원 · 레벨 · 합(신발 능력치는 섞지 않는다).
 */
@Composable
fun CrewBonusSheet(
    count: Int,
    started: Int,
    bonusPct: Double,
    level: Int,
    levelPct: Double,
    nearM: Int,
    onClose: () -> Unit,
) {
    val none = count < 2
    val title = when {
        none -> stringResource(Res.string.crew_bonus_none_title)
        count < started -> stringResource(Res.string.crew_bonus_partial_title, count)
        else -> stringResource(Res.string.crew_bonus_confirmed_title, count)
    }
    NavySheet(title, onClose, Modifier.testTag("run-crew-bonus-sheet")) {
        Text(
            when {
                none -> stringResource(Res.string.crew_bonus_none_body)
                count < started -> stringResource(Res.string.crew_bonus_partial_body, started, started - count)
                else -> stringResource(Res.string.crew_bonus_confirmed_body)
            },
            style = navyText(16.sp, CrewNavy.Sub, FontWeight.Medium, 1.45f),
        )
        Spacer(Modifier.height(14.dp))
        NavyCard {
            NavyRow(stringResource(Res.string.crew_bonus_row_headcount), stringResource(Res.string.crew_bonus_pct, CrewRunMath.percent(if (none) 0.0 else bonusPct)))
            NavyRow(stringResource(Res.string.crew_bonus_row_level, level), stringResource(Res.string.crew_bonus_pct, CrewRunMath.percent(levelPct)))
            NavyRow(
                stringResource(Res.string.crew_bonus_row_total),
                stringResource(Res.string.crew_bonus_pct, CrewRunMath.percent((if (none) 0.0 else bonusPct) + levelPct)),
                valueColor = CrewNavy.Cyan, big = true,
            )
        }
        Spacer(Modifier.height(18.dp))
        NavyPrimaryButton(stringResource(Res.string.run_continue), onClose, Modifier.testTag("run-crew-bonus-ok"))
    }
}

/** 공용 체력이 20% 아래 — 한 번. 남은 / 총량과 0 이 되면 일어나는 일 */
@Composable
fun CrewLowSheet(remaining: String, total: String, onClose: () -> Unit) {
    NavySheet(stringResource(Res.string.crew_live_pool_low), onClose, Modifier.testTag("run-crew-low-sheet")) {
        NavyCard {
            NavyRow(stringResource(Res.string.crew_live_pool), stringResource(Res.string.crew_run_pool_value, remaining, total), valueColor = CrewNavy.Warn, big = true)
        }
        Spacer(Modifier.height(12.dp))
        Text(stringResource(Res.string.crew_live_pool_low_body), style = navyText(15.sp, CrewNavy.Sub, FontWeight.Medium, 1.45f))
        Spacer(Modifier.height(18.dp))
        NavyPrimaryButton(stringResource(Res.string.crew_live_pool_low_ok), onClose, Modifier.testTag("run-crew-low-ok"))
    }
}

/** 다른 참가자가 모두 끝내 서버가 내 크루 러닝도 끝냈다 — 기록은 그대로 저장된다 */
@Composable
fun CrewAloneSheet(distance: String, time: String, onClose: () -> Unit) {
    NavySheet(stringResource(Res.string.crew_alone_title), onClose, Modifier.testTag("run-crew-alone-sheet")) {
        Text(stringResource(Res.string.crew_alone_body), style = navyText(16.sp, CrewNavy.Sub, FontWeight.Medium, 1.45f))
        Spacer(Modifier.height(14.dp))
        NavyCard {
            NavyRow(stringResource(Res.string.run_label_distance), "$distance km")
            NavyRow(stringResource(Res.string.run_label_time), time)
        }
        Spacer(Modifier.height(18.dp))
        NavyPrimaryButton(stringResource(Res.string.crew_alone_ok), onClose, Modifier.testTag("run-crew-alone-ok"))
    }
}

/** 거리 | 시간 | 페이스 — 이름 위, 큰 수(세로선으로 나눈다) */
@Composable
fun CrewStatsRow(
    distance: String,
    time: String,
    pace: String,
    size: androidx.compose.ui.unit.TextUnit = 28.sp,
    /** 칸마다 붙이는 이름표(검사용) — 마칠까요 시트는 러닝 중 화면과 겹치지 않게 다른 이름 */
    tags: List<String> = listOf("run-distance-value", "run-hero-value", "run-pace-value"),
    center: Boolean = false,
) {
    DividedRow(columns = 3, gap = 14.dp) {
        CrewStat(stringResource(Res.string.run_label_distance), distance, "km", tags[0], size, center)
        CrewStat(stringResource(Res.string.stat_time), time, null, tags[1], size, center)
        CrewStat(stringResource(Res.string.run_label_pace), pace, "/km", tags[2], size, center)
    }
}

/**
 * 내 목표 {n}km · 진행률 카드 — 거리를 모르면 "확인할 수 없어요"(막대는 비운다). 오른쪽은 러닝 정보(E03) 입구 —
 * 예상 보상 · 내구도 · 측정 까닭은 거기서 본다. [onDetails] 가 없으면(저장 중 · 실패) 입구를 두지 않는다.
 */
@Composable
private fun CrewGoal(goalKm: Double, fraction: Float?, onDetails: (() -> Unit)?) {
    val c = crewColors()
    val goal = if (goalKm % 1.0 == 0.0) "${com.stepup.android.domain.formatFixed((goalKm).toDouble(), 0)}" else "${com.stepup.android.domain.formatFixed((goalKm).toDouble(), 1)}"
    val line = if (fraction != null) {
        stringResource(Res.string.run_crew_goal, goal, (fraction * 100).toInt())
    } else {
        stringResource(Res.string.run_crew_goal_unknown, goal)
    }
    CrewCard(padding = 14.dp) {
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(vertical = 6.dp).semantics(mergeDescendants = true) {
                contentDescription = line
                if (fraction != null) progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
            }.testTag("run-goal-bar")) {
                Text(line, style = runTextStyle(14.sp, c.text, FontWeight.SemiBold), maxLines = 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(8.dp))
                Box(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.goalTrack)) {
                    if (fraction != null && fraction > 0f) {
                        Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.badge))
                    }
                }
            }
            if (onDetails != null) {
                Spacer(Modifier.width(10.dp))
                CrewTextAction(stringResource(Res.string.run_details), onDetails, Modifier.testTag("run-details-open"), chevron = true)
            }
        }
    }
}

// ── 함께 달리는 사람(CR10) ─────────────────────────────────────────

/**
 * 함께 달리는 사람 — 진행자 · 나 · 참여 중. 거리는 공유를 켠 사람만(각 휴대폰이 잰 화면용 값 — 보상과 무관), 나머지는 "비공개".
 * 다른 사람이 달리는지 멈췄는지는 모른다 — 내 줄만 달리는 중 · 일시정지를 적는다.
 * [myKm] 은 내 거리(위치 없이 기록하면 null — "—").
 */
@Composable
fun ColumnScope.CrewTogetherSheetContent(
    members: List<PartyMember>,
    myKm: Double?,
    myPaused: Boolean,
    myShare: Boolean,
    onShare: (Boolean) -> Unit,
    onClose: () -> Unit,
) {
    val c = crewColors()
    CrewSheetTitle(stringResource(Res.string.run_together_sheet_title, members.size), modifier = Modifier.testTag("run-together-title"))
    Spacer(Modifier.height(14.dp))
    CrewCard(Modifier.heightIn(max = 380.dp).verticalScroll(rememberScrollState()).testTag("run-together-list"), padding = 14.dp) {
        crewOrder(members).forEachIndexed { i, m ->
            if (i > 0) CrewLine()
            val meta = when {
                m.isHost && m.isMe -> stringResource(Res.string.run_crew_host_me)
                m.isHost -> stringResource(Res.string.run_cr_host)
                m.isMe && myPaused -> stringResource(Res.string.run_together_paused)
                m.isMe -> stringResource(Res.string.run_crew_my_run)
                else -> stringResource(Res.string.run_together_in)
            }
            CrewPersonRow(m, meta, avatar = 40.dp) {
                val km = if (m.isMe) myKm else m.km.takeIf { m.sharing }
                Text(
                    when {
                        km != null -> "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)} km"
                        m.isMe -> "—"
                        else -> stringResource(Res.string.run_together_hidden)
                    },
                    style = runTextStyle(15.sp, if (km != null) c.text else c.muted, FontWeight.SemiBold),
                    modifier = Modifier.testTag("run-together-km-${m.id}"),
                )
            }
        }
    }
    Spacer(Modifier.height(6.dp))
    CrewToggleRow(
        stringResource(Res.string.run_crew_share_location), stringResource(if (myShare) Res.string.run_my_share_on else Res.string.run_my_share_off),
        myShare, onShare, "run-together-share-toggle", Modifier.testTag("run-together-share"),
    )
    Text(stringResource(Res.string.run_together_note), style = runTextStyle(12.sp, c.muted, FontWeight.Normal, 1.45f),
        modifier = Modifier.fillMaxWidth())
    Spacer(Modifier.height(14.dp))
    FreeRunButton(stringResource(Res.string.common_confirm), onClose, Modifier.fillMaxWidth().testTag("run-together-close"))
}

// ── 내 러닝 종료(CR12) ─────────────────────────────────────────────

/**
 * 내 러닝을 마칠까요? — 실제로 일어나는 일만 적는다. 참가자: 저장하고 함께 달리기에서 나온다(다른 참가자는 그대로).
 * 진행자: 저장하면 이 함께 달리기가 끝난다(방이 닫힌다 — 다른 참가자의 기록은 각자 휴대폰에서 이어지지만 서로 보이지 않는다).
 * 혼자: 저장하고 마친다. 선택하는 동안 내 기록은 멈춰 있다.
 * 끝나지 않은 사람이 나와 한 사람뿐이면([endsOther]) 내가 마칠 때 그 사람의 크루 러닝도 끝난다(서버 R06 — 마지막 한 사람은 1분 뒤 끝난다) —
 * "다른 참가자의 러닝은 그대로 이어져요" 대신 그렇게 적는다(2026-11-18).
 */
@Composable
fun ColumnScope.CrewFinishSheetContent(
    end: CrewEnd,
    distance: String,
    time: String,
    pace: String,
    onSave: () -> Unit,
    onContinue: () -> Unit,
    onDiscard: (() -> Unit)?,
    /** 크루 러닝(0071)이면 끝내면 그날 다시 들어올 수 없다고 한 줄 더 */
    crewRunOnce: Boolean = false,
    /** 끝나지 않은 참가자가 나와 한 사람뿐이다(서버가 센 값) — 내가 마치면 그 사람의 크루 러닝도 끝난다 */
    endsOther: Boolean = false,
) {
    val c = crewColors()
    CrewSheetTitle(
        stringResource(Res.string.run_crew_finish_title),
        body = stringResource(
            when (end) {
                CrewEnd.Host -> Res.string.run_crew_end_host
                CrewEnd.Member -> Res.string.run_crew_end_member
                CrewEnd.Alone -> Res.string.run_crew_end_alone
            },
        ),
        modifier = Modifier.testTag("run-crew-end-${end.name.lowercase()}"),
    )
    Spacer(Modifier.height(14.dp))
    CrewStatsRow(distance, time, pace, 26.sp, tags = listOf("run-end-distance", "run-end-time", "run-end-pace"))
    if (end != CrewEnd.Alone || endsOther) {
        Spacer(Modifier.height(14.dp))
        CrewNote(
            stringResource(crewEndNote(end, endsOther)),
            tag = if (endsOther) "run-crew-end-last-note" else "run-crew-end-note",
        )
    }
    Spacer(Modifier.height(10.dp))
    Text(stringResource(Res.string.run_crew_end_paused), style = runTextStyle(13.sp, c.muted, FontWeight.Medium),
        modifier = Modifier.fillMaxWidth())
    if (crewRunOnce) {
        Text(stringResource(Res.string.crew_finish_once), style = runTextStyle(13.sp, c.label, FontWeight.SemiBold),
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp).testTag("run-crew-end-once"))
    }
    Spacer(Modifier.height(14.dp))
    FreeRunButton(stringResource(Res.string.run_free_save_finish), onSave, Modifier.fillMaxWidth().testTag("run-end-save"))
    Spacer(Modifier.height(10.dp))
    FreeRunButton(stringResource(Res.string.run_continue), onContinue, Modifier.fillMaxWidth().testTag("run-end-continue"),
        kind = FreeButtonKind.Secondary)
    if (onDiscard != null) {
        Spacer(Modifier.height(4.dp))
        Box(
            Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(onClick = onDiscard)
                .testTag("run-end-discard"),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(Res.string.run_free_discard), style = runTextStyle(16.sp, freeRunColors().dangerText, FontWeight.Bold),
                textAlign = TextAlign.Center)
        }
    }
}
