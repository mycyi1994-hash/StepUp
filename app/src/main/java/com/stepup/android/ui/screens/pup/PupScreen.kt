package com.stepup.android.ui.screens.pup

import android.widget.Toast
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Pets
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.airbnb.lottie.compose.LottieAnimation
import com.airbnb.lottie.compose.LottieCompositionSpec
import com.airbnb.lottie.compose.LottieConstants
import com.airbnb.lottie.compose.animateLottieCompositionAsState
import com.airbnb.lottie.compose.rememberLottieComposition
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupAction
import com.stepup.android.domain.PupFed
import com.stepup.android.domain.PupRewardKind
import com.stepup.android.domain.PupState
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpSpinner
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpColors

/*
 * 스댕이 키우기 = 출석 이벤트(서버 0129, 2026-11-28 — 사용자 "스댕이 키우기는 출석체크 이벤트", 고른 안은 모두 추천안).
 *
 * 하루 한 번 밥 주기 = 출석(성장 1) · 그날 목표 걸음을 채우면 간식(성장 1 더) · 성장 30 이면 7단계(다 키움 → 배지, 다음 날 새 시즌) ·
 * 단계마다 상자 · 아이템(SUP 를 바로 주지 않는다). 숫자는 모두 서버 값(PupState) — 앱은 셈하지 않는다.
 * 서버에 0129 가 없거나 꺼져 있으면 "곧 열려요"(입구는 테스트 판에만).
 *
 * 그림: 방은 시제품 캡처에서 잘라 낸 `pup_room_<단계>`(어두운 테마는 `_d` — 앱 테마는 앱 설정이라 drawable-night 를 쓰지 않는다),
 * 강아지는 `assets/pup/lv<단계>/` 의 json(Lottie, 1080 정사각, 발 위치 540 · 900). 밥을 주면 쓰다듬기 움직임이 한 번 돈다.
 */
object PupFeature {
    /** 테스트 판은 서버를 보기 전에도 입구를 연다(미리보기) */
    val TEST: Boolean get() = com.stepup.android.BuildConfig.TEST_TOOLS

    /**
     * 스댕이 화면을 여는가(2026-11-29 사용자 "누르면 팝업창 뜨면서 준비중") — false 면 러닝 홈 배너는 "준비 중" 팝업만 띄우고
     * 내 정보 줄은 숨긴다. 열 때 true 로 바꾸면 예전처럼 서버가 켰을 때(또는 테스트 판) 스댕이 화면으로 간다.
     */
    const val OPEN = false

    /** 새 경제 화면(0140) — 최종 판단은 서버 on · economy · holdout(기획서 25.2) */
    const val ECONOMY_UI = true

    /** 같이 달린 사람 방(1-b+ · 2차) — 아직 닫음 */
    const val FRIENDS = false

    /**
     * 입구(러닝 홈 배너 · 내 정보)에서 스댕이 화면으로 가는가. 열었고 서버가 켠 것을 읽었거나 테스트 판이면 간다(0129).
     * [OPEN] 이 false 인 동안에도 테스트 판은 서버가 새 경제를 켜 주면(pup_economy_rule TEST · ON) 새 화면으로 간다.
     * 대조군(holdout)은 늘 "준비 중" 팝업(18.1 숨김).
     */
    fun shown(state: com.stepup.android.domain.PupState?, economy: com.stepup.android.domain.PupEconomy? = null): Boolean {
        if (economy?.holdout == true) return false
        if (OPEN && (TEST || state?.on == true)) return true
        return TEST && ECONOMY_UI && state?.on == true && economy?.economy == true
    }
}

