package com.stepup.android.ui.screens.walk

import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.formatPattern
import com.stepup.android.core.AppServices
import com.stepup.android.ui.theme.StepUpFonts
import kotlinx.coroutines.flow.first
import com.stepup.android.domain.wornPercent
import com.stepup.android.domain.DietRoutine
import com.stepup.android.domain.DietSegment
import com.stepup.android.domain.DietSegmentKind
import com.stepup.android.domain.GoalAttempt
import com.stepup.android.domain.RunPlan
import com.stepup.android.domain.RunPlans
import com.stepup.android.domain.RunPermissionRules
import com.stepup.android.domain.RunPermissionStep
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import com.stepup.android.ui.components.AdaptiveNumber
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.GpsFixed
import androidx.compose.material.icons.filled.Route
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.LaunchedEffect
import com.stepup.android.ui.screens.items.withPendingWear
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.ui.components.showToast
import com.stepup.android.service.WalkSessionState
import com.stepup.android.service.RunSaveStatus
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.layout.layout
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Pause
import com.stepup.android.data.local.UploadState
import com.stepup.android.ui.components.RunShareCard
import androidx.compose.ui.platform.testTag
import com.stepup.android.ui.components.PrimaryCta
import com.stepup.android.domain.CourseRewards
import com.stepup.android.domain.GeoPoint
import com.stepup.android.domain.RunVerdict
import com.stepup.android.core.ExternalIntents
import com.stepup.android.domain.RewardEconomy
import com.stepup.android.domain.energyMultOf
import com.stepup.android.domain.RunCourse
import com.stepup.android.service.RunLap
import com.stepup.android.domain.trackDistanceKm
import com.stepup.android.ui.StepPermissions
import com.stepup.android.ui.components.BarMeter
import com.stepup.android.ui.components.LiveRouteMap
import com.stepup.android.ui.components.rememberCurrentLocation
import com.stepup.android.ui.components.GhostButton
import com.stepup.android.ui.components.GlowCard
import com.stepup.android.ui.components.NeonRing
import com.stepup.android.ui.components.VoltButton
import com.stepup.android.ui.components.breathing
import com.stepup.android.ui.components.quietClickable
import com.stepup.android.ui.theme.CarbonHigh
import com.stepup.android.ui.theme.Edge
import com.stepup.android.ui.theme.Silver
import com.stepup.android.ui.theme.Slate
import com.stepup.android.ui.theme.Snow
import com.stepup.android.ui.theme.Volt

import com.stepup.android.ui.components.reveal
import com.stepup.android.ui.components.celebrate
import kotlin.math.max
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.RunStat
import com.stepup.android.ui.components.runTone
import androidx.compose.material.icons.filled.Groups
import com.stepup.android.ui.components.StopBrush
import com.stepup.android.ui.components.joinShown

/** 랩 스냅샷(누적)을 구간값으로 변환한 것 */
private data class LapSegment(
    val index: Int,
    val km: Double,
    val sec: Long,
    val paceSec: Long,
)

