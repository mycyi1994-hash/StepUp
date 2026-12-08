package com.stepup.android.ui.lite.run

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ExternalIntents
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.repo.LiteRuns
import com.stepup.android.data.repo.PartyPhase
import com.stepup.android.data.repo.PartyState
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RunDistance
import com.stepup.android.domain.RunEdition
import com.stepup.android.domain.RunNotificationText
import com.stepup.android.domain.RunOverspeed
import com.stepup.android.domain.liveHead
import com.stepup.android.domain.segmentBreaks
import com.stepup.android.service.RunGroup
import com.stepup.android.service.WalkSessionService
import com.stepup.android.service.WalkSessionState
import com.stepup.android.ui.components.BrightMapTone
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.RunFeedback
import com.stepup.android.ui.screens.walk.RunShareSheet
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.flatMapLatest

/**
 * 라이트 러닝 화면 하나(LiteRunRoutes 의 달리는 중) — 러닝 서비스의 상태를 보고 달리는 중(04 · 05 · 11) · 끝(06 · 12)을 그린다.
 * 라이트 러닝이 아니면(프로 러닝 · 아무것도 없음) 그리지 않고 [onDone] — 잠깐 기다린다(되살리는 러닝 · 막 끝난 저장이 상태를 채우는 사이).
 */
@Composable
internal fun LiteRunScreen(onDone: () -> Unit) {
    val session by WalkSessionService.state.collectAsStateWithLifecycle()
    RunFeedback()
    val liveLite = session.isActive && session.lite
    val resultLite = !session.isActive && session.lastEdition == RunEdition.LITE && session.lastStartedAt > 0 && session.lastRewardPoints != null
    when {
        liveLite -> LiteRunLiveHost(session)
        resultLite -> LiteRunResultHost(session, onDone)
        else -> LaunchedEffect(Unit) {
            delay(NOTHING_WAIT_MS)
            val now = WalkSessionService.state.value
            val still = !(now.isActive && now.lite) && !(now.lastEdition == RunEdition.LITE && now.lastStartedAt > 0)
            if (still) onDone()
        }
    }
}

/** 라이트 러닝도 결과도 아닌 채로 이만큼 지나면 돌아간다(되살리기 · 저장이 상태를 채우는 사이는 기다린다) */
private const val NOTHING_WAIT_MS = 2_500L

/** 달리는 중(04 · 05 · 11) — 출발 연출의 펼침 아래에서도 이것을 그린다(LiteRunStartScreen) */
@Composable
internal fun LiteRunLiveHost(session: WalkSessionState) {
    val context = LocalContext.current
    val party by ServiceLocator.crewRepository.party.collectAsStateWithLifecycle()
    val flash = session.group == RunGroup.FLASH
    // 잠금 화면 · 알림의 거리도 이 화면과 같은 값(경로 100m 부터 GPS, 그 전엔 걸음 — RunDistance)
    LaunchedEffect(session.startedAt) { RunNotificationText.markShown(session.startedAt, freeRun = false) }
    val km = RunDistance.liveKm(session.gpsKm, session.steps)
    val me = party.members.firstOrNull { it.isMe }
    val runners = if (flash) liteRunners(party, km) else emptyList()
    // 경제 2판 — 출발할 때의 오늘 체력(달리는 동안 다른 러닝이 올라가 바뀌어도 이 러닝의 기준은 출발 때 값)
    val liteMe by remember { com.stepup.android.data.repo.LiteRepository.shared.me }.collectAsStateWithLifecycle()
    val economyKnown = liteMe?.economy != null
    val startLeftSec = remember(session.startedAt, economyKnown) { liteMe?.economy?.stamina?.leftSec }
    val notice = liteLiveNotice(session) ?: liteStaminaNotice(LiteStaminaLive.of(startLeftSec, session.elapsedSec))?.let { it to false }
    val ui = LiteLiveUi(
        paused = session.isPaused && session.saveStatus == com.stepup.android.service.RunSaveStatus.IDLE,
        elapsedSec = session.elapsedSec,
        km = km,
        steps = session.steps,
        flash = flash,
        flashCount = if (flash) maxOf(party.members.size, session.partySize, 1) else 1,
        goalKm = me?.goalKm?.toDouble(),
        runners = runners,
        notice = notice?.first,
        noticeWarn = notice?.second == true,
        saving = session.saveStatus == com.stepup.android.service.RunSaveStatus.SAVING,
        saveFailed = session.saveStatus == com.stepup.android.service.RunSaveStatus.FAILED,
    )
    val others = if (flash) {
        party.members.filter { !it.isMe && it.point != null }.map { it.point!! to it.name.take(1) }
    } else {
        emptyList()
    }
    LiteRunLiveContent(
        ui = ui,
        map = { LiteLiveMap(session, others) },
        onPause = { WalkSessionService.pause(context) },
        onResume = { WalkSessionService.resume(context) },
        onEnd = { WalkSessionService.stop(context) },
        onRetrySave = { WalkSessionService.stop(context) },
        onNotice = if (!session.locationOn) ({ ExternalIntents.openLocationSettings(context) }) else null,
    )
}