/** 일곱 단계 — 시제품의 이름 · 방 · 바탕색 · 강아지 크기(방 그림 높이에 대한 비율) · 발 위치 */
private class PupStage(
    val level: Int,
    @StringRes val name: Int,
    @DrawableRes val room: Int,
    @DrawableRes val roomNight: Int,
    val light: Color,
    val night: Color,
    /** 방 그림 안의 발 위치(0 ~ 1) */
    val footX: Float,
    val footY: Float,
    /** 강아지 키 / 방 그림 높이 */
    val height: Float,
    /** 이 단계 Lottie 안에서 강아지 키(px, 1080 정사각 안) */
    val artHeight: Float,
)

// 시제품 data.js 의 PUP · LOTTIE 값 — 화면(1598px) 기준을 잘라 낸 방(150 ~ 615px)으로 옮겼다
private const val SCREEN_H = 1598f
private const val CROP_TOP = 150f
private const val CROP_H = 465f
private fun footY(screen: Float) = (screen * SCREEN_H - CROP_TOP) / CROP_H
private fun tall(screen: Float) = screen * SCREEN_H / CROP_H

private val Stages = listOf(
    PupStage(1, R.string.pup_stage_1, R.drawable.pup_room_1, R.drawable.pup_room_1_d, Color(0xFFE5E1EF), Color(0xFF211E33), .490f, footY(.3120f), tall(.0727f), 300f),
    PupStage(2, R.string.pup_stage_2, R.drawable.pup_room_2, R.drawable.pup_room_2_d, Color(0xFFF5E5E8), Color(0xFF2C1F29), .490f, footY(.3082f), tall(.1148f), 420f),
    PupStage(3, R.string.pup_stage_3, R.drawable.pup_room_3, R.drawable.pup_room_3_d, Color(0xFFE7EEDE), Color(0xFF1C2627), .490f, footY(.3131f), tall(.1131f), 470f),
    PupStage(4, R.string.pup_stage_4, R.drawable.pup_room_4, R.drawable.pup_room_4_d, Color(0xFFDBF0E9), Color(0xFF112929), .490f, footY(.3156f), tall(.1397f), 520f),
    PupStage(5, R.string.pup_stage_5, R.drawable.pup_room_5, R.drawable.pup_room_5_d, Color(0xFFF2E7D5), Color(0xFF272530), .504f, footY(.3462f), tall(.1746f), 560f),
    PupStage(6, R.string.pup_stage_6, R.drawable.pup_room_6, R.drawable.pup_room_6_d, Color(0xFFDCEAF5), Color(0xFF13253B), .501f, footY(.3436f), tall(.1589f), 600f),
    PupStage(7, R.string.pup_stage_7, R.drawable.pup_room_7, R.drawable.pup_room_7_d, Color(0xFFD5DCF6), Color(0xFF171D3F), .510f, footY(.3338f), tall(.1994f), 640f),
)

private const val LOTTIE_SIZE = 1080f
private const val LOTTIE_FOOT_X = 540f
private const val LOTTIE_FOOT_Y = 900f

private sealed interface PupLoad {
    data object Loading : PupLoad
    data object SignIn : PupLoad
    data object Failed : PupLoad
    data class Ready(val state: PupState) : PupLoad
}