@Composable
@OptIn(ExperimentalLayoutApi::class, androidx.compose.material3.ExperimentalMaterial3Api::class)
fun RunScreen(
    onBack: () -> Unit = {},
    onOpenCourses: () -> Unit = {},
    /** 결과의 "처음 화면으로" — 러닝 탭 첫 화면(홈) */
    onHome: () -> Unit = onBack,
    /** 챌린지 결과의 "챌린지로 돌아가기" — 러닝 챌린지 목록 */
    onGoals: () -> Unit = onBack,
    /** 다이어트 결과의 "같은 방법 다시 하기" */
    onRepeat: (RunPlan) -> Unit = {},
    /** 러닝 홈의 "러닝 시작"에서 왔으면 곧바로 달리기를 시작한다 */
    autoStart: Boolean = false,
    /** 권한 안내의 "홈으로 돌아가기"(시작·로그인·첫 사용 v1 시안 14 · 15) — 러닝 탭 첫 화면 */
    onLeaveToHome: () -> Unit = onHome,
    /** 결과의 "내 러닝 기록 보기" · 기록 삭제 뒤 — 러닝 기록 */
    onOpenRecords: () -> Unit = {},
    /** 결과 보상 칸의 "내역 보기"(미지급 E09) — 지갑 */
    onOpenWallet: () -> Unit = {},
    /** 크루에 기록 공유를 보낸 뒤 "크루 채팅 보기"(CR21) — 그 러닝의 크루 채팅방 */
    onOpenCrewChat: (String) -> Unit = {},
    viewModel: WalkViewModel = viewModel(factory = WalkViewModel.Factory),
) {
    // 러닝 서비스는 끝난 러닝을 백그라운드 스레드에서 내놓는다. 화면은 그 값을 메인 스레드에서 받는다 — 기기 테스트의
    // 즉시 실행 환경에서 결과 목록(LazyColumn)을 백그라운드 스레드에서 처음 그리다 멈췄다(Looper 없음, QA 147)
    val liveSession = viewModel.session.collectAsStateWithLifecycle(context = Dispatchers.Main.immediate)
    // 라이트 러닝(달리는 중 · 방금 끝난 결과)은 프로 러닝 화면이 그리지 않는다 — 이어 달리기 · 프로 결과로 넘어가지 않게(2026-12-01 라이트 점검).
    // 상태로 둔다 — 버튼 · 효과가 누른 때의 값을 읽는다(예전 `by` 와 같다)
    val session by remember(liveSession) { androidx.compose.runtime.derivedStateOf { liveSession.value.proView() } }
    // 경로 좌표는 읽을 때마다 새 목록을 만든다(track.toGeoPoints) — 갱신(1초에 여러 번)마다 여러 번 만들지 않게 경로가 바뀔 때만
    val geoTrack = remember(session.track) { session.geoTrack }
    val energy by viewModel.energy.collectAsStateWithLifecycle()
    val sneakerLevel by viewModel.sneakerLevel.collectAsStateWithLifecycle()
    val equipped by viewModel.equipped.collectAsStateWithLifecycle()
    val xpBoosted by viewModel.xpBoosted.collectAsStateWithLifecycle()
    val balance by viewModel.balance.collectAsStateWithLifecycle()
    val laps by viewModel.laps.collectAsStateWithLifecycle()
    // 값으로 받는다 — 아래에서 고른 코스가 있는지 본 뒤 그 코스의 거리 · 이름을 그대로 쓴다
    val course = viewModel.selectedCourse.collectAsStateWithLifecycle().value
    val lastUpload by viewModel.lastUpload.collectAsStateWithLifecycle()
    val lastServerPoints by viewModel.lastServerPoints.collectAsStateWithLifecycle()
    // 서버가 적은 이번 러닝의 판정 까닭 — 무효 러닝의 "보상이 없는 이유"(카드 · 시트가 같은 글)와 크루 체력 줄
    val lastServerReason by viewModel.lastServerReason.collectAsStateWithLifecycle()
    val voidText = voidReasonText(lastServerReason, session.lastSimulated)
    // 서버가 적립을 확인한 순간에만 sfx_sup_receive(배치표 2026-11-26 — 예상값일 때는 내지 않는다).
    // 이 화면에서 "확인 전"을 본 뒤 확인됐을 때만 — 지난 러닝 결과를 다시 열 때는 울리지 않는다
    val supFeedback = com.stepup.android.ui.experience.LocalFeedback.current
    var supPending by remember { mutableStateOf(false) }
    LaunchedEffect(lastServerPoints) {
        val points = lastServerPoints
        if (points == null) supPending = true
        else if (supPending) {
            supPending = false
            if (points > 0.0) supFeedback?.play(com.stepup.android.ui.experience.FeedbackCue.SupReceive)
        }
    }
    val lastShoeSettled by viewModel.lastShoeSettled.collectAsStateWithLifecycle()
    val todaySteps by viewModel.todaySteps.collectAsStateWithLifecycle()
    val dailyGoal by viewModel.dailyGoal.collectAsStateWithLifecycle()
    val activityRationale = com.stepup.android.ui.components.rememberActivityRationale()
    // 잠금 화면(홀드 화면)의 러닝 현황은 앱 맨 위 겹(LockRunHost)이 그린다 — 러닝 중이면 어느 화면에서 잠가도 가운데에 지금 기록
    // 종료는 한 번 더 묻는다 — 뛰다가 손이 스쳐 러닝이 끝나면 되돌릴 수 없다
    var confirmStop by rememberSaveable { mutableStateOf(false) }
    val largeText = androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.15f

    // 목표 거리(km) — 프로세스에 살아서 화면을 나갔다 와도, 회전해도 유지된다
    val goalKm by viewModel.goalKm.collectAsStateWithLifecycle()

    // 코스 녹화 — "코스 만들기"에서 넘어온 러닝인지, 그리고 방금 끝난 트랙.
    // 러닝이 끝나고(isActive=false) 트랙이 남아 있으면 저장 창을 띄운다.
    val recordingCourse by viewModel.courseRecording.collectAsStateWithLifecycle()
    val recordedTrack by viewModel.lastTrack.collectAsStateWithLifecycle()
    val readyToSaveCourse = recordingCourse && !session.isActive && recordedTrack.size >= 2

    var countingDown by rememberSaveable { mutableStateOf(false) }
    // 한 번 고른 러닝 — 권한 안내(시작·로그인·첫 사용 v1 시안 13~19)를 활동 → 위치 → 알림 차례로 지나 3-2-1(R01)로 간다.
    // 안내를 닫으면 아무것도 시작하지 않는다. 필요한 권한이 이미 있으면 안내 없이 바로 3-2-1 이다.
    var startPending by rememberSaveable { mutableStateOf(false) }
    // E07 — 위치 권한은 있는데 휴대폰 위치 기능이 꺼져 있어 시작 전에 묻는 중
    var locationOffGate by rememberSaveable { mutableStateOf(false) }
    // 자유러닝 — 시작 전에 신고 있는 신발을 확인하는 중(2026-10-17 전달본 SHOE_CHECK). 닫으면 아무것도 시작하지 않는다
    var shoeCheck by rememberSaveable { mutableStateOf(false) }
    var batteryOnce by rememberSaveable { mutableStateOf(false) }
    // 수리 시트를 연 신발(신고 있는 신발) — 출발 전 점검 · 러닝 완료의 "수리"에서 연다. 열려 있는 동안 점검창은 잠깐 숨긴다
    var repairShoeId by rememberSaveable { mutableStateOf<Long?>(null) }
    val startScope = androidx.compose.runtime.rememberCoroutineScope()
    var locationAllowed by remember { mutableStateOf(com.stepup.android.ui.StepPermissions.hasLocation()) }
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        locationAllowed = com.stepup.android.ui.StepPermissions.hasLocation()
        onPauseOrDispose { }
    }

    // 착용 스니커즈 · 파티 인원 · XP 부스터를 모두 반영한 예상 적립
    val earningMultiplier = equipped?.earningMultiplier
        ?: RewardEconomy.sneakerMultiplier(sneakerLevel)
    val energyEfficiency = equipped?.energyEfficiency ?: 1.0
    // 크루 러닝(크루 방에서 2명 이상 출발) — 오늘 크루 공용 체력(서버 0071). 5초마다 서버에 내 상태를 알리고 받은 값(남은 체력 ·
    // 인원 판정 · 레벨)으로 보인다. 예상 보상 = 고른 신발 기준 × (1 + 확정된 인원 보너스 + 레벨 보너스) — 확정은 서버가 정산한 뒤다
    val crewRunGroup = session.isActive && session.group == com.stepup.android.service.RunGroup.CREW &&
        session.partySize > 1 && session.groupCrewId.isNotBlank()
    val crewPartyNow by AppServices.crewRepository.party.collectAsStateWithLifecycle()
    val crewRoomId = crewPartyNow.partyId.takeIf { crewRunGroup && crewPartyNow.crewId == session.groupCrewId }
    val crewRoomFlow = remember(crewRoomId) {
        crewRoomId?.let { AppServices.crewRun.room(it) } ?: kotlinx.coroutines.flow.flowOf(null)
    }
    val crewRunRoomNow by crewRoomFlow.collectAsStateWithLifecycle(
        initialValue = crewRoomId?.let { AppServices.crewRun.roomNow(it) },
    )
    LaunchedEffect(crewRoomId) { crewRoomId?.let { AppServices.crewRun.loadRoom(it) } }
    val crewLiveAll by AppServices.crewRun.live.collectAsStateWithLifecycle()
    // 이 러닝의 서버 상태만 — 같은 크루 · 출발 시각이 이 러닝 무렵(앞 러닝의 값을 이어 보이지 않게)
    val crewNow = crewLiveAll?.takeIf { live ->
        crewRunGroup && live.crewId == session.groupCrewId &&
            (live.startedAtMs == null || kotlin.math.abs(live.startedAtMs!! - session.startedAt) < CREW_LIVE_MATCH_MS)
    }
    // 대기실에서 크루 모임으로 출발한 러닝은 크루 러닝이다 — 서버 상태를 아직 못 받았어도(첫 5초 · 끊김 · 앱이 죽었다 되살린 러닝).
    // 서버가 "이 방에 내 참여가 없다"고 답한 러닝만 아니다. 예전엔 방 · 서버 상태를 둘 다 모르면(되살린 러닝이 끊겨 있을 때)
    // "오늘 크루 러닝을 이미 했어요"와 혼자 러닝 예상을 보였다(2026-11-18)
    val crewNotCrewRun by AppServices.crewRun.notCrewRun.collectAsStateWithLifecycle()
    val crewPoolRun = crewRunGroup && crewNotCrewRun != session.startedAt
    val myShoes by AppServices.sneakerRepository.inventory.collectAsStateWithLifecycle(initialValue = emptyList())
    // 크루 러닝은 고른 신발의 효율 그대로(내구도와 상관없다 — 크루 러닝은 신발이 닳지 않는다)
    val crewShoeMultiplier = crewRunRoomNow?.me?.sneakerId?.let { id -> myShoes.firstOrNull { it.id == id } }?.server
        ?.let { 1.0 + it.efficiencyBps / 10_000.0 }
        ?: equipped?.server?.let { 1.0 + it.efficiencyBps / 10_000.0 } ?: earningMultiplier
    val crewBonusPct = crewNow?.bonus?.takeIf { it.status == com.stepup.android.domain.CrewBonusStatus.CONFIRMED && it.count >= 2 }?.pct ?: 0.0
    val crewLevelPct = crewNow?.levelPct ?: crewRunRoomNow?.rewardBonus ?: 0.0
    // 공용 체력이 0 이던 동안의 걸음은 예상에서 뺀다(다시 채워지면 그 뒤는 센다 — 서버도 빈 구간만 뺀다). 크루 러닝 상태 알림
    // (CrewRunRepository)이 1초마다 센다 — 예전엔 이 화면이 세어, 화면이 꺼져 있거나 다른 화면에 가 있는 동안 0 이 되면 그 걸음을
    // 예상에 넣었다(2026-11-18). 총량이 0 이거나 받은 뒤 흘려 본 남은 양이 0 이하여도 비었다고 본다(CrewRunLive.poolEmptyAfter)
    val crewEmptyAll by AppServices.crewRun.emptySteps.collectAsStateWithLifecycle()
    val crewEmptySteps = crewEmptyAll?.takeIf { crewRunGroup && it.startedAt == session.startedAt }
    val crewEmpty = crewEmptySteps?.emptyNow == true
    // 걸음당 SUP 는 서버 규칙(경제 4판 0116 — 운영자가 바꿀 수 있다). 신발의 효율 지수 ÷ 100 이 배율이다
    val shoeRules = com.stepup.android.ui.screens.items.rememberShoeRules()
    val estimate = if (crewPoolRun) {
        RewardEconomy.sessionReward(
            walkedSteps = crewEmptySteps?.earningSteps(session.steps) ?: session.steps,
            // 크루 러닝은 개인 에너지 · 개인 상한을 쓰지 않는다 — 공용 체력만 막는다
            energyRemaining = CREW_RUN_NO_ENERGY_LIMIT,
            earningMultiplier = crewShoeMultiplier,
            partyMultiplier = 1.0 + crewBonusPct + crewLevelPct,
            boostMultiplier = if (xpBoosted) RewardEconomy.XP_BOOST_MULTIPLIER else 1.0,
            pointsPerStep = shoeRules.pointsPerStep,
        )
    } else {
        // 혼자 러닝 — 신발 수명(남은 내구도 × 12초 ÷ 효율 포인트 배수)까지의 걸음은 다, 그 뒤의 걸음은 서버 규칙의 비율만큼
        // (0119 — 30%, 걸음은 그대로 센다. 그 전 규칙이면 적립하지 않는다 0066). 러닝을 마칠 때의 예상(RewardRepository)과 같은 셈이다
        RewardEconomy.shoeSessionReward(
            steps = session.steps,
            activeSec = session.elapsedSec,
            energyRemaining = energy,
            shoe = equipped,
            rules = shoeRules,
            fallbackMultiplier = RewardEconomy.sneakerMultiplier(sneakerLevel),
            // 크루 방에서 크루 러닝이 아니면(오늘 이미 했다) 인원 보너스도 없다. 번개 · 옛 방은 함께 달린 사람만 세는 규칙(0120 ACTIVE)이면
            // 올릴 때 인원 배수가 없다(× 1 — 함께 달린 사람이 올릴 때마다 서버가 더한다). 예전 규칙이면 함께 출발한 인원으로
            partyMultiplier = if (crewRunGroup) 1.0 else shoeRules.together.forFlash().uploadPartyMultiplier(session.partySize),
            boostMultiplier = if (xpBoosted) RewardEconomy.XP_BOOST_MULTIPLIER else 1.0,
        )
    }
    val earnableSteps = if (crewPoolRun) {
        if (crewEmpty) 0 else Int.MAX_VALUE
    } else {
        // 효율 포인트를 넣은 신발은 그 배수만큼 에너지를 더 쓴다(0119)
        RewardEconomy.earnableSteps(energy, energyEfficiency, equipped?.let { shoeRules.energyMultOf(it) } ?: 1.0)
    }
    val maxEnergy = RewardEconomy.maxEnergy(equipped?.level ?: sneakerLevel, shoeRules.stats)
    // 크루 효율 8 : 2(0120 · 0122) — 서버는 올릴 때 내 신발과 "내 신발 80% + 함께 달린 크루원 평균 20%" 가운데 낮은 쪽으로 주고,
    // 함께 달린 사람이 정해질 때마다 차이를 더한다. 이 폰은 방 사람들의 신발 효율을 모르니 금액을 보이지 않는다(서버가 치르지 않을 수 있는
    // 숫자를 보이지 않는다) — 규칙만 한 줄로. 규칙을 아직 못 받았으면(기본값) 섞는 쪽으로 본다
    val crewBlendRun = crewPoolRun && shoeRules.together.mayBlend
    // 이 러닝의 거리 — 화면 · 결과 · 기록 · 서버와 같은 기준(RunDistance: 경로 100m 부터 GPS, 그 전엔 걸음). 나이트 러너 도전 띠의 이번
    // 러닝 몫도 이것이다(서버가 친 거리로 센다) — 예전엔 걸음 거리라 바깥에서 띠와 서버 진행이 달랐다(2026-10-19 점검)
    val distanceKm = com.stepup.android.domain.RunDistance.liveKm(session.gpsKm, session.steps)
    val calories = RewardEconomy.calories(session.steps)
    val running = session.isActive && !session.isPaused


    val avgPaceSec: Long? = if (distanceKm >= 0.01 && session.elapsedSec > 0) {
        (session.elapsedSec / distanceKm).toLong()
    } else {
        null
    }
    // 현재 구간(마지막 랩 이후) 페이스 — 구간 데이터가 모자라면 평균으로 대체
    val lastLap = laps.lastOrNull()
    val segKm = distanceKm - (lastLap?.km ?: 0.0)
    val segSec = session.elapsedSec - (lastLap?.splitSec ?: 0L)
    val segPaceSec: Long = if (segKm >= 0.01 && segSec > 0) (segSec / segKm).toLong() else 0L
    val curPaceSec: Long? = if (segPaceSec > 0) segPaceSec else avgPaceSec

    val cadenceVal = if (session.elapsedSec > 0) (session.steps * 60L / session.elapsedSec).toInt() else 0
    val speedVal = if (session.elapsedSec > 0) distanceKm / (session.elapsedSec / 3600.0) else 0.0
    // No heart-rate source is connected; never infer a health reading from steps.
    val hr: Int? = null

    val segments = lapSegments(laps)


    val finishing = !session.isActive && session.lastRewardPoints != null

    // 시작 메뉴 · 러닝 챌린지에서 고른 계획(시안 U01 · U02) — 처음 만난 러닝 하나에 묶는다
    val planNow by RunPlans.current.collectAsStateWithLifecycle()
    LaunchedEffect(session.isActive, session.startedAt) {
        if (session.isActive) RunPlans.bind(session.startedAt)
    }
    val plan: RunPlan = when {
        session.isActive -> remember(session.startedAt, planNow) { RunPlans.planFor(session.startedAt) }
        finishing -> remember(session.lastStartedAt, planNow) { RunPlans.planFor(session.lastStartedAt) }
        else -> planNow
    }
    val goal = (plan as? RunPlan.Goal)?.goal
    // 목표 거리는 결과(finishKm) · 기록과 같은 기준 — 경로가 100m 넘으면 GPS 거리, 그 전엔 걸음 거리(RunDistance). 예전엔 GPS 가
    // 조금이라도 잡히면 바로 GPS 거리로 바뀌어, 러닝머신에서 걸음 2.50km 가 와이파이 떨림 0.04km 로 거꾸로 갔다(2026-10-17 점검)
    val goalKmNow = com.stepup.android.domain.RunDistance.liveKm(session.gpsKm, session.steps)
    val goalReached = goal != null && goal.reached(session.elapsedSec, goalKmNow)
    // 다이어트 모드(시안 D07~D13) — 구간은 운동 시간에서 계산한다
    val diet = (plan as? RunPlan.Diet)?.let { DietRoutine.forExperience(it.experience) }
    val dietPos = diet?.at(session.elapsedSec)
    val dietDone = diet != null && session.isActive && diet.finished(session.elapsedSec)
    val cues = com.stepup.android.ui.experience.LocalFeedback.current
    LaunchedEffect(dietPos?.index) {
        // 구간이 바뀌면 소리로도 알린다 — 화면을 보지 않고 달려도 알 수 있게
        if (dietPos != null && dietPos.index > 0 && running) cues?.play(com.stepup.android.ui.experience.FeedbackCue.Lap)
    }
    // 오래 멈춤(RunStill) · 신발 다 씀 · 과속(RunOverspeed) 경고 소리는 러닝 서비스가 낸다(RunSounds — 화면이 꺼져 있어도, 2026-11-26 배치표).
    // 신발을 다 썼을 때 알림을 띄울 수 있으면 소리는 신발 알림(ShoeDurabilityAlerts)이 낸다 — 두 번 울리지 않게
    var dietDoneFor by rememberSaveable { mutableLongStateOf(0L) }
    LaunchedEffect(dietDone, session.startedAt) {
        // 루틴을 다 마치면 한 번 멈추고 완료 화면(D10)을 보인다 — 저장은 사용자가 누른다
        if (dietDone && dietDoneFor != session.startedAt) {
            dietDoneFor = session.startedAt
            if (!session.isPaused) com.stepup.android.core.AppServices.run.pause()
            cues?.play(com.stepup.android.ui.experience.FeedbackCue.Finish)
        }
    }

    // 확인 창들 — 종료(R04) · 저장 없이 끝내기(R07) · 목표 달성(C01). 일시정지(R03)는 창 없이 화면이 바뀐다
    var discardDialog by rememberSaveable { mutableStateOf(false) }
    // 저장 없이 끝내기를 서비스가 마칠 때까지 기다린다 — 못 지웠으면 러닝이 그대로 이어진다
    var discarding by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(discarding, session.isActive) {
        if (discarding && !session.isActive) {
            discarding = false
            RunPlans.clear()
            onBack()
        }
    }
    val discardFailures by com.stepup.android.core.AppServices.run.discardFailures.collectAsStateWithLifecycle()
    val discardFailedText = stringResource(Res.string.runflow_discard_failed)
    // 자유 러닝은 못 지웠다는 것을 토스트 대신 지도 위 띠와 다시 시도 · 돌아가기로 남긴다(전달본 14 오른쪽)
    var discardFailedBand by rememberSaveable { mutableStateOf(false) }
    // 알림 등에서 다시 달리면 실패 안내를 접는다 — 달리는 화면에 "삭제하지 못했어요"가 남지 않게
    LaunchedEffect(session.isPaused) { if (!session.isPaused) discardFailedBand = false }
    var goalSheetFor by rememberSaveable { mutableLongStateOf(0L) }
    var showGoalReached by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(goalReached, session.startedAt, session.isPaused) {
        if (goalReached && running && goalSheetFor != session.startedAt) {
            goalSheetFor = session.startedAt
            showGoalReached = true
        }
    }
    val canAskEnd = session.isActive && session.saveStatus == RunSaveStatus.IDLE
    // 종료를 누르면 먼저 멈추고 묻는다 — "계속 달리기"를 눌렀을 때만 다시 달린다
    val askEnd = {
        if (canAskEnd) {
            if (!session.isPaused) com.stepup.android.core.AppServices.run.pause()
            showGoalReached = false
            confirmStop = true
        }
    }
    // 러닝이 끝나면(알림에서 마쳤거나 다른 화면에서 저장) 묻던 창을 접는다 — 다음 러닝에 남지 않게
    LaunchedEffect(session.isActive) {
        if (!session.isActive) {
            confirmStop = false
            discardDialog = false
            showGoalReached = false
            discardFailedBand = false
        }
    }

    // 저장한 챌린지 러닝은 지난 도전에 남긴다(시안 C03) — 같은 러닝은 한 줄
    LaunchedEffect(finishing, session.lastStartedAt, goal) {
        if (finishing && goal != null && session.lastStartedAt > 0) {
            val km = finishKm(session)
            AppServices.userPrefs.addGoalAttempt(
                GoalAttempt(session.lastStartedAt, goal, goal.reached(session.lastElapsedSec, km), session.lastElapsedSec, km),
            )
        }
    }

    var showDetails by rememberSaveable { mutableStateOf(false) }
    // 러닝 전체 리메이크(2026-10-02) — 전체 지도(K07) · 목표 수정(E02) · 위치 신호(L04) · 코스 이탈(K05) · 자유 러닝 전환(K08)
    var showFullMap by rememberSaveable { mutableStateOf(false) }
    var goalEdit by rememberSaveable { mutableStateOf<Double?>(null) }
    // 러닝이 끝나면 러닝 자세히 · 목표 바꾸기 창도 접는다 — 결과 위에 0으로 돌아간 값으로 남지 않게(달리던 → 끝남일 때만)
    var wasActive by remember { mutableStateOf(session.isActive) }
    LaunchedEffect(session.isActive) {
        if (wasActive && !session.isActive) {
            showDetails = false
            goalEdit = null
        }
        wasActive = session.isActive
    }
    var gpsLostSheet by rememberSaveable { mutableStateOf(false) }
    var gpsLostSeen by rememberSaveable { mutableStateOf(false) }
    var courseOffSheet by rememberSaveable { mutableStateOf(false) }
    var courseFreeSheet by rememberSaveable { mutableStateOf(false) }
    var togetherSheet by rememberSaveable { mutableStateOf(false) }
    // 결과 — 공유 미리보기(E05) · 삭제 확인(R06) · 삭제 실패(H16) · 무효 까닭
    var showShare by rememberSaveable { mutableStateOf(false) }
    // 크루에 기록 공유(CR21) — 크루 러닝 결과의 공유
    var crewShare by rememberSaveable { mutableStateOf(false) }
    var deleteSheet by rememberSaveable { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var deleteFailed by rememberSaveable { mutableStateOf<String?>(null) }
    var voidReason by rememberSaveable { mutableStateOf(false) }
    // 전체 지도 · 공유 미리보기는 뒤로 가기로 닫는다(러닝 · 결과로 돌아간다). 러닝이 끝나거나 결과를 떠나면 접는다
    com.stepup.android.ui.components.SystemBackHandler(enabled = showFullMap && session.isActive) { showFullMap = false }
    com.stepup.android.ui.components.SystemBackHandler(enabled = showShare && finishing) { showShare = false }
    com.stepup.android.ui.components.SystemBackHandler(enabled = crewShare && finishing) { crewShare = false }
    LaunchedEffect(session.isActive) { if (!session.isActive) showFullMap = false }
    LaunchedEffect(finishing) {
        if (!finishing) {
            showShare = false
            crewShare = false
            deleteFailed = null
        }
    }
    val tone = runTone()
    val party by AppServices.crewRepository.party.collectAsStateWithLifecycle()
    // 이 러닝을 연 모임(크루 달리기 v2, 2026-10-16) — 대기실에서 출발할 때 적은 값이다. 혼자 출발 · 혼자 남음 · 되살린 러닝 · 결과도
    // 같은 모임이고, 지금 방 상태(party.isActive)만으로 번개 러닝을 크루 달리기로 보지 않는다. 달리기 전(결과도 아님)에는 모임이 없다
    val group = when {
        session.isActive -> session.group
        finishing -> session.lastGroup
        else -> com.stepup.android.service.RunGroup.NONE
    }
    val crewRun = group == com.stepup.android.service.RunGroup.CREW
    val flashRun = group == com.stepup.android.service.RunGroup.FLASH
    val runCrewId = if (session.isActive) session.groupCrewId else session.lastGroupCrewId
    val runGroupName = if (session.isActive) session.groupName else session.lastGroupName
    // 크루 이름 — 출발할 때 적은 이름, 비었으면 같은 크루의 지금 방 · 크루 목록, 그래도 없으면 일반 이름(다른 크루 이름을 쓰지 않는다)
    val crewTitle = runGroupName
        .ifBlank { party.crewName.takeIf { runCrewId.isNotBlank() && party.crewId == runCrewId }.orEmpty() }
        .ifBlank { runCrewId.takeIf { it.isNotBlank() }?.let { AppServices.crewRepository.crewOf(it)?.name }.orEmpty() }
        .ifBlank { stringResource(Res.string.run_crew_title) }
    // 번개러닝 이름 — 글 제목(없으면 "번개러닝"). 번개는 크루가 아니다 — "크루 달리기"라고 적지 않는다
    val flashTitle = runGroupName.ifBlank { stringResource(Res.string.post_cat_flash) }
    // 끝난 크루 러닝의 크루 — 결과에서 그 크루에 기록 공유(CR21). 번개러닝은 크루가 없다. 다른 계정의 러닝이면 비어 있다
    val crewShareId = runCrewId.takeIf { crewRun && finishing && it.isNotBlank() }
    // 크루 달리기 중 방과의 연결 — 명단 · 다른 사람 위치를 보일지(CR09 · CR18 · 방 닫힘 · 끊김)
    val crewLinkNow = crewLink(party, runCrewId)
    val coursePoints = course?.takeIf { it.hasTrack && plan is RunPlan.Free && !recordingCourse }?.points.orEmpty()
    val courseRun = coursePoints.isNotEmpty() && !crewRun && !flashRun

    // 자유 러닝(2026-10-14 v2) — 보상 UI 없는 지도 중심 화면. 시작 메뉴 · 러닝 홈에서 고른 자유 러닝만 그린다.
    // 코스 · 코스 만들기 · 크루 · 이벤트 챌린지 러닝도 계획은 자유(RunPlan.Free)지만 예전 화면 그대로다.
    // 챌린지 화면에서 시작한 러닝 — 진행값을 못 읽었어도(막대 없음) 챌린지 러닝이다
    val challengeLaunched by com.stepup.android.ui.screens.events.ChallengeRunFocus.launched.collectAsStateWithLifecycle()
    LaunchedEffect(session.isActive, session.startedAt) {
        if (session.isActive) com.stepup.android.ui.screens.events.ChallengeRunFocus.bind(session.startedAt)
    }
    val focusRun = challengeLaunched &&
        com.stepup.android.ui.screens.events.ChallengeRunFocus.isChallengeRun(if (session.isActive) session.startedAt else session.lastStartedAt)
    // 모임 러닝은 출발할 때 적은 모임으로 가른다 — 대기실을 떠나 따로 켠 러닝은 뒤에서 방이 출발했어도(party.isActive) 자유 러닝이다
    val freeRunNow = plan is RunPlan.Free && coursePoints.isEmpty() && !crewRun && !flashRun && !recordingCourse && !focusRun
    // 잠금 화면 · 러닝 알림이 이 화면과 같은 거리를 보이게 적어 둔다(자유 러닝은 GPS 거리, 다른 러닝은 RunDistance.liveKm)
    LaunchedEffect(session.isActive, session.startedAt, freeRunNow) {
        if (session.isActive) com.stepup.android.domain.RunNotificationText.markShown(session.startedAt, freeRunNow)
    }
    // 달리는 중 뒤로 가기는 화면을 닫지 않는다 — 달리고 있으면 일시정지(R03), 멈춰 있으면 마칠지 묻는다(R04)
    // 자유 러닝(UI 최종 통합안)은 마칠지 묻지 않는다 — 멈춘 뒤 뒤로 가기는 화면만 닫는다(러닝은 멈춘 채 남고 홈의 "러닝 이어가기"로 돌아온다).
    // 마치기는 멈춘 화면의 "길게 눌러 종료"(1초)
    com.stepup.android.ui.components.SystemBackHandler(enabled = canAskEnd && !confirmStop && !discardDialog) {
        when {
            !session.isPaused -> com.stepup.android.core.AppServices.run.pause()
            freeRunNow -> onBack()
            else -> askEnd()
        }
    }
    // 시작 — 자유러닝은 신발 점검부터(출발을 확인해야 3-2-1), 다른 러닝은 권한 안내부터
    // 과속으로 멈춘 뒤 10분은 러닝 금지(2026-10-17 사용자 결정) — 점검창 · 3-2-1 을 열기 전에 알린다. 서비스도 시작을 거절한다
    val runBanUntil by AppServices.userPrefs.runBanUntil.collectAsStateWithLifecycle(0L)
    val requestStart = {
        val banLeft = com.stepup.android.domain.RunOverspeed.banLeftMinutes(runBanUntil, com.stepup.android.domain.epochMillis())
        if (banLeft > 0) {
            showToast(com.stepup.android.ui.components.pluralNow(Res.plurals.run_overspeed_ban, banLeft, banLeft), long = true)
        } else if (!startPending && !countingDown && !locationOffGate && !shoeCheck) {
            if (freeRunNow) {
                // 13차 — 배터리 안내는 처음 한 번만(절전 대상일 때), 그 뒤 출발 전 신발 확인
                startScope.launch {
                    val prefs = AppServices.userPrefs
                    if (batteryRestricted() && !prefs.batteryHintSeen()) batteryOnce = true else shoeCheck = true
                }
            } else {
                // 점검(아이템 고르기)이 없는 러닝 — 앞서 고르다 만 아이템이 이 러닝에 쓰이지 않게 비운다
                AppServices.itemsRepository.clearPicks()
                startPending = true
            }
        }
    }
    // 달리기 시작했으면(알림 · 다른 화면) 점검창을 거둔다 — 그 러닝이 끝난 뒤에 저절로 다시 뜨지 않게
    LaunchedEffect(session.isActive) { if (session.isActive) shoeCheck = false }

    // 러닝 홈에서 "러닝 시작"을 눌렀으면 이 화면에서 한 번 더 누르게 하지 않는다.
    // 한 번만 — 화면을 돌리거나 돌아와도 다시 시작하지 않는다.
    var autoStartDone by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(autoStart) {
        if (autoStart && !autoStartDone) {
            autoStartDone = true
            if (!com.stepup.android.core.AppServices.runActive().value) {
                viewModel.clearReward()
                requestStart()
            }
        }
    }
    // 달리는 동안의 판단을 러닝(시작 시각)마다 기억한다 — 끝난 뒤의 모임 상태(모임 종료 · 혼자 남아 인원 1)로 다시 셈하면
    // 크루 · 번개 러닝이 보상 없는 자유 러닝 결과로 바뀐다
    var freeLatchStart by rememberSaveable { mutableLongStateOf(0L) }
    var freeLatch by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(session.isActive, session.startedAt, freeRunNow) {
        if (session.isActive && session.startedAt > 0) {
            freeLatchStart = session.startedAt
            freeLatch = freeRunNow
        }
    }
    // 결과 · 공유는 저장된 순간의 판단을 지킨다 — 코스 저장 창을 닫거나 코스를 바꿔도 결과 모습이 바뀌지 않게(회전에도).
    // 달리는 모습을 보지 못한 러닝(되살린 러닝 등)만 지금 상태로 정한다
    val freeRunResult = rememberSaveable(session.lastStartedAt, finishing) {
        if (freeLatchStart > 0 && freeLatchStart == session.lastStartedAt) freeLatch else freeRunNow
    }
    LaunchedEffect(discardFailures) {
        if (discarding) {
            discarding = false
            // 띠는 멈춘 러닝에만 — 그사이 다시 달리고 있으면 띠를 남기지 않는다(다음 일시정지에 "다시 시도"가 확인 없이 지우지 않게)
            if (freeRunNow) { if (session.isPaused) discardFailedBand = true }
            else showToast(discardFailedText, long = true)
        }
    }

    // 위치 신호가 끊기면(L04) 한 번 알린다 — 다시 잡히면 다음 끊김에 또 알린다. 자유 러닝은 시트 대신 지도 위 띠로 알린다
    LaunchedEffect(session.gpsLost, running) {
        if (session.gpsLost && running && !gpsLostSeen && !freeRunNow && !crewRun) {
            gpsLostSeen = true
            gpsLostSheet = true
        }
        if (!session.gpsLost) {
            gpsLostSeen = false
            gpsLostSheet = false
        }
    }
    // 코스에서 벗어났는가(K05) — 지금 자리가 코스 선에서 60m 넘게 15초 넘게 떨어지면 한 번 알린다(기록은 그대로 이어진다)
    // 코스 선까지 거리는 자리가 바뀔 때만 잰다(갱신마다 코스 전체를 돌지 않게)
    // 흐린 위치(오차 50m 초과 — 터널 · 기지국)로는 코스 이탈을 보지 않는다 — 수백 m 틀린 자리로 "코스 이탈"이 떴다(2026-10-17 점검)
    val offCourseMeters = remember(session.here, session.hereAccurate, coursePoints) {
        session.here?.takeIf { session.hereAccurate }?.let { com.stepup.android.domain.distanceToPathMeters(it, coursePoints) }
    }
    val offCourse = courseRun && running && session.gpsFix && offCourseMeters != null && offCourseMeters > OFF_COURSE_METERS
    var offSince by remember { mutableLongStateOf(0L) }
    var offShown by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(offCourse) {
        if (offCourse) {
            if (offSince == 0L) offSince = com.stepup.android.domain.epochMillis()
            kotlinx.coroutines.delay(OFF_COURSE_MS)
            if (!offShown) {
                offShown = true
                courseOffSheet = true
            }
        } else {
            offSince = 0L
            offShown = false
        }
    }

    // 달리는 중 뒤로 가기(머리 · 시스템) — 달리고 있으면 일시정지(R03), 멈춰 있으면 마칠지 묻는다(R04)
    val pauseOrAsk = {
        if (canAskEnd) {
            if (!session.isPaused) com.stepup.android.core.AppServices.run.pause() else askEnd()
        }
    }
    val timeOnly = !locationAllowed || (!session.locationOn && !session.gpsFix && geoTrack.isEmpty())
    val liveKm = goalKmNow
    // 위치 없이 기록하는 동안(R02_TIME)은 거리 · 페이스를 재지 않은 것으로 둔다 — 걸음으로 셈한 값은 저장한 결과에만 그 근거와 함께 적는다
    val liveKmText = if (timeOnly) "—" else "${com.stepup.android.domain.formatFixed((liveKm).toDouble(), 2)}"
    val livePace = if (!timeOnly && liveKm >= 0.05 && session.elapsedSec > 0) formatPace((session.elapsedSec / liveKm).toLong()) else "—"
    val distanceCaption = if (timeOnly) stringResource(Res.string.run_needs_location) else null
    val gpsBadge = when {
        !locationAllowed -> GpsBadge.None
        // 위치 기능을 끄면 한 번 잡혔던 러닝이라도 "꺼짐" — 예전엔 "GPS 연결됨"이 그대로 남았다(2026-10-17 점검)
        !session.locationOn -> GpsBadge.Off
        session.gpsLost -> GpsBadge.Weak
        // 대략적인 위치만 허용했으면 흐린 위치만 와 "잡힌" 적이 없어도 알린다
        !session.precise -> GpsBadge.Approx
        session.gpsFix -> GpsBadge.Connected
        // 위치를 찾는 동안은 아무것도 적지 않는다 — 지도 앱처럼 잡히는 대로 내 점이 뜬다(2026-10-17 "그 글도 없애고")
        else -> GpsBadge.None
    }
    val distanceStat = RunStat(stringResource(Res.string.run_label_distance), liveKmText, "km", caption = distanceCaption, tag = "run-distance-value")
    val paceStat = RunStat(stringResource(Res.string.run_label_pace), livePace, "/km", caption = distanceCaption)

    // 자유 러닝 기록 판 — GPS 로 잰 값만(걸음으로 셈한 거리 · 평균을 쓰지 않는다). 믿을 수 없으면 "—"
    val freeNow = remember(session.elapsedSec, session.track.size, session.lastFlaggedAt) { com.stepup.android.domain.epochMillis() }
    val freeVoid = session.isActive && session.liveVerdict == RunVerdict.VOID
    val freeSpeed = freeSpeedKmh(
        paused = session.isPaused, locationAllowed = locationAllowed, locationOn = session.locationOn, gpsLost = session.gpsLost,
        void = freeVoid, track = session.track, now = freeNow, flaggedAt = session.lastFlaggedAt, movingAt = session.movingAt,
    )
    val freeDist = freeDistance(timeOnly, session.gpsKm)
    // GPS 줄 · 결과 한 줄의 장소 — 지금 자리(러닝 중) · 출발 자리(결과)가 들어 있는 장소(spots.json 반경 안). 없으면 쓰지 않는다
    val placeAt = session.here ?: session.track.firstOrNull()?.toGeoPoint()
    val freePlace by androidx.compose.runtime.produceState<String?>(null, placeAt?.let { (it.lat * 500).toInt() to (it.lng * 500).toInt() }) {
        value = placeAt?.let { com.stepup.android.ui.background.Spots.nearest(it.lat, it.lng)?.name }
    }
    // 신은 신발의 남은 비율(%) — 러닝 화면의 작은 칸 · 결과. 달리는 동안은 이번 러닝으로 닳을 만큼(달린 1분마다 5 — 움직였든 서 있었든,
    // 서버 0064 · 0068. 효율 포인트를 넣은 신발은 그 배수만큼 더, 0119)을 미리 뺀다. 끝난 뒤에도 서버가 이 러닝을 확인하고 그 뒤 동기화가
    // 신발 사본을 새로 받을 때까지는 미리 뺀 값을 보인다 — 예전엔 결과에서 러닝 전 값(100%)으로 되돌아가 "안 닳는다"로 보였다
    // (2026-10-17 점검), 확인된 순간 동기화 전에도 그랬다(2026-11-03 점검). 사본이 새로 온 뒤에는 서버가 정산하며 뺀 값을 그대로
    // 보인다(두 번 빼지 않게). 무효 러닝은 닳지 않는다
    val freeDurability = equipped?.let {
        when {
            session.isActive && !freeVoid ->
                com.stepup.android.ui.screens.items.durabilityPercentDuringRun(it, session.elapsedSec, shoeRules)
            !session.isActive && session.lastElapsedSec > 0 && session.lastVerdict != RunVerdict.VOID && !lastShoeSettled ->
                com.stepup.android.ui.screens.items.durabilityPercentDuringRun(it, session.lastElapsedSec, shoeRules)
            else -> com.stepup.android.ui.screens.items.durabilityPercent(it)
        }
    }
    val freeBandNow = freeBand(
        active = session.isActive, paused = session.isPaused, asking = confirmStop || discardDialog,
        locationAllowed = locationAllowed, locationOn = session.locationOn, gpsLost = session.gpsLost,
        precise = session.precise, void = freeVoid, still = session.still,
        // 방금 읽은 속도가 사람 속도를 넘어 버려졌다 — 사람 속도의 점이 다시 들어올 때까지(현재 속도와 같은 신호)
        speedFlagged = !session.isPaused && session.lastFlaggedAt > (session.track.lastOrNull()?.at ?: 0L),
        overspeed = session.overspeed != null,
        shoeWorn = session.shoeWornOut,
    )
    // 과속이 이어지면 러닝이 멈추기까지 남은 초(RunOverspeed) — 1초마다 다시 센다(freeNow 는 러닝 시간과 함께 바뀐다)
    val overspeedLeft = session.overspeed?.let { com.stepup.android.domain.RunOverspeed.secondsLeft(it, freeNow) } ?: 0
    val freeLiveNumbers = FreeRunNumbers(
        time = formatDuration(session.elapsedSec), paceSec = freePaceSec(freeSpeed), distance = freeDist,
        speedKmh = freeSpeed, durability = freeDurability,
    )
    // 멈춘 뒤(저장 중 · 저장 실패 · 지우기 실패) — 이번 러닝 전체 평균(GPS 거리)
    val freeGpsKm = session.gpsKm.takeIf { !timeOnly && it > 0.0 }
    val freeAverageNumbers = FreeRunNumbers(
        time = formatDuration(session.elapsedSec), paceSec = freeAveragePaceSec(freeGpsKm, session.elapsedSec),
        // 경로 없이 멈췄으면 평균 거리는 모른다("—") — 달리는 중의 0.00 과 다르다
        distance = if (!timeOnly && session.gpsKm <= 0.0 && geoTrack.isEmpty()) FreeDistance.Unknown else freeDist,
        speedKmh = freeGpsKm?.let { averageSpeedKmh(it, session.elapsedSec) }, durability = freeDurability, average = true,
    )

    // 지도 틀 안 — 실제 지도(달린 길 · 지금 자리 · 고른 코스 · 같이 뛰는 사람). 위치 없이 기록하면 안내만
    // 모임에서 출발한 러닝일 때만 — 혼자 러닝 지도에 지난 방의 크루원을 그리지 않게(2026-11-18)
    val together = session.isActive && session.group != com.stepup.android.service.RunGroup.NONE &&
        party.phase == com.stepup.android.data.repo.PartyPhase.RUNNING && party.members.size > 1
    // 같이 뛰는 사람 · 지금 자리 목록은 바뀔 때만 새로 만든다 — 갱신(1초에 여러 번)마다 새 목록을 넘기면 지도가 매번 타일부터 다시 그린다
    // 방과 끊겼으면(내보냄 · 로그인 필요 · 방 닫힘) 더 묻지 않아 남은 점이 굳는다 — 지금 위치처럼 그리지 않는다
    val showOthers = together && !party.networkProblem && !party.roomClosed &&
        party.problem != com.stepup.android.data.repo.PartyProblem.REMOVED &&
        party.problem != com.stepup.android.data.repo.PartyProblem.SIGN_IN
    val others = remember(party.members, showOthers, crewRun, crewLinkNow) {
        when {
            // 크루 달리기 — 이어져 있는 동안, 위치 공유를 켠 사람만(공유하지 않는 사람은 줄에만 있다)
            crewRun -> crewPins(party, crewLinkNow).mapNotNull { m -> m.point?.let { it to m.name } }
            showOthers -> party.members.filter { !it.isMe }.mapNotNull { m -> m.point?.let { it to m.name } }
            else -> emptyList()
        }
    }
    val hereOnly = remember(session.here) { listOfNotNull(session.here) }
    // 지도의 내 점 · 화살표 자리 — 경로 점(오차보다 크게 움직여야 생긴다)을 기다리지 않고 받은 위치마다 따라간다
    // (2026-10-16 "인식도 잘 안 되고 느려"). 경로 선은 거리로 센 점까지만 긋는다
    val liveHead = remember(session.track, session.here, session.hereAt, session.hereAccurate) {
        com.stepup.android.domain.liveHead(session.track, session.here, session.hereAt, session.hereAccurate)
    }
    val breaks = remember(session.track) { com.stepup.android.domain.segmentBreaks(session.track) }
    // 달리는 중 지도의 두 손가락 확대 · 축소(1 = 기본, 기본은 30% 가까이 — MapTiles.FOLLOW_MAGNIFY). 러닝마다 처음부터.
    // 화면이 들고 있어야 첫 경로 점이 생겨 지도가 "지금 자리"에서 "경로"로 바뀌어도 고른 배율이 남는다
    val liveMapZoom = rememberSaveable(session.startedAt) { androidx.compose.runtime.mutableFloatStateOf(1f) }
    val liveMap: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit = {
        val here = session.here
        when {
            timeOnly && geoTrack.isEmpty() -> NoLocationMap()
            geoTrack.isNotEmpty() -> LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize(), others = others, follow = true,
                breaks = breaks, course = coursePoints, routeColor = tone.cyan, live = true, pinchZoom = liveMapZoom, head = liveHead,
            )
            here != null -> LiveRouteMap(
                points = hereOnly, modifier = Modifier.fillMaxSize().testTag("run-rough-location"), others = others,
                follow = true, course = coursePoints, routeColor = tone.cyan, live = true, pinchZoom = liveMapZoom,
            )
            coursePoints.isNotEmpty() -> LiveRouteMap(points = emptyList(), course = coursePoints, modifier = Modifier.fillMaxSize())
            else -> MapWaiting(Modifier.fillMaxSize())
        }
    }
    // 자유 러닝 지도 — 형광 초록 경로 · 남색 테 · 고리 출발점 · 방향 화살표. 경로 전에는 지금 자리 점만(가짜 길을 그리지 않는다)
    val freeLiveMap: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit = {
        val here = session.here
        when {
            timeOnly && geoTrack.isEmpty() -> NoLocationMap()
            geoTrack.isNotEmpty() -> LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize(), follow = true, breaks = breaks, routeColor = FreeRunRoute,
                live = true, pinchZoom = liveMapZoom, routeOutline = FreeRunRouteOutline, markers = com.stepup.android.ui.components.RouteMarkers.Pin,
                head = liveHead,
            )
            here != null -> LiveRouteMap(
                points = hereOnly, modifier = Modifier.fillMaxSize().testTag("run-rough-location"), follow = true,
                routeColor = FreeRunRoute, live = true, pinchZoom = liveMapZoom,
            )
            else -> MapWaiting(Modifier.fillMaxSize())
        }
    }
    // 크루 달리기 지도(CR09) — 내 경로(형광 초록 · 남색 테)와 위치를 공유한 사람(남색 원 · 흰 테). 경로 전에는 지금 자리 점만
    val crewLiveMap: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit = {
        val here = session.here
        when {
            timeOnly && geoTrack.isEmpty() -> NoLocationMap()
            geoTrack.isNotEmpty() -> LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize(), others = others, follow = true, breaks = breaks,
                routeColor = FreeRunRoute, live = true, pinchZoom = liveMapZoom, routeOutline = FreeRunRouteOutline,
                markers = com.stepup.android.ui.components.RouteMarkers.Pin, crewPins = true, head = liveHead,
            )
            here != null -> LiveRouteMap(
                points = hereOnly, modifier = Modifier.fillMaxSize().testTag("run-rough-location"), others = others, follow = true,
                routeColor = FreeRunRoute, live = true, pinchZoom = liveMapZoom, crewPins = true,
            )
            else -> MapWaiting(Modifier.fillMaxSize())
        }
    }
    // 마지막 한 사람(2026-11-18) — 함께 달리던 사람이 모두 마쳐 내 크루 러닝도 곧 끝난다. 상태 알림이 소리 · 진동 · 알림으로 알리고
    // (CrewRunAlerts) 서버가 적립하는 데까지 기록한 뒤 멈춘다. 화면은 띠에 남은 초를 센다(일시정지한 동안에도 흐르게 따로 센다)
    val crewAloneAll by AppServices.crewRun.alone.collectAsStateWithLifecycle()
    val crewAloneNow = crewAloneAll?.takeIf { session.isActive && crewRun && it.startedAt == session.startedAt }
    val crewAloneLeft by androidx.compose.runtime.produceState<Int?>(initialValue = null, crewAloneNow) {
        val grace = crewAloneNow
        if (grace == null) {
            value = null
        } else {
            while (true) {
                value = grace.leftSec(com.stepup.android.domain.monotonicMillis())
                kotlinx.coroutines.delay(500)
            }
        }
    }
    LaunchedEffect(crewAloneNow?.startedAt) {
        // 화면을 보고 있으면 여기서도 소리 · 진동으로 한 번 — 알림을 꺼 둔 사람도 알 수 있게
        if (crewAloneNow != null) cues?.play(com.stepup.android.ui.experience.FeedbackCue.RunWarning)
    }
    // 크루 달리기 판 — 거리는 다른 러닝(결과 · 정산)과 같은 기준, 위치 없이 기록하면 거리 · 페이스 · 진행률을 적지 않는다
    val crewPace = if (!timeOnly && liveKm >= 0.05 && session.elapsedSec > 0) formatPacePrime((session.elapsedSec / liveKm).toLong()) else "—"
    // 예상 보상(확인 전) · 내구도는 러닝 정보(E03)가 보인다 — 정상 화면에 문장으로 두지 않는다(2026-10-16 크루 전달본)
    val crewLiveUi = CrewLiveUi(
        crewName = crewTitle,
        members = if (crewLinkNow == CrewLink.Linked) party.members else emptyList(),
        link = crewLinkNow,
        paused = session.isPaused,
        distance = liveKmText,
        time = formatDuration(session.elapsedSec),
        pace = crewPace,
        goalKm = goalKm,
        goalFraction = if (timeOnly || goalKm <= 0) null else (liveKm / goalKm).toFloat().coerceIn(0f, 1f),
        // 공용 체력(0071) — 서버가 준 오늘 크루 체력(남은 양만 지금 쓰는 사람 수로 보간) · 인원 판정 · 레벨
        pool = crewNow?.let { live ->
            val snap = live.pool
            // 받은 뒤 흐른 시간(부팅 기준 시계 — 폰 시계를 바꿔도 틀어지지 않는다)만큼 보간한다
            val since = AppServices.crewRun.sinceLiveMs()
            val left = snap?.remainingAt(snap.asOfMs + since) ?: 0.0
            val total = snap?.total ?: 0.0
            CrewLivePool(
                remaining = com.stepup.android.domain.CrewRunMath.amount(left),
                total = com.stepup.android.domain.CrewRunMath.amount(total),
                fraction = com.stepup.android.domain.CrewRunMath.fraction(left, total),
                low = com.stepup.android.domain.CrewRunMath.low(left, total),
                // 다 썼다 — 서버가 그렇다고 했거나, 총량이 0 이거나, 흘려 본 남은 양이 0 이하(예상 보상이 걸음을 빼는 것과 같은 판단)
                empty = crewEmpty || live.poolEmptyAfter(since),
                runners = snap?.activeRunners ?: live.roomActiveRunners,
                status = live.bonus.status,
                checkLeft = com.stepup.android.domain.CrewRunMath.checkLeftSec(live.bonus.checkAtMs, live.serverNowMs, 0L, since)
                    ?.takeIf { live.bonus.status == com.stepup.android.domain.CrewBonusStatus.PENDING }?.let { formatDuration(it) },
                bonusCount = live.bonus.count,
                bonusPercent = com.stepup.android.domain.CrewRunMath.percent(live.bonus.pct),
                levelPercent = com.stepup.android.domain.CrewRunMath.percent(live.levelPct),
                paused = session.isPaused,
            )
        },
        aloneLeftSec = crewAloneLeft,
        // 끝나지 않은 참가자가 나뿐이다 — 방이 닫혔어도 "내 기록은 계속돼요"라고 적지 않는다
        lastOne = crewNow?.let { it.notEnded <= 1 } == true,
    )
    // 위치 · 측정 문제는 자유 러닝과 같은 노란 띠로 지도 위에(일시정지는 크루 띠가 맡는다)
    val crewProblemBand = freeBandNow.takeIf { it != FreeBand.None && it != FreeBand.Paused }?.let { band ->
        liveTop(
            band, paused = false, noLocation = !locationAllowed, onBandTap = { showDetails = true }, overspeedLeft = overspeedLeft,
            onBandAction = {
                when (band) {
                    // 오래 서 있음 — 띠의 알약이 일시정지다
                    FreeBand.Still -> com.stepup.android.core.AppServices.run.pause()
                    FreeBand.LocationOff -> ExternalIntents.openLocationSettings()
                    else -> ExternalIntents.openAppSettings()
                }
            },
        )
    }
    val crewLive: @Composable (CrewLiveMode) -> Unit = { mode ->
        CrewRunLive(
            ui = crewLiveUi, map = crewLiveMap, mode = mode,
            onPrimary = {
                when {
                    mode == CrewLiveMode.Failed -> com.stepup.android.core.AppServices.run.stop()
                    running -> com.stepup.android.core.AppServices.run.pause()
                    else -> com.stepup.android.core.AppServices.run.resume()
                }
            },
            onFinish = askEnd,
            onTogether = { togetherSheet = true },
            onDetails = { showDetails = true },
            onExpandMap = if (mode != CrewLiveMode.Live || (timeOnly && geoTrack.isEmpty())) null else ({ showFullMap = true }),
            onReconnect = { AppServices.crewRepository.wakeParty() },
            problemBand = if (mode == CrewLiveMode.Live) crewProblemBand else null,
        )
    }
    // 달리는 중 3판(2026-12-01) — 번개 · 크루 · 혼자 러닝이 같은 틀(runV3Prep)
    val v3 = runV3Prep(
        session = session, party = party, crewRun = crewRun, flashRun = flashRun, freeRunNow = freeRunNow,
        discardFailedBand = discardFailedBand, crewLinkNow = crewLinkNow, together = together, showOthers = showOthers,
        timeOnly = timeOnly, liveKm = liveKm, goalKm = goalKm, freeDist = freeDist, freeGpsKm = freeGpsKm,
        crewAloneLeft = crewAloneLeft, freeBandNow = freeBandNow, overspeedLeft = overspeedLeft, crewLiveUi = crewLiveUi,
        shoeRules = shoeRules, crewTitle = crewTitle, runCrewId = runCrewId, liveKmText = liveKmText, crewPace = crewPace,
        equipped = equipped, freeDurability = freeDurability,
    )
    val v3Ui = v3.ui
    val v3Mode = v3Ui?.mode
    val v3Linked = v3.linked
    val v3Me = v3.me
    val v3Others = v3.others
    val v3MyKm = v3.myKm
    // 도착(after-11 · after-12) — 번개러닝은 대기실에서 고른 내 거리, 크루 만나서는 코스를 다 돌면 한 번 멈추고 도착 화면.
    // 저장은 "결과 보기"가 한다(다이어트 완료처럼 — 멈춘 채 두고, 뒤로 가면 멈춘 러닝 화면으로)
    val arrivalGoal: Double? = when (v3Mode) {
        RunV3Mode.Flash -> v3Me?.goalKm?.toDouble()?.takeIf { it > 0 }
        RunV3Mode.CrewMeet -> party.course?.km?.takeIf { it > 0 }
        else -> null
    }
    var arrivedFor by rememberSaveable { mutableLongStateOf(0L) }
    var arrivalHidden by rememberSaveable { mutableLongStateOf(0L) }
    val reachedGoal = arrivalGoal != null && v3MyKm != null && v3MyKm >= arrivalGoal
    LaunchedEffect(reachedGoal, running, session.startedAt) {
        if (reachedGoal && running && arrivedFor != session.startedAt) {
            arrivedFor = session.startedAt
            com.stepup.android.core.AppServices.run.pause()
            cues?.play(com.stepup.android.ui.experience.FeedbackCue.Finish)
        }
    }
    val showArrival = v3Ui != null && arrivalGoal != null && session.isPaused && arrivedFor == session.startedAt &&
        arrivalHidden != session.startedAt
    com.stepup.android.ui.components.SystemBackHandler(enabled = showArrival) { arrivalHidden = session.startedAt }
    // 14 오른쪽 — 자유 러닝 결과의 "다시 시도". 삭제 확인(R06)과 같은 지우기이고, 기록 화면으로는 지운 뒤에만 간다
    val freeDeleteScope = androidx.compose.runtime.rememberCoroutineScope()
    val freeDeleteFailedText = stringResource(Res.string.run_free_try_again)
    val retryFreeDelete: () -> Unit = {
        if (!deleting && finishing) {
            deleting = true
            val startedAt = session.lastStartedAt
            freeDeleteScope.launch {
                val records = AppServices.runRecordsRepository
                val outcome = runCatching {
                    records.idForStart(startedAt)?.let { records.delete(it) } ?: com.stepup.android.data.repo.RecordDeletion.Missing
                }.getOrNull()
                kotlinx.coroutines.withContext(Dispatchers.Main.immediate) {
                    deleting = false
                    when (outcome) {
                        com.stepup.android.data.repo.RecordDeletion.Deleted,
                        com.stepup.android.data.repo.RecordDeletion.Missing -> {
                            deleteFailed = null
                            viewModel.clearReward()
                            onOpenRecords()
                        }
                        else -> deleteFailed = freeDeleteFailedText
                    }
                }
            }
        }
    }
    // S01 — 저장이 실패하면 한 번 알린다. 기록은 화면에 남고, 같은 러닝으로 다시 저장하거나 기록을 확인한다
    // (자유 러닝은 시트 대신 화면 아래 "화면에 머물기"가 이 알림을 맡는다 — 아래 화면 갈래가 읽으므로 여기서 둔다)
    var saveFailedDialog by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(session.saveStatus) {
        if (session.saveStatus == RunSaveStatus.FAILED) saveFailedDialog = true
    }

    Box(Modifier.fillMaxSize()) {
        val dietFinished = finishing && diet != null && diet.finished(session.lastElapsedSec)
        val dietPartial = finishing && diet != null && !dietFinished
        val done = {
            viewModel.clearReward()
            onHome()
        }
        when {
            finishing && crewShare && crewShareId != null -> CrewShareFor(
                session, crewShareId, crewTitle, onClose = { crewShare = false }, onOpenChat = { onOpenCrewChat(crewShareId) },
            )
            // 08 · 14 — 자유 러닝 결과. 기록 저장만 보고 보상 상태(예상 · 확인 중 · 무효 · 미지급 · 로그아웃)로 나누지 않는다
            finishing && freeRunResult -> SoloResultV3(
                session = session, geoTrack = geoTrack, shoeRules = shoeRules, lastServerPoints = lastServerPoints, lastUpload = lastUpload,
                voidText = voidText, equipped = equipped, freeDurability = freeDurability, deleteFailed = deleteFailed, deleting = deleting,
                onReason = { voidReason = true }, onHistory = onOpenWallet, onShare = { showShare = true }, onDone = done,
                onRecords = {
                    viewModel.clearReward()
                    onOpenRecords()
                },
                onDelete = { deleteFailed = null; deleteSheet = true }, onRetryDelete = retryFreeDelete, onDeleteBack = { deleteFailed = null },
                onRepair = { repairShoeId = it },
            )
            // CR13 — 크루 러닝 결과. 함께 출발한 인원 · 내 기록 · 저장 · 보상 상태 · 크루에 기록 공유
            finishing && crewRun -> {
                val km = finishKm(session)
                // 확인 전에는 금액을 적지 않는다 — 이 폰의 예상은 혼자 러닝 셈(개인 에너지 · 신은 신발)이라 크루 보상과 다르다(crewResultReward)
                val reward = crewResultReward(finishReward(session, lastServerPoints, lastUpload, voidText), label = stringResource(Res.string.result_reward))
                val lastTrackBreaks = remember(session.track) { com.stepup.android.domain.segmentBreaks(session.track) }
                // 크루 러닝 3판(0070) — 서버가 이 러닝을 기록한 뒤 읽은 크루 러닝 한 줄(크루 러닝이 아니었으면 그렇다고).
                // 적립이 0 이어도 읽는다([recorded]) — 예전엔 적립이 있을 때만 읽어 0 SUP 크루 러닝의 까닭 줄이 끝내 보이지 않았다(2026-11-18)
                val confirmed = finishConfirmed(session, lastServerPoints, lastUpload)
                val recorded = crewOutcomeReady(lastUpload)
                val groupRun = runCrewId.isNotBlank() && session.lastGroupSize > 1
                val outcomeFlow = remember(session.lastStartedAt, groupRun) {
                    if (groupRun) AppServices.crewRun.outcome(session.lastStartedAt)
                    else kotlinx.coroutines.flow.flowOf(null)
                }
                val outcomeSlot by outcomeFlow.collectAsStateWithLifecycle(initialValue = null)
                // 한 번 못 읽으면(연결 끊김) 보상 줄이 끝내 안 보였다 — 결과가 떠 있는 동안 3 · 6 · 12초 … (최대 1분) 간격으로 5분까지
                // 다시 읽는다. 인터넷이 다시 되면(NetworkWatch) 바로 한 번 더(2026-11-03)
                val netBack by com.stepup.android.core.AppServices.networkBack.collectAsStateWithLifecycle()
                LaunchedEffect(session.lastStartedAt, groupRun, recorded, netBack) {
                    if (!groupRun || !recorded) return@LaunchedEffect
                    val crewRunRepo = AppServices.crewRun
                    val until = com.stepup.android.domain.monotonicMillis() + CREW_OUTCOME_RETRY_FOR_MS
                    var wait = CREW_OUTCOME_RETRY_FIRST_MS
                    while (crewRunRepo.loadOutcome(session.lastStartedAt) == null) {
                        if (com.stepup.android.domain.monotonicMillis() + wait > until) break
                        kotlinx.coroutines.delay(wait)
                        wait = (wait * 2).coerceAtMost(CREW_OUTCOME_RETRY_MAX_MS)
                    }
                }
                // 함께 달린 보너스는 친구가 러닝을 올릴 때마다 서버가 더한다(0120) — 결과로 돌아올 때마다 한 번, 보고 있는 동안은
                // 출발 뒤 더하는 시간 안에서만 1분마다 다시 읽는다(처음 한 번은 위에서 읽는다)
                val togetherRule = shoeRules.together
                var outcomeResumed by remember(session.lastStartedAt) { mutableStateOf(false) }
                val outcomeScope = androidx.compose.runtime.rememberCoroutineScope()
                androidx.lifecycle.compose.LifecycleResumeEffect(session.lastStartedAt, groupRun, recorded, togetherRule.active) {
                    val job = if (groupRun && recorded) outcomeScope.launch {
                        val crewRunRepo = AppServices.crewRun
                        if (outcomeResumed) crewRunRepo.loadOutcome(session.lastStartedAt)
                        outcomeResumed = true
                        while (togetherRule.topupOpen(session.lastStartedAt, com.stepup.android.domain.epochMillis())) {
                            kotlinx.coroutines.delay(CREW_OUTCOME_TOGETHER_REFRESH_MS)
                            crewRunRepo.loadOutcome(session.lastStartedAt)
                        }
                    } else null
                    onPauseOrDispose { job?.cancel() }
                }
                val outcome = outcomeSlot?.value
                val m = com.stepup.android.domain.CrewRunMath
                // 보상 설명 시트(2026-12-01) — 금액 줄(이름 | 값)과 꼭 필요할 때만 한 문장. 서버가 정산하기 전에는 줄 없이 "정산이 끝나면 금액이 보여요."
                val crewBreakdown = when {
                    !recorded || outcomeSlot == null -> CrewRewardBreakdown()
                    outcome == null -> CrewRewardBreakdown(sentence = stringResource(Res.string.crew_result_not_crew))
                    // 서버가 아직 나누지 않았다 — 금액을 꾸며 적지 않는다
                    !outcome.settled || outcome.base == null || outcome.total == null ->
                        CrewRewardBreakdown(sentence = stringResource(Res.string.crew_reward_settle_later))
                    else -> {
                        val rows = buildList {
                            // 금액 줄(내 신발 · 인원 · 레벨 · 운)은 적립이 있을 때만
                            if (crewMoneyLines(outcome.total)) {
                                add(CrewRewardRow(stringResource(Res.string.crew_reward_row_shoe), m.sup(outcome.base), "run-result-crew-base"))
                                val counted = outcome.bonus.status == com.stepup.android.domain.CrewBonusStatus.CONFIRMED && outcome.bonus.count >= 2
                                if (counted) {
                                    add(CrewRewardRow(stringResource(Res.string.crew_reward_row_together, outcome.bonus.count),
                                        "+" + m.sup(outcome.headcount ?: 0.0), "run-result-crew-headcount"))
                                }
                                if ((outcome.level ?: 0.0) > 0.0) {
                                    add(CrewRewardRow(stringResource(Res.string.crew_reward_row_level, outcome.levelBefore ?: 1),
                                        "+" + m.sup(outcome.level ?: 0.0), "run-result-crew-level"))
                                }
                            }
                        }
                        // 함께 달린 사람만 세는 규칙(0120) — 친구가 올릴 때마다 서버가 더한다. 더해질 수 있는 동안만 한 문장
                        val together = togetherResultLine(togetherRule, outcome, session.lastStartedAt, com.stepup.android.domain.epochMillis())
                        val sentence = when {
                            together is TogetherResultLine.Counting -> stringResource(Res.string.crew_reward_more_coming)
                            outcome.poolEmpty -> stringResource(Res.string.crew_reward_pool_out)
                            else -> null
                        }
                        CrewRewardBreakdown(rows, sentence)
                    }
                }
                val levelUp = outcome?.takeIf { recorded && it.levelUp }?.levelAfter
                    ?.let { stringResource(Res.string.crew_result_level_up, it) }
                // 오늘의 보상(0118) — 크루 체력을 다 쓴 뒤 걸음은 보상 걸음(상자 · 목표)에 들지 않는다. 그 러닝의 서버 까닭에 있을 때만 한 줄.
                // 서버 0119(닳은 뒤에도 적립하는 규칙)부터는 경로로 확인된 걸음을 모두 센다 — 크루 체력이 비었어도. 그때는 이 줄을 두지 않는다
                val rewardStepsOn by remember {
                    if (AppServices.serverEconomyOn) AppServices.shoeRules.daily
                    else kotlinx.coroutines.flow.MutableStateFlow(null)
                }.collectAsStateWithLifecycle()
                val staminaCuts = rewardStepsOn != null && !shoeRules.stats.earnsWhenWorn
                val staminaNote = if (
                    com.stepup.android.domain.RunVerdictReason.crewStaminaOut(lastServerReason, staminaCuts) ||
                    com.stepup.android.domain.RunVerdictReason.crewStaminaOut(outcome?.reason?.takeIf { recorded }, staminaCuts)
                ) stringResource(Res.string.dr_crew_stamina_note) else null
                // 결과 3판(after-14) — 크루 줄 "퇴근런 크루, 4명 함께 출발" · 큰 거리 + 만나서 · 랜선 · 보상 줄(이름 | 값)
                val started = session.lastGroupSize.coerceAtLeast(1)
                val roomMode = party.takeIf { runCrewId.isNotBlank() && it.crewId == runCrewId && it.partyId != null }?.roomMode
                RunV3Result(
                    ui = RunV3ResultUi(
                        kind = RunV3ResultKind.Crew,
                        title = stringResource(Res.string.rv3_result_crew),
                        crewLine = if (started > 1) stringResource(Res.string.run_crew_started_room_n, crewTitle, started)
                        else stringResource(Res.string.run_crew_started_room_solo, crewTitle),
                        pill = when (roomMode) {
                            com.stepup.android.domain.RoomMode.TOGETHER -> stringResource(Res.string.rv3_meet)
                            com.stepup.android.domain.RoomMode.REMOTE -> stringResource(Res.string.rv3_remote)
                            null -> null
                        },
                        distance = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", time = formatDuration(session.lastElapsedSec),
                        pace = finishPace(session)?.let { formatPacePrime(it) } ?: "—",
                        steps = session.lastSessionSteps.takeIf { it > 0 }?.let { "${com.stepup.android.domain.formatGrouped((it).toLong())}" },
                        basis = if (session.lastGpsKm <= 0.0 && km > 0.0) stringResource(Res.string.run_result_steps_basis) else null,
                        notes = listOfNotNull(levelUp?.let { it to "run-result-level-up" }, staminaNote?.let { it to "run-result-reward-steps-note" }),
                    ),
                    reward = reward,
                    rows = crewBreakdown.rows,
                    sentence = crewBreakdown.sentence?.takeIf { reward.settle == Settle.DONE },
                    map = if (geoTrack.size >= 2) ({
                        LiveRouteMap(
                            points = geoTrack, modifier = Modifier.fillMaxSize().testTag("run-result-map"), breaks = lastTrackBreaks,
                            routeColor = RunV3Colors.Violet, routeOutline = FreeRunRouteOutline,
                            markers = com.stepup.android.ui.components.RouteMarkers.Pin,
                        )
                    }) else null,
                    onReason = { voidReason = true },
                    onHistory = onOpenWallet,
                    // 크루가 적힌 러닝은 그 크루 채팅으로(CR21), 아니면(다른 계정의 러닝) 공유 그림(E05)
                    onShare = if (crewShareId != null) ({ crewShare = true }) else ({ showShare = true }),
                    shareLabel = stringResource(if (crewShareId != null) Res.string.run_crew_share else Res.string.run_share),
                    sharePrimary = true,
                    onDone = done,
                    onRecords = {
                        viewModel.clearReward()
                        onOpenRecords()
                    },
                    onDelete = { deleteFailed = null; deleteSheet = true },
                    // 지우기가 실패하면 ⋯ 이 숨는다 — 자유 러닝과 같이 아래 "돌아가기 · 다시 시도"
                    deleteFailed = deleteFailed, deleting = deleting,
                    onRetryDelete = retryFreeDelete, onDeleteBack = { deleteFailed = null },
                    modifier = Modifier.reveal(session.lastStartedAt)
                        .celebrate(if (confirmed) session.lastStartedAt else null),
                )
            }
            // 결과 3판(after-13) — 번개러닝: 큰 거리 + 번개 알약 · 함께 달린 사람(각자 고른 거리 대비) · 보상
            finishing && flashRun -> FlashResultV3(
                session = session, geoTrack = geoTrack, party = party, lastServerPoints = lastServerPoints, lastUpload = lastUpload,
                voidText = voidText, deleteFailed = deleteFailed, deleting = deleting,
                onReason = { voidReason = true }, onHistory = onOpenWallet, onShare = { showShare = true }, onDone = done,
                onRecords = {
                    viewModel.clearReward()
                    onOpenRecords()
                },
                onDelete = { deleteFailed = null; deleteSheet = true },
                onRetryDelete = retryFreeDelete, onDeleteBack = { deleteFailed = null },
            )
            finishing -> {
                val km = finishKm(session)
                val paceSec = finishPace(session)
                // 보상의 운은 화면에 보이지 않는다(2026-12-01 사용자 결정 — 운은 모르게 적용된다)
                val reward = finishReward(session, lastServerPoints, lastUpload, voidText)
                val datePattern = stringResource(Res.string.result_date_pattern)
                // 요일은 앱 언어로 — 앱 안에서 고른 언어가 기기 기본 언어와 다를 수 있다
                val locale = androidx.compose.ui.text.intl.Locale.current
                val date = remember(session.lastStartedAt, datePattern, locale) {
                    if (session.lastStartedAt > 0L) {
                        runCatching {
                            com.stepup.android.domain.DatePattern.format(session.lastStartedAt, kotlinx.datetime.TimeZone.currentSystemDefault(), datePattern, locale.language)
                        }.getOrNull()
                    } else null
                }
                val goalMissed = goal != null && !goal.reached(session.lastElapsedSec, km)
                val lastTrackBreaks = remember(session.track) { com.stepup.android.domain.segmentBreaks(session.track) }
                val timeText = formatDuration(session.lastElapsedSec)
                val speed = averageSpeedKmh(km, session.lastElapsedSec)
                val baseStats = listOf(
                    RunStat(stringResource(Res.string.run_label_time), timeText, tag = "run-result-time"),
                    RunStat(stringResource(Res.string.run_label_pace), paceSec?.let { formatPace(it) } ?: "—", "/km", tag = "run-result-pace"),
                    RunStat(stringResource(Res.string.run_label_speed), speed?.let { "${com.stepup.android.domain.formatFixed((it).toDouble(), 1)}" } ?: "—", "km/h", tag = "run-result-speed"),
                )
                val courseDone = courseRun || (course != null && plan is RunPlan.Free && session.lastPartySize <= 1 &&
                    course.hasTrack && km >= course.distanceKm * 0.98)
                val minutesTotal = (diet?.totalSec ?: 0L) / 60
                val ui = when {
                    diet != null && dietFinished -> RunResultUi(
                        title = stringResource(Res.string.run_diet_saved_title),
                        subtitle = stringResource(Res.string.run_diet_saved_sub, minutesTotal.toInt()),
                        pill = stringResource(Res.string.run_diet_saved_pill, minutesTotal.toInt()),
                        date = null, heroValue = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", heroUnit = "km", heroLine = null,
                        stats = baseStats.take(2), message = null,
                    )
                    dietPartial -> RunResultUi(
                        title = stringResource(Res.string.run_diet_saved_title),
                        pill = stringResource(Res.string.run_diet_pill),
                        date = null,
                        heroAbove = stringResource(Res.string.run_diet_partial_line, formatDurationWords(session.lastElapsedSec), minutesTotal.toInt()),
                        heroValue = formatDurationWords(session.lastElapsedSec), heroUnit = null,
                        heroLine = null,
                        stats = listOf(
                            RunStat(stringResource(Res.string.run_label_run_distance), "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", "km", tag = "run-result-distance-stat"),
                            baseStats[0], baseStats[1],
                        ),
                        message = null,
                    )
                    reward.settle == Settle.NOT_PAID -> RunResultUi(
                        title = stringResource(Res.string.run_result_saved_title),
                        subtitle = null,
                        pill = null, date = date, heroValue = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", heroUnit = "km",
                        heroLine = planTitle(plan), stats = baseStats, message = null,
                    )
                    else -> RunResultUi(
                        title = if (flashRun) flashTitle else stringResource(Res.string.run_result_title),
                        subtitle = null,
                        pill = stringResource(if (flashRun) Res.string.run_crew_line else Res.string.run_saved_pill),
                        date = date,
                        heroAbove = when {
                            goal != null && goalMissed -> stringResource(Res.string.run_result_challenge_tried, challengeTitle(goal), formatDurationWords(session.lastElapsedSec))
                            goal != null -> stringResource(Res.string.run_result_challenge_line, challengeTitle(goal),
                                if (goal.isDistance) "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)} km" else formatDurationWords(session.lastElapsedSec))
                            courseDone && course != null -> course.name
                            else -> null
                        },
                        heroValue = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", heroUnit = "km",
                        // 번개러닝은 제목이 이미 말한다 — 큰 수 아래 같은 말을 두지 않는다
                        heroLine = when {
                            flashRun || goal != null || courseDone -> null
                            else -> planTitle(plan)
                        },
                        stats = baseStats,
                        message = when {
                            goal != null && goalMissed -> stringResource(Res.string.run_result_partial)
                            courseDone && course != null && km >= course.distanceKm * 0.98 -> stringResource(Res.string.run_result_course_done)
                            else -> null
                        },
                    )
                }.copy(note = if (session.lastGpsKm <= 0.0 && km > 0.0) stringResource(Res.string.run_result_steps_basis) else null)
                ReviewAfterRun(session.lastStartedAt, reward.settle == Settle.DONE && finishConfirmed(session, lastServerPoints, lastUpload))
                RunResultContent(
                    ui = ui,
                    onBack = done,
                    onDelete = { deleteFailed = null; deleteSheet = true },
                    // 크루 러닝이면 크루 채팅으로(CR21), 아니면 공유 그림(E05)
                    onShare = { if (crewShareId != null) crewShare = true else showShare = true },
                    shareLabel = stringResource(if (crewShareId != null) Res.string.run_crew_share else Res.string.run_share),
                    onRecords = {
                        viewModel.clearReward()
                        onOpenRecords()
                    },
                    onHome = done,
                    map = {
                        if (geoTrack.isNotEmpty()) {
                            LiveRouteMap(points = geoTrack, modifier = Modifier.fillMaxSize().testTag("run-result-map"),
                                breaks = lastTrackBreaks, routeColor = tone.cyan)
                        } else {
                            com.stepup.android.ui.components.RunMapPlaceholder(
                                Icons.Filled.GpsFixed, stringResource(Res.string.run_result_route_none), null,
                                Modifier.testTag("run-result-no-route"),
                            )
                        }
                    },
                    cards = {
                        deleteFailed?.let { why ->
                            FailureBanner(stringResource(Res.string.run_delete_failed), why, "run-delete-failed")
                        }
                        if (flashRun) CrewResultCard(session.lastGroupSize.takeIf { it > 1 })
                        equipped?.let { ResultShoeCard(it, freeDurability ?: com.stepup.android.ui.screens.items.durabilityPercent(it)) }
                        ResultRewardCard(reward, onReason = { voidReason = true }, onHistory = onOpenWallet)
                    },
                    extra = {
                        if (diet != null) {
                            Spacer(Modifier.height(4.dp))
                            com.stepup.android.ui.components.RunTextAction(
                                stringResource(Res.string.run_diet_repeat), {
                                    viewModel.clearReward()
                                    onRepeat(plan)
                                }, modifier = Modifier.fillMaxWidth().testTag("run-result-repeat"),
                            )
                        }
                    },
                    modifier = Modifier.reveal(session.lastStartedAt)
                        .celebrate(if (finishConfirmed(session, lastServerPoints, lastUpload)) session.lastStartedAt else null),
                )
            }
            // 06 — 자유 러닝 기록 저장 중. 같은 지도 · 판, 버튼 하나(누를 수 없음). 보상을 기다리는 것이 아니다
            session.isActive && session.saveStatus == RunSaveStatus.SAVING && freeRunNow -> FreeRunLive(
                mode = FreeLiveMode.Saving, numbers = freeAverageNumbers, map = freeLiveMap, onPrimary = {}, onSecondary = {},
            )
            session.isActive && session.saveStatus == RunSaveStatus.SAVING && crewRun -> crewLive(CrewLiveMode.Saving)
            session.isActive && session.saveStatus == RunSaveStatus.SAVING -> RunSavingContent(
                stats = listOf(
                    RunStat(stringResource(Res.string.run_label_distance), liveKmText, "km"),
                    RunStat(stringResource(Res.string.run_label_time), formatDuration(session.elapsedSec)),
                    RunStat(stringResource(Res.string.run_label_pace), livePace, "/km"),
                ),
                map = liveMap,
            )
            dietDone && diet != null -> DietCompleteContent(
                totalMinutes = (diet.totalSec / 60).toInt(), runMinutes = (diet.totalRunSec / 60).toInt(),
                walkMinutes = (diet.totalWalkSec / 60).toInt(),
                onSave = { com.stepup.android.core.AppServices.run.stop() }, saving = session.saveStatus == RunSaveStatus.SAVING,
            )
            showFullMap && session.isActive -> RunFullMapContent(
                title = stringResource(if (courseRun) Res.string.run_course_map_title else Res.string.run_full_map_title),
                courseName = if (courseRun) course?.name else null,
                stats = buildList {
                    add(RunStat(stringResource(Res.string.run_label_run_distance),
                        if (freeRunNow) (freeDist as? FreeDistance.Km)?.let { "${com.stepup.android.domain.formatFixed((it.km).toDouble(), 2)}" } ?: "—" else liveKmText, "km"))
                    if (courseRun && course != null) add(RunStat(stringResource(Res.string.run_total_distance), "${com.stepup.android.domain.formatFixed((course.distanceKm).toDouble(), 2)}", "km"))
                    else add(RunStat(stringResource(Res.string.run_label_time), formatDuration(session.elapsedSec)))
                },
                status = stringResource(if (session.isPaused) Res.string.run_paused_title else Res.string.run_status_recording),
                onClose = { showFullMap = false },
                map = {
                    val here = session.here
                    LiveRouteMap(
                        points = geoTrack.ifEmpty { hereOnly }, modifier = Modifier.fillMaxSize(), head = liveHead,
                        interactive = true, others = others, breaks = breaks, course = coursePoints,
                        routeColor = if (freeRunNow) FreeRunRoute else tone.cyan, live = true,
                        routeOutline = if (freeRunNow) FreeRunRouteOutline else null,
                        markers = if (freeRunNow) com.stepup.android.ui.components.RouteMarkers.Pin else com.stepup.android.ui.components.RouteMarkers.Classic,
                        controlLabels = com.stepup.android.ui.components.MapControlLabels(
                            zoomIn = stringResource(Res.string.rec_zoom_in), zoomOut = stringResource(Res.string.rec_zoom_out),
                            recenter = stringResource(Res.string.rec_map_recenter),
                        ),
                    )
                },
            )
            // 07 — 자유 러닝 기록 저장 실패. 위 노란 띠는 남고, "화면에 머물기"는 한 번 누르면 숨는다. 기록은 서비스에 그대로 있다
            session.isActive && session.saveStatus == RunSaveStatus.FAILED && freeRunNow -> FreeRunLive(
                mode = FreeLiveMode.Failed, numbers = freeAverageNumbers, map = freeLiveMap,
                onPrimary = { com.stepup.android.core.AppServices.run.stop() }, onSecondary = { saveFailedDialog = false },
                showSecondary = saveFailedDialog,
            )
            session.isActive && session.saveStatus == RunSaveStatus.FAILED && crewRun -> crewLive(CrewLiveMode.Failed)
            session.isActive && session.saveStatus == RunSaveStatus.FAILED -> RunLiveContent(
                // S01 — 저장 전 요약. 기록은 서비스에 그대로 있고, 같은 러닝으로 다시 저장한다
                ui = LiveRunUi(
                    title = stringResource(Res.string.run_result_title), paused = true,
                    status = stringResource(Res.string.run_unsaved_pill), hero = LiveHero.Clock(stringResource(Res.string.run_label_time), formatDuration(session.elapsedSec)),
                    stats = listOf(distanceStat, paceStat), primaryLabel = stringResource(Res.string.run_save_again), primaryIcon = null,
                    finishLabel = "", pillCentered = false,
                ),
                // 위 화살표도 시스템 뒤로 가기와 같이 — 기록은 서비스에 그대로 있어 다시 들어오면 이 화면이다
                onBack = onBack, onDetails = { showDetails = true },
                onPrimary = { com.stepup.android.core.AppServices.run.stop() }, onFinish = {}, onExpandMap = null, map = liveMap,
                showFinish = false,
                // 창을 닫은 뒤에도 저장되지 않았다는 것을 화면에 남긴다 — 기록은 서비스에 그대로 있고 같은 러닝으로 다시 저장한다
                notices = {
                    RunNotice(stringResource(Res.string.run_save_failed_title), body = stringResource(Res.string.run_save_failed_body),
                        kind = RunNoticeKind.Error, tag = "run-save-error")
                },
            )
            // CR09 · CR11 · CR18 — 크루 달리기 중(지도 · 같이 달리는 사람 · 내 기록 · 내 목표 · 일시정지 | 종료)
            showArrival && v3Ui != null && arrivalGoal != null -> RunV3Arrival(
                ui = v3Ui, goalKm = arrivalGoal,
                title = if (v3Ui.mode == RunV3Mode.Flash) stringResource(Res.string.rv3_arrived_title, kmShort(arrivalGoal))
                else stringResource(Res.string.rv3_course_done),
                others = if (v3Ui.mode == RunV3Mode.CrewMeet) v3Others.map { RunV3Runner(it.id, it.name, it.km, null) } else emptyList(),
                onResult = { if (canAskEnd) com.stepup.android.core.AppServices.run.stop() },
            )
            // 달리는 중 3판 — 번개 · 크루 · 혼자 러닝
            v3Ui != null -> RunV3Live(
                ui = v3Ui,
                map = if (v3Ui.mode == RunV3Mode.Solo) freeLiveMap else crewLiveMap,
                onPrimary = { if (running) com.stepup.android.core.AppServices.run.pause() else com.stepup.android.core.AppServices.run.resume() },
                // 혼자 러닝은 1초 길게 눌러 저장하고 마친다(확인창 없음), 모임 러닝은 마칠지 묻는다(역할마다 일어나는 일)
                onStop = { if (v3Ui.mode == RunV3Mode.Solo) { if (canAskEnd) com.stepup.android.core.AppServices.run.stop() } else askEnd() },
                holdToStop = v3Ui.mode == RunV3Mode.Solo,
                onDetails = { showDetails = true },
                onExpandMap = if (timeOnly && geoTrack.isEmpty()) null else ({ showFullMap = true }),
                onBandTap = { showDetails = true },
                onBandAction = v3.bandAction,
                onTrack = when {
                    crewRun && v3Linked && party.members.size > 1 -> ({ togetherSheet = true })
                    flashRun && together -> ({ togetherSheet = true })
                    else -> null
                },
            )
            crewRun && session.isActive -> crewLive(CrewLiveMode.Live)
            // 01 · 03 · 13 · 14 오른쪽 — 자유 러닝 중(시작 전 · 일시정지 · 위치 · 속도 띠 · 저장 없이 종료 실패)
            freeRunNow -> {
                val discardFailedNow = discardFailedBand && session.isActive && session.isPaused
                FreeRunLive(
                    mode = when {
                        !session.isActive -> FreeLiveMode.Idle
                        discardFailedNow -> FreeLiveMode.DiscardFailed
                        else -> FreeLiveMode.Live
                    },
                    numbers = if (discardFailedNow) freeAverageNumbers else freeLiveNumbers,
                    map = freeLiveMap,
                    band = freeBandNow,
                    overspeedLeft = overspeedLeft,
                    paused = session.isPaused,
                    noLocation = !locationAllowed,
                    onPrimary = {
                        when {
                            !session.isActive -> requestStart()
                            discardFailedNow -> if (com.stepup.android.core.AppServices.run.canDiscard(session) && !party.isActive && !discarding) {
                                discardFailedBand = false
                                discarding = true
                                com.stepup.android.core.AppServices.run.discard()
                            }
                            running -> com.stepup.android.core.AppServices.run.pause()
                            else -> com.stepup.android.core.AppServices.run.resume()
                        }
                    },
                    onSecondary = {
                        when {
                            // 돌아가기 — 러닝은 멈춘 채 그대로
                            discardFailedNow -> discardFailedBand = false
                            session.isActive -> askEnd()
                            else -> onBack()
                        }
                    },
                    onDetails = { showDetails = true },
                    // 크게 보기는 달리는 중에만(K07)
                    onExpandMap = if (!session.isActive || (timeOnly && geoTrack.isEmpty())) null else ({ showFullMap = true }),
                    onBack = { if (session.isActive && running) com.stepup.android.core.AppServices.run.pause() else onBack() },
                    // 1초 길게 — 저장하고 마친다("러닝을 마칠까요?" 확인창 없음)
                    onHoldEnd = { if (canAskEnd) com.stepup.android.core.AppServices.run.stop() },
                    gpsOk = locationAllowed && session.locationOn && !session.gpsLost && session.here != null,
                    place = freePlace,
                    shoe = equipped.takeIf { session.isActive },
                    steps = session.steps.takeIf { session.isActive },
                    onBandTap = { showDetails = true },
                    onBandAction = {
                        when (freeBandNow) {
                            // 오래 서 있음 — 띠의 알약이 일시정지다
                            FreeBand.Still -> com.stepup.android.core.AppServices.run.pause()
                            FreeBand.LocationOff -> ExternalIntents.openLocationSettings()
                            else -> ExternalIntents.openAppSettings()
                        }
                    },
                )
            }
            else -> {
                val ui = liveRunUi(
                    plan = plan, diet = diet, dietPos = dietPos, goal = goal, goalReached = goalReached,
                    elapsedSec = session.elapsedSec, km = liveKm, paused = session.isPaused,
                    timeOnly = timeOnly, gps = gpsBadge, distance = distanceStat, pace = paceStat,
                    courseName = if (courseRun) course?.name else null, courseKm = if (courseRun) course?.distanceKm else null,
                    crewName = if (flashRun) runGroupName else null,
                    partyLabel = if (flashRun) stringResource(Res.string.post_cat_flash) else null,
                    active = session.isActive,
                    asking = confirmStop || discardDialog,
                )
                RunLiveContent(
                    ui = ui,
                    onBack = { if (session.isActive) pauseOrAsk() else onBack() },
                    onDetails = { showDetails = true },
                    onPrimary = {
                        when {
                            !session.isActive -> requestStart()
                            running -> com.stepup.android.core.AppServices.run.pause()
                            else -> com.stepup.android.core.AppServices.run.resume()
                        }
                    },
                    onFinish = { if (session.isActive) askEnd() else onBack() },
                    // 크게 보기는 달리는 중에만(K07) — 시작 전에 눌러 두면 다음 러닝이 지도부터 열리지 않게
                    onExpandMap = if (!session.isActive || (timeOnly && geoTrack.isEmpty())) null else ({ showFullMap = true }),
                    map = liveMap,
                    notices = {
                        val voidNow = session.isActive && session.liveVerdict == RunVerdict.VOID
                        val flaggedNow = session.isActive && session.flaggedSegments > 0
                        if (session.isActive && !session.isPaused && session.overspeed != null) {
                            // 과속이 이어진다 — 30초를 채우면 러닝이 멈추고 패널티(RunOverspeed). 무효 · 속도 오류 안내보다 앞선다
                            RunNotice(stringResource(Res.string.run_overspeed_band, overspeedLeft),
                                body = stringResource(Res.string.run_overspeed_body), kind = RunNoticeKind.Error,
                                action = stringResource(Res.string.run_details_more), onAction = { showDetails = true },
                                tag = "run-overspeed")
                        } else if (voidNow) {
                            RunNotice(stringResource(Res.string.run_live_void_title), body = stringResource(Res.string.run_void_banner),
                                kind = RunNoticeKind.Error, action = stringResource(Res.string.run_details_more), onAction = { showDetails = true },
                                tag = "run-void-banner")
                        } else if (flaggedNow) {
                            RunNotice(stringResource(Res.string.run_flag_title), body = stringResource(Res.string.run_flag_body),
                                kind = RunNoticeKind.Warn, action = stringResource(Res.string.run_details_more), onAction = { showDetails = true },
                                tag = "run-speed-banner")
                        }
                        // 30초 넘게 서 있음(RunStill) — 쉬는 중이면 일시정지를 권한다. 다시 움직이면 사라진다
                        if (session.isActive && !session.isPaused && session.still && !voidNow) {
                            RunNotice(stringResource(Res.string.run_still_title), body = stringResource(Res.string.run_still_body),
                                kind = RunNoticeKind.Warn, action = stringResource(Res.string.run_pause),
                                onAction = { com.stepup.android.core.AppServices.run.pause() }, tag = "run-still")
                        }
                        // 신발 내구도를 다 썼다 — 이제부터 걸음은 N%만 적립된다(0119 — 걸음은 그대로 센다, 수리하면 다시 100%).
                        // 예전 규칙이면 보상이 없다(기록은 그대로 이어진다, 2026-10-19)
                        if (session.isActive && session.shoeWornOut && !voidNow) {
                            RunNotice(shoeWornBandText(shoeRules), body = shoeWornBodyText(shoeRules),
                                kind = RunNoticeKind.Warn, tag = "run-shoe-worn")
                        }
                        if (recordingCourse && !readyToSaveCourse) {
                            RunNotice(stringResource(Res.string.course_rec_title),
                                body = stringResource(if (session.isActive) Res.string.course_rec_running else Res.string.course_rec_ready),
                                action = stringResource(Res.string.common_cancel), onAction = viewModel::cancelRecording, tag = "run-course-recording")
                        }
                        if (session.isActive && locationAllowed && (!session.gpsFix || !session.precise || !session.locationOn)) {
                            when {
                                !session.locationOn -> RunNotice(
                                    stringResource(Res.string.run_location_off_hint), kind = RunNoticeKind.Warn,
                                    action = stringResource(Res.string.run_location_off_action),
                                    onAction = { ExternalIntents.openLocationSettings() }, tag = "run-location-off",
                                )
                                !session.precise -> RunNotice(
                                    stringResource(Res.string.run_location_approx_hint), kind = RunNoticeKind.Warn,
                                    action = stringResource(Res.string.cd_open_settings),
                                    onAction = { ExternalIntents.openAppSettings() }, tag = "run-location-approx",
                                )
                            }
                        }
                        // 번개러닝 같이 뛰는 중. 연결이 끊기면 옛 인원 · 위치를 보이지 않는다(내 기록은 이어진다)
                        if (flashRun && session.isActive) {
                            if (party.networkProblem) {
                                RunNotice(stringResource(Res.string.run_crew_reconnect_title), body = stringResource(Res.string.run_crew_reconnect_body),
                                    kind = RunNoticeKind.Warn, action = stringResource(Res.string.run_crew_reconnect),
                                    onAction = { AppServices.crewRepository.wakeParty() }, tag = "run-crew-offline")
                                CrewOfflineCard()
                            } else if (together && !session.isPaused) {
                                TogetherRow(party.members.size) { togetherSheet = true }
                            }
                        }
                        val challenge by com.stepup.android.ui.screens.events.ChallengeRunFocus.current.collectAsStateWithLifecycle()
                        LaunchedEffect(session.isActive, session.startedAt) {
                            if (session.isActive) com.stepup.android.ui.screens.events.ChallengeRunFocus.bind(session.startedAt)
                        }
                        val focus = challenge?.takeIf { com.stepup.android.ui.screens.events.ChallengeRunFocus.matches(session.startedAt) }
                        if (focus != null && session.isActive) {
                            com.stepup.android.ui.components.RunCard(padding = PaddingValues(horizontal = 14.dp, vertical = 10.dp)) {
                                // 나이트 러너는 서버가 경로가 받쳐 준 러닝(경로 100m 이상)의 거리만 센다 — 그 전엔 이번 러닝 몫이 없다
                                val nightKm = if (session.gpsKm * 1000 >= com.stepup.android.domain.RunDistance.GPS_MIN_M) distanceKm else 0.0
                                ChallengeRunStrip(focus, focus.expected(session.steps, nightKm, session.startedAt))
                            }
                        }
                    },
                )
            }
        }
        // 13차 공유(자랑하기) 시트 — 결과 화면 위로(지도 · 기록 · 신발 카드 · 보낼 곳). 예전 전면 공유 화면을 대신한다
        if (finishing && showShare && !(crewShare && crewShareId != null)) {
            RunShareSheet(
                km = if (freeRunResult) freeResultKm(session.lastGpsKm) else finishKm(session),
                elapsedSec = session.lastElapsedSec,
                startedAt = session.lastStartedAt,
                steps = session.lastSessionSteps,
                track = session.geoTrack,
                shoe = equipped,
                onDismiss = { showShare = false },
            )
        }
        if (startPending && !session.isActive) {
            RunPermissionFlow(
                minimal = freeRunNow,
                onReady = {
                    startPending = false
                    locationAllowed = com.stepup.android.ui.StepPermissions.hasLocation()
                    // 권한은 있는데 휴대폰 위치 기능이 꺼져 있으면(E07) 시작 전에 묻는다 — 앱 권한 거절(L02)과 다른 원인.
                    // 켜져 있으면 바로 3-2-1 — 위치는 기다리지 않고 3-2-1 · 러닝 동안 찾는다(2026-10-16 "안 뜨게")
                    if (!com.stepup.android.core.locationServicesOn()) locationOffGate = true else countingDown = true
                },
                // 닫기 — 아무것도 시작하지 않는다. 이 러닝을 연 화면(시작 메뉴 · 챌린지 · 다이어트)에서 왔으면 그리로
                onCancel = {
                    startPending = false
                    // 출발을 그만뒀다 — 고른 아이템을 다음 러닝으로 넘기지 않는다
                    AppServices.itemsRepository.clearPicks()
                    if (autoStart) onBack()
                },
                onHome = {
                    startPending = false
                    AppServices.itemsRepository.clearPicks()
                    onLeaveToHome()
                },
            )
        }
        if (locationOffGate && !session.isActive) {
            // 위치 설정에서 돌아와 켜져 있으면 바로 3-2-1. 위치 기능이 꺼진 채 시작하는 길은 없다
            androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME) {
                if (com.stepup.android.core.locationServicesOn()) {
                    locationOffGate = false
                    countingDown = true
                }
            }
            val leave = {
                locationOffGate = false
                AppServices.itemsRepository.clearPicks()
                if (autoStart) onBack()
            }
            com.stepup.android.ui.components.SystemBackHandler { leave() }
            RunLocationOffContent(
                title = planTitle(plan),
                onBack = leave,
                onOpenSettings = { ExternalIntents.openLocationSettings() },
            )
        }
        if (batteryOnce && !session.isActive) {
            BatteryOnceSheet(onDone = {
                batteryOnce = false
                startScope.launch { AppServices.userPrefs.setBatteryHintSeen() }
                shoeCheck = true
            })
        }
        if (shoeCheck && !session.isActive && repairShoeId == null) {
            val shoes by viewModel.shoes.collectAsStateWithLifecycle()
            val wearing by viewModel.wearing.collectAsStateWithLifecycle()
            // 아직 서버가 빼지 않은(또는 이 폰 사본에 아직 들지 않은) 러닝의 닳음을 미리 뺀다 — 화면에만(2026-11-03 점검).
            // 러닝 줄에 적힌 출발 신발마다 뺀다(신발 고르기 목록도). 출발 신발을 모르는 예전 줄만 지금 신은 신발에서(2026-11-17 점검 #14)
            // 효율 포인트를 넣은 신발은 그 배수만큼 더 닳았다(0119) — 신발마다 그 신발의 배수로
            val pendingWear by viewModel.pendingShoeWear.collectAsStateWithLifecycle()
            val checkShoe = equipped?.let { it.withPendingWear(pendingWear.of(it, shoeRules)) }
            // 이번 러닝에 쓸 아이템(0106) — 점검이 열릴 때 가방을 다시 읽고, 지난번에 고르다 만 것은 비운다
            val itemsRepo = AppServices.itemsRepository
            val bag by itemsRepo.bag.collectAsStateWithLifecycle()
            val pickedItems by itemsRepo.picks.collectAsStateWithLifecycle()
            LaunchedEffect(Unit) {
                itemsRepo.clearPicks()
                runCatching { itemsRepo.refresh() }
            }
            // 오늘 적립 한도(에너지) — 읽은 값으로만(읽기 전 0 으로 단정하지 않는다). 다 썼어도 출발은 그대로
            val energyNow by viewModel.energyKnown.collectAsStateWithLifecycle()
            FreeRunShoeCheck(
                energyUsedUp = energyUsedUp(
                    energyNow, checkShoe?.energyEfficiency ?: 1.0, checkShoe?.let { shoeRules.energyMultOf(it) } ?: 1.0,
                ),
                // 신발 줄의 "약 N분 동안 적립돼요"는 신발 수명과 오늘 남은 에너지 가운데 먼저 끝나는 쪽(2026-11-22 경제 점검) —
                // 고른 에너지 드링크(그 비율만큼만 쓴다)까지. 에너지를 모르면 null(분을 약속하지 않는다)
                energySteps = todayEarnableSteps(
                    energyNow, checkShoe, shoeRules,
                    com.stepup.android.domain.RunItemPicks.energyFactor(pickedItems, bag),
                ),
                // 배번 칸 셋(2026-12-01 solo-02) — 하나라도 가졌으면 세 가지 모두(없는 것은 0개로 흐리게), 하나도 없으면 칸을 두지 않는다
                runItems = bag?.takeIf { it.runPicks.isNotEmpty() }?.let { b ->
                    com.stepup.android.domain.ItemKind.entries.filter { it.runPick }
                        .map { com.stepup.android.domain.BagItem(it, b.value(it), b.qty(it)) }
                }.orEmpty(),
                pickedItems = pickedItems,
                onPickItem = { kind ->
                    com.stepup.android.ui.experience.ExperienceEvents.emit(com.stepup.android.ui.experience.FeedbackCue.ItemSet)
                    itemsRepo.toggle(kind)
                },
                // 보상 이벤트 · 24시간 부스터가 이미 켜져 있으면 그보다 크지 않은 배수 아이템은 고르지 못한다(쓰면 아이템만 사라진다)
                coveredRewardMult = bag?.activeRewardMult(com.stepup.android.domain.epochMillis()) ?: 1.0,
                shoe = checkShoe,
                shoes = shoes.map {
                    if (checkShoe != null && it.id == checkShoe.id) checkShoe else it.withPendingWear(pendingWear.of(it, shoeRules))
                },
                wearing = wearing,
                onWear = viewModel::wear,
                // 다 닳았으면 수리로 — 신발 탭과 같은 수리 시트를 이 화면에서 연다
                onRepair = { id -> repairShoeId = id },
                onStart = {
                    // PREPARING — 권한 · 위치 기능이 다 있으면 점검창에서 바로 3-2-1. 아니면 기존 안내(권한 · E07)를 지난다
                    startScope.launch {
                        val ready = RunPermissionRules.next(readRunPermissionState(activityRationale())) == RunPermissionStep.Ready
                        // 읽는 사이 닫았다(뒤로) — 시작하지 않는다
                        if (!shoeCheck) return@launch
                        shoeCheck = false
                        // 고른 아이템은 지금 누른 이 출발에만 실린다 — 그만두면 아래 길들이 비운다
                        itemsRepo.arm()
                        locationAllowed = com.stepup.android.ui.StepPermissions.hasLocation()
                        when {
                            !ready -> startPending = true
                            !com.stepup.android.core.locationServicesOn() -> locationOffGate = true
                            else -> countingDown = true
                        }
                    }
                },
                // 돌아가기 · 닫기 — 아무것도 시작하지 않는다(고른 아이템도 비운다). 이 러닝을 연 화면(시작 메뉴)에서 왔으면 그리로
                onCancel = {
                    itemsRepo.clearPicks()
                    shoeCheck = false
                    if (autoStart) onBack()
                },
            )
        }
        // 수리 시트 — 출발 전 점검(다 닳은 신발) · 러닝 완료(내구도 다 씀)의 "수리". 신발 탭 상세와 같은 수리 길([ShoeCareStore]):
        // 최신 내구도 · 비용 · 잔고를 읽고, 확인을 눌렀을 때만 서버에 한 번 보낸다. 닫으면 점검창이 다시 보인다(새 내구도로)
        repairShoeId?.let { id ->
            val careStore = com.stepup.android.ui.screens.items.ShoeCareStore.shared
            val repairs by careStore.repair.collectAsStateWithLifecycle()
            val ownedShoes by viewModel.shoes.collectAsStateWithLifecycle()
            val repairShoe = equipped?.takeIf { it.id == id } ?: ownedShoes.firstOrNull { it.id == id }
            LaunchedEffect(id) {
                if (careStore.repair.value[id] == null) careStore.openRepair(id)
            }
            val closeRepair = {
                repairShoeId = null
                careStore.closeRepair(id)
            }
            // 러닝이 다시 켜졌거나 신발이 목록에서 사라졌으면 닫는다
            if (session.isActive) LaunchedEffect(Unit) { closeRepair() }
            if (repairShoe != null && !session.isActive) {
                com.stepup.android.ui.screens.items.ShoeRepairSheet(
                    shoe = repairShoe,
                    phase = repairs[id] ?: com.stepup.android.ui.screens.items.RepairPhase.Loading,
                    onConfirm = { careStore.confirmRepair(id) },
                    onRecheck = { careStore.recheckRepair(id) },
                    onReload = { careStore.reloadRepair(id) },
                    // 로그인 화면으로 — 돌아온 뒤 저절로 수리하지 않는다. 서버 설정이 없는 빌드는 로그인할 수 없다(버튼 없음)
                    onSignIn = if (!AppServices.serverEconomyOn) null else ({
                        startScope.launch { runCatching { com.stepup.android.ui.components.returnToSignIn() } }
                    }),
                    onClose = closeRepair,
                )
            } else if (repairShoe == null && ownedShoes.isNotEmpty()) {
                LaunchedEffect(Unit) { closeRepair() }
            }
        }
        // 3-2-1 을 시작한 순간의 러닝 종류로 끝까지 — 기록이 시작된 뒤 모습이 바뀌어도(챌린지로 묶임 등) 연출이 끊기지 않게
        val freeLaunch = rememberSaveable(countingDown) { countingDown && freeRunNow }
        if (countingDown && freeLaunch) {
            // 자유러닝 3·2·1·0 → StepUP! → 지도 펼침(2026-10-17 전달본). 러닝 기록은 누른 순간 한 번 시작하고(2026-11-26) 연출은 그 위에 다 보인다(2026-12-01)
            val refusals by com.stepup.android.core.AppServices.run.startRefusals.collectAsStateWithLifecycle()
            FreeRunStartSequence(
                sessionActive = session.isActive,
                startRefusals = refusals,
                onStartSession = {
                    // 앱이 화면에 있을 때만 불린다 — 서비스를 켜지 못하면(안드로이드의 제한 등) 시작하지 않은 것으로 거둔다
                    com.stepup.android.core.AppServices.runActive().value || runCatching { com.stepup.android.core.AppServices.run.start() }.isSuccess
                },
                onFinished = { countingDown = false },
                // 시작이 거절됐다 — 끝나지 않은 러닝 묻기 · 저장 공간 안내는 서비스 · 앱이 띄운다. 연출만 거두고 시작 전 화면으로
                onFailed = {
                    countingDown = false
                    AppServices.itemsRepository.clearPicks()
                },
                // 기록 전 뒤로 가기 — 이 러닝을 연 화면(시작 메뉴)으로 돌아간다(시안 R01 의 시작 취소와 같다)
                onCancel = {
                    countingDown = false
                    AppServices.itemsRepository.clearPicks()
                    onBack()
                },
            )
        } else if (countingDown) {
            // 챌린지 · 코스 · 다이어트도 누른 순간 기록을 켠다(2026-11-26 테스터 "누르자마자 측정되게") — 3-2-1 은 그 위에 보이기만 한다
            // (2026-12-01 사용자 "연출은 보여야"). 예전 3-2-1 은 다 센 뒤에 기록을 켜, 그 사이 화면을 끄거나 다른 러닝 앱으로 넘어가면
            // 기록이 시작되지 않았다
            val refusals by com.stepup.android.core.AppServices.run.startRefusals.collectAsStateWithLifecycle()
            var refusalsAtStart by rememberSaveable { mutableStateOf<Int?>(null) }
            val stop = {
                countingDown = false
                AppServices.itemsRepository.clearPicks()
            }
            LaunchedEffect(Unit) {
                if (refusalsAtStart != null) return@LaunchedEffect
                // 이미 달리는 러닝으로 돌아왔다(되살린 러닝) — 3-2-1 을 다시 보이지 않는다
                if (com.stepup.android.core.AppServices.runActive().value) {
                    countingDown = false
                    return@LaunchedEffect
                }
                refusalsAtStart = refusals
                if (runCatching { com.stepup.android.core.AppServices.run.start() }.isFailure) stop()
            }
            // 시작이 거절됐다(끝나지 않은 러닝 · 저장 공간) — 안내는 서비스 · 앱이 띄운다. 연출만 거둔다
            val refusedAt = refusalsAtStart
            if (refusedAt != null && refusals != refusedAt) LaunchedEffect(Unit) { stop() }
            val servicesOn = remember { locationServicesOn(context) }
            RunCountdown(
                courseName = course?.name,
                locationAllowed = locationAllowed,
                locationServicesOn = servicesOn,
                title = planTitle(plan),
                onDone = { countingDown = false },
            )
        }
    }

    // E03 — 러닝 상세 정보: 시간 · 거리 · 목표와 달성률(수정) · 예상 SUP(확인 중) · 선택한 코스 · 현재 속도 · 내구도
    if (showDetails) {
        val now = remember(session.elapsedSec, session.track.size, session.lastFlaggedAt) { com.stepup.android.domain.epochMillis() }
        val speedKmh = if (running && !session.gpsLost) currentSpeedKmh(session.track, now, session.lastFlaggedAt, session.movingAt) else null
        // 목표 칸은 이 러닝의 목표 — 챌린지(1km · 3km · 10분) · 코스 거리. 예전엔 늘 하루 목표(기본 5km)라 1km 챌린지에서
        // 본 화면은 "0.50 / 1km · 50%", 여기는 "5.0km · 10%"였다(2026-10-17 점검)
        val courseGoalKm = course?.distanceKm?.takeIf { courseRun && it > 0 }
        val detailsGoalKm = goal?.km ?: courseGoalKm ?: goalKm
        com.stepup.android.ui.components.RunSheet(onDismiss = { showDetails = false }) {
            RunDetailsContent(
                ui = RunDetailsUi(
                    time = formatDuration(session.elapsedSec),
                    // 자유 러닝은 GPS 거리만(걸음으로 셈한 거리를 쓰지 않는다)
                    km = if (freeRunNow) (freeDist as? FreeDistance.Km)?.let { "${com.stepup.android.domain.formatFixed((it.km).toDouble(), 2)}" } ?: "—" else liveKmText,
                    goalKm = detailsGoalKm,
                    goalSeconds = goal?.seconds,
                    goalEditable = goal == null && courseGoalKm == null,
                    goalFraction = goal?.fraction(session.elapsedSec, goalKmNow) ?: if (detailsGoalKm > 0) {
                        ((if (freeRunNow) (freeDist as? FreeDistance.Km)?.km ?: 0.0 else liveKm) / detailsGoalKm).toFloat().coerceIn(0f, 1f)
                    } else 0f,
                    // 자유 러닝에는 보상 칸을 두지 않는다(2026-10-14 v2)
                    // 크루 효율을 섞는 크루 러닝은 금액을 올린 뒤에 정한다 — 보상 칸을 두지 않는다(아래 까닭 줄이 규칙을 말한다)
                    estimate = if (freeRunNow || crewBlendRun) null else "+" + rewardAmount(estimate.points), courseName = course?.name,
                    speed = (if (freeRunNow) freeSpeed else speedKmh)?.let { "${com.stepup.android.domain.formatFixed((it).toDouble(), 1)}" } ?: "—",
                    durability = freeDurability?.toString() ?: "—",
                    // 자유 러닝은 측정 까닭만 — 적립 한도 · 부스터 · 크루 보너스 같은 보상 줄은 두지 않는다
                    reasons = if (freeRunNow) buildList {
                        if (freeVoid) add(com.stepup.android.ui.components.stringNow(Res.string.run_free_measure_invalid))
                        else if (session.flaggedSegments > 0) add(com.stepup.android.ui.components.stringNow(Res.string.run_flagged_body, session.flaggedSegments))
                    } else buildList {
                        if (session.flaggedSegments > 0) {
                            add(if (session.liveVerdict == RunVerdict.VOID) com.stepup.android.ui.components.stringNow(Res.string.run_void_body)
                            else com.stepup.android.ui.components.stringNow(Res.string.run_flagged_body, session.flaggedSegments))
                        }
                        // 크루 러닝은 크루 체력(0070) — 다 썼으면 그 뒤는 적립이 없다(기록은 계속). 개인 에너지는 그대로
                        when {
                            crewPoolRun -> add(com.stepup.android.ui.components.stringNow(if (crewEmpty) Res.string.run_crew_pool_empty else Res.string.run_crew_pool_on))
                            earnableSteps <= 0 -> add(com.stepup.android.ui.components.stringNow(Res.string.home_energy_empty))
                        }
                        if (xpBoosted) add(com.stepup.android.ui.components.stringNow(Res.string.run_boost_active))
                        when {
                            // 크루 효율을 섞으면 숫자 없이 — "함께 달린 인원은 기록을 올린 뒤 정해져요 · Lv +N%" · "효율은 내 신발 80% + 평균 20%"
                            crewBlendRun -> {
                                add(com.stepup.android.ui.components.stringNow(Res.string.tb_live_counting, com.stepup.android.domain.CrewRunMath.percent(crewLevelPct)))
                                val blend = shoeRules.together.blendShare
                                add(com.stepup.android.ui.components.stringNow(
                                    Res.string.tb_blend_note, com.stepup.android.domain.CrewRunMath.percent(1.0 - blend),
                                    com.stepup.android.domain.CrewRunMath.percent(blend),
                                ))
                            }
                            crewPoolRun -> add(com.stepup.android.ui.components.stringNow(
                                Res.string.run_crew_estimate_rule, com.stepup.android.domain.CrewRunMath.percent(crewBonusPct),
                                com.stepup.android.domain.CrewRunMath.percent(crewLevelPct),
                            ))
                            crewRunGroup -> add(com.stepup.android.ui.components.stringNow(Res.string.crew_lobby_done_today))
                            // 번개 · 옛 방 — 함께 달린 사람만 세는 규칙(0120)이면 인원은 올린 뒤 정해진다("+N%"를 미리 말하지 않는다)
                            session.partySize > 1 -> add(
                                if (shoeRules.together.forFlash().active) com.stepup.android.ui.components.stringNow(Res.string.tb_live_counting_plain)
                                else com.stepup.android.ui.components.stringNow(Res.string.crew_boost, RewardEconomy.partyBonusPercent(session.partySize)),
                            )
                        }
                    },
                ),
                // 목표 수정은 멈춘 뒤에(E02) — 적용 · 취소 뒤에도 멈춘 채로 둔다
                onEditGoal = {
                    showDetails = false
                    if (session.isActive && !session.isPaused && session.saveStatus == RunSaveStatus.IDLE) com.stepup.android.core.AppServices.run.pause()
                    goalEdit = goalKm
                },
                onCourse = {
                    showDetails = false
                    if (course != null && session.isActive) showFullMap = true else onOpenCourses()
                },
                onClose = { showDetails = false },
                extra = {
                    // 자유 러닝 — 저장하지 않고 종료는 멈춘 뒤 러닝 정보 안에(종료 확인창을 뺐다, UI 최종 통합안)
                    if (freeRunNow && canAskEnd && session.isPaused && com.stepup.android.core.AppServices.run.canDiscard(session) && !party.isActive) {
                        TextButton(
                            onClick = { showDetails = false; discardDialog = true },
                            modifier = Modifier.fillMaxWidth().testTag("run-details-discard"),
                        ) {
                            Text(stringResource(Res.string.run_discard_from_details), color = com.stepup.android.ui.components.StepUpUi.colors.live)
                        }
                    }
                    if (com.stepup.android.core.AppBuild.TEST_TOOLS) {
                        TextButton(onClick = { viewModel.simulateSteps(100) }) {
                            Text(stringResource(Res.string.run_simulate), color = tone.muted)
                        }
                    }
                },
            )
        }
    }

    // E02 — 러닝 목표 수정. 바꾼 값은 적용할 때만 남고, 적용 · 취소 · 닫기 모두 멈춘 채로 돌아간다
    goalEdit?.let { pendingGoal ->
        com.stepup.android.ui.components.RunSheet(onDismiss = { goalEdit = null }) {
            GoalEditContent(
                km = pendingGoal,
                onMinus = { goalEdit = (pendingGoal - 0.5).coerceAtLeast(1.0) },
                onPlus = { goalEdit = (pendingGoal + 0.5).coerceAtMost(42.0) },
                onApply = {
                    viewModel.setGoalKm(pendingGoal)
                    goalEdit = null
                },
                onCancel = { goalEdit = null },
            )
        }
    }

    // L04 — 위치 신호가 약해요. 시간은 계속 기록하고, 끊긴 구간의 거리는 더하지 않는다
    if (gpsLostSheet && session.isActive) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { gpsLostSheet = false }, modifier = Modifier.testTag("run-gps-lost")) {
            GpsLostContent(
                onRetry = {
                    gpsLostSheet = false
                    if (!session.locationOn) ExternalIntents.openLocationSettings()
                },
                onTimeOnly = { gpsLostSheet = false },
            )
        }
    }

    // K05 — 코스에서 벗어났어요. K08 — 자유 러닝으로 바꿀까요?(코스 안내만 끈다)
    if (courseOffSheet && session.isActive) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { courseOffSheet = false }) {
            CourseOffContent(
                onMap = { courseOffSheet = false; showFullMap = true },
                onFree = { courseOffSheet = false; courseFreeSheet = true },
            )
        }
    }
    if (courseFreeSheet && session.isActive) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { courseFreeSheet = false }) {
            CourseFreeContent(
                onSwitch = {
                    courseFreeSheet = false
                    viewModel.clearCourse()
                },
                onCancel = { courseFreeSheet = false },
            )
        }
    }

    // CR10 — 함께 달리는 사람(거리를 보이기로 한 사람만 수, 나머지는 비공개)
    // 달리는 중에 바꾼 위치 공유도 대기실처럼 기억한다 — 다음 방에서도 이 값으로 시작한다
    val shareScope = androidx.compose.runtime.rememberCoroutineScope()
    val setShare: (Boolean) -> Unit = { on ->
        AppServices.crewRepository.setMyShare(on)
        shareScope.launch { AppServices.userPrefs.setPartyShareLocation(on) }
    }
    if (togetherSheet && crewRun && session.isActive && crewLinkNow == CrewLink.Linked) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { togetherSheet = false }) {
            CrewTogetherSheetContent(
                members = party.members, myKm = if (timeOnly) null else liveKm, myPaused = session.isPaused, myShare = party.myShare,
                onShare = setShare, onClose = { togetherSheet = false },
            )
        }
    } else if (togetherSheet && together && !crewRun) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { togetherSheet = false }) {
            TogetherSheetContent(
                members = party.members, myKm = liveKm, myPaused = session.isPaused, myShare = party.myShare,
                onShare = setShare, onClose = { togetherSheet = false },
            )
        }
    }

    if (saveFailedDialog && session.saveStatus == RunSaveStatus.FAILED && !freeRunNow) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { saveFailedDialog = false }, modifier = Modifier.testTag("run-save-failed-dialog")) {
            SaveFailedContent(
                onRetry = {
                    saveFailedDialog = false
                    com.stepup.android.core.AppServices.run.stop()
                },
                onReview = { saveFailedDialog = false },
            )
        }
    }

    // 04 — 자유 러닝: 러닝을 마칠까요? 저장하고 종료 · 계속 달리기 · 저장하지 않고 종료. 닫으면 멈춘 채로 둔다
    if (confirmStop && canAskEnd && freeRunNow) {
        com.stepup.android.ui.components.RunSheet(
            onDismiss = { confirmStop = false }, modifier = Modifier.testTag("run-end-dialog"), showClose = false,
        ) {
            FreeFinishSheetContent(
                time = formatDuration(session.elapsedSec), distance = freeDist,
                onSave = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.stop()
                },
                onContinue = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.resume()
                },
                onDiscard = if (com.stepup.android.core.AppServices.run.canDiscard(session) && !party.isActive) {
                    {
                        confirmStop = false
                        discardDialog = true
                    }
                } else null,
            )
        }
    }
    // 크루 러닝 안내(0071) — 러닝마다 한 번씩: 출발 2분 뒤 인원 보너스 판정 · 공용 체력 20% 아래 · 다른 참가자가 모두 끝내 자동 종료
    var crewBonusSeen by rememberSaveable(session.startedAt) { mutableStateOf(false) }
    var crewLowSeen by rememberSaveable(session.startedAt) { mutableStateOf(false) }
    var crewAloneSeen by rememberSaveable { mutableStateOf(0L) }
    crewNow?.let { live ->
        val decided = live.bonus.status != com.stepup.android.domain.CrewBonusStatus.PENDING
        if (session.isActive && decided && !crewBonusSeen && !confirmStop) {
            CrewBonusSheet(
                count = live.bonus.count, started = live.participants, bonusPct = live.bonus.pct,
                level = live.crewLevel, levelPct = live.levelPct, nearM = crewRunRoomNow?.rules?.nearM ?: com.stepup.android.domain.CrewRunMath.NEAR_M,
                onClose = { crewBonusSeen = true },
            )
        } else if (session.isActive && (crewBonusSeen || !decided) && !crewLowSeen && !confirmStop && live.pool?.low == true &&
            live.earning != com.stepup.android.domain.CrewEarning.POOL_EMPTY
        ) {
            CrewLowSheet(
                com.stepup.android.domain.CrewRunMath.amount(live.pool!!.remaining), com.stepup.android.domain.CrewRunMath.amount(live.pool!!.total),
                onClose = { crewLowSeen = true },
            )
        }
    }
    // 서버가 나를 끝냈다(마지막 한 사람) — 러닝은 저장되어 결과로 간다. 결과 위에 한 번 알린다
    crewLiveAll?.takeIf { it.endedAlone && !session.isActive && session.lastStartedAt > 0 && crewAloneSeen != session.lastStartedAt &&
        it.startedAtMs != null && kotlin.math.abs(it.startedAtMs!! - session.lastStartedAt) < CREW_LIVE_MATCH_MS
    }?.let {
        CrewAloneSheet(
            distance = "${com.stepup.android.domain.formatFixed((finishKm(session)).toDouble(), 2)}", time = formatDuration(session.lastElapsedSec),
            onClose = { crewAloneSeen = session.lastStartedAt },
        )
    }
    // CR12 — 크루 달리기: 내 러닝을 마칠까요? 진행자가 마치면 방이 닫힌다(서버) — 역할마다 실제로 일어나는 일만 적는다
    if (confirmStop && canAskEnd && crewRun) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { confirmStop = false }, modifier = Modifier.testTag("run-end-dialog")) {
            CrewFinishSheetContent(
                crewRunOnce = crewPoolRun,
                // 끝나지 않은 사람이 나와 한 사람뿐이면 내가 마칠 때 그 사람의 크루 러닝도 끝난다 — 그렇게 적는다
                endsOther = crewEndsOther(crewNow),
                end = crewEnd(party, crewLinkNow),
                distance = liveKmText, time = formatDuration(session.elapsedSec), pace = crewPace,
                onSave = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.stop()
                },
                onContinue = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.resume()
                },
                // 방에 들어가 있으면(혼자여도) 저장하고 마친다 — 서비스도 같은 까닭으로 거절한다
                onDiscard = if (com.stepup.android.core.AppServices.run.canDiscard(session) && !party.isActive) {
                    {
                        confirmStop = false
                        discardDialog = true
                    }
                } else null,
            )
        }
    }
    // R04 — 러닝을 마칠까요? 저장하고 마치기 · 계속 달리기 · 기록 없이 끝내기. 닫으면 멈춘 채로 둔다
    if (confirmStop && canAskEnd && !freeRunNow && !crewRun) {
        val partyOpen = party.isActive
        com.stepup.android.ui.components.RunSheet(onDismiss = { confirmStop = false }, modifier = Modifier.testTag("run-end-dialog")) {
            FinishSheetContent(
                time = minSecText(session.elapsedSec), km = liveKmText,
                onSave = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.stop()
                },
                onContinue = {
                    confirmStop = false
                    com.stepup.android.core.AppServices.run.resume()
                },
                // 모임 러닝(방에 들어가 있으면 혼자여도)은 저장하고 마친다 — 서비스도 같은 까닭으로 거절한다
                onDiscard = if (com.stepup.android.core.AppServices.run.canDiscard(session) && !partyOpen) {
                    {
                        confirmStop = false
                        discardDialog = true
                    }
                } else null,
                title = stringResource(if (flashRun) Res.string.run_crew_finish_title else Res.string.run_finish_title),
                note = if (flashRun) stringResource(Res.string.run_crew_finish_note) else stringResource(Res.string.run_finish_note),
                saveLabel = stringResource(if (flashRun) Res.string.run_crew_finish_save else Res.string.run_save_finish),
            )
        }
    }

    // 05 — 자유 러닝: 저장하지 않고 종료할까요? 돌아가기 · 바깥 · 뒤로는 04 로(러닝은 멈춘 채)
    if (discardDialog && canAskEnd && !discarding && freeRunNow) {
        com.stepup.android.ui.components.RunSheet(
            onDismiss = { discardDialog = false }, modifier = Modifier.testTag("run-discard-dialog"), showClose = false,
        ) {
            FreeDiscardSheetContent(
                time = formatDuration(session.elapsedSec), distance = freeDist,
                onDiscard = {
                    discardDialog = false
                    discardFailedBand = false
                    discarding = true
                    com.stepup.android.core.AppServices.run.discard()
                },
                // 돌아가면 멈춘 러닝 화면으로(마칠지 묻는 창은 없다)
                onCancel = { discardDialog = false },
            )
        }
    }
    // R07 — 저장 없이 끝낼까요? 취소 · 바깥 · 뒤로는 마칠까요(R04)로 돌아간다(러닝은 멈춘 채)
    if (discardDialog && canAskEnd && !discarding && !freeRunNow) {
        com.stepup.android.ui.components.RunSheet(
            onDismiss = { discardDialog = false; confirmStop = true }, modifier = Modifier.testTag("run-discard-dialog"),
        ) {
            DiscardSheetContent(
                time = minSecText(session.elapsedSec), km = liveKmText,
                onDiscard = {
                    discardDialog = false
                    // "코스 만들기"로 시작한 러닝이면 녹화도 그만둔다 — 다음 러닝이 녹화로 이어지지 않게
                    if (recordingCourse) viewModel.cancelRecording()
                    discarding = true
                    com.stepup.android.core.AppServices.run.discard()
                },
                onCancel = { discardDialog = false; confirmStop = true },
            )
        }
    }

    // C01 — 목표를 달성했어요. 계속 달리면 기록은 이어진다(달성 안내는 한 번만)
    if (showGoalReached && session.isActive && session.saveStatus == RunSaveStatus.IDLE && goal != null) {
        com.stepup.android.ui.components.RunDialog(onDismiss = { showGoalReached = false }, modifier = Modifier.testTag("run-goal-reached")) {
            GoalReachedContent(
                goalShort = goalShort(goal),
                onSave = {
                    showGoalReached = false
                    com.stepup.android.core.AppServices.run.stop()
                },
                onMore = { showGoalReached = false },
            )
        }
    }

    // R06 — 저장한 이 기록을 지울까요? 실패하면 결과에 남기고 까닭을 적는다(H16)
    if (deleteSheet && finishing) {
        val scope = androidx.compose.runtime.rememberCoroutineScope()
        val subject = stringResource(
            Res.string.run_delete_subject,
            kotlin.time.Instant.fromEpochMilliseconds(session.lastStartedAt).toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault()).date
                .formatPattern(stringResource(Res.string.date_month_day), androidx.compose.ui.text.intl.Locale.current.language),
            // 자유 러닝은 GPS 거리만(없으면 "—") — 걸음으로 셈한 거리를 적지 않는다
            if (freeRunResult) freeResultKm(session.lastGpsKm)?.let { "${com.stepup.android.domain.formatFixed((it).toDouble(), 2)}" } ?: "—" else "${com.stepup.android.domain.formatFixed((finishKm(session)).toDouble(), 2)}",
            minSecText(session.lastElapsedSec),
        )
        val uploadingText = stringResource(Res.string.run_delete_uploading)
        val keptText = stringResource(Res.string.run_delete_kept)
        com.stepup.android.ui.components.RunSheet(
            onDismiss = { if (!deleting) deleteSheet = false }, dismissible = !deleting, modifier = Modifier.testTag("run-delete-sheet"),
        ) {
            DeleteSheetContent(
                subject = subject, busy = deleting,
                onDelete = {
                    deleting = true
                    scope.launch {
                        val records = AppServices.runRecordsRepository
                        val outcome = runCatching {
                            records.idForStart(session.lastStartedAt)?.let { records.delete(it) }
                                ?: com.stepup.android.data.repo.RecordDeletion.Missing
                        }.getOrNull()
                        // 지우기는 다른 스레드에서 끝날 수 있다 — 화면 상태 · 기록 화면 이동은 메인에서
                        kotlinx.coroutines.withContext(Dispatchers.Main.immediate) {
                            deleting = false
                            deleteSheet = false
                            when (outcome) {
                                com.stepup.android.data.repo.RecordDeletion.Deleted,
                                com.stepup.android.data.repo.RecordDeletion.Missing -> {
                                    viewModel.clearReward()
                                    onOpenRecords()
                                }
                                com.stepup.android.data.repo.RecordDeletion.Uploading -> deleteFailed = uploadingText
                                null -> deleteFailed = keptText
                            }
                        }
                    }
                },
                onCancel = { deleteSheet = false },
            )
        }
    }

    // 보상이 없는 이유(E08 자세히 보기) — 결과 카드와 같은 한 줄(서버 까닭이 있으면 그것, 모르면 기본 글)
    if (voidReason && finishing) {
        com.stepup.android.ui.components.RunSheet(onDismiss = { voidReason = false }, modifier = Modifier.testTag("run-void-sheet")) {
            com.stepup.android.ui.components.RunSheetText(stringResource(Res.string.run_void_sheet_title), body = voidText)
            Spacer(Modifier.height(20.dp))
            com.stepup.android.ui.components.RunButton(stringResource(Res.string.run_close), { voidReason = false })
        }
    }

    if (readyToSaveCourse) {
        SaveCourseDialog(
            track = recordedTrack,
            elapsedSec = session.lastElapsedSec,
            onSave = viewModel::saveRecordedCourse,
            onDismiss = viewModel::cancelRecording,
        )
    }
}