/** 함께 달리는 사람 — 나는 맨 위(내 거리는 이 폰의 값), 다른 사람은 위치 공유를 켰을 때만 거리가 온다 */
internal fun liteRunners(party: PartyState, myKm: Double): List<LiteRunner> {
    val me = party.members.firstOrNull { it.isMe }
    val mine = me?.let { LiteRunner(it.id, it.name, true, myKm, it.goalKm?.toDouble()) }
    val others = party.members.filter { !it.isMe }.map { LiteRunner(it.id, it.name, false, it.km, it.goalKm?.toDouble()) }
    return listOfNotNull(mine) + others
}

/** 한 줄 안내 — 위치 꺼짐 · 대략 위치 · 과속(남은 초) · 위치 신호 약함 · 오래 멈춤 차례. 없으면 null. (글, 경고인가) */
@Composable
private fun liteLiveNotice(session: WalkSessionState): Pair<String, Boolean>? {
    if (session.isPaused) return null
    val overspeed = session.overspeed
    return when {
        !session.locationOn -> stringResource(R.string.lite_run_notice_location_off) to true
        !session.precise -> stringResource(R.string.lite_run_notice_precise) to true
        overspeed != null -> stringResource(
            R.string.lite_run_notice_overspeed, RunOverspeed.secondsLeft(overspeed, System.currentTimeMillis()),
        ) to true
        session.gpsLost -> stringResource(R.string.lite_run_notice_signal) to false
        session.still -> stringResource(R.string.lite_run_notice_still) to false
        else -> null
    }
}

/** 달리는 중 체력 한 줄(조용한 회색) — 출발 직후 남은 체력 · 다 쓴 뒤. 기록은 늘 계속된다 */
@Composable
private fun liteStaminaNotice(state: LiteStaminaLive?): String? = when (state) {
    null -> null
    is LiteStaminaLive.Start -> stringResource(R.string.lmo_live_start, state.minutes)
    LiteStaminaLive.EmptyAtStart -> stringResource(R.string.lmo_live_empty_start)
    LiteStaminaLive.Out -> stringResource(R.string.lmo_live_out)
}

/** 달리는 중 체력 안내의 때 */
internal sealed interface LiteStaminaLive {
    /** 출발 직후 — 오늘 남은 체력(분) */
    data class Start(val minutes: Long) : LiteStaminaLive

    /** 출발할 때 이미 다 썼다 — 이번 러닝은 기록만 */
    data object EmptyAtStart : LiteStaminaLive

    /** 달리다 다 썼다 — 기록은 계속 */
    data object Out : LiteStaminaLive

