package com.stepup.android.ui.screens.setup

import org.jetbrains.compose.resources.painterResource
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.LiteFeature
import com.stepup.android.ui.components.BlueToast
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.SetupWordmark
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.cachedPainterResource
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.LocalMotion
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.lite.LiteSwitch
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.StopBrush
import kotlinx.coroutines.withContext

/** 첫 설정의 판 고르기 — LITE 를 고를 수 있는지 */
object EditionChooser {
    /** 이 판은 누구에게나 LITE 를 잠근다(2026-12-02 사용자 "지금 버전에는 lite를 막아둘거"). 열 때 true — 그래도 LITE 를 쓸 수 있는 빌드에서만 */
    val LITE_OPEN: Boolean = false

    val liteOpen: Boolean get() = LITE_OPEN && LiteFeature.AVAILABLE
}

/**
 * 첫 설정(2026-12-02 시안 7-3) — 로그인한 새 회원에게 한 번, 어떤 StepUp(PRO · LITE)으로 시작할지 고른다.
 *
 * 예전의 모드(라이트 · 러너) 단계를 대신한다 — 그 값은 어디서도 읽지 않았다(저장된 값은 지우지 않고 더는 쓰지 않는다).
 * 키 · 몸무게 · 목표 몸무게는 묻지 않는다(2026-12-02 사용자 "빼자"). 예전에 저장한 몸 정보는 그대로 둔다.
 * - LITE 는 잠겨 있다([EditionChooser.LITE_OPEN]) — 누르면 고르지 않고 "곧 열려요"만.
 * - 시작은 판과 "첫 설정 봤음"을 저장한 **뒤에** 나간다. 저장하는 동안 다시 누를 수 없고, 실패하면 머물며 알린다.
 */
@Composable
fun S2SetupFlow(onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    val prefs = AppServices.userPrefs
    var picked by rememberSaveable { mutableStateOf(Edition.PRO) }
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }
    var notice by remember { mutableStateOf<String?>(null) }
    val soon = stringResource(Res.string.edition_lite_soon)
    LaunchedEffect(notice) {
        if (notice != null) {
            delay(2_000)
            notice = null
        }
    }
    val liteOpen = EditionChooser.liteOpen

    fun start() {
        if (saving) return
        saving = true
        saveFailed = false
        val chosen = picked
        scope.launch {
            try {
                // 판이 바뀌면 뿌리가 이 화면을 바로 치운다 — 남은 저장이 끊기지 않게
                withContext(NonCancellable) {
                    if (chosen == Edition.LITE) {
                        check(LiteSwitch.to(Edition.LITE))
                    } else {
                        prefs.setEdition(Edition.PRO)
                    }
                    prefs.setS2SetupSeen()
                }
                onDone()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                saveFailed = true
            } finally {
                saving = false
            }
        }
    }

    EditionChooserContent(
        selected = picked,
        liteOpen = liteOpen,
        changeLaterShown = LiteFeature.AVAILABLE,
        onPick = { edition ->
            if (edition == Edition.LITE && !liteOpen) notice = soon else picked = edition
        },
        onStart = ::start,
        busy = saving,
        failed = saveFailed,
        notice = notice,
    )
}

/**
 * 판 고르기 화면(상태 없음) — 왼쪽 위 로고 · 큰 제목 · 카드 둘(스댕이가 카드 위로 튀어나온다) · 아래 주 버튼 하나.
 * 카드 색은 테마와 상관없이 그대로(PRO 파랑 · LITE 노랑), 바탕만 테마를 따른다.
 * [changeLaterShown] = "나중에 내 정보에서 바꿀 수 있어요" — 판을 바꾸는 길이 있는 빌드에서만(스토어 판은 PRO 만이라 쓰지 않는다).
 */