/** 코스에서 벗어났다고 볼 거리(m)와 시간(ms) — 화면 안내용(서버 판정과 별개) */
private const val OFF_COURSE_METERS = 60.0

/** 크루 러닝 예상 — 개인 에너지로 막지 않는다(크루 체력 몫 시간만 막는다) */
private const val CREW_RUN_NO_ENERGY_LIMIT = 1e9

/** 서버의 크루 러닝 출발 시각과 이 폰의 러닝 시작이 이만큼 안이면 같은 러닝으로 본다(카운트다운 · 시계 차이) */
private const val CREW_LIVE_MATCH_MS = 10 * 60_000L
private const val OFF_COURSE_MS = 15_000L

/** 크루 러닝 결과의 보상 줄을 못 읽었을 때 다시 읽는 간격(처음 · 최대)과 그만둘 때까지의 시간 */
private const val CREW_OUTCOME_RETRY_FIRST_MS = 3_000L
private const val CREW_OUTCOME_RETRY_MAX_MS = 60_000L
private const val CREW_OUTCOME_RETRY_FOR_MS = 5 * 60_000L

/** 함께 달린 보너스가 더해질 수 있는 동안(0120) 결과를 보고 있으면 다시 읽는 간격 */
private const val CREW_OUTCOME_TOGETHER_REFRESH_MS = 60_000L