@Composable
fun PupScreen(onBack: () -> Unit) {
    val repo = ServiceLocator.pup
    val known by repo.state.collectAsStateWithLifecycle()
    val missing by repo.missing.collectAsStateWithLifecycle()
    var load by remember { mutableStateOf<PupLoad>(known?.let { PupLoad.Ready(it) } ?: PupLoad.Loading) }
    var busy by remember { mutableStateOf(false) }
    var reload by remember { mutableIntStateOf(0) }
    var pets by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val feedback = com.stepup.android.ui.experience.LocalFeedback.current
    LaunchedEffect(reload) {
        load = when (val r = repo.refresh()) {
            is PupCall.Ok -> PupLoad.Ready(r.value)
            PupCall.Missing -> PupLoad.Ready(PupState.OFF)
            PupCall.SignIn -> PupLoad.SignIn
            PupCall.Failed -> known?.let { PupLoad.Ready(it) } ?: PupLoad.Failed
        }
    }
    val state = (load as? PupLoad.Ready)?.state ?: (if (missing) PupState.OFF else null)
    val shownStage = (state?.stage ?: 1).coerceIn(1, Stages.size)
    val stage = Stages[shownStage - 1]
    // 방 배경음 — 단계에 맞는 곡을 이 화면에 있는 동안만 반복, 나가면 0.5초 동안 줄이며 멈춘다(배치표 2026-11-26)
    val room = com.stepup.android.ui.experience.AmbientScene.pupRoom(state?.stage?.takeIf { it > 0 })
    androidx.compose.runtime.DisposableEffect(feedback, room) {
        feedback?.setAmbientScene(room)
        onDispose { feedback?.setAmbientScene(null) }
    }
    // 하루 첫 방문이면 이름을 부른다(sfx_call) — 앱이 켜진 동안 하루 한 번
    LaunchedEffect(state?.on) {
        val today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul"))
        if (state?.on == true && PupSounds.calledOn != today) {
            PupSounds.calledOn = today
            delay(PupSounds.LOTTIE_LEAD_MS)
            feedback?.play(com.stepup.android.ui.experience.FeedbackCue.PupCall)
        }
    }
    val dark = StepUpColors.dark
    val page = if (dark) stage.night else stage.light
    val card = if (dark) Color.White.copy(alpha = .08f) else Color.White
    val c = StepUpUi.colors

    // 밥 주기 뒤 알림 한 줄 — 밥 · 간식, 단계가 올랐으면 그 이름, 받은 보상, 다 키웠으면 배지
    val mealText = stringResource(R.string.pup_fed_meal)
    val snackText = stringResource(R.string.pup_fed_snack)
    val failedText = stringResource(R.string.pup_feed_failed)
    val completedText = stringResource(R.string.pup_completed)
    val stageUpFormat = stringResource(R.string.pup_stage_up)
    val gotFormat = stringResource(R.string.pup_got_reward_0129)
    val stageNames = Stages.map { stringResource(it.name) }
    val rewardNames = rewardNames()
    val feed: () -> Unit = {
        if (!busy) {
            busy = true
            scope.launch {
                try {
                    when (val r = repo.feed()) {
                        is PupCall.Ok -> {
                            val f = r.value
                            load = PupLoad.Ready(f.state)
                            if (f.fed != null) {
                                pets++
                                PupSounds.afterFeed(feedback, scope, f.state.stage, stageUp = f.stageUp, completed = f.completed,
                                    gift = f.newRewards.isNotEmpty())
                                val lines = buildList {
                                    add(if (f.fed == PupFed.Snack) snackText else mealText)
                                    if (f.completed) add(completedText)
                                    else if (f.stageUp) stageNames.getOrNull(f.state.stage - 1)?.let { add(String.format(stageUpFormat, it)) }
                                    f.newRewards.mapNotNull { rw -> rw.kind?.let { rewardNames(it) } }.forEach { add(String.format(gotFormat, it)) }
                                }
                                Toast.makeText(context, lines.joinToString("\n"), Toast.LENGTH_LONG).show()
                            }
                        }
                        PupCall.Missing -> load = PupLoad.Ready(PupState.OFF)
                        PupCall.SignIn -> load = PupLoad.SignIn
                        PupCall.Failed -> Toast.makeText(context, failedText, Toast.LENGTH_SHORT).show()
                    }
                } finally {
                    busy = false
                }
            }
        }
    }

    Column(Modifier.fillMaxSize().background(page).testTag("pup-screen")) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
            Box(Modifier.fillMaxWidth()) {
                PupRoom(stage, pets)
                Row(
                    Modifier.statusBarsPadding().padding(horizontal = 8.dp).height(52.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        Modifier.size(44.dp).clip(RoundedCornerShape(22.dp))
                            .feedbackClickable(cue = com.stepup.android.ui.experience.FeedbackCue.PupTap, onClick = onBack).testTag("pup-back"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, stringResource(R.string.cd_back), tint = c.label)
                    }
                    Text(stringResource(R.string.pup_title), style = StepUpUi.type.navTitle.copy(fontSize = 20.sp), color = c.label)
                }
            }
            Column(Modifier.padding(horizontal = StepUpUi.Gutter), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                when {
                    load == PupLoad.Loading && state == null -> PupCard(card) {
                        Box(Modifier.fillMaxWidth().height(80.dp), contentAlignment = Alignment.Center) { StepUpSpinner() }
                    }
                    load == PupLoad.SignIn -> PupCard(card) {
                        Text(stringResource(R.string.pup_sign_in), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.testTag("pup-sign-in"))
                    }
                    load == PupLoad.Failed -> PupCard(card) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(stringResource(R.string.pup_failed), color = c.label, fontSize = 16.sp, fontWeight = FontWeight.SemiBold,
                                modifier = Modifier.weight(1f).testTag("pup-failed"))
                            Text(stringResource(R.string.pup_retry), color = c.accentText, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                                modifier = Modifier.clip(RoundedCornerShape(12.dp)).feedbackClickable { load = PupLoad.Loading; reload++ }
                                    .padding(horizontal = 8.dp, vertical = 10.dp).testTag("pup-retry"))
                        }
                    }
                    state != null && !state.on -> PupCard(card) {
                        Text(stringResource(R.string.pup_soon), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.testTag("pup-closed"))
                    }
                    state != null -> {
                        PupGrowthCard(state, card)
                        PupTodayCard(state, card)
                        PupRewardsCard(state, card, rewardNames)
                    }
                }
                Spacer(Modifier.height(8.dp))
            }
        }
        val action = state?.action ?: PupAction.Closed
        Column(Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 8.dp, bottom = 12.dp).navigationBarsPadding()) {
            PrimaryButton(
                stringResource(
                    when (action) {
                        PupAction.Meal -> R.string.pup_feed
                        PupAction.Snack -> R.string.pup_action_snack
                        PupAction.WaitGoal -> R.string.pup_action_wait_goal
                        PupAction.DoneToday -> R.string.pup_action_done
                        PupAction.Grown -> R.string.pup_action_grown
                        PupAction.Closed -> R.string.pup_soon
                    },
                ),
                feed, arrow = false,
                state = when {
                    busy -> ButtonState.Loading
                    action == PupAction.Meal || action == PupAction.Snack -> ButtonState.Idle
                    else -> ButtonState.Disabled
                },
                modifier = Modifier.fillMaxWidth().testTag("pup-feed"),
            )
            // 밥을 준 뒤 꺼진 버튼 아래 회색 한 줄(P-36, 기획서 22장 pup_snack_when)
            if (action == PupAction.WaitGoal) {
                Text(
                    stringResource(R.string.pup_snack_when), color = c.secondaryLabel, fontSize = 13.sp,
                    modifier = Modifier.fillMaxWidth().padding(top = 8.dp).testTag("pup-snack-when"),
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                )
            }
        }
    }
}