    companion object {
        /** 출발 뒤 이 초 동안 남은 체력을 보인다 */
        const val START_SHOW_SEC = 10L

        /** [startLeftSec] — 출발 때 오늘 남은 체력(모르면 · 1판이면 null), [elapsedSec] — 달린 초 */
        fun of(startLeftSec: Long?, elapsedSec: Long): LiteStaminaLive? = when {
            startLeftSec == null -> null
            startLeftSec <= 0 -> if (elapsedSec < START_SHOW_SEC) EmptyAtStart else null
            elapsedSec >= startLeftSec -> Out
            elapsedSec < START_SHOW_SEC -> Start((startLeftSec / 60).coerceAtLeast(1))
            else -> null
        }
    }
}

/** 달리는 중 지도 — 지금 자리를 따라가며(30% 가까이), 두 손가락으로 확대 · 축소. 자리를 모르면 빈 바탕 */
@Composable
private fun BoxScope.LiteLiveMap(session: WalkSessionState, others: List<Pair<GeoPoint, String>>) {
    val c = StepUpUi.colors
    val geoTrack = remember(session.track) { session.geoTrack }
    val head = remember(session.track, session.here, session.hereAt, session.hereAccurate) {
        liveHead(session.track, session.here, session.hereAt, session.hereAccurate)
    }
    val breaks = remember(session.track) { segmentBreaks(session.track) }
    val zoom = rememberSaveable(session.startedAt) { mutableFloatStateOf(1f) }
    val here = session.here
    LiteMapTone {
        when {
            geoTrack.isNotEmpty() -> LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize(), others = others, follow = true, breaks = breaks,
                routeColor = c.primary, live = true, pinchZoom = zoom, head = head, crewPins = true,
            )
            here != null -> LiveRouteMap(
                points = listOf(here), modifier = Modifier.fillMaxSize(), others = others, follow = true,
                routeColor = c.primary, live = true, pinchZoom = zoom, crewPins = true,
            )
            else -> LiteMapBlank()
        }
    }
}

/** 라이트 지도 색 — 밝은 테마는 밝은 거리 지도(시안), 어두운 테마는 앱의 지도 색 그대로 */
@Composable
internal fun LiteMapTone(content: @Composable () -> Unit) {
    if (StepUpUi.colors.dark) content() else CompositionLocalProvider(LocalMapTone provides BrightMapTone, content = content)
}