/** "12분 30초" — 마칠까요 · 기록 없이 끝낼까요 · 삭제 확인의 한 줄 */
@Composable
private fun minSecText(totalSec: Long): String =
    stringResource(Res.string.run_min_sec, (totalSec / 60).toInt(), (totalSec % 60).toInt())

/** 챌린지 짧은 이름 — "10분" · "1km" · "3km" */
@Composable
private fun goalShort(goal: com.stepup.android.domain.RunGoal): String = stringResource(when (goal) {
    com.stepup.android.domain.RunGoal.TEN_MIN -> Res.string.run_short_10min
    com.stepup.android.domain.RunGoal.ONE_KM -> Res.string.run_short_1km
    com.stepup.android.domain.RunGoal.THREE_KM -> Res.string.run_short_3km
})


/**
 * 러닝 중 화면의 내용 — 계획(자유 · 챌린지 · 코스 · 다이어트 · 크루)과 지금 값으로 제목 · 상태 · 큰 수 · 막대를 정한다.
 */
@Composable
private fun liveRunUi(
    plan: RunPlan,
    diet: DietRoutine?,
    dietPos: DietRoutine.Position?,
    goal: com.stepup.android.domain.RunGoal?,
    goalReached: Boolean,
    elapsedSec: Long,
    km: Double,
    paused: Boolean,
    timeOnly: Boolean,
    gps: GpsBadge,
    distance: RunStat,
    pace: RunStat,
    courseName: String?,
    courseKm: Double?,
    crewName: String?,
    active: Boolean,
    /** 모임 러닝의 이름표 — 번개러닝은 "번개러닝"(크루 달리기라고 적지 않는다). null 이면 "크루 달리기" */
    partyLabel: String? = null,
    /** 마칠지 묻는 중(R04 · R07) — 뒤 화면은 이번 러닝 이름 · 왼쪽 "일시정지" 알약 그대로 */
    asking: Boolean = false,
): LiveRunUi {
    val pauseLabel = stringResource(Res.string.run_pause)
    val resumeLabel = stringResource(Res.string.run_resume)
    val primaryLabel = when {
        !active -> stringResource(Res.string.home_start_run)
        paused -> resumeLabel
        else -> pauseLabel
    }
    val primaryIcon = if (active && !paused) Icons.Filled.Pause else Icons.Filled.PlayArrow
    val finish = stringResource(if (crewName != null) Res.string.run_finish_mine else Res.string.run_finish_run)
    val status = when {
        paused && asking -> stringResource(Res.string.run_paused_title)
        paused -> stringResource(Res.string.run_status_paused)
        timeOnly -> stringResource(Res.string.run_status_no_gps)
        goal != null -> stringResource(Res.string.run_status_challenge)
        courseName != null -> stringResource(Res.string.run_status_course)
        else -> stringResource(Res.string.run_status_recording)
    }
    val time = formatDuration(elapsedSec)
    val timeLabel = stringResource(Res.string.run_label_time)
    return when {
        diet != null && dietPos != null -> {
            val seg = dietPos.segment
            val upcoming = diet.next(dietPos.index)
            val kindWord = stringResource(if (seg.kind == DietSegmentKind.RUN) Res.string.run_diet_kind_run else Res.string.run_diet_kind_walk)
            LiveRunUi(
                title = stringResource(Res.string.runflow_diet),
                subtitle = if (paused) stringResource(Res.string.run_paused_title) else when (seg.kind) {
                    DietSegmentKind.WARMUP -> stringResource(Res.string.run_diet_warmup_part)
                    DietSegmentKind.COOLDOWN -> stringResource(Res.string.run_diet_last_part)
                    DietSegmentKind.RUN -> stringResource(Res.string.run_diet_round_run, seg.round, diet.rounds)
                    DietSegmentKind.WALK -> stringResource(Res.string.run_diet_round_walk, seg.round, diet.rounds)
                },
                paused = paused, status = status, gps = gps,
                hero = LiveHero.Clock(
                    label = if (paused) stringResource(Res.string.run_diet_paused_left, kindWord) else stringResource(when (seg.kind) {
                        DietSegmentKind.WARMUP -> Res.string.run_diet_seg_warmup
                        DietSegmentKind.RUN -> Res.string.run_diet_seg_run
                        DietSegmentKind.WALK -> Res.string.run_diet_seg_walk
                        DietSegmentKind.COOLDOWN -> Res.string.run_diet_seg_cooldown
                    }),
                    value = formatDuration(dietPos.remainingSec),
                    caption = when {
                        // D12 — 어느 구간에서 멈췄는지와, 다시 시작하면 그 구간부터 이어진다는 것
                        paused -> listOf(
                            when (seg.kind) {
                                DietSegmentKind.WARMUP -> stringResource(Res.string.run_diet_warmup_part)
                                DietSegmentKind.COOLDOWN -> stringResource(Res.string.run_diet_last_part)
                                DietSegmentKind.RUN -> stringResource(Res.string.run_diet_paused_run_part, seg.round, diet.rounds)
                                DietSegmentKind.WALK -> stringResource(Res.string.run_diet_paused_walk_part, seg.round, diet.rounds)
                            },
                            stringResource(Res.string.run_diet_paused_note),
                        ).joinToString("\n")
                        seg.kind == DietSegmentKind.RUN -> stringResource(Res.string.run_diet_run_hint)
                        else -> stringResource(Res.string.run_diet_left)
                    },
                    accentLabel = true,
                ),
                stats = listOf(
                    RunStat(stringResource(Res.string.run_diet_total), time, "/ " + formatDuration(diet.totalSec)),
                    RunStat(stringResource(Res.string.run_diet_moved), distance.value, "km", caption = distance.caption),
                ),
                meter = (elapsedSec.toFloat() / diet.totalSec).coerceIn(0f, 1f),
                next = if (paused) null else upcoming?.let {
                    stringResource(Res.string.run_diet_next_value, stringResource(Res.string.run_diet_min, (it.seconds / 60).toInt()),
                        stringResource(if (it.kind == DietSegmentKind.RUN) Res.string.run_diet_kind_run else Res.string.run_diet_kind_walk))
                } ?: stringResource(Res.string.run_diet_next_finish),
                primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish, dietLayout = true,
                // 구간 이름이 상태 알약 자리를 맡는다(시안 D07~D12) — 위치 문제는 아래 안내 띠로 알린다
                showStatus = false,
            )
        }
        goal != null && goal.isDistance -> {
            val target = goal.km ?: 1.0
            val left = (target - km).coerceAtLeast(0.0)
            LiveRunUi(
                title = challengeTitle(goal), subtitle = if (paused) stringResource(Res.string.run_paused_title) else null,
                paused = paused, status = status, gps = gps,
                hero = LiveHero.Distance(stringResource(Res.string.run_label_run_distance), "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}",
                    "km " + stringResource(Res.string.run_goal_of, "${com.stepup.android.domain.formatFixed((target).toDouble(), 0)}km")),
                stats = listOf(RunStat(stringResource(Res.string.run_label_elapsed), time), pace),
                meter = goal.fraction(elapsedSec, km), meterInside = "${(goal.fraction(elapsedSec, km) * 100).toInt()}%",
                meterCaption = if (goalReached) stringResource(Res.string.runflow_goal_reached_title)
                    else if (left < 1.0) stringResource(Res.string.run_goal_left_m, (left * 1000).toInt())
                    else stringResource(Res.string.run_goal_left_km, "${com.stepup.android.domain.formatFixed((left).toDouble(), 2)}"),
                primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish,
            )
        }
        goal != null -> {
            val left = ((goal.seconds ?: 0L) - elapsedSec).coerceAtLeast(0L)
            LiveRunUi(
                title = challengeTitle(goal), subtitle = if (paused) stringResource(Res.string.run_paused_title) else null,
                paused = paused, status = status, gps = gps,
                hero = LiveHero.Clock(stringResource(Res.string.run_label_elapsed), time),
                stats = listOf(distance, pace),
                meter = goal.fraction(elapsedSec, km), meterInside = "${(goal.fraction(elapsedSec, km) * 100).toInt()}%",
                meterCaption = if (goalReached) stringResource(Res.string.runflow_goal_reached_title)
                    else stringResource(Res.string.run_goal_left_time, formatDurationWords(left)),
                primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish,
            )
        }
        crewName != null -> LiveRunUi(
            title = if (paused) stringResource(Res.string.run_my_pause_title) else partyLabel ?: stringResource(Res.string.run_crew_title),
            subtitle = crewName.ifBlank { null },
            paused = paused, status = status, gps = gps,
            hero = LiveHero.Clock(timeLabel, time),
            stats = listOf(distance, pace),
            primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish,
        )
        courseName != null -> LiveRunUi(
            title = stringResource(Res.string.run_course_title), subtitle = courseName,
            paused = paused, status = status, gps = gps,
            hero = LiveHero.Clock(timeLabel, time, caption = if (paused) stringResource(Res.string.run_paused_caption) else null),
            stats = listOf(distance, pace),
            meter = courseKm?.takeIf { it > 0 }?.let { (km / it).toFloat().coerceIn(0f, 1f) },
            meterCaption = courseKm?.let { "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)} / ${com.stepup.android.domain.formatFixed((it).toDouble(), 2)} km" },
            primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish,
        )
        else -> LiveRunUi(
            title = if (paused && !asking) stringResource(Res.string.run_paused_title) else planTitle(plan),
            paused = paused, status = status, gps = gps,
            hero = LiveHero.Clock(timeLabel, time, caption = if (paused && !asking) stringResource(Res.string.run_paused_caption) else null),
            stats = listOf(distance, pace),
            primaryLabel = primaryLabel, primaryIcon = primaryIcon, finishLabel = finish,
        )
    }.let { if (asking) it.copy(pillCentered = false) else it }
}