/** 단계 · 시즌 · 다음 단계까지 · 막대 · 배지 */
@Composable
private fun PupGrowthCard(state: PupState, card: Color) {
    val c = StepUpUi.colors
    PupCard(card) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (state.stage > 0) {
                Text("Lv.${state.stage}", color = c.secondaryLabel, fontSize = 15.sp, fontWeight = FontWeight.Medium)
                Spacer(Modifier.width(8.dp))
            }
            Text(
                stringResource(Stages.getOrNull(state.stage - 1)?.name ?: R.string.pup_stage_0),
                color = c.label, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.weight(1f).testTag("pup-stage-name"),
            )
            Text(stringResource(R.string.pup_season, state.season), color = c.accentText, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(RoundedCornerShape(50)).background(c.fill).padding(horizontal = 10.dp, vertical = 5.dp)
                    .testTag("pup-season"))
        }
        Spacer(Modifier.height(10.dp))
        val next = state.toNext
        val nextName = Stages.getOrNull(state.stage)?.name
        Text(
            when {
                state.grown -> stringResource(R.string.pup_grown_body)
                next != null && nextName != null -> stringResource(R.string.pup_to_next, stringResource(nextName), next)
                else -> stringResource(R.string.pup_last_stage)
            },
            color = c.label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("pup-next"),
        )
        Spacer(Modifier.height(10.dp))
        PupBar(state.stageFraction)
        if (state.seasonsDone > 0) {
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("pup-badges")) {
                Icon(Icons.Rounded.EmojiEvents, null, tint = c.accentText, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.pup_badges, state.seasonsDone), color = c.label, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/** 오늘 출석 — 밥 · 간식 */
@Composable
private fun PupTodayCard(state: PupState, card: Color) {
    val c = StepUpUi.colors
    PupCard(card) {
        Text(stringResource(R.string.pup_today), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(12.dp))
        Row(Modifier.fillMaxWidth()) {
            PupCheck(stringResource(R.string.pup_food), state.fedToday,
                stringResource(if (state.fedToday) R.string.pup_given else R.string.pup_not_yet), Modifier.weight(1f).testTag("pup-today-meal"))
            PupCheck(
                stringResource(R.string.pup_snack), state.snackToday,
                stringResource(
                    when {
                        state.snackToday -> R.string.pup_given
                        state.snackReady -> R.string.pup_snack_ready
                        state.grown -> R.string.pup_entry_grown
                        else -> R.string.pup_snack_how
                    },
                ),
                Modifier.weight(1f).testTag("pup-today-snack"),
            )
        }
        if (state.accountNew) {
            Spacer(Modifier.height(8.dp))
            Text(stringResource(R.string.pup_account_new), color = c.secondaryLabel, fontSize = 13.sp, modifier = Modifier.testTag("pup-account-new"))
        }
    }
}

@Composable
private fun PupCheck(label: String, done: Boolean, status: String, modifier: Modifier) {
    val c = StepUpUi.colors
    Row(modifier.padding(end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(18.dp)).background(if (done) c.primary else c.fill),
            contentAlignment = Alignment.Center,
        ) {
            Icon(if (done) Icons.Rounded.Check else Icons.Rounded.Pets, null, tint = if (done) Color.White else c.secondaryLabel,
                modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(10.dp))
        Column {
            Text(label, color = c.label, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(status, color = if (done) c.accentText else c.secondaryLabel, fontSize = 13.sp)
        }
    }
}

/** 단계 보상 — 단계 이름 · 보상 · 받음 / 필요한 성장(보상이 없는 단계는 줄이 없다) */
@Composable
private fun PupRewardsCard(state: PupState, card: Color, rewardNames: (PupRewardKind) -> String) {
    val c = StepUpUi.colors
    val rows = state.rewards.filter { it.kind != null }
    if (rows.isEmpty()) return
    PupCard(card) {
        Text(stringResource(R.string.pup_rewards_title), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(6.dp))
        rows.forEach { r ->
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag("pup-reward-${r.stage}"), verticalAlignment = Alignment.CenterVertically) {
                Text("Lv.${r.stage}", color = c.secondaryLabel, fontSize = 13.sp, fontWeight = FontWeight.Medium, modifier = Modifier.width(40.dp))
                Column(Modifier.weight(1f)) {
                    Text(Stages.getOrNull(r.stage - 1)?.name?.let { stringResource(it) }.orEmpty(), color = c.label, fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold)
                    Text(r.kind?.let { rewardNames(it) }.orEmpty(), color = c.secondaryLabel, fontSize = 13.sp)
                }
                if (r.got) {
                    Icon(Icons.Rounded.Check, null, tint = c.accentText, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(stringResource(R.string.pup_reward_got), color = c.accentText, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                } else {
                    Text(stringResource(R.string.pup_reward_at, Stages.getOrNull(r.stage - 1)?.name?.let { stringResource(it) }.orEmpty()), color = c.secondaryLabel, fontSize = 13.sp)
                }
            }
        }
    }
}

/** 보상 이름 — 아이템은 가방과 같은 이름, 상자는 일반 · 상급(밥 주기 뒤 알림에서도 쓰게 글을 미리 읽어 둔다) */
@Composable
internal fun rewardNames(): (PupRewardKind) -> String {
    val box = stringResource(R.string.pup_reward_box)
    val gift = stringResource(R.string.pup_reward_gift)
    val items = com.stepup.android.domain.ItemKind.entries.associateWith { com.stepup.android.ui.screens.items.itemName(it) }
    return { kind ->
        when (kind) {
            is PupRewardKind.Box -> if (kind.gift) gift else box
            is PupRewardKind.Item -> items[kind.kind].orEmpty()
        }
    }
}

/** 방 그림 위에 강아지(Lottie) — 가만히 있을 때 숨쉬기, 누르면 쓰다듬기 한 번 */
@Composable
private fun PupRoom(stage: PupStage, pets: Int = 0) {
    BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio(720f / CROP_H)) {
        Image(painterResource(if (StepUpColors.dark) stage.roomNight else stage.room), null, Modifier.fillMaxSize(), contentScale = ContentScale.FillBounds)
        var touches by remember(stage.level) { mutableIntStateOf(0) }
        val feedback = com.stepup.android.ui.experience.LocalFeedback.current
        val scope = rememberCoroutineScope()
        // 밥을 주면 쓰다듬기 한 번
        LaunchedEffect(pets) { if (pets > 0) touches++ }
        val idle by rememberLottieComposition(LottieCompositionSpec.Asset("pup/lv${stage.level}/idle_loop.json"))
        val touch by rememberLottieComposition(LottieCompositionSpec.Asset("pup/lv${stage.level}/touch.json"))
        val touching = touches > 0
        val progress by animateLottieCompositionAsState(
            if (touching) touch else idle,
            iterations = if (touching) 1 else LottieConstants.IterateForever,
            restartOnPlay = true,
        )
        if (touching && progress >= 1f) touches = 0
        // 강아지 크기 — 방 높이 × 비율이 Lottie 안 강아지 키가 되도록 1080 정사각을 키운다
        val scale = maxHeight * stage.height / stage.artHeight
        val box = scale * LOTTIE_SIZE
        val left = maxWidth * stage.footX - scale * LOTTIE_FOOT_X
        val top = maxHeight * stage.footY - scale * LOTTIE_FOOT_Y
        LottieAnimation(
            composition = if (touching) touch else idle,
            progress = { progress },
            modifier = Modifier.offset(left, top).size(box)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {
                    touches++
                    // 쓰다듬기 움직임이 시작하고 50ms 뒤(sfx_touch)
                    scope.launch { delay(PupSounds.LOTTIE_LEAD_MS); feedback?.play(com.stepup.android.ui.experience.FeedbackCue.PupTouch) }
                }
                .testTag("pup-dog"),
        )
    }
}

@Composable
private fun PupCard(color: Color, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(color).padding(20.dp)) { content() }
}

@Composable
private fun PupBar(fraction: Float) {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(c.fill)) {
        if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction).height(6.dp).clip(RoundedCornerShape(3.dp)).background(c.primary))
    }
}