@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
@Composable
private fun LiteRunResultHost(session: WalkSessionState, onDone: () -> Unit) {
    val c = StepUpUi.colors
    val repo = ServiceLocator.crewRepository
    val party by repo.party.collectAsStateWithLifecycle()
    val startedAt = session.lastStartedAt
    // 이 러닝의 폰 DB 줄 — 올리기 일꾼이 서버 답(포인트 · 판정)을 적으면 바뀐다
    val rowFlow = remember(startedAt) {
        ServiceLocator.recordingOwnerFlow().flatMapLatest { owner -> LiteRuns.uploads.run(owner, startedAt) }
    }
    val row by rowFlow.collectAsStateWithLifecycle(initialValue = null)
    val recorded by LiteRuns.uploads.recorded.collectAsStateWithLifecycle()
    val answer = recorded[startedAt]
    val flash = session.lastGroup == RunGroup.FLASH
    val km = row?.distanceMeters?.let { it / 1000.0 } ?: RunDistance.liveKm(session.lastGpsKm, session.lastSessionSteps)
    val points = LiteResultRules.points(row?.uploadState, row?.verdict, row?.pointsEarned)
    val members = party.members.takeIf { party.phase == PartyPhase.FINISHED }.orEmpty()
    val goal = members.firstOrNull { it.isMe }?.goalKm?.toDouble()
    val title = if (flash && LiteResultRules.arrived(km, goal)) {
        stringResource(R.string.lite_run_arrived, com.stepup.android.domain.LiteRunText.goal(goal ?: 0.0))
    } else {
        stringResource(R.string.lite_run_result_title)
    }
    val note = when {
        points == LitePoints.None -> liteVoidReason(row?.uploadError.orEmpty(), row?.verdictReason.orEmpty())
        points is LitePoints.Earned && LiteResultRules.capReached(answer) -> stringResource(R.string.lite_run_cap_reached)
        else -> null
    }
    // 경제 2판 — 서버 대답의 덮은 · 덮지 못한 몫과 더 받기(받은 뒤에는 다시 읽은 러닝으로 대답이 바뀐다)
    val meNow by remember { com.stepup.android.data.repo.LiteRepository.shared.me }.collectAsStateWithLifecycle()
    val money = liteRunMoney(answer, meNow?.economy, points)
    val claim = com.stepup.android.ui.lite.rememberLiteClaim(runId = answer?.runId?.takeIf { it.isNotBlank() })
    val together = maxOf(members.size, session.lastGroupSize, 1)
    val faces = if (members.isNotEmpty()) members.map { it.id to it.isMe } else List(together) { i -> "runner-$i" to (i == 0) }
    var sharing by rememberSaveable { mutableStateOf(false) }
    val geoTrack = remember(session.track) { session.geoTrack }
    val done = {
        WalkSessionService.clearLastReward()
        if (flash) repo.dismissResult()
        onDone()
    }
    LiteRunResultContent(
        ui = LiteResultUi(
            flash = flash, title = title, points = points, note = note,
            levelUp = answer?.takeIf { it.levelUp && points is LitePoints.Earned }?.level,
            km = km.takeIf { it > 0.0 || row != null }, elapsedSec = session.lastElapsedSec, steps = session.lastSessionSteps,
            faces = faces, together = together,
        ),
        map = if (geoTrack.size >= 2) {
            {
                LiteMapTone {
                    LiveRouteMap(points = geoTrack, modifier = Modifier.fillMaxSize(), routeColor = c.primary)
                }
            }
        } else {
            null
        },
        onShare = { sharing = true },
        onDone = done,
        money = money?.takeIf { it.any || it.uncountedSec > 0 }?.let { m ->
            {
                com.stepup.android.ui.lite.LiteRunMoneyBlock(
                    m, working = claim.working,
                    onRecover = { claim.claim(com.stepup.android.domain.lite.LiteAdKind.RECOVER, answer?.runId) },
                    onDouble = { claim.claim(com.stepup.android.domain.lite.LiteAdKind.DOUBLE, answer?.runId) },
                )
            }
        },
        moneyHeight = money?.let(::liteMoneyHeight) ?: 0.dp,
    )
    if (sharing) {
        // 공유는 앱 공용 공유 시트(지도 · 기록 카드) — 신발 카드 · SUP 는 없다(라이트)
        RunShareSheet(
            km = km.takeIf { it > 0.0 }, elapsedSec = session.lastElapsedSec, startedAt = startedAt,
            steps = session.lastSessionSteps, track = geoTrack, shoe = null, onDismiss = { sharing = false },
        )
    }
}

/**
 * 결과 화면의 더 받기 — 2판 서버 대답이고 포인트가 쌓인 러닝일 때만(1판 · 무효 · 확인 전이면 null). 버튼은 서버가 받을 수 있다고 하고
 * 오늘 횟수가 남았을 때만.
 */
internal fun liteRunMoney(
    answer: com.stepup.android.data.remote.LiteRunRecorded?,
    economy: com.stepup.android.domain.lite.LiteEconomyV2?,
    points: LitePoints,
    nowMs: Long = System.currentTimeMillis(),
): com.stepup.android.ui.lite.LiteRunMoney? {
    if (answer == null || economy == null || !answer.economyV2 || points !is LitePoints.Earned) return null
    return com.stepup.android.ui.lite.LiteRunMoney.of(
        answer.countedSec, answer.uncountedSec, answer.canRecover, answer.canDouble, answer.doubleBonus, economy, nowMs,
    )
}

/** 더 받기 묶음의 대략 높이 — 광고 자리를 그만큼 줄인다 */
internal fun liteMoneyHeight(m: com.stepup.android.ui.lite.LiteRunMoney): androidx.compose.ui.unit.Dp =
    (if (m.uncountedSec > 0) 40.dp else 0.dp) + (if (m.canRecover) 62.dp else 0.dp) + (if (m.canDouble) 58.dp else 0.dp)