/** 준비 / 러닝 중 / 일시정지 — 러닝 중엔 볼트 점이 호흡한다. */
@Composable
private fun StatusChip(isActive: Boolean, isPaused: Boolean) {
    val running = isActive && !isPaused
    val pulse = breathing()
    val label = when {
        !isActive -> stringResource(Res.string.run_ready)
        isPaused -> stringResource(Res.string.run_paused)
        else -> stringResource(Res.string.run_live)
    }
    val accent = if (running) Volt else Silver
    Row(
        modifier = Modifier
            .background(
                if (running) Volt.copy(alpha = 0.10f) else CarbonHigh,
                RoundedCornerShape(50),
            )
            .border(
                1.dp,
                if (running) Volt.copy(alpha = 0.35f) else Color.Transparent,
                RoundedCornerShape(50),
            )
            .padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(6.dp)
                .alpha(if (running) 0.45f + pulse * 0.55f else 0.7f)
                .background(accent, CircleShape),
        )
        Spacer(Modifier.width(7.dp))
        Text(
            text = label,
            color = accent,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = 1.sp,
        )
    }
}

/** 지표 그리드 셀 — 아이콘+라벨 / 큰 값+단위 / (선택) 존 칩 / 얇은 게이지 */
@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun MetricCell(
    icon: ImageVector,
    label: String,
    value: String,
    fraction: Float,
    unit: String? = null,
    chip: String? = null,
    chipColor: Color = Volt,
) {
    Column(
        modifier = Modifier.fillMaxWidth(if (LocalDensity.current.fontScale > 1.2f) 1f else 0.48f),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = Slate,
                modifier = Modifier.size(16.dp),
            )
            Text(
                text = label,
                fontSize = 12.sp,
                color = Slate,
            )
        }
        FlowRow(
            verticalArrangement = Arrangement.spacedBy(2.dp),
            horizontalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Text(
                text = value,
                fontFamily = com.stepup.android.ui.theme.StepUpFonts.numbers,
                fontSize = 17.sp,
                fontWeight = FontWeight.ExtraBold,
                letterSpacing = (-0.3).sp,
                color = Snow,
            )
            if (unit != null) {
                Text(
                    text = unit,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = Volt,
                    modifier = Modifier.padding(bottom = 2.dp),
                )
            }
        }
        if (chip != null) {
            Box(
                modifier = Modifier
                    .border(1.dp, chipColor.copy(alpha = 0.45f), RoundedCornerShape(50))
                    .padding(horizontal = 7.dp, vertical = 2.dp),
            ) {
                Text(
                    text = chip,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = chipColor,
                )
            }
        }
        BarMeter(fraction = fraction, height = 3.dp)
    }
}