/** 러닝 홈 · 내 정보의 한 줄 — "스댕이 키우기 · 오늘 밥을 주세요 ›"(서버 값을 아직 모르면 이름만) */
@Composable
fun PupEntryRow(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val state by ServiceLocator.pup.state.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { runCatching { ServiceLocator.pup.refresh() } }
    val status = state?.let { s ->
        when (s.action) {
            PupAction.Meal -> R.string.pup_entry_meal
            PupAction.Snack -> R.string.pup_entry_snack
            PupAction.WaitGoal, PupAction.DoneToday -> R.string.pup_entry_done
            PupAction.Grown -> R.string.pup_entry_grown
            PupAction.Closed -> R.string.pup_soon
        }
    } ?: if (PupFeature.TEST) R.string.pup_soon else null
    val todo = state?.action == PupAction.Meal || state?.action == PupAction.Snack
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).feedbackClickable(onClick = onClick)
            .padding(horizontal = 4.dp, vertical = 12.dp).testTag("pup-entry"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Rounded.Pets, null, tint = c.label, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(10.dp))
        Text(stringResource(R.string.pup_title), color = c.label, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.width(8.dp))
        Text(status?.let { stringResource(it) }.orEmpty(), color = if (todo) c.accentText else c.secondaryLabel, fontSize = 14.sp,
            fontWeight = if (todo) FontWeight.Bold else FontWeight.Normal, modifier = Modifier.weight(1f).testTag("pup-entry-status"))
        if (todo) {
            Box(Modifier.size(8.dp).clip(RoundedCornerShape(4.dp)).background(c.primary))
            Spacer(Modifier.width(6.dp))
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = c.secondaryLabel, modifier = Modifier.size(20.dp))
    }
}