@Composable
fun EditionChooserContent(
    selected: Edition,
    liteOpen: Boolean,
    changeLaterShown: Boolean,
    onPick: (Edition) -> Unit,
    onStart: () -> Unit,
    busy: Boolean = false,
    failed: Boolean = false,
    notice: String? = null,
) {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxSize().background(c.background).testTag("s2-setup")) {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                Spacer(Modifier.height(20.dp))
                SetupWordmark(138.dp, Modifier.padding(horizontal = 24.dp))
                Spacer(Modifier.height(14.dp))
                Text(
                    stringResource(Res.string.edition_pick_title),
                    style = StepUpUi.type.largeTitle.copy(fontSize = 27.sp, lineHeight = 35.sp),
                    color = c.label,
                    modifier = Modifier.padding(horizontal = 24.dp).semantics { heading() },
                )
                if (changeLaterShown) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        stringResource(Res.string.edition_pick_sub),
                        style = StepUpUi.type.body.copy(fontSize = 14.sp, lineHeight = 20.sp),
                        color = c.secondaryLabel,
                        modifier = Modifier.padding(horizontal = 24.dp),
                    )
                }
                Spacer(Modifier.height(20.dp))
                EditionCard(
                    edition = Edition.PRO,
                    picked = selected == Edition.PRO,
                    locked = false,
                    onClick = { onPick(Edition.PRO) },
                )
                Spacer(Modifier.height(16.dp))
                EditionCard(
                    edition = Edition.LITE,
                    picked = selected == Edition.LITE,
                    locked = !liteOpen,
                    onClick = { onPick(Edition.LITE) },
                )
                Spacer(Modifier.height(20.dp))
            }
            Column(
                Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 6.dp, bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (failed) {
                    RunNotice(
                        stringResource(Res.string.setup_save_failed), kind = RunNoticeKind.Error,
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }, tag = "setup-save-failed",
                    )
                }
                PrimaryButton(
                    stringResource(if (selected == Edition.LITE) Res.string.edition_start_lite else Res.string.edition_start_pro),
                    onStart,
                    Modifier.fillMaxWidth().testTag("setup-primary"),
                    state = if (busy) ButtonState.Loading else ButtonState.Idle,
                    arrow = false,
                )
            }
        }
        BlueToast(
            notice,
            Modifier.align(Alignment.BottomCenter).safeDrawingPadding().padding(horizontal = 24.dp, vertical = 84.dp),
            success = false, tag = "edition-lite-soon",
        )
    }
}

private val ProTop = Color(0xFF0E1F5C)
private val ProBottom = Color(0xFF3D74FA)
private val ProEdge = Color(0xFF6E9BFF)
private val LiteTop = Color(0xFFFFF1B8)
private val LiteBottom = Color(0xFFFFD66B)
private val LiteInk = Color(0xFF5A4300)

/** 그림이 카드 위로 튀어나오는 높이 · 그림 너비(시안 7-3: PRO 160 · 위로 92, LITE 120 · 위로 86) */
private class PupPlace(val res: org.jetbrains.compose.resources.DrawableResource, val width: Dp, val aspect: Float, val above: Dp)

private val ProPup = PupPlace(Res.drawable.edition_pup_pro, 160.dp, 531f / 554f, 92.dp)
private val LitePup = PupPlace(Res.drawable.edition_pup_lite, 112.dp, 173f / 164f, 78.dp)

@Composable
private fun EditionCard(edition: Edition, picked: Boolean, locked: Boolean, onClick: () -> Unit) {
    val pro = edition == Edition.PRO
    val shape = RoundedCornerShape(30.dp)
    val pup = if (pro) ProPup else LitePup
    val ink = if (pro) Color.White else LiteInk
    Box(
        Modifier.fillMaxWidth()
            .feedbackClickable(cue = if (locked) FeedbackCue.Tap else FeedbackCue.Select, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) { selected = picked }
            .testTag("edition-${edition.name.lowercase()}"),
    ) {
        // 카드 — 그림이 올라탈 자리만큼 아래에서 시작한다
        Column(
            Modifier.padding(top = pup.above).padding(horizontal = 20.dp).fillMaxWidth()
                .then(
                    if (pro) Modifier.shadow(if (picked) 22.dp else 0.dp, shape, ambientColor = ProBottom, spotColor = ProBottom)
                    else Modifier,
                )
                .alpha(if (locked) .72f else 1f)
                .clip(shape)
                .background(
                    Brush.linearGradient(if (pro) listOf(ProTop, ProBottom) else listOf(LiteTop, LiteBottom)),
                    shape,
                )
                .then(
                    when {
                        pro && picked -> Modifier.border(2.dp, ProEdge, shape)
                        picked -> Modifier.border(2.dp, LiteInk.copy(alpha = .6f), shape)
                        else -> Modifier
                    },
                )
                .padding(start = 24.dp, end = 24.dp, top = pup.width * (1f / pup.aspect) - pup.above + if (pro) 12.dp else 28.dp, bottom = 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                Text(
                    stringResource(if (pro) Res.string.edition_pro else Res.string.edition_lite),
                    style = StepUpUi.type.largeTitle.copy(fontSize = 30.sp, lineHeight = 36.sp, letterSpacing = 0.sp),
                    color = ink,
                )
                if (locked) {
                    Spacer(Modifier.width(8.dp))
                    SoonChip()
                }
            }
            Spacer(Modifier.height(6.dp))
            Text(
                stringResource(if (pro) Res.string.edition_pro_body else Res.string.edition_lite_body),
                style = StepUpUi.type.body.copy(fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.Medium),
                color = if (pro) Color.White.copy(alpha = .88f) else LiteInk,
                textAlign = TextAlign.Center,
            )
        }
        // 고름 표시 — 카드 오른쪽 위 흰 원 + 파란 체크
        if (picked) {
            Box(
                Modifier.align(Alignment.TopEnd).padding(top = pup.above + 18.dp, end = 40.dp).size(32.dp)
                    .clip(CircleShape).background(Color.White).testTag("edition-${edition.name.lowercase()}-check"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Rounded.Check, contentDescription = null, tint = ProBottom, modifier = Modifier.size(20.dp))
            }
        }
        PupArt(pup, running = pro, dim = locked, modifier = Modifier.align(Alignment.TopCenter))
    }
}