/** Lap measurements; heart rate remains unavailable until actually measured. */
@Composable
private fun LapRow(
    index: Int,
    km: Double,
    paceSec: Long,
    bpm: Int,
    highlight: Boolean,
    dimmed: Boolean = false,
) {
    val main = when {
        highlight -> Volt
        dimmed -> Slate
        else -> Silver
    }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "${index}",
            fontFamily = com.stepup.android.ui.theme.StepUpFonts.numbers,
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            color = if (highlight) Volt else Slate,
            modifier = Modifier.width(18.dp),
        )
        Text(
            text = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}",
            fontFamily = com.stepup.android.ui.theme.StepUpFonts.numbers,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = main,
            maxLines = 1,
            modifier = Modifier.weight(1f),
        )
        Text(
            text = if (paceSec > 0) formatPace(paceSec) else "—",
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = main,
            maxLines = 1,
            modifier = Modifier.weight(1.2f),
        )
        Text(
            text = if (bpm > 0) "${bpm} bpm" else "—",
            fontSize = 10.sp,
            color = if (highlight) Volt else Slate,
            maxLines = 1,
        )
    }
}

/** 랩 스플릿 페이스 폴리라인 — 빠를수록 위쪽. 데이터 2개 미만이면 기준선만 그린다. */
@Composable
private fun PaceChart(paces: List<Long>, modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val valid = paces.filter { it > 0 }
        if (valid.size < 2) {
            drawLine(
                color = Snow.copy(alpha = 0.12f),
                start = Offset(0f, size.height * 0.55f),
                end = Offset(size.width, size.height * 0.55f),
                strokeWidth = 2f,
            )
            return@Canvas
        }
        val minP = valid.min().toFloat()
        val maxP = valid.max().toFloat()
        val span = (maxP - minP).coerceAtLeast(1f)
        val inset = 5f
        fun pointAt(i: Int): Offset {
            val x = inset + (size.width - inset * 2) * i / (valid.size - 1)
            // 초/km가 작을수록(빠를수록) 위로
            val y = size.height * (0.12f + 0.72f * ((valid[i] - minP) / span))
            return Offset(x, y)
        }
        val line = Path()
        for (i in valid.indices) {
            val p = pointAt(i)
            if (i == 0) line.moveTo(p.x, p.y) else line.lineTo(p.x, p.y)
        }
        val fill = Path().apply {
            addPath(line)
            lineTo(pointAt(valid.size - 1).x, size.height)
            lineTo(inset, size.height)
            close()
        }
        drawPath(fill, StopBrush.verticalGradient(listOf(Volt.copy(alpha = 0.22f), Color.Transparent)))
        drawPath(line, Volt, style = Stroke(width = 2.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawCircle(Volt, radius = 3.5f, center = pointAt(valid.size - 1))
    }
}


/** GhostButton 톤의 랩 기록 버튼 — 깃발 아이콘 포함 */
@Composable
private fun LapButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val shape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .height(44.dp)
            .clip(shape)
            .background(Volt.copy(alpha = if (enabled) 0.08f else 0.03f), shape)
            .border(1.dp, Volt.copy(alpha = if (enabled) 0.45f else 0.15f), shape)
            .feedbackClickable(enabled = enabled, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        Icon(
            imageVector = Icons.Filled.Flag,
            contentDescription = null,
            tint = if (enabled) Volt else Slate,
            modifier = Modifier.size(14.dp),
        )
        Spacer(Modifier.width(5.dp))
        Text(
            text = text,
            color = if (enabled) Volt else Slate,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
        )
    }
}

/** 목표 거리 스테퍼 (− / +) */
@Composable
private fun StepperButton(text: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(56.dp)
            .clip(CircleShape)
            .background(CarbonHigh, CircleShape)
            .border(1.dp, Edge, CircleShape)
            .feedbackClickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            fontSize = 24.sp,
            fontWeight = FontWeight.Bold,
            color = Volt,
        )
    }
}

/** 누적 랩 스냅샷 → 구간 리스트 (직전 랩과의 차) */
private fun lapSegments(laps: List<RunLap>): List<LapSegment> {
    var prevKm = 0.0
    var prevSec = 0L
    return laps.map { lap ->
        val dKm = lap.km - prevKm
        val dSec = lap.splitSec - prevSec
        prevKm = lap.km
        prevSec = lap.splitSec
        LapSegment(
            index = lap.index,
            km = dKm,
            sec = dSec,
            paceSec = if (dKm >= 0.001 && dSec > 0) (dSec / dKm).toLong() else 0L,
        )
    }
}



/** 페이스 게이지 정규화 — 15'00"/km ≈ 0, 5'00"/km ≈ 1 */
private fun paceFraction(secPerKm: Long?): Float =
    if (secPerKm == null || secPerKm <= 0) 0f else ((900f - secPerKm) / 600f).coerceIn(0f, 1f)