/**
 * 스댕이 방 소리(배치표 2026-11-26 — design/sound-2026-11-26). 밥: Lv.1 ~ 2 우유 · Lv.3 ~ 그릇.
 * 단계가 오르면 새 모습(sfx_grow) 뒤 축하(sfx_levelup), 다 키우면 졸업(sfx_graduate), 보상을 받으면 선물(sfx_gift).
 * 산책 · 재우기 · 꾸미기 · 이름 짓기 · 도장 소리(sfx_leash · sfx_steps · sfx_walked · sfx_yawn · sfx_sleep · sfx_dress ·
 * sfx_name · sfx_medal · sfx_play)는 그 기능이 생길 때 FeedbackCue 의 같은 이름으로 낸다.
 */
internal object PupSounds {
    /** 로티 동작이 시작하고 소리가 나기까지 */
    const val LOTTIE_LEAD_MS = 50L
    /** 밥 먹는 소리 뒤 단계 소리까지 */
    private const val AFTER_EAT_MS = 2_800L
    /** 새 모습(sfx_grow) 뒤 축하(sfx_levelup)까지 */
    private const val GROW_TO_LEVELUP_MS = 1_050L
    /** 오늘 이름을 부른 날(앱이 켜진 동안) */
    var calledOn: java.time.LocalDate? = null