/** 카드 위로 튀어나온 스댕이 — PRO 는 달리는 듯 살짝 위아래로 흔들리고(동작 줄이기면 멈춤) 왼쪽에 속도 줄 셋 */
@Composable
private fun PupArt(pup: PupPlace, running: Boolean, dim: Boolean, modifier: Modifier) {
    val motion = LocalMotion.current
    val bobbing = running && motion.decorative
    val loop = rememberInfiniteTransition(label = "editionPupRun")
    val lift = loop.animateFloat(0f, 1f, infiniteRepeatable(tween(340, easing = LinearEasing), RepeatMode.Reverse), label = "lift")
    val tilt = loop.animateFloat(-1f, 1f, infiniteRepeatable(tween(680, easing = LinearEasing), RepeatMode.Reverse), label = "tilt")
    val extra = if (running) SpeedRoom else 0.dp
    // 속도 줄은 바탕 위에 그린다 — 밝은 테마에서는 흰 줄이 보이지 않아 옅은 파랑
    val lineColor = if (StepUpUi.colors.dark) Color.White.copy(alpha = .7f) else ProBottom.copy(alpha = .35f)
    val height = pup.width / pup.aspect
    Box(modifier.width(pup.width + extra).height(height)) {
        if (running) {
            // 속도 줄 — 스댕이 왼쪽, 아래로 갈수록 짧게(시안 48 · 38 · 28), 스댕이와 함께 조금 흔들린다
            for ((top, length, x) in SpeedLines) {
                Box(
                    Modifier
                        .offset {
                            val sway = if (bobbing) lift.value else 0f
                            IntOffset((x - 6.dp * sway).roundToPx(), top.roundToPx())
                        }
                        .width(length).height(5.dp).clip(CircleShape).background(lineColor),
                )
            }
        }
        Image(
            painterResource(pup.res), contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier.align(Alignment.TopCenter).width(pup.width).height(height)
                .graphicsLayer {
                    if (bobbing) {
                        translationY = -6.dp.toPx() * lift.value
                        rotationZ = 2.5f * tilt.value
                    }
                    alpha = if (dim) .72f else 1f
                },
        )
    }
}

/** PRO 그림 상자 양옆에 더한 폭(속도 줄 자리) */
private val SpeedRoom = 120.dp

/** 속도 줄 — (위, 길이, 왼쪽) 그림 상자 안에서(시안 7-3 의 자리를 상자 기준으로 옮긴 값) */
private val SpeedLines = listOf(
    Triple(62.dp, 48.dp, 34.dp),
    Triple(78.dp, 38.dp, 26.dp),
    Triple(94.dp, 28.dp, 18.dp),
)

/** "준비 중" 작은 칩 — 자물쇠 + 글(잠긴 LITE 카드 제목 옆) */
@Composable
private fun SoonChip() {
    Row(
        Modifier.height(28.dp).clip(CircleShape).background(Color.Black.copy(alpha = .25f)).padding(horizontal = 10.dp)
            .testTag("edition-lite-locked"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(Icons.Rounded.Lock, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
        Text(stringResource(Res.string.runflow_soon), style = StepUpUi.type.caption.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold), color = Color.White)
    }
}