/** 달리는 중 3판의 값 — 화면(RunV3Live) · 도착이 읽는다 */
private class RunV3Prep(
    val ui: RunV3Ui?,
    val bandAction: (() -> Unit)?,
    val linked: Boolean,
    val me: com.stepup.android.data.repo.PartyMember?,
    val others: List<com.stepup.android.data.repo.PartyMember>,
    val myKm: Double?,
)

/**
 * 달리는 중 3판(2026-12-01 run-01 ~ run-04) — 번개 · 크루(만나서 · 랜선) · 혼자 러닝이 같은 틀(RunV3Live). 값은 러닝 화면이 이미 쥔
 * 러닝 · 방 상태 그대로(셈 · 서버로 보내는 것은 그대로다). 저장 중 · 저장 실패 · 시작 전 · 지우기 실패는 예전 화면이 맡는다(ui 가 null)
 */
@Composable
private fun runV3Prep(
    session: WalkSessionState,
    party: com.stepup.android.data.repo.PartyState,
    crewRun: Boolean,
    flashRun: Boolean,
    freeRunNow: Boolean,
    discardFailedBand: Boolean,
    crewLinkNow: CrewLink,
    together: Boolean,
    showOthers: Boolean,
    timeOnly: Boolean,
    liveKm: Double,
    goalKm: Double,
    freeDist: FreeDistance,
    freeGpsKm: Double?,
    crewAloneLeft: Int?,
    freeBandNow: FreeBand,
    overspeedLeft: Int,
    crewLiveUi: CrewLiveUi,
    shoeRules: com.stepup.android.domain.ShoeRules,
    crewTitle: String,
    runCrewId: String,
    liveKmText: String,
    crewPace: String,
    equipped: com.stepup.android.domain.Sneaker?,
    freeDurability: Int?,
): RunV3Prep {
    val context = LocalContext.current
    val v3Linked = crewLinkNow == CrewLink.Linked
    val v3Mode: RunV3Mode? = when {
        !session.isActive || session.saveStatus != RunSaveStatus.IDLE -> null
        crewRun -> if (v3Linked && party.roomMode == com.stepup.android.domain.RoomMode.TOGETHER) RunV3Mode.CrewMeet else RunV3Mode.CrewRemote
        flashRun -> RunV3Mode.Flash
        freeRunNow && !(discardFailedBand && session.isPaused) -> RunV3Mode.Solo
        else -> null
    }
    val v3MyKm: Double? = if (timeOnly) null else liveKm
    val v3Me = party.members.firstOrNull { it.isMe }.takeIf { together || (crewRun && v3Linked) }
    val v3Others = when {
        crewRun -> if (v3Linked) party.members.filter { !it.isMe } else emptyList()
        showOthers -> party.members.filter { !it.isMe }
        else -> emptyList()
    }
    // 번개 — 대기실에서 고른 내 거리(0132), 없으면 방의 코스 · 내 목표. 크루 랜선 — 같은 목표(방의 코스 · 내 목표). 크루 만나서 — 코스
    val v3MyGoal: Double = v3Me?.goalKm?.toDouble() ?: party.course?.km?.takeIf { it > 0 } ?: goalKm
    val v3Shared: Double = party.course?.km?.takeIf { it > 0 } ?: v3Me?.goalKm?.toDouble() ?: goalKm
    val v3Track: RunV3Track = when (v3Mode) {
        RunV3Mode.Flash -> RunV3Track.Goals(
            runners = listOf(RunV3Runner(v3Me?.id ?: "me", v3Me?.name.orEmpty(), v3MyKm, v3MyGoal, me = true)) +
                v3Others.map { m -> RunV3Runner(m.id, m.name, m.km, m.goalKm?.toDouble() ?: party.course?.km?.takeIf { it > 0 }) },
            ownGoals = true, sharedGoalKm = null,
        )
        RunV3Mode.CrewMeet -> RunV3Track.Pack(
            count = (v3Others.size + 1).coerceAtLeast(session.partySize), km = v3MyKm, courseKm = v3Shared,
            others = v3Others.map { m -> RunV3Runner(m.id, m.name, m.km, null) },
        )
        RunV3Mode.CrewRemote -> RunV3Track.Goals(
            runners = listOf(RunV3Runner(v3Me?.id ?: "me", v3Me?.name.orEmpty(), v3MyKm, v3Shared, me = true)) +
                v3Others.filter { it.km != null }.map { m -> RunV3Runner(m.id, m.name, m.km, v3Shared) },
            ownGoals = false, sharedGoalKm = v3Shared,
        )
        else -> RunV3Track.Signposts((freeDist as? FreeDistance.Km)?.km)
    }
    // 경고 띠 하나 — 지금 할 수 있는 일 · 러닝이 멈추는 일부터
    val v3AloneText = crewAloneLeft?.let { "${it / 60}:${com.stepup.android.domain.zeroPad((it % 60).toLong(), 2)}" }
    val v3Band: Pair<RunV3Band, (() -> Unit)?>? = when {
        v3Mode == null -> null
        v3AloneText != null -> RunV3Band(
            RunV3BandIcon.Flag, stringResource(Res.string.rv3_alone_title), stringResource(Res.string.rv3_alone_left, v3AloneText),
            highlight = v3AloneText, tag = "run-crew-alone", tone = RunV3BandTone.Violet,
        ) to null
        freeBandNow == FreeBand.Overspeed -> RunV3Band(
            RunV3BandIcon.Speed, stringResource(Res.string.rv3_overspeed_title), stringResource(Res.string.rv3_overspeed_left, overspeedLeft),
            highlight = overspeedLeft.toString(), tag = "run-overspeed", tone = RunV3BandTone.Orange, tappable = true,
        ) to null
        freeBandNow == FreeBand.LocationOff -> RunV3Band(
            RunV3BandIcon.LocationOff, stringResource(Res.string.run_free_location_off), action = stringResource(Res.string.run_free_settings),
            tag = "run-location-off", tone = RunV3BandTone.Red,
        ) to { ExternalIntents.openLocationSettings() }
        freeBandNow == FreeBand.MeasureInvalid -> RunV3Band(
            RunV3BandIcon.Warn, stringResource(Res.string.run_free_measure_invalid), tag = "run-void-banner", tone = RunV3BandTone.Red, tappable = true,
        ) to null
        freeBandNow == FreeBand.SpeedError -> RunV3Band(
            RunV3BandIcon.Speed, stringResource(Res.string.run_speed_error), tag = "run-speed-banner", tone = RunV3BandTone.Orange, tappable = true,
        ) to null
        freeBandNow == FreeBand.Still -> RunV3Band(
            RunV3BandIcon.Clock, stringResource(Res.string.run_still_title), action = stringResource(Res.string.run_pause), tag = "run-still",
        ) to { com.stepup.android.core.AppServices.run.pause() }
        (crewRun && crewLinkNow == CrewLink.Offline) || (flashRun && party.networkProblem) -> RunV3Band(
            RunV3BandIcon.Offline, stringResource(Res.string.run_crew_offline_band), action = stringResource(Res.string.run_crew_reconnect_again),
            tag = "run-crew-offline",
        ) to { AppServices.crewRepository.wakeParty() }
        crewRun && crewLinkNow == CrewLink.Closed -> RunV3Band(
            RunV3BandIcon.People,
            stringResource(if (crewLiveUi.lastOne) Res.string.run_crew_closed_band_last else Res.string.run_crew_closed_band),
            tag = "run-crew-closed",
        ) to null
        crewRun && crewLinkNow == CrewLink.Detached -> RunV3Band(
            RunV3BandIcon.Link, stringResource(Res.string.run_crew_detached_band), tag = "run-crew-detached",
        ) to null
        freeBandNow == FreeBand.Weak -> RunV3Band(
            RunV3BandIcon.Gps, stringResource(Res.string.rv3_gps_weak_title), stringResource(Res.string.rv3_gps_weak_body), tag = "run-gps-weak",
        ) to null
        freeBandNow == FreeBand.Approx -> RunV3Band(
            RunV3BandIcon.Gps, stringResource(Res.string.run_gps_approx), action = stringResource(Res.string.run_free_settings),
            tag = "run-location-approx",
        ) to { ExternalIntents.openAppSettings() }
        crewRun && crewLiveUi.pool?.empty == true && !session.isPaused -> RunV3Band(
            RunV3BandIcon.Heart, stringResource(Res.string.rv3_pool_empty_title), stringResource(Res.string.rv3_pool_empty_body),
            tag = "run-crew-pool-empty", tone = RunV3BandTone.Violet,
        ) to null
        freeBandNow == FreeBand.Worn -> RunV3Band(
            RunV3BandIcon.Shoe, stringResource(Res.string.rv3_worn_title),
            if (shoeRules.stats.earnsWhenWorn) stringResource(Res.string.rv3_worn_body_some, shoeRules.stats.wornPercent)
            else stringResource(Res.string.rv3_worn_body_none),
            tag = "run-shoe-worn", tone = RunV3BandTone.Red, tappable = true,
        ) to null
        else -> null
    }
    val v3Ui = v3Mode?.let { mode ->
        val solo = mode == RunV3Mode.Solo
        RunV3Ui(
            mode = mode,
            crewName = crewTitle,
            monogram = runCrewId.takeIf { it.isNotBlank() }?.let { AppServices.crewRepository.crewOf(it)?.monogram },
            crewModeKnown = !mode.crew || v3Linked,
            time = formatDuration(session.elapsedSec),
            // 혼자 러닝은 예전 자유 러닝처럼 GPS 로 잰 거리 · 그 평균 페이스, 모임 러닝은 정산과 같은 거리
            distance = if (solo) (freeDist as? FreeDistance.Km)?.let { "${com.stepup.android.domain.formatFixed((it.km).toDouble(), 2)}" } ?: "—" else liveKmText,
            pace = if (solo) freeAveragePaceSec(freeGpsKm, session.elapsedSec)?.let { formatPacePrime(it) } ?: "—" else crewPace,
            paused = session.isPaused,
            track = v3Track,
            pool = if (mode.crew) crewLiveUi.pool?.fraction else null,
            poolEmpty = mode.crew && crewLiveUi.pool?.empty == true,
            shoe = equipped.takeIf { solo },
            shoePercent = freeDurability,
            band = v3Band?.first,
            lockGoal = when (mode) {
                RunV3Mode.Solo -> null
                RunV3Mode.Flash -> v3MyKm?.let { it to v3MyGoal }
                else -> v3MyKm?.let { it to v3Shared }
            },
        )
    }
    return RunV3Prep(v3Ui, v3Band?.second, v3Linked, v3Me, v3Others, v3MyKm)
}

/** 혼자 러닝 결과 3판(after-15) — 큰 거리 + 혼자 러닝 알약 · 시간 · 평균 페이스 · 걸음 · 받은 SUP · 신은 신발 */
@Composable
private fun SoloResultV3(
    session: WalkSessionState,
    geoTrack: List<com.stepup.android.domain.GeoPoint>,
    shoeRules: com.stepup.android.domain.ShoeRules,
    lastServerPoints: Double?,
    lastUpload: String?,
    voidText: String,
    equipped: com.stepup.android.domain.Sneaker?,
    freeDurability: Int?,
    deleteFailed: String?,
    deleting: Boolean,
    onReason: () -> Unit,
    onHistory: () -> Unit,
    onShare: () -> Unit,
    onDone: () -> Unit,
    onRecords: () -> Unit,
    onDelete: () -> Unit,
    onRetryDelete: () -> Unit,
    onDeleteBack: () -> Unit,
    onRepair: (Long) -> Unit,
) {
    // 거리는 예전 자유 러닝 결과처럼 GPS 로 잰 거리만(걸음으로 셈한 거리로 채우지 않는다)
    val km = freeResultKm(session.lastGpsKm)
    val lastTrackBreaks = remember(session.track) { com.stepup.android.domain.segmentBreaks(session.track) }
    val penalty = if (session.lastOverspeedStopped) stringResource(Res.string.run_overspeed_result) else null
    val shoeNote = if (session.lastShoeWornOut) shoeWornResultText(shoeRules) else null
    // 패널티 · 신발 줄은 위 알림 줄이 말한다 — 보상 칸에서 다시 적지 않는다
    val reward = finishReward(session, lastServerPoints, lastUpload, voidText)
        .let { r -> r.copy(notes = r.notes.filter { it != penalty && it != shoeNote }) }
    RunV3Result(
        ui = RunV3ResultUi(
            kind = RunV3ResultKind.Solo,
            title = stringResource(Res.string.run_result_title),
            pill = stringResource(Res.string.rv3_chip_solo),
            distance = km?.let { "${com.stepup.android.domain.formatFixed((it).toDouble(), 2)}" } ?: "—",
            time = formatDuration(session.lastElapsedSec),
            pace = freeAveragePaceSec(km, session.lastElapsedSec)?.let { formatPacePrime(it) } ?: "—",
            steps = session.lastSessionSteps.takeIf { it > 0 }?.let { "${com.stepup.android.domain.formatGrouped((it).toLong())}" },
            alerts = listOfNotNull(penalty?.let { it to "run-result-overspeed" }, shoeNote?.let { it to "run-result-shoe-worn" }),
        ),
        reward = reward,
        map = if (geoTrack.size >= 2) ({
            LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize().testTag("run-result-map"), breaks = lastTrackBreaks,
                routeColor = FreeRunRoute, routeOutline = FreeRunRouteOutline,
                markers = com.stepup.android.ui.components.RouteMarkers.Pin,
            )
        }) else null,
        onReason = onReason,
        onHistory = onHistory,
        onShare = onShare,
        shareLabel = stringResource(Res.string.run_share_record),
        onDone = onDone,
        onRecords = onRecords,
        onDelete = onDelete,
        // 지우기 실패 — 기록은 그대로, 다시 시도하거나 돌아간다
        deleteFailed = deleteFailed?.let { stringResource(Res.string.run_free_try_again) },
        deleting = deleting,
        onRetryDelete = onRetryDelete,
        onDeleteBack = onDeleteBack,
        // 신은 신발 — 내구도 · 고칠 내구도가 있으면 "수리"(신발 탭과 같은 수리)
        shoe = equipped,
        shoePercent = freeDurability,
        onShoeRepair = equipped?.takeIf { com.stepup.android.ui.screens.items.repairable(it) || session.lastShoeWornOut }
            ?.let { shoe -> { onRepair(shoe.id) } },
        modifier = Modifier.reveal(session.lastStartedAt)
            .celebrate(if (finishConfirmed(session, lastServerPoints, lastUpload)) session.lastStartedAt else null),
    )
}

/** 번개러닝 결과 3판(after-13) — 큰 거리 + 번개 알약 · 함께 달린 사람(각자 고른 거리 대비) · 보상 */
@Composable
private fun FlashResultV3(
    session: WalkSessionState,
    geoTrack: List<com.stepup.android.domain.GeoPoint>,
    party: com.stepup.android.data.repo.PartyState,
    lastServerPoints: Double?,
    lastUpload: String?,
    voidText: String,
    deleteFailed: String?,
    deleting: Boolean,
    onReason: () -> Unit,
    onHistory: () -> Unit,
    onShare: () -> Unit,
    onDone: () -> Unit,
    onRecords: () -> Unit,
    onDelete: () -> Unit,
    onRetryDelete: () -> Unit,
    onDeleteBack: () -> Unit,
) {
    val km = finishKm(session)
    val reward = finishReward(session, lastServerPoints, lastUpload, voidText)
    val lastTrackBreaks = remember(session.track) { com.stepup.android.domain.segmentBreaks(session.track) }
    // 방이 아직 이어져 있으면(다른 사람은 달리는 중) 그 값 그대로 — 끝난 방이면 마지막으로 받은 값(달리는 중이라 적지 않는다)
    val flashRoom = party.takeIf { it.flashPostId != null && it.members.size > 1 }
    val roomLive = flashRoom?.isActive == true && !flashRoom.networkProblem
    val meRow = flashRoom?.members?.firstOrNull { it.isMe }
    val togetherRows = if (flashRoom == null) emptyList() else buildList {
        add(RunV3Together(meRow?.id ?: "me", meRow?.name.orEmpty(), me = true, km = km, goalKm = meRow?.goalKm?.toDouble(), live = false))
        flashRoom.members.filter { !it.isMe && (it.km != null || it.goalKm != null) }.forEach { m ->
            add(RunV3Together(m.id, m.name, me = false, km = m.km, goalKm = m.goalKm?.toDouble(), live = roomLive))
        }
    }
    ReviewAfterRun(session.lastStartedAt, reward.settle == Settle.DONE && finishConfirmed(session, lastServerPoints, lastUpload))
    RunV3Result(
        ui = RunV3ResultUi(
            kind = RunV3ResultKind.Flash,
            title = stringResource(Res.string.rv3_result_flash),
            pill = stringResource(Res.string.post_cat_flash),
            distance = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", time = formatDuration(session.lastElapsedSec),
            pace = finishPace(session)?.let { formatPacePrime(it) } ?: "—",
            steps = session.lastSessionSteps.takeIf { it > 0 }?.let { "${com.stepup.android.domain.formatGrouped((it).toLong())}" },
            basis = if (session.lastGpsKm <= 0.0 && km > 0.0) stringResource(Res.string.run_result_steps_basis) else null,
            together = togetherRows.takeIf { it.size > 1 }.orEmpty(),
        ),
        reward = reward,
        map = if (geoTrack.size >= 2) ({
            LiveRouteMap(
                points = geoTrack, modifier = Modifier.fillMaxSize().testTag("run-result-map"), breaks = lastTrackBreaks,
                routeColor = FreeRunRoute, routeOutline = FreeRunRouteOutline,
                markers = com.stepup.android.ui.components.RouteMarkers.Pin,
            )
        }) else null,
        onReason = onReason,
        onHistory = onHistory,
        onShare = onShare,
        shareLabel = stringResource(Res.string.run_share_record),
        onDone = onDone,
        onRecords = onRecords,
        onDelete = onDelete,
        deleteFailed = deleteFailed,
        deleting = deleting,
        onRetryDelete = onRetryDelete,
        onDeleteBack = onDeleteBack,
        modifier = Modifier.reveal(session.lastStartedAt)
            .celebrate(if (finishConfirmed(session, lastServerPoints, lastUpload)) session.lastStartedAt else null),
    )
}

/** 리뷰 요청 팝업(2026-11-29) — 서버가 적립을 확인한 러닝 · 러닝 3번 이상 · 30일에 한 번. 축하 연출 뒤에 */
@Composable
private fun ReviewAfterRun(startedAt: Long, reviewReady: Boolean) {
    var reviewOpen by rememberSaveable(startedAt) { mutableStateOf(false) }
    LaunchedEffect(startedAt, reviewReady) {
        if (!reviewReady) return@LaunchedEffect
        kotlinx.coroutines.delay(2_500)
        val prefs = AppServices.userPrefs
        val today = com.stepup.android.ui.screens.review.reviewToday()
        val runs = runCatching {
            AppServices.stepRepository.observeSessionCount().first()
        }.getOrNull() ?: 0
        if (com.stepup.android.domain.ReviewPrompt.afterRun(prefs.reviewState().shownDay, today, runs, confirmed = true)) {
            prefs.setReviewShown(today)
            reviewOpen = true
        }
    }
    if (reviewOpen) {
        com.stepup.android.ui.screens.review.ReviewPromptDialog(com.stepup.android.ui.screens.review.ReviewPlace.RESULT) { reviewOpen = false }
    }
}

internal fun formatDuration(totalSec: Long): String {
    val hours = totalSec / 3600
    val minutes = (totalSec % 3600) / 60
    val seconds = totalSec % 60
    return if (hours > 0) {
        "${hours}:${com.stepup.android.domain.zeroPad((minutes).toLong(), 2)}:${com.stepup.android.domain.zeroPad((seconds).toLong(), 2)}"
    } else {
        "${com.stepup.android.domain.zeroPad((minutes).toLong(), 2)}:${com.stepup.android.domain.zeroPad((seconds).toLong(), 2)}"
    }
}


/**
 * 오늘의 챌린지 카드 — 선택한 코스의 실제 GPS 트랙을 네온 지도로 보여준다.
 *
 * 러닝 중에는 내가 실제로 그리고 있는 GPS 경로를 함께 얹고,
 * 완주 진행도(코스 거리 대비 세션 거리)와 거리 정량 보상을 표시한다.
 * 코스를 고르지 않았으면 실제 현재 위치 또는 위치 대기 상태를 보여준다.
 */
@Composable
private fun CourseChallengeCard(
    course: RunCourse?,
    sessionKm: Double,
    liveTrack: List<GeoPoint>,
    onOpenCourses: () -> Unit,
    /** 달리는 중이면 지도와 완주 진행만 — 코스 고르기는 러닝 전에 한다 */
    running: Boolean = false,
) {
    val routePoints = when {
        liveTrack.size >= 2 -> liveTrack
        course != null && course.hasTrack -> course.points
        else -> emptyList()
    }
    val here = rememberCurrentLocation(enabled = routePoints.isEmpty())
    val mapPoints = when {
        routePoints.isNotEmpty() -> routePoints
        here != null -> listOf(here)
        else -> emptyList()
    }
    val first = mapPoints.firstOrNull()
    val seed = remember(course?.id, first?.lat?.toInt(), first?.lng?.toInt()) {
        course?.id?.toInt() ?: first?.let { (it.lat * 1e4).toInt() xor (it.lng * 1e4).toInt() } ?: 0
    }
    val progress = if (course != null && course.distanceKm > 0) (sessionKm / course.distanceKm).toFloat().coerceIn(0f, 1f) else 0f
    val activityRationale = com.stepup.android.ui.components.rememberActivityRationale()
    GlowCard(contentPadding = PaddingValues(20.dp), spacing = 16.dp) {
        Text(course?.name ?: stringResource(Res.string.course_none_title), style = MaterialTheme.typography.titleMedium, color = Snow)
        Box(Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(16.dp))) {
            if (mapPoints.isNotEmpty()) {
                LiveRouteMap(
                    interactive = true, points = mapPoints, seed = seed,
                    progress = progress.takeIf { course != null && sessionKm > 0.005 },
                    modifier = Modifier.fillMaxSize(),
                )
            } else MapWaiting(Modifier.fillMaxSize())
        }
        if (course != null) {
            FinishStat(stringResource(Res.string.course_to_finish), "${com.stepup.android.domain.formatFixed(((course.distanceKm - sessionKm).coerceAtLeast(0.0)).toDouble(), 2)}", "km")
            BarMeter(fraction = progress, height = 7.dp)
            // 서버가 주는 코스만 금액을 보인다(최대치) — 체험 · 내 코스는 "보상 없음"
            if (course.serverReward > 0) {
                Text(stringResource(Res.string.course_reward_upto, "${com.stepup.android.domain.formatFixed((course.serverReward).toDouble(), 0)}"), style = MaterialTheme.typography.titleMedium, color = com.stepup.android.ui.theme.VoltText)
            } else {
                Text(stringResource(Res.string.course_reward_none), style = MaterialTheme.typography.bodyMedium, color = Silver)
            }
            if (course.serverReward > 0) Text(stringResource(Res.string.course_per_km, "${com.stepup.android.domain.formatFixed((CourseRewards.SUP_PER_KM).toDouble(), 0)}", "${com.stepup.android.domain.formatFixed((CourseRewards.MAX_REWARD).toDouble(), 0)}"), style = MaterialTheme.typography.bodyMedium, color = Silver)
        } else if (!running) {
            Text(stringResource(Res.string.course_none_body), style = MaterialTheme.typography.bodyMedium, color = Silver)
        }
        if (!running) {
            VoltButton(stringResource(if (course != null) Res.string.course_change else Res.string.course_pick), onClick = onOpenCourses, modifier = Modifier.fillMaxWidth())
            if (mapPoints.size >= 2) {
                GhostButton(stringResource(Res.string.map_open_google), onClick = { ExternalIntents.openRouteInMaps(mapPoints) }, modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

/**
 * 위치를 아직 하나도 모를 때의 지도 자리 — 위치 그림만 둔다. "찾는 중" 글은 두지 않는다(2026-10-17 "그 글도 없애고" — 지도 앱처럼).
 * 경로처럼 보이는 선 · 가짜 지도는 그리지 않는다. 위치가 오면 [LiveRouteMap] 이 이 자리를 실제 위치와 경로로 바꾼다.
 */
@Composable
private fun MapWaiting(modifier: Modifier = Modifier) {
    Box(modifier.testTag("run-map-waiting"), contentAlignment = Alignment.Center) {
        com.stepup.android.ui.components.RunStateArt(Icons.Filled.GpsFixed, size = 72.dp)
    }
}

/**
 * 코스 녹화 중이라는 띠.
 *
 * 러닝 화면은 녹화 중이나 아니나 똑같이 생겼다. 표시가 없으면 끝나고 뜨는
 * 저장 창이 난데없이 느껴지고, 그만두고 싶어도 그만둘 자리가 없다.
 */
@Composable
private fun CourseRecordingStrip(running: Boolean, onCancel: () -> Unit) {
    GlowCard(
        accent = true,
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 12.dp),
        spacing = 6.dp,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(
                imageVector = Icons.Filled.Route,
                contentDescription = null,
                tint = Volt,
                modifier = Modifier.size(18.dp),
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = stringResource(Res.string.course_rec_title),
                    style = MaterialTheme.typography.titleSmall,
                    color = Snow,
                )
                Text(
                    text = stringResource(
                        if (running) Res.string.course_rec_running else Res.string.course_rec_ready,
                    ),
                    fontSize = 14.sp,
                    color = Silver,
                    lineHeight = 20.sp,
                )
            }
        }
        GhostButton(stringResource(Res.string.common_cancel), onClick = onCancel, modifier = Modifier.fillMaxWidth())
    }
}

/**
 * 러닝이 끝나고 뜨는 코스 저장(시안 K15) — 지도 · 거리 | 달린 시간 · 코스 이름 · 지역 · 코스 공유하기.
 *
 * 여기서 저장해야 방금 뛴 길이 코스가 된다. 닫으면 녹화를 그만둔다 — 그래서 바깥을 눌러 닫히지 않고, 아래 버튼에도
 * "저장 안 함"이라고 적는다. "취소"라고만 적으면 나중에 저장할 수 있다고 읽힌다.
 */
@Composable
private fun SaveCourseDialog(
    track: List<GeoPoint>,
    elapsedSec: Long,
    onSave: (name: String, area: String, shared: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val t = runTone()
    var name by rememberSaveable { mutableStateOf("") }
    var area by rememberSaveable { mutableStateOf("") }
    var share by rememberSaveable { mutableStateOf(true) }
    val km = remember(track) { track.trackDistanceKm() }
    com.stepup.android.ui.components.RunSheet(onDismiss = onDismiss, dismissible = false, modifier = Modifier.testTag("course-save-sheet")) {
        Column(Modifier.fillMaxWidth().heightIn(max = 620.dp).verticalScroll(rememberScrollState())) {
            Text(stringResource(Res.string.run_course_save_title),
                style = com.stepup.android.ui.components.runTextStyle(24.sp, t.text, FontWeight.ExtraBold))
            Spacer(Modifier.height(12.dp))
            com.stepup.android.ui.components.RunMapFrame(Modifier.fillMaxWidth().height(170.dp)) {
                LiveRouteMap(points = track, modifier = Modifier.fillMaxSize(), routeColor = t.cyan)
            }
            Spacer(Modifier.height(12.dp))
            com.stepup.android.ui.components.RunStatRow(
                listOf(
                    RunStat(stringResource(Res.string.run_label_distance), "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", "km", tag = "course-save-km"),
                    RunStat(stringResource(Res.string.run_label_time), formatDuration(elapsedSec)),
                ),
                valueSize = 32.sp,
            )
            Spacer(Modifier.height(12.dp))
            com.stepup.android.ui.components.RunTextField(
                name, { name = it }, label = stringResource(Res.string.run_course_field_name),
                clearLabel = stringResource(Res.string.run_course_clear_text), fieldTag = "course-save-name",
            )
            Spacer(Modifier.height(10.dp))
            com.stepup.android.ui.components.RunTextField(
                area, { area = it }, label = stringResource(Res.string.run_course_field_area),
                clearLabel = stringResource(Res.string.run_course_clear_text), fieldTag = "course-save-area",
            )
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(Res.string.run_course_save_share),
                        style = com.stepup.android.ui.components.runTextStyle(15.sp, t.text, FontWeight.Bold))
                    Text(stringResource(Res.string.run_course_save_share_desc),
                        style = com.stepup.android.ui.components.runTextStyle(12.sp, t.label))
                }
                Switch(
                    checked = share, onCheckedChange = { share = it },
                    colors = SwitchDefaults.colors(
                        checkedThumbColor = Color.White, checkedTrackColor = t.cobalt,
                        uncheckedThumbColor = Color.White, uncheckedTrackColor = t.track, uncheckedBorderColor = t.panelEdge,
                    ),
                    modifier = Modifier.testTag("course-save-share"),
                )
            }
        }
        Spacer(Modifier.height(16.dp))
        com.stepup.android.ui.components.RunButton(
            stringResource(Res.string.run_course_save_do), { onSave(name, area, share) }, enabled = name.isNotBlank(),
            modifier = Modifier.testTag("course-save-do"),
        )
        Spacer(Modifier.height(10.dp))
        com.stepup.android.ui.components.RunButton(
            stringResource(Res.string.course_save_skip), onDismiss, kind = com.stepup.android.ui.components.RunButtonKind.Secondary,
            modifier = Modifier.testTag("course-save-skip"),
        )
    }
}