    fun eatCue(stage: Int) = if (stage <= 2) com.stepup.android.ui.experience.FeedbackCue.PupEatMilk
        else com.stepup.android.ui.experience.FeedbackCue.PupEatBowl

    fun afterFeed(
        feedback: com.stepup.android.ui.experience.ExperienceFeedback?,
        scope: kotlinx.coroutines.CoroutineScope,
        stage: Int,
        stageUp: Boolean,
        completed: Boolean,
        gift: Boolean,
    ) {
        if (feedback == null) return
        scope.launch {
            // 밥은 먹기 전 단계의 그릇으로 — 단계가 올랐으면 한 단계 아래
            delay(LOTTIE_LEAD_MS)
            feedback.play(eatCue(if (stageUp) stage - 1 else stage))
            when {
                completed -> { delay(AFTER_EAT_MS); feedback.play(com.stepup.android.ui.experience.FeedbackCue.PupGraduate) }
                stageUp -> {
                    delay(AFTER_EAT_MS)
                    feedback.play(com.stepup.android.ui.experience.FeedbackCue.PupGrow)
                    delay(GROW_TO_LEVELUP_MS)
                    feedback.play(com.stepup.android.ui.experience.FeedbackCue.PupLevelUp)
                }
            }
            if (gift) { delay(AFTER_EAT_MS); feedback.play(com.stepup.android.ui.experience.FeedbackCue.PupGift) }
        }
    }
}