@Composable
private fun RunTimeRing(
    distanceKm: Double, goalKm: Double, elapsedSec: Long, running: Boolean,
    onEditGoal: () -> Unit, modifier: Modifier = Modifier.size(150.dp),
) {
    NeonRing(
        progress = if (goalKm > 0) (distanceKm / goalKm).toFloat() else 0f,
        modifier = modifier,
        ringWidth = 9.dp,
        glowAlpha = if (running) 0.20f else 0.12f,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Filled.DirectionsRun,
                contentDescription = null,
                tint = Volt,
                modifier = Modifier.size(14.dp),
            )
            Text(
                text = stringResource(Res.string.run_total_time),
                fontSize = 9.sp,
                color = Slate,
            )
            Text(
                text = formatDuration(elapsedSec),
                fontFamily = com.stepup.android.ui.theme.StepUpFonts.numbers,
                fontSize = 23.sp,
                fontWeight = FontWeight.ExtraBold,
                letterSpacing = (-0.5).sp,
                color = Snow,
            )
            Row(
                modifier = Modifier.quietClickable { onEditGoal() },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                Text(
                    text = stringResource(Res.string.run_goal_label, "${com.stepup.android.domain.formatFixed((goalKm).toDouble(), 2)}"),
                    fontSize = 10.sp,
                    color = Silver,
                )
                Icon(
                    imageVector = Icons.Filled.Edit,
                    contentDescription = null,
                    tint = Volt,
                    modifier = Modifier.size(14.dp),
                )
            }
        }
    }
}

// ── 러닝 완료 ───────────────────────────────────────────────────────

/**
 * 러닝 완료 카드.
 *
 * ── 머리말은 서버가 정한다 ──
 *
 * 적립은 러닝이 끝날 때 앱 안의 원장에 먼저 적힌다. 서버가 그 기록을
 * 확인(서명)해야 온체인으로 청구할 수 있다. 그래서 서명을 받기 전에는
 * "적립 완료"라고 적지 않고 "서버 확인 중"이라고 적는다. 거절되면 그렇게
 * 적는다.
 *
 * ── 중복 적립 ──
 *
 * 이 카드는 이미 끝난 정산의 결과를 **보여 주기만** 한다. "완료"를 눌러도,
 * 화면을 다시 열어도 정산을 다시 하지 않는다 — 정산은 서비스가 러닝을
 * 끝낼 때 한 번만 한다.
 */
/** 서버가 확인했고 그 금액까지 읽었을 때만 확정 — 금액이 0 이면(무효 · 상한) 확인은 됐어도 적립이 아니다 */
private fun finishConfirmed(session: WalkSessionState, points: Double?, upload: String?): Boolean =
    session.lastVerdict != RunVerdict.VOID && upload == UploadState.SIGNED.name && points != null && points > 0.0

/** 결과의 거리 — 달리는 중 · 기록과 같은 기준(경로가 100m 넘으면 GPS 거리, 그 전엔 걸음 거리, RunDistance) */
private fun finishKm(session: WalkSessionState): Double =
    com.stepup.android.domain.RunDistance.liveKm(session.lastGpsKm, session.lastSessionSteps)

private fun finishPace(session: WalkSessionState): Long? {
    val km = finishKm(session)
    return if (km >= 0.05 && session.lastElapsedSec > 0) (session.lastElapsedSec / km).toLong() else null
}

/**
 * 러닝 완료의 보상 줄(전달본 03) — 서버가 확인하기 전에는 이 폰이 셈한 값을 "예상 보상 · 정산 대기"로만 보인다.
 * 서버가 확인하고 금액까지 읽었을 때만 "보상 · 적립 완료". 무효 · 거절 · 적립 없음은 0 과 그 까닭.
 */
@Composable
private fun finishReward(session: WalkSessionState, points: Double?, upload: String?, voidText: String): ResultReward {
    val sync by AppServices.economySync.state.collectAsStateWithLifecycle()
    val voided = session.lastVerdict == RunVerdict.VOID
    // 걸음이 0 인 러닝은 서버에 올리지 않는다(올릴 것이 없다) — "정산 대기"로 영영 두지 않고 적립 없음으로
    val nothingToUpload = !voided && session.lastSessionSteps <= 0
    val noReward = !voided && upload == UploadState.SIGNED.name && points != null && points <= 0.0
    val reward = stringResource(Res.string.result_reward)
    // 과속이 30초 이어져 앱이 멈춘 러닝 — 패널티를 맨 앞에 알린다(보상 규칙은 그대로다)
    val penalty = if (session.lastOverspeedStopped) stringResource(Res.string.run_overspeed_result) else null
    // 이 러닝에서 신발 내구도를 다 썼다(2026-10-19 "내구도 다 소모하면 따로 안내") — 그 뒤 걸음은 N%만 적립되고 걸음은 그대로 센다
    // (서버 0119). 예전 규칙이면 보상에 들지 않았다
    val shoeWorn = if (session.lastShoeWornOut) shoeWornResultText() else null
    val extra = listOfNotNull(penalty, shoeWorn)
    return finishRewardLines(points, upload, sync, voided, nothingToUpload, noReward, reward, voidText, session).let { r ->
        if (extra.isNotEmpty()) r.copy(notes = extra + r.notes) else r
    }
}

@Composable
private fun finishRewardLines(
    points: Double?,
    upload: String?,
    sync: com.stepup.android.data.repo.EconomySyncState,
    voided: Boolean,
    nothingToUpload: Boolean,
    noReward: Boolean,
    reward: String,
    voidText: String,
    session: WalkSessionState,
): ResultReward {
    return when {
        // 까닭 한 줄 — 카드와 "보상이 없는 이유" 시트가 같은 글(voidReasonText)
        voided -> ResultReward(reward, "0", Settle.VOID, listOf(voidText), reason = voidText)
        // 따로 도는 두 흐름이 잠깐 어긋나도 "+0" 을 보이지 않게 — 확정은 서버 금액까지 읽었을 때만
        finishConfirmed(session, points, upload) && points != null -> ResultReward(reward, "+" + rewardAmount(points), Settle.DONE)
        nothingToUpload -> ResultReward(reward, "0", Settle.NOT_PAID, listOf(stringResource(Res.string.finish_no_steps)))
        noReward -> ResultReward(reward, "0", Settle.NOT_PAID, listOf(stringResource(Res.string.finish_no_reward)))
        upload == UploadState.REJECTED.name -> ResultReward(reward, "0", Settle.NOT_PAID, listOf(stringResource(Res.string.finish_rejected)))
        else -> {
            val estimate = session.lastRewardPoints ?: 0.0
            // 로그인이 풀렸으면 올리기가 조용히 멈춘다 — 서버는 7일 지난 러닝을 받지 않으므로 여기서 알린다
            val signedOut = sync == com.stepup.android.data.repo.EconomySyncState.SIGNED_OUT
            ResultReward(
                label = stringResource(Res.string.result_estimated_reward),
                amount = if (estimate > 0.0) "+" + rewardAmount(estimate) else "0",
                settle = Settle.PENDING,
                notes = if (signedOut) listOf(stringResource(Res.string.finish_sign_in_needed)) else emptyList(),
                signIn = signedOut,
            )
        }
    }
}

/** 러닝 중 위 판 — 계획마다 두 칸의 이름 · 값과 아래 한두 줄(자유 러닝: 러닝 시간 | 달린 거리만) */
@Composable
private fun RunPlanPanel(
    diet: DietRoutine?,
    dietPos: DietRoutine.Position?,
    dietDone: Boolean,
    goal: com.stepup.android.domain.RunGoal?,
    goalReached: Boolean,
    elapsedSec: Long,
    km: Double,
    paused: Boolean,
) {
    val timeLabel = stringResource(Res.string.runflow_time_label)
    val distance = stringResource(Res.string.runflow_distance_label) to "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}"
    when {
        // D10 — 루틴 완료
        diet != null && (dietDone || dietPos == null) -> RunTopPanel(
            left = stringResource(Res.string.diet_total_time) to formatDuration(diet.totalSec),
            right = distance, rightUnit = "km", dim = false,
            captions = listOf(
                stringResource(Res.string.diet_done_headline, (diet.totalSec / 60).toInt()),
                joinShown(
                    stringResource(Res.string.diet_total_run) + " " + minutesText(diet.totalRunSec),
                    stringResource(Res.string.diet_total_walk) + " " + minutesText(diet.totalWalkSec),
                ),
            ),
        )
        // D07 · D08 · D09 · D11 — 남은 구간 시간, 이번 구간 안내와 다음 구간(버튼이 아니다)
        diet != null && dietPos != null -> {
            val upcoming = diet.next(dietPos.index)
            RunTopPanel(
                left = dietSubtitle(dietPos.segment, diet) to formatDuration(dietPos.remainingSec),
                right = stringResource(Res.string.diet_total_exercise) to formatDuration(elapsedSec), rightUnit = null,
                dim = paused, progress = dietPos.fraction,
                captions = listOf(
                    joinShown(
                        dietHeadline(dietPos.segment),
                        if (upcoming == null) stringResource(Res.string.diet_next_last)
                        else stringResource(Res.string.diet_next, dietKindName(upcoming.kind), minutesText(upcoming.seconds)),
                    ),
                    stringResource(Res.string.diet_next_auto),
                ),
            )
        }
        goal != null -> RunTopPanel(
            left = timeLabel to formatDuration(elapsedSec), right = distance, rightUnit = "km", dim = paused,
            progress = goal.fraction(elapsedSec, km),
            captions = listOf(when {
                goalReached -> stringResource(Res.string.runflow_goal_reached_title)
                goal.km != null -> stringResource(Res.string.runflow_goal_dist_left, "${com.stepup.android.domain.formatFixed((max(goal.km!! - km, 0.0)).toDouble(), 2)}")
                goal.seconds != null -> stringResource(Res.string.runflow_goal_time_left, formatDurationWords(max(goal.seconds!! - elapsedSec, 0L)))
                else -> goalName(goal)
            }),
        )
        else -> RunTopPanel(left = timeLabel to formatDuration(elapsedSec), right = distance, rightUnit = "km", dim = paused)
    }
}

/**
 * E05 — 러닝 기록 공유 미리보기. 내보낼 그림을 그대로 보이고, "경로 포함"을 끄면(기본 끔) 그림에서 달린 길 · 출발 · 도착이
 * 빠진다 — 미리보기 · 공유 · 이미지 저장이 같은 그림이다. 사용자가 "공유하기"를 눌러야 시스템 공유 창이 열린다.
 * SUP 는 그림에 넣지 않는다(서버 확인 전 금액이 밖으로 나가지 않게). 글에는 서버가 확인한 금액만 적는다.
 */
/** 크루에 기록 공유(CR21) — 이 러닝의 거리 · 시간 · 페이스와(켜면) 공유 카드 그림 */
@Composable
private fun CrewShareFor(session: WalkSessionState, crewId: String, crewName: String, onClose: () -> Unit, onOpenChat: () -> Unit) {
    val kit = RunShareCard.rememberKit()
    val km = finishKm(session)
    val elapsed = formatDuration(session.lastElapsedSec)
    // 크루 결과와 같은 페이스 표기(7′30″)
    val pace = finishPace(session)?.let { formatPacePrime(it) } ?: "—"
    val labels = RunShareCard.Labels(
        distance = stringResource(Res.string.share_card_distance),
        time = stringResource(Res.string.share_card_time),
        pace = stringResource(Res.string.share_card_pace),
        footer = stringResource(Res.string.share_card_footer),
    )
    CrewShareScreen(
        crewId = crewId, crewName = crewName.ifBlank { stringResource(Res.string.run_crew_title) },
        monogram = AppServices.crewRepository.crewOf(crewId)?.monogram.orEmpty(),
        km = "${com.stepup.android.domain.formatFixed((km).toDouble(), 2)}", time = elapsed, pace = pace,
        card = { route ->
            run {
                runCatching {
                    RunShareCard.render(kit, km, elapsed, pace, if (route) session.geoTrack else emptyList(), labels)
                }.getOrNull()
            }
        },
        hasRoute = session.geoTrack.size >= 2,
        onClose = onClose,
        onOpenChat = onOpenChat,
    )
}

/**
 * 러닝 중 머리 — 상태 · GPS · 큰 시계 · 거리와 평균 페이스.
 *
 * 시계는 시스템 글자 크기를 따르되, 전체 시간이 한 줄에 들어오도록 폭에 맞춘다.
 */
@Composable
private fun GpsStatusLine(
    gpsFix: Boolean,
    locationAllowed: Boolean,
    /** GPS 전에 대략적인 위치는 알고 있다 */
    roughFix: Boolean = false,
    /** 잡혔던 위치가 한동안 안 온다(L04) */
    lost: Boolean = false,
) {
    val gps = stringResource(when {
        !locationAllowed -> Res.string.run_location_disabled
        lost -> Res.string.runflow_gps_lost_title
        gpsFix -> Res.string.run_gps_ok
        roughFix -> Res.string.run_gps_search_rough
        else -> Res.string.run_gps_search
    })
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(7.dp).background(if (gpsFix && locationAllowed) com.stepup.android.ui.theme.Cyan else Slate, CircleShape))
        Text(gps,
            color = if (gpsFix && locationAllowed) com.stepup.android.ui.theme.VoltText else Silver,
            fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
    }
}

/** 이번 러닝의 이름 — "자유 러닝" · "10분 러닝" */
@Composable
private fun planTitle(plan: RunPlan): String = when (plan) {
    is RunPlan.Goal -> goalName(plan.goal)
    is RunPlan.Diet -> stringResource(Res.string.runflow_diet)
    RunPlan.Free -> stringResource(Res.string.runflow_free)
}

@Composable
private fun planHeadline(plan: RunPlan): String = stringResource(when (plan) {
    is RunPlan.Goal -> if (plan.goal.isDistance) Res.string.runflow_goal_dist_headline else Res.string.runflow_goal_time_headline
    else -> Res.string.runflow_free_headline
})

@Composable
private fun planSubtitle(plan: RunPlan): String = when (plan) {
    is RunPlan.Goal -> if (plan.goal.isDistance) stringResource(Res.string.runflow_goal_dist_sub)
        else stringResource(Res.string.runflow_goal_time_sub, goalName(plan.goal))
    else -> stringResource(Res.string.runflow_free_sub)
}

@Composable
private fun dietKindName(kind: DietSegmentKind): String = stringResource(when (kind) {
    DietSegmentKind.WARMUP -> Res.string.diet_seg_warmup
    DietSegmentKind.RUN -> Res.string.diet_seg_run
    DietSegmentKind.WALK -> Res.string.diet_seg_walk
    DietSegmentKind.COOLDOWN -> Res.string.diet_seg_cooldown
})

@Composable
private fun dietHeadline(segment: DietSegment): String = stringResource(when (segment.kind) {
    DietSegmentKind.WARMUP -> Res.string.diet_head_warmup
    DietSegmentKind.RUN -> Res.string.diet_head_run
    DietSegmentKind.WALK -> Res.string.diet_head_walk
    DietSegmentKind.COOLDOWN -> Res.string.diet_head_cooldown
})

/** "준비 걷기 3분" · "달리기 1회 / 3회" */
@Composable
private fun dietSubtitle(segment: DietSegment, routine: DietRoutine): String = when (segment.kind) {
    DietSegmentKind.RUN, DietSegmentKind.WALK ->
        stringResource(Res.string.diet_round_of, dietKindName(segment.kind), segment.round, routine.rounds)
    else -> dietKindName(segment.kind) + " " + minutesText(segment.seconds)
}

/** "3분 36초" 모양 — 남은 시간 한 줄 */
@Composable
private fun formatDurationWords(totalSec: Long): String {
    val m = totalSec / 60
    val sec = totalSec % 60
    return if (m > 0) stringResource(Res.string.runflow_min_sec, m.toInt(), sec.toInt())
    else stringResource(Res.string.runflow_sec, sec.toInt())
}

/** GPS 상태 알약 — 잡혔으면 시안, 찾는 중이면 흐리게 */
@Composable
private fun GpsChip(fix: Boolean, allowed: Boolean = true) {
    val color = if (fix) com.stepup.android.ui.theme.Cyan else Slate
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(color.copy(alpha = 0.10f))
            .border(1.dp, color.copy(alpha = 0.7f), RoundedCornerShape(50))
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(Icons.Filled.GpsFixed, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(
            text = stringResource(when {
                !allowed -> Res.string.run_location_disabled
                fix -> Res.string.run_gps_ok
                else -> Res.string.run_gps_search
            }),
            fontSize = 14.sp,
            fontWeight = FontWeight.Bold,
            color = if (fix) Snow else Silver,
        )
    }
}

/** 러닝 조작 버튼 — 어두운 바탕에 색 테. 일시정지와 종료가 같은 크기로 선다. */
@Composable
private fun RunControlButton(
    text: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    accent: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier = modifier
            .heightIn(min = 58.dp)
            .clip(shape)
            .background(accent.copy(alpha = 0.08f), shape)
            .border(1.5.dp, accent.copy(alpha = 0.75f), shape)
            .quietClickable(onClick)
            .padding(horizontal = 12.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(8.dp))
        Text(
            text = text,
            fontSize = 17.sp,
            fontWeight = FontWeight.Bold,
            color = if (accent == Snow) Snow else accent,
            maxLines = 1,
        )
    }
}

@Composable
private fun FinishStat(label: String, value: String, unit: String, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = Silver)
        AdaptiveNumber(value, 26.sp)
        if (unit.isNotEmpty()) Text(unit, style = MaterialTheme.typography.bodyMedium, color = Silver)
    }
}

/**
 * 같이 뛰는 중 실시간 순위 — 거리를 보이기로 한 사람만 숫자가 있고, 나머지는 "비공개"로 아래에 둔다.
 * 거리는 각 폰이 잰 화면용 값이다(적립과 무관).
 */
@Composable
fun TogetherRanking(members: List<com.stepup.android.data.repo.PartyMember>, myKm: Double) {
    val rows = members.map { m -> Triple(m, if (m.isMe) myKm else m.km, m.isMe) }
        .sortedWith(compareByDescending<Triple<com.stepup.android.data.repo.PartyMember, Double?, Boolean>> { it.second != null }
            .thenByDescending { it.second ?: 0.0 })
    Column(Modifier.fillMaxWidth().testTag("run-together-ranking"), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(stringResource(Res.string.run_together_title, members.size), color = Silver,
            style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(bottom = 4.dp))
        rows.forEachIndexed { index, (member, km, me) ->
            Row(Modifier.fillMaxWidth().heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(if (km != null) "${index + 1}" else "–", color = Slate, fontSize = 13.sp,
                    modifier = Modifier.width(18.dp))
                Text(
                    if (me) stringResource(Res.string.run_together_me) else member.name,
                    color = if (me) Snow else Silver, fontSize = 14.sp, maxLines = 1, modifier = Modifier.weight(1f),
                )
                Text(km?.let { "${com.stepup.android.domain.formatFixed((it).toDouble(), 2)} km" } ?: stringResource(Res.string.run_together_hidden),
                    color = if (km != null) Snow else Slate, fontSize = 13.sp)
            }
        }
    }
}

/** 위치가 안 잡히는 까닭 한 줄 + 고치러 가는 버튼 */
@Composable
private fun LocationHint(text: String, action: String, tag: String, onAction: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 8.dp).testTag(tag), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(text, color = Silver, style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
        TextButton(onClick = onAction) { Text(action) }
    }
}

/** 러닝 중 챌린지 예상 진행 — 확정은 저장 · 서버 확인 뒤 챌린지 화면에서 */
@Composable
private fun ChallengeRunStrip(focus: com.stepup.android.ui.screens.events.ChallengeFocus, value: Double) {
    val km = focus.kind == com.stepup.android.ui.screens.events.ChallengeKind.NIGHT
    fun fmt(v: Double) = if (km) "${com.stepup.android.domain.formatFixed((v).toDouble(), 1)}" else "${com.stepup.android.domain.formatGrouped((v.toLong()).toLong())}"
    val title = stringResource(when (focus.kind) {
        com.stepup.android.ui.screens.events.ChallengeKind.DAILY -> Res.string.challenge_daily_title
        com.stepup.android.ui.screens.events.ChallengeKind.WEEKLY -> Res.string.event_step_surge
        com.stepup.android.ui.screens.events.ChallengeKind.NIGHT -> Res.string.event_night_quest
    })
    val unit = stringResource(if (km) Res.string.challenge_unit_km else Res.string.challenge_unit_steps)
    val fraction = focus.fraction(value)
    Column(Modifier.fillMaxWidth().testTag("run-challenge-progress"), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(title, color = com.stepup.android.ui.theme.VoltText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f), maxLines = 1)
            Text("${fmt(value)} / ${fmt(focus.target)} $unit", color = Snow, fontSize = 13.sp)
            Spacer(Modifier.width(10.dp))
            Text("${(fraction * 100).toInt()}%", color = Snow, fontSize = 13.sp)
        }
        BarMeter(fraction = fraction, height = 5.dp)
        Text(stringResource(Res.string.challenge_run_expected), color = Slate, fontSize = 11.sp)
    }
}

/** 러닝 지도의 위 · 아래가 바닥색에 녹아드는 띠(높이 비율) — 그 사이가 또렷한 곳 */
private const val MAP_FADE_TOP = 0.14f
private const val MAP_FADE_BOTTOM = 0.72f
