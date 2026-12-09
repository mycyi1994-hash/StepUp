package com.stepup.android.ui.screens.walk

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.GpsFixed
import androidx.compose.material.icons.outlined.LinkOff
import androidx.compose.material.icons.outlined.LocationOff
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.LockOpen
import androidx.compose.material.icons.outlined.OpenInFull
import androidx.compose.material.icons.outlined.PeopleAlt
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.Sneaker
import com.stepup.android.ui.components.HoldBubble
import com.stepup.android.ui.components.LocalMapTone
import com.stepup.android.ui.components.MapTone
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.RimKind
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.pressable
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.components.stepUpRim
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.items.shoeName
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.floor

/*
 * 달리는 중 3판(2026-12-01 함께 뛰기 리디자인 run-01 ~ run-04 · after-01 ~ after-12).
 *
 * 네 모드(번개러닝 · 크루 만나서 · 크루 랜선 · 혼자 러닝)가 같은 틀: 지도 카드(왼쪽 위 모드 칩, 오른쪽 위 화면 잠금) → 기록 카드
 * (시간 크게, 오른쪽에 거리 · 평균 페이스) → 스댕이 트랙 → 일시정지 + 정지. 맨 위 방 이름 줄은 없다.
 * 색: 번개 · 혼자 = 파랑(번개는 번개 무늬), 크루 = 보라(점 무늬). 경고는 지도 카드 아래쪽 띠 하나.
 * 상태 없이 그린다 — 값은 WalkScreen 이 이미 쥔 러닝 · 방 상태에서 만든다(셈 · 서버로 보내는 것은 바꾸지 않는다).
 */

// ── 값 ─────────────────────────────────────────────────────────────

internal enum class RunV3Mode { Flash, CrewMeet, CrewRemote, Solo;
    val crew: Boolean get() = this == CrewMeet || this == CrewRemote
}

/** 트랙 위 한 사람 — 거리 · 목표를 모르면 null(그 사람은 트랙에 놓지 않는다). 나는 늘 있다 */
@Immutable
internal data class RunV3Runner(
    val id: String,
    val name: String,
    val km: Double?,
    val goalKm: Double?,
    val me: Boolean = false,
)

@Immutable
internal sealed interface RunV3Track {
    /**
     * 각자 목표 대비 진행(번개 — 이름표 "준호 0.4/3km", 끝 "도착") 또는 같은 목표(크루 랜선 — "준호 2.7km", 끝 "5km").
     * [ownGoals] 가 참이면 사람마다 목표를 적는다
     */
    data class Goals(val runners: List<RunV3Runner>, val ownGoals: Boolean, val sharedGoalKm: Double?) : RunV3Track

    /** 크루 만나서 — 한 덩어리로 코스를 돈다. [count] 는 나 포함 인원, [others] 는 얼굴 셋까지 */
    data class Pack(val count: Int, val km: Double?, val courseKm: Double?, val others: List<RunV3Runner>) : RunV3Track

    /** 혼자 러닝 — 목표 없이 지나온 km 표지판 */
    data class Signposts(val km: Double?) : RunV3Track
}

internal enum class RunV3BandIcon { Speed, Clock, Shoe, Gps, Heart, Flag, Warn, Offline, Link, LocationOff, People }

/**
 * 지도 카드 아래쪽 경고 띠 하나 — 굵은 제목 + 한 줄. [highlight] 는 본문 안에서 강조할 조각(남은 초).
 * [action] 이 있으면 오른쪽 파란 알약(일시정지 · 설정 · 다시 연결하기). [tag] 는 예전 띠 이름표 그대로(run-still · run-gps-weak …)
 */
@Immutable
internal data class RunV3Band(
    val icon: RunV3BandIcon,
    val title: String,
    val body: String? = null,
    val highlight: String? = null,
    val action: String? = null,
    val tag: String,
    /** 아이콘 · 강조 색 — 과속 주황, 신발 빨강, 크루 보라, 그 밖 회색 */
    val tone: RunV3BandTone = RunV3BandTone.Gray,
    /** 띠를 누르면 까닭(러닝 정보)을 연다 */
    val tappable: Boolean = false,
)

internal enum class RunV3BandTone { Gray, Orange, Red, Violet }

@Immutable
internal data class RunV3Ui(
    val mode: RunV3Mode,
    /** 크루 이름(크루 모드) — 칩 "퇴근런 크루, 만나서" */
    val crewName: String = "",
    val monogram: String? = null,
    /** 크루 모드의 방식을 모르면(방과 끊김) 칩에 이름만 */
    val crewModeKnown: Boolean = true,
    val time: String,
    val distance: String,
    val pace: String,
    val paused: Boolean,
    val track: RunV3Track,
    /** 크루 체력(0..1) — 크루 러닝이 아니거나 모르면 null. 숫자는 적지 않는다 */
    val pool: Float? = null,
    val poolEmpty: Boolean = false,
    /** 혼자 러닝의 신은 신발과 남은 비율 */
    val shoe: Sneaker? = null,
    val shoePercent: Int? = null,
    val band: RunV3Band? = null,
    /** 잠금 화면의 진행 막대 — 지금 거리 · 목표(목표가 없으면 null) */
    val lockGoal: Pair<Double, Double>? = null,
)

// ── 색 ─────────────────────────────────────────────────────────────

internal object RunV3Colors {
    val Blue = Color(0xFF2A55E6)
    val BlueDark = Color(0xFF3A6CF5)
    val Violet = Color(0xFF7B5CFF)
    val VioletDark = Color(0xFF7A5DF5)
    val PausedLight = Color(0xFF5D6886)
    val PausedDark = Color(0xFF2C3550)
    val Stop = Color(0xFFE5484D)
    val StopSoft = Color(0xFFF4A3A5)
    val Bolt = Color(0xFFFFC23D)
    val Flag = Color(0xFFFFC93C)
    val Orange = Color(0xFFF2711C)
    val Green = Color(0xFF17A974)
    val Amber = Color(0xFFF0A020)
    /** 크루원 얼굴 대신 색 동그라미(사진은 서버에 없다) */
    val Faces = listOf(
        Color(0xFFFFD2B0), Color(0xFFCFE0FF), Color(0xFFF6CFEE), Color(0xFFCDEFD5), Color(0xFFFFE6A3), Color(0xFFDCD3FF),
    )

    fun accent(mode: RunV3Mode, dark: Boolean): Color = when {
        mode.crew -> if (dark) VioletDark else Violet
        else -> if (dark) BlueDark else Blue
    }

    fun face(id: String): Color = Faces[abs(id.hashCode()) % Faces.size]
}

// ── 그림 조각 ─────────────────────────────────────────────────────────

/** 그림의 한 부분만 — 스댕이 얼굴 · 트랙 바탕을 큰 그림 하나에서 자른다 */
@Composable
private fun cropPainter(id: Int, x: Int, y: Int, w: Int, h: Int): Painter {
    val img: ImageBitmap = ImageBitmap.imageResource(id)
    return remember(img, x, y, w, h) {
        val sx = x.coerceIn(0, img.width - 1)
        val sy = y.coerceIn(0, img.height - 1)
        BitmapPainter(img, IntOffset(sx, sy), IntSize(w.coerceAtMost(img.width - sx), h.coerceAtMost(img.height - sy)))
    }
}

/** 달리는 스댕이 얼굴(둥근 틀) — 밝은 테마는 트랙 위, 어두운 테마는 밤 하늘 아래 */
@Composable
internal fun RunPupFace(size: Dp, ring: Color, modifier: Modifier = Modifier) {
    val dark = StepUpUi.colors.dark
    val painter = if (dark) cropPainter(R.drawable.home_pup_night, 230, 650, 580, 580)
    else cropPainter(R.drawable.home_pup_track, 190, 600, 600, 600)
    Box(
        modifier.size(size).clip(CircleShape).background(ring).padding(3.dp).clip(CircleShape)
            .background(Color.White).padding(2.dp).clip(CircleShape),
    ) {
        Image(painter, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
    }
}

/** 다른 사람 — 색 동그라미 + 사람 모양(사진은 서버에 없다). [faded] 면 끝낸 사람 */
@Composable
internal fun RunFaceDot(id: String, size: Dp, modifier: Modifier = Modifier, faded: Boolean = false) {
    val c = StepUpUi.colors
    Box(
        modifier.size(size).clip(CircleShape).background(if (c.dark) Color(0xFF0B1222) else Color.White).padding(3.dp)
            .clip(CircleShape).background(RunV3Colors.face(id).copy(alpha = if (faded) .45f else 1f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * .55f))
    }
}

/** 트랙 카드 바탕 — 밝은 테마는 트랙 · 풀숲, 어두운 테마는 별 · 달 */
@Composable
private fun TrackBackdrop() {
    val dark = StepUpUi.colors.dark
    val painter = if (dark) cropPainter(R.drawable.home_pup_night, 0, 40, 941, 600)
    else cropPainter(R.drawable.home_pup_track, 0, 1225, 941, 447)
    Image(painter, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
}

private val numberFont: TextStyle get() = StepUpUi.type.numberStat

// ── 달리는 중 ──────────────────────────────────────────────────────

/**
 * 달리는 중 · 일시정지 — 네 모드가 같은 틀. [onPrimary] 는 일시정지 · 다시 달리기, [onStop] 은 정지.
 * [holdToStop] 이면(혼자 러닝) 정지는 1초 길게 눌러 저장하고 마친다(짧게 누르면 말풍선) — 아니면(번개 · 크루) 누르면 마칠지 묻는 창.
 * [onTrack] 이 있으면 트랙 카드를 눌러 함께 달리는 사람(위치 공유 켜고 끄기)을 연다.
 */
@Composable
internal fun RunV3Live(
    ui: RunV3Ui,
    map: @Composable BoxScope.() -> Unit,
    onPrimary: () -> Unit,
    onStop: () -> Unit,
    holdToStop: Boolean,
    modifier: Modifier = Modifier,
    onDetails: (() -> Unit)? = null,
    onExpandMap: (() -> Unit)? = null,
    onBandTap: (() -> Unit)? = null,
    onBandAction: (() -> Unit)? = null,
    onTrack: (() -> Unit)? = null,
) {
    val c = StepUpUi.colors
    val t = runTone()
    var locked by rememberSaveable { mutableStateOf(false) }
    var tip by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(tip) { if (tip != null) { kotlinx.coroutines.delay(2_200); tip = null } }
    val holdTip = stringResource(R.string.run_hold_tip)
    Box(modifier.fillMaxSize().background(c.background).testTag("run-live")) {
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()
                .padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp),
        ) {
            // 지도 카드
            val mapShape = RoundedCornerShape(26.dp)
            Box(
                Modifier.fillMaxWidth().weight(1.45f).heightIn(min = 150.dp).clip(mapShape).background(c.mapBackground)
                    .stepUpRim(mapShape, RimKind.Surface),
            ) {
                CompositionLocalProvider(LocalMapTone provides MapTone(t.mapFilter, t.mapShade, t.mapRoads)) {
                    Box(Modifier.fillMaxSize().testTag("run-live-map"), content = map)
                }
                val circles = if (onDetails != null) 104.dp else 52.dp
                ModeChip(ui, Modifier.padding(12.dp).padding(end = circles))
                Row(Modifier.align(Alignment.TopEnd).padding(12.dp), verticalAlignment = Alignment.Top) {
                    if (onDetails != null) {
                        MapCircle(Icons.Rounded.MoreHoriz, stringResource(R.string.run_details), onDetails, "run-details-open")
                        Spacer(Modifier.width(8.dp))
                    }
                    MapCircle(Icons.Outlined.Lock, stringResource(R.string.run_lock), { locked = true }, "run-lock")
                }
                val band = ui.band
                if (band != null) {
                    BandCard(
                        band, onTap = onBandTap.takeIf { band.tappable }, onAction = onBandAction,
                        modifier = Modifier.align(Alignment.BottomCenter).padding(12.dp),
                    )
                } else if (onExpandMap != null) {
                    MapCircle(
                        Icons.Outlined.OpenInFull, stringResource(R.string.run_map_expand), onExpandMap, "run-map-expand",
                        Modifier.align(Alignment.BottomEnd).padding(12.dp),
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
            StatCard(ui)
            Spacer(Modifier.height(12.dp))
            TrackCard(ui, onTrack, Modifier.fillMaxWidth().weight(1f).heightIn(min = 168.dp))
            if (ui.mode == RunV3Mode.Solo && ui.shoe != null) {
                Spacer(Modifier.height(10.dp))
                RunShoeCard(ui.shoe, ui.shoePercent)
            }
            Spacer(Modifier.height(14.dp))
            RunControls(
                paused = ui.paused, onPrimary = onPrimary, onStop = onStop, holdToStop = holdToStop,
                onHint = { tip = holdTip },
            )
        }
        val shown = tip
        if (shown != null) {
            HoldBubble(shown, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 92.dp).testTag("run-hold-tip"))
        }
        if (locked) RunV3Lock(ui, onPrimary = onPrimary, onUnlock = { locked = false })
    }
}

/** 지도 왼쪽 위 칩 — "번개러닝"(번개) · 크루 머리글자 + "퇴근런 크루, 만나서" · "혼자 러닝" */
@Composable
private fun ModeChip(ui: RunV3Ui, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    val text = when (ui.mode) {
        RunV3Mode.Flash -> stringResource(R.string.post_cat_flash)
        RunV3Mode.Solo -> stringResource(R.string.rv3_chip_solo)
        RunV3Mode.CrewMeet -> if (ui.crewModeKnown) stringResource(R.string.rv3_chip_crew_meet, ui.crewName) else ui.crewName
        RunV3Mode.CrewRemote -> if (ui.crewModeKnown) stringResource(R.string.rv3_chip_crew_remote, ui.crewName) else ui.crewName
    }
    Row(
        modifier.heightIn(min = 40.dp).clip(shape).background(if (c.dark) Color(0xF00E1626) else Color.White.copy(alpha = .96f))
            .stepUpRim(shape, RimKind.Surface).padding(start = if (ui.mode.crew) 6.dp else 14.dp, end = 16.dp)
            .semantics(mergeDescendants = true) { heading() },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        when (ui.mode) {
            RunV3Mode.Flash -> {
                Icon(Icons.Filled.Bolt, contentDescription = null, tint = RunV3Colors.Bolt, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(4.dp))
            }
            RunV3Mode.CrewMeet, RunV3Mode.CrewRemote -> {
                Monogram(ui.monogram?.takeIf { it.isNotBlank() } ?: initialsOf(ui.crewName), 28.dp)
                Spacer(Modifier.width(8.dp))
            }
            RunV3Mode.Solo -> Unit
        }
        Text(
            text, style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.ExtraBold), color = c.label,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.testTag(if (ui.paused) "run-mode-chip" else "run-status"),
        )
    }
}

/** 크루 머리글자 — 보라 둥근 네모 */
@Composable
internal fun Monogram(text: String, size: Dp) {
    Box(
        Modifier.size(size).clip(RoundedCornerShape(size * .3f)).background(RunV3Colors.Violet),
        contentAlignment = Alignment.Center,
    ) {
        Text(text.take(1).uppercase(), style = StepUpUi.type.rowTitle.copy(fontSize = (size.value * .5f).sp, fontWeight = FontWeight.ExtraBold),
            color = Color.White, maxLines = 1)
    }
}

@Composable
private fun MapCircle(icon: ImageVector, label: String, onClick: () -> Unit, tag: String, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(
        modifier.size(44.dp).clip(CircleShape).background(if (c.dark) Color(0xF00E1626) else Color.White.copy(alpha = .96f))
            .stepUpRim(CircleShape, RimKind.Surface).pressable(onClick = onClick)
            .semantics { contentDescription = label }.testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = c.label, modifier = Modifier.size(21.dp))
    }
}

/** 지도 아래쪽 경고 띠 — 둥근 흰 카드, 왼쪽 색 동그라미 아이콘, 굵은 제목 + 한 줄, 오른쪽 알약(있으면) */
@Composable
private fun BandCard(band: RunV3Band, onTap: (() -> Unit)?, onAction: (() -> Unit)?, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(22.dp)
    val (tint, face) = when (band.tone) {
        RunV3BandTone.Orange -> RunV3Colors.Orange to Color(0xFFFFE9DA)
        RunV3BandTone.Red -> RunV3Colors.Stop to Color(0xFFFFE3E4)
        RunV3BandTone.Violet -> RunV3Colors.Violet to Color(0xFFEDE8FF)
        RunV3BandTone.Gray -> c.secondaryLabel to c.fill
    }
    Row(
        modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)
            .then(if (onTap != null) Modifier.feedbackClickable(onClick = onTap) else Modifier)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
            .padding(horizontal = 14.dp, vertical = 13.dp).testTag(band.tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(if (c.dark) tint.copy(alpha = .18f) else face), contentAlignment = Alignment.Center) {
            when (band.icon) {
                RunV3BandIcon.Shoe -> Icon(painterResource(R.drawable.ic_tab_shoes), null, tint = tint, modifier = Modifier.size(22.dp))
                else -> Icon(bandIcon(band.icon), null, tint = tint, modifier = Modifier.size(22.dp))
            }
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(band.title, style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.ExtraBold), color = c.label,
                maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (band.body != null) {
                val hl = band.highlight
                val text = if (hl != null && band.body.contains(hl)) buildAnnotatedString {
                    val at = band.body.indexOf(hl)
                    append(band.body.substring(0, at))
                    withStyle(SpanStyle(color = tint, fontWeight = FontWeight.ExtraBold)) { append(hl) }
                    append(band.body.substring(at + hl.length))
                } else buildAnnotatedString { append(band.body) }
                Spacer(Modifier.height(2.dp))
                Text(text, style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel, maxLines = 2,
                    overflow = TextOverflow.Ellipsis)
            }
        }
        if (band.action != null && onAction != null) {
            Spacer(Modifier.width(10.dp))
            Box(
                Modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(50)).background(c.primary).pressable(onClick = onAction)
                    .padding(horizontal = 16.dp).testTag("${band.tag}-action"),
                contentAlignment = Alignment.Center,
            ) {
                Text(band.action, style = StepUpUi.type.smallButton.copy(fontSize = 15.sp), color = c.onPrimary, maxLines = 1)
            }
        }
    }
}

private fun bandIcon(icon: RunV3BandIcon): ImageVector = when (icon) {
    RunV3BandIcon.Speed -> Icons.Outlined.Speed
    RunV3BandIcon.Clock -> Icons.Outlined.Schedule
    RunV3BandIcon.Gps -> Icons.Outlined.GpsFixed
    RunV3BandIcon.Heart -> Icons.Outlined.FavoriteBorder
    RunV3BandIcon.Flag -> Icons.Outlined.Flag
    RunV3BandIcon.Offline -> Icons.Outlined.WifiOff
    RunV3BandIcon.Link -> Icons.Outlined.LinkOff
    RunV3BandIcon.LocationOff -> Icons.Outlined.LocationOff
    RunV3BandIcon.People -> Icons.Outlined.PeopleAlt
    RunV3BandIcon.Warn, RunV3BandIcon.Shoe -> Icons.Outlined.ErrorOutline
}

/** 기록 카드 — 파랑(번개 · 혼자) · 보라(크루), 멈추면 회색 남색. 왼쪽 시간 크게, 오른쪽 거리 · 평균 페이스 */
@Composable
private fun StatCard(ui: RunV3Ui) {
    val c = StepUpUi.colors
    val dark = c.dark
    val face = when {
        ui.paused -> if (dark) RunV3Colors.PausedDark else RunV3Colors.PausedLight
        else -> RunV3Colors.accent(ui.mode, dark)
    }
    val shape = RoundedCornerShape(24.dp)
    val labelStyle = StepUpUi.type.caption.copy(fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
    val ink = Color.White
    Box(
        Modifier.fillMaxWidth().clip(shape).background(face)
            .drawBehind { if (!ui.paused) cardPattern(ui.mode) }
            .padding(horizontal = 20.dp, vertical = 14.dp),
    ) {
        // 2026-12-09 테스터 "시간과 거리 숫자가 붙거나 겹친다" — 시간이 길어지면(1:02:33) 한 줄의 거리 · 페이스 칸을 덮었다.
        // 시간은 윗줄 혼자, 거리 · 페이스는 아랫줄 반반(가운데 옅은 선), 숫자 사이는 조금 띄운다
        val spaced = numberFont.copy(letterSpacing = 0.02.em)
        Column(Modifier.fillMaxWidth()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.stat_time), style = labelStyle, color = ink.copy(alpha = .85f))
                if (ui.paused) {
                    Spacer(Modifier.width(10.dp))
                    Box(
                        Modifier.clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = .2f))
                            .padding(horizontal = 10.dp, vertical = 2.dp).testTag("run-paused-band"),
                    ) {
                        Text(stringResource(R.string.run_pause), style = labelStyle, color = ink)
                    }
                }
            }
            Text(
                ui.time, style = spaced.copy(fontSize = 56.sp, lineHeight = 58.sp), color = ink, maxLines = 1, softWrap = false,
                overflow = TextOverflow.Clip, modifier = Modifier.testTag("run-hero-value"),
            )
            Spacer(Modifier.height(6.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(Color.White.copy(alpha = .22f)))
            Spacer(Modifier.height(8.dp))
            Row(Modifier.fillMaxWidth().height(androidx.compose.foundation.layout.IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.run_label_distance), style = labelStyle, color = ink.copy(alpha = .85f))
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(ui.distance, style = spaced.copy(fontSize = 36.sp, lineHeight = 38.sp), color = ink, maxLines = 1,
                            softWrap = false, overflow = TextOverflow.Clip, modifier = Modifier.alignByBaseline().testTag("run-distance-value"))
                        Spacer(Modifier.width(4.dp))
                        Text("km", style = StepUpUi.type.unit.copy(fontSize = 15.sp), color = ink.copy(alpha = .9f),
                            modifier = Modifier.alignByBaseline())
                    }
                }
                Box(Modifier.padding(horizontal = 12.dp).width(1.dp).fillMaxHeight().background(Color.White.copy(alpha = .22f)))
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.run_label_pace), style = labelStyle, color = ink.copy(alpha = .85f))
                    Text(ui.pace, style = spaced.copy(fontSize = 36.sp, lineHeight = 38.sp), color = ink, maxLines = 1, softWrap = false,
                        overflow = TextOverflow.Clip, modifier = Modifier.testTag("run-pace-value"))
                }
            }
        }
    }
}

/** 기록 카드 무늬 — 파랑은 옅은 사선, 크루는 점, 번개는 오른쪽에 큰 번개 하나 더 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.cardPattern(mode: RunV3Mode) {
    val ink = Color.White
    if (mode.crew) {
        val step = 22.dp.toPx()
        var y = step / 2
        var row = 0
        while (y < size.height) {
            var x = if (row % 2 == 0) step / 2 else step
            while (x < size.width) {
                drawCircle(ink.copy(alpha = .10f), radius = 2.6.dp.toPx(), center = Offset(x, y))
                x += step
            }
            y += step
            row++
        }
        return
    }
    val gap = 30.dp.toPx()
    val w = 13.dp.toPx()
    var x = -size.height
    while (x < size.width + size.height) {
        drawLine(ink.copy(alpha = .06f), Offset(x, size.height), Offset(x + size.height, 0f), strokeWidth = w)
        x += gap
    }
    if (mode == RunV3Mode.Flash) {
        val h = size.height * 1.1f
        val left = size.width - h * .55f
        val top = -size.height * .05f
        val p = Path().apply {
            moveTo(left + h * .42f, top)
            lineTo(left + h * .08f, top + h * .56f)
            lineTo(left + h * .30f, top + h * .56f)
            lineTo(left + h * .16f, top + h)
            lineTo(left + h * .52f, top + h * .40f)
            lineTo(left + h * .30f, top + h * .40f)
            close()
        }
        drawPath(p, ink.copy(alpha = .08f))
    }
}

// ── 스댕이 트랙 ────────────────────────────────────────────────────

/** 트랙 위 놓인 한 사람(그릴 자리) */
private data class Placed(val runner: RunV3Runner, val f: Float, val label: String, val row: Int, val dx: Dp = 0.dp)

@Composable
private fun TrackCard(ui: RunV3Ui, onTrack: (() -> Unit)?, modifier: Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(26.dp)
    val accent = RunV3Colors.accent(ui.mode, c.dark)
    val togetherLabel = stringResource(R.string.rv3_together_live)
    Box(
        modifier.clip(shape).background(if (c.dark) Color(0xFF17204A) else Color(0xFF8EC5F5))
            .then(if (onTrack != null) Modifier.pressable(onClick = onTrack).semantics { contentDescription = togetherLabel }.testTag("run-together-row") else Modifier)
            .testTag("run-track"),
    ) {
        if (ui.paused) {
            PausedPup()
        } else {
            TrackBackdrop()
            when (val track = ui.track) {
                is RunV3Track.Goals -> GoalsTrack(track, accent)
                is RunV3Track.Pack -> PackTrack(track, accent)
                is RunV3Track.Signposts -> SignpostTrack(track, accent)
            }
        }
        if (ui.pool != null) {
            PoolChip(ui.pool, ui.poolEmpty, Modifier.align(Alignment.TopStart).padding(12.dp))
        }
    }
}

/** 멈춘 동안 — 방석 위에서 쉬는 스댕이 */
@Composable
private fun PausedPup() {
    val c = StepUpUi.colors
    Box(Modifier.fillMaxSize().background(Color(0xFFFCE7D2))) {
        Image(
            painterResource(R.drawable.pup_soon_cushion), contentDescription = null, modifier = Modifier.fillMaxSize(),
            contentScale = ContentScale.Crop, alignment = Alignment.CenterEnd,
        )
        if (c.dark) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = .28f)))
    }
}

/** 크루 체력 — 이름 + 막대(숫자 없음). 다 쓰면 이름이 빨강, 막대는 빈다 */
@Composable
private fun PoolChip(fraction: Float, empty: Boolean, modifier: Modifier) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    Row(
        modifier.clip(shape).background(if (c.dark) Color(0xF00E1626) else Color.White.copy(alpha = .96f))
            .padding(horizontal = 14.dp, vertical = 9.dp).testTag("run-crew-pool"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(R.string.rv3_crew_pool), style = StepUpUi.type.caption.copy(fontSize = 13.5.sp, fontWeight = FontWeight.ExtraBold),
            color = if (empty) RunV3Colors.Stop else c.label)
        Spacer(Modifier.width(10.dp))
        Box(Modifier.width(96.dp).height(8.dp).clip(RoundedCornerShape(4.dp)).background(RunV3Colors.Violet.copy(alpha = .16f))) {
            val f = if (empty) 0f else fraction.coerceIn(0f, 1f)
            if (f > 0f) Box(Modifier.fillMaxWidth(f).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(RunV3Colors.Violet))
        }
    }
}

/** 트랙 막대의 자리 — 카드 양옆 24dp 안, 아래에서 38dp 위 */
private val BarSide = 24.dp
private val BarBottom = 40.dp
private val BarHeight = 14.dp
private val FaceOther = 44.dp
private val FaceMe = 66.dp
private val LabelHeight = 24.dp
private val RowLift = 70.dp

@Composable
private fun GoalsTrack(track: RunV3Track.Goals, accent: Color) {
    val me = track.runners.firstOrNull { it.me }
    val meLabel = trackLabel(me, track.ownGoals)
    val shown = track.runners.filter { !it.me && it.km != null && (it.goalKm ?: track.sharedGoalKm ?: 0.0) > 0.0 }
    val labels = shown.associate { it.id to trackLabel(it, track.ownGoals) }
    val end = if (track.ownGoals) stringResource(R.string.rv3_track_end_flash)
    else track.sharedGoalKm?.let { stringResource(R.string.rv3_km, kmShort(it)) } ?: ""
    TrackFrame(accent, end = end, startLabel = "0") { width, barY ->
        val measure = rememberTextMeasurer()
        val density = LocalDensity.current
        val style = labelStyle()
        // 긴 이름 · 큰 글꼴이어도 이름표는 트랙 폭 안에서 줄인다(…)
        fun labelW(text: String): Dp = minOf(with(density) { measure.measure(text, style).size.width.toDp() } + 20.dp, width - 8.dp)
        val barW = width - BarSide * 2
        fun fraction(r: RunV3Runner): Float {
            val goal = r.goalKm ?: track.sharedGoalKm ?: return 0f
            val km = r.km ?: return 0f
            return if (goal <= 0.0) 0f else (km / goal).toFloat().coerceIn(0f, 1f)
        }
        val meF = me?.let(::fraction) ?: 0f
        val placed = placeRunners(shown.map { it to fraction(it) }, labels, meF, meLabel, ::labelW, barW)
        // 막대 — 내 진행까지 채움, 다른 사람 자리에 눈금
        ProgressBar(barW, barY, meF, accent, placed.map { it.f })
        placed.forEach { p -> RunnerMark(p, barW, barY, labelW(p.label)) }
        if (me != null) MeMark(meLabel, meF, barW, barY, accent, labelW(meLabel), FaceMe)
    }
}

@Composable
private fun PackTrack(track: RunV3Track.Pack, accent: Color) {
    val course = track.courseKm
    val end = course?.let { stringResource(R.string.rv3_track_end_course, kmShort(it)) } ?: ""
    val label = stringResource(R.string.rv3_pack, track.count, kmText(track.km ?: 0.0))
    TrackFrame(accent, end = end, startLabel = "0") { width, barY ->
        val measure = rememberTextMeasurer()
        val density = LocalDensity.current
        val lw = with(density) { measure.measure(label, labelStyle()).size.width.toDp() } + 20.dp
        val barW = width - BarSide * 2
        val f = if (course != null && course > 0 && track.km != null) (track.km / course).toFloat().coerceIn(0f, 1f) else 0f
        ProgressBar(barW, barY, f, accent, emptyList())
        MeMark(label, f, barW, barY, accent, lw, 76.dp, others = track.others.take(3))
    }
}

@Composable
private fun SignpostTrack(track: RunV3Track.Signposts, accent: Color) {
    val km = track.km ?: 0.0
    val passed = floor(km).toInt()
    // 지나온 표지판 둘 + 다음 하나 — 1km 부터
    val first = (passed - 1).coerceAtLeast(1)
    val signs = (first..(first + 2)).toList()
    val from = first - .8
    val to = signs.last() + .6
    val me = stringResource(R.string.rv3_km, kmText(km))
    TrackFrame(accent, end = null, startLabel = null) { width, barY ->
        val measure = rememberTextMeasurer()
        val density = LocalDensity.current
        val lw = with(density) { measure.measure(me, labelStyle()).size.width.toDp() } + 20.dp
        val barW = width - BarSide * 2
        fun at(v: Double): Float = ((v - from) / (to - from)).toFloat().coerceIn(0f, 1f)
        val meF = if (track.km == null) 0f else at(km)
        ProgressBar(barW, barY, meF, accent, signs.map { at(it.toDouble()) })
        signs.forEach { s ->
            val done = s <= passed
            val x = BarSide + barW * at(s.toDouble())
            val text = stringResource(R.string.rv3_km_sign, s)
            Box(
                Modifier.offset(x = x - 24.dp, y = barY + BarHeight + 6.dp).width(48.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                Box(
                    Modifier.clip(RoundedCornerShape(9.dp)).background(if (done) accent else Color.White)
                        .padding(horizontal = 8.dp, vertical = 3.dp),
                ) {
                    Text(text, style = numberFont.copy(fontSize = 14.sp, lineHeight = 16.sp), color = if (done) Color.White else accent, maxLines = 1)
                }
            }
        }
        MeMark(me, meF, barW, barY, accent, lw, 84.dp)
    }
}

/** 트랙 카드 안 공통 틀 — 막대 자리(위에서 [barY])와 아래 "0" · 끝 글, 끝 깃발 */
@Composable
private fun TrackFrame(
    accent: Color,
    end: String?,
    startLabel: String?,
    content: @Composable BoxScope.(width: Dp, barY: Dp) -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val bottom = if (end == null && startLabel == null) BarBottom + 8.dp else BarBottom
        val barY = maxHeight - bottom - BarHeight
        // 끝 깃발
        Canvas(Modifier.offset(x = maxWidth - BarSide - 22.dp, y = barY - 38.dp).size(width = 26.dp, height = 44.dp)) {
            val pole = 3.dp.toPx()
            drawRect(Color.White, topLeft = Offset(size.width * .2f, 0f), size = Size(pole, size.height))
            val p = Path().apply {
                moveTo(size.width * .2f + pole, 2.dp.toPx())
                lineTo(size.width, size.height * .2f)
                lineTo(size.width * .2f + pole, size.height * .4f)
                close()
            }
            drawPath(p, RunV3Colors.Flag)
        }
        content(maxWidth, barY)
        val edge = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.ExtraBold,
            shadow = androidx.compose.ui.graphics.Shadow(Color(0x55000000), Offset(0f, 1f), 3f))
        if (startLabel != null) {
            Text(startLabel, style = edge, color = Color.White, modifier = Modifier.align(Alignment.BottomStart).padding(start = BarSide, bottom = 10.dp))
        }
        if (!end.isNullOrBlank()) {
            Text(end, style = edge, color = Color.White, maxLines = 1,
                modifier = Modifier.align(Alignment.BottomEnd).padding(end = BarSide, bottom = 10.dp).testTag("run-track-end"))
        }
    }
}

@Composable
private fun labelStyle(): TextStyle = StepUpUi.type.caption.copy(fontSize = 13.5.sp, fontWeight = FontWeight.Bold)

/** 막대 — 흰 반투명 바탕, 내 진행까지 모드 색, 다른 사람 · 표지판 자리에 눈금 */
@Composable
private fun ProgressBar(barW: Dp, barY: Dp, f: Float, accent: Color, ticks: List<Float>) {
    val c = StepUpUi.colors
    Canvas(Modifier.offset(x = BarSide, y = barY).size(width = barW, height = BarHeight)) {
        val r = CornerRadius(size.height / 2, size.height / 2)
        drawRoundRect(Color.White.copy(alpha = if (c.dark) .78f else .72f), cornerRadius = r)
        if (f > 0f) drawRoundRect(accent, size = Size((size.width * f).coerceAtLeast(size.height), size.height), cornerRadius = r)
        ticks.forEach { t ->
            val x = size.width * t
            val on = t <= f
            drawLine(if (on) Color.White else Color(0xFF3B4256), Offset(x, size.height * .22f), Offset(x, size.height * .78f),
                strokeWidth = 2.dp.toPx(), cap = StrokeCap.Round)
        }
    }
}

/**
 * 겹치지 않게 두 줄에 놓는다 — 아래 줄(막대 바로 위)이 차 있으면 위 줄(막대까지 선을 내린다). 위 줄에도 내 얼굴(크다)이 걸치므로
 * 그 자리를 비운다. 두 줄이 다 차면 위 줄에 두고 이름표 · 얼굴을 내 얼굴 옆으로 민다(선은 제자리에서 막대로)
 */
private fun placeRunners(
    runners: List<Pair<RunV3Runner, Float>>,
    labels: Map<String, String>,
    meF: Float,
    meLabel: String,
    width: (String) -> Dp,
    barW: Dp,
): List<Placed> {
    data class Span(val from: Float, val to: Float)
    fun span(x: Float, w: Dp): Span = Span(x - w.value / 2 - 6, x + w.value / 2 + 6)
    val meX = barW.value * meF
    val rows = mutableListOf(
        mutableListOf(span(meX, maxOf(width(meLabel), FaceMe))),
        mutableListOf(span(meX, FaceMe)),
    )
    val out = mutableListOf<Placed>()
    runners.sortedBy { it.second }.forEach { (r, f) ->
        val label = labels[r.id] ?: r.name
        val w = maxOf(width(label), FaceOther)
        val x = barW.value * f
        val s = span(x, w)
        val free = rows.indexOfFirst { taken -> taken.none { it.from < s.to && s.from < it.to } }
        if (free >= 0) {
            rows[free] += s
            out += Placed(r, f, label, free)
        } else {
            val side = if (x >= meX) 1 else -1
            val target = meX + side * (FaceMe.value / 2 + w.value / 2 + 6)
            val moved = clampOrCenter(target, w.value / 2 - BarSide.value + 2, barW.value + BarSide.value - w.value / 2 - 2)
            rows[1] += span(moved, w)
            out += Placed(r, f, label, 1, (moved - x).dp)
        }
    }
    return out
}

/** 다른 사람 — 색 동그라미 + 이름표, 위 줄이면 막대까지 흰 선 */
@Composable
private fun RunnerMark(p: Placed, barW: Dp, barY: Dp, labelW: Dp) {
    val c = StepUpUi.colors
    val x = BarSide + barW * p.f
    val lift = if (p.row == 0) 0.dp else RowLift
    val labelTop = barY - 6.dp - LabelHeight - lift
    if (p.row > 0) {
        Box(Modifier.offset(x = x - 1.dp, y = labelTop + LabelHeight).size(width = 2.dp, height = lift + 6.dp).background(Color.White))
    }
    val lx = x + p.dx
    Box(Modifier.offset(x = lx - FaceOther / 2, y = labelTop - FaceOther + 6.dp)) {
        RunFaceDot(p.runner.id, FaceOther)
    }
    Box(
        Modifier.offset(x = lx - labelW / 2, y = labelTop).width(labelW).height(LabelHeight).clip(RoundedCornerShape(50))
            .background(if (c.dark) Color(0xE60B1222) else Color.White),
        contentAlignment = Alignment.Center,
    ) {
        Text(p.label, style = labelStyle(), color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 8.dp))
    }
}

/** 나 — 스댕이 얼굴 + 모드 색 이름표. [others] 가 있으면(크루 만나서) 얼굴 위에 겹친 작은 동그라미 */
@Composable
private fun MeMark(label: String, f: Float, barW: Dp, barY: Dp, accent: Color, labelW: Dp, face: Dp, others: List<RunV3Runner> = emptyList()) {
    val half = maxOf(labelW, face) / 2
    val x = clampOrCenter((BarSide + barW * f).value, (half + 4.dp).value, (BarSide * 2 + barW - half - 4.dp).value).dp
    val labelTop = barY - 6.dp - LabelHeight
    if (others.isNotEmpty()) {
        val small = 34.dp
        val total = small + (small * .62f) * (others.size - 1)
        others.forEachIndexed { i, r ->
            Box(Modifier.offset(x = x - total / 2 + small * .62f * i, y = labelTop - face - small + 12.dp)) { RunFaceDot(r.id, small) }
        }
    }
    Box(Modifier.offset(x = x - face / 2, y = labelTop - face + 6.dp)) { RunPupFace(face, accent) }
    Box(
        Modifier.offset(x = x - labelW / 2, y = labelTop).width(labelW).height(LabelHeight).clip(RoundedCornerShape(50)).background(accent)
            .testTag("run-track-me"),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = labelStyle(), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 8.dp))
    }
}

/**
 * [lo] .. [hi] 안으로 — 이름표가 트랙보다 넓으면(긴 이름 · 큰 글꼴 · 좁은 화면) 범위가 뒤집혀 coerceIn 이 멈추므로 그때는 가운데에 둔다
 */
internal fun clampOrCenter(v: Float, lo: Float, hi: Float): Float = if (lo <= hi) v.coerceIn(lo, hi) else (lo + hi) / 2

/** 이름표 글 — "준호 0.4/3km"(각자 목표) · "준호 2.7km". 나는 "나" */
@Composable
private fun trackLabel(r: RunV3Runner?, ownGoals: Boolean): String {
    if (r == null) return ""
    val name = if (r.me) stringResource(R.string.rv3_me) else r.name
    val km = r.km ?: 0.0
    val goal = r.goalKm
    return if (ownGoals && goal != null) stringResource(R.string.rv3_runner_goal, name, kmText(km, short = !r.me), kmShort(goal))
    else stringResource(R.string.rv3_runner_km, name, kmText(km, short = !r.me))
}

/** 거리 글 — 나는 소수 둘(2.05), 다른 사람은 하나(0.4) */
internal fun kmText(km: Double, short: Boolean = false): String = if (short) "%.1f".format(km) else "%.2f".format(km)

/** 목표 · 코스 거리 — 정수면 정수(5), 아니면 소수 하나(3.2) */
internal fun kmShort(km: Double): String = if (abs(km - Math.round(km)) < 0.05) "%d".format(Math.round(km)) else "%.1f".format(km)

// ── 신발 카드(혼자 러닝) ───────────────────────────────────────────

/** 신은 신발 — 그림 · 이름 · 남은 / 가득 분 · 막대(넉넉하면 초록, 얼마 남지 않으면 주황, 다 쓰면 빨강) */
@Composable
internal fun RunShoeCard(shoe: Sneaker, percent: Int?, modifier: Modifier = Modifier, onRepair: (() -> Unit)? = null) {
    val c = StepUpUi.colors
    val rules = com.stepup.android.ui.screens.items.rememberShoeRules()
    val pct = (percent ?: com.stepup.android.ui.screens.items.durabilityPercent(shoe)).coerceIn(0, 100)
    val full = com.stepup.android.ui.screens.items.wholeMinutes(shoe, com.stepup.android.ui.screens.items.durabilityMax(shoe), rules)
    val left = if (shoe.server?.hasDurabilityMax == true) {
        com.stepup.android.ui.screens.items.wholeMinutes(shoe, com.stepup.android.ui.screens.items.durabilityMax(shoe) * pct / 100, rules)
    } else null
    val tint = when {
        pct <= 0 -> RunV3Colors.Stop
        pct < 35 -> RunV3Colors.Amber
        else -> RunV3Colors.Green
    }
    val shape = RoundedCornerShape(22.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(c.card).stepUpRim(shape, RimKind.Surface)
            .padding(horizontal = 16.dp, vertical = 12.dp).testTag("run-shoe-strip"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(width = 64.dp, height = 44.dp), contentAlignment = Alignment.Center) {
            com.stepup.android.ui.components.ShoeArtThumbnail(shoe, Modifier.fillMaxWidth())
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(shoe.shoeName(), style = StepUpUi.type.rowTitle.copy(fontSize = 16.sp, fontWeight = FontWeight.ExtraBold),
                    color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(8.dp))
                Text(
                    if (left != null) stringResource(R.string.v4s_minutes, "$left/$full") else "$pct%",
                    style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp, fontWeight = FontWeight.ExtraBold),
                    color = if (pct <= 0) RunV3Colors.Stop else if (pct < 35) RunV3Colors.Amber else c.secondaryLabel,
                    modifier = Modifier.testTag("run-shoe-strip-durability"),
                )
            }
            Spacer(Modifier.height(8.dp))
            Box(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.fill)) {
                if (pct > 0) Box(Modifier.fillMaxWidth(pct / 100f).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(tint))
            }
        }
        if (onRepair != null) {
            Spacer(Modifier.width(10.dp))
            com.stepup.android.ui.screens.items.V12RepairChip(pct < 35, true, onRepair)
        }
    }
}

// ── 일시정지 · 정지 ────────────────────────────────────────────────

/**
 * 일시정지 · 정지 알약 반반(2026-12-09 테스터 "일시정지와 정지가 반반이면" · "버튼이 작다" — 높이 64 → 72). [holdToStop] 이면 정지를 1초 길게 — 누르는 동안 일시정지가 동그라미로 줄고 정지가 빨간 알약으로
 * 늘며 "끝내는 중"이 왼쪽부터 찬다(after-02). 아니면 정지를 누르면 [onStop](마칠지 묻는 창).
 */
@Composable
private fun RunControls(paused: Boolean, onPrimary: () -> Unit, onStop: () -> Unit, holdToStop: Boolean, onHint: () -> Unit) {
    val c = StepUpUi.colors
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    var holding by remember { mutableStateOf(false) }
    val stop by rememberUpdatedState(onStop)
    val hint by rememberUpdatedState(onHint)
    val height = 72.dp
    BoxWithConstraints(Modifier.fillMaxWidth().height(height)) {
        val gap = 12.dp
        val half = (maxWidth - gap) / 2
        val stopW by animateDpAsState(if (holding) maxWidth - height - gap else half, tween(180), label = "stopW")
        val pauseW = maxWidth - stopW - gap
        val pillShape = RoundedCornerShape(height / 2)
        val pauseLabel = stringResource(if (paused) R.string.rv3_resume else R.string.run_pause)
        Row(
            Modifier.width(pauseW).height(height).pressable(onClick = onPrimary).clip(pillShape).background(c.primary)
                .stepUpRim(pillShape, RimKind.Primary)
                .semantics(mergeDescendants = true) { contentDescription = pauseLabel; role = Role.Button }
                .testTag("run-primary-action"),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(if (paused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause, null, tint = c.onPrimary, modifier = Modifier.size(28.dp))
            if (!holding) {
                Spacer(Modifier.width(8.dp))
                Text(
                    pauseLabel, style = StepUpUi.type.button.copy(fontSize = 19.sp), color = c.onPrimary, maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false),
                )
            }
        }
        val stopLabel = stringResource(R.string.v13_run_end)
        val stopShape = RoundedCornerShape(height / 2)
        val base = Modifier.align(Alignment.CenterEnd).width(stopW).height(height).clip(stopShape)
        val stopMod = if (holdToStop) {
            base.semantics {
                role = Role.Button
                contentDescription = stopLabel
                onClick(label = stopLabel) { hint(); true }
                onLongClick(label = stopLabel) { stop(); true }
            }.pointerInput(Unit) {
                detectTapGestures(onPress = {
                    holding = true
                    val job = scope.launch {
                        progress.animateTo(1f, tween(1_000, easing = LinearEasing))
                        stop()
                    }
                    tryAwaitRelease()
                    holding = false
                    if (progress.value < 1f) {
                        job.cancel()
                        scope.launch { progress.snapTo(0f) }
                        hint()
                    }
                })
            }
        } else {
            base.pressable(onClick = onStop).semantics { contentDescription = stopLabel }
        }
        Box(
            stopMod.background(if (holding) RunV3Colors.StopSoft else if (c.dark) Color(0xFF141C2E) else Color.White)
                .drawBehind { if (holding) drawRect(RunV3Colors.Stop, size = Size(size.width * progress.value, size.height)) }
                .stepUpRim(stopShape, RimKind.Surface).testTag("run-finish"),
            contentAlignment = Alignment.Center,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(if (holding) 14.dp else 20.dp).clip(RoundedCornerShape(5.dp)).background(if (holding) Color.White else RunV3Colors.Stop))
                Spacer(Modifier.width(10.dp))
                Text(
                    if (holding) stringResource(R.string.rv3_stopping) else stopLabel, style = StepUpUi.type.button.copy(fontSize = 19.sp),
                    color = if (holding) Color.White else c.label, maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                )
            }
        }
    }
}

// ── 화면 잠금(after-03) ────────────────────────────────────────────

/** 화면 잠금 — 스댕이 · 모드 · 큰 시간 · 거리 · 평균 페이스 · 목표 막대, 아래 일시정지 + 길게 눌러 풀기 */
@Composable
private fun RunV3Lock(ui: RunV3Ui, onPrimary: () -> Unit, onUnlock: () -> Unit) {
    val c = StepUpUi.colors
    val accent = RunV3Colors.accent(ui.mode, c.dark)
    androidx.activity.compose.BackHandler { }
    val bg = if (c.dark) Brush.verticalGradient(listOf(Color(0xFF0B1430), Color(0xFF05070D)))
    else Brush.verticalGradient(listOf(Color(0xFFE6ECFF), Color(0xFFF9FAFF), Color.White))
    Box(
        Modifier.fillMaxSize().background(bg)
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent() } }
            .testTag("run-locked"),
    ) {
        // 가로 화면 · 큰 글씨 — 높이가 모자라면 넘겨서 아래 버튼까지 닿는다(남는 높이는 그대로 위아래 빈칸이 나눠 갖는다)
        BoxWithConstraints(Modifier.fillMaxSize()) {
            Column(
                Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight)
                    .statusBarsPadding().navigationBarsPadding().padding(horizontal = 20.dp).padding(top = 18.dp, bottom = 12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Row(
                    Modifier.clip(RoundedCornerShape(50)).background(c.card).stepUpRim(RoundedCornerShape(50), RimKind.Surface)
                        .padding(horizontal = 16.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Outlined.Lock, null, tint = c.secondaryLabel, modifier = Modifier.size(17.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.run_lock), style = StepUpUi.type.smallButton, color = c.secondaryLabel)
                }
                Spacer(Modifier.weight(.6f))
                RunPupFace(160.dp, Color.White, Modifier.border(6.dp, accent.copy(alpha = .12f), CircleShape))
                Spacer(Modifier.height(22.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (ui.mode == RunV3Mode.Flash) {
                        Icon(Icons.Filled.Bolt, null, tint = RunV3Colors.Bolt, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(4.dp))
                    }
                    Text(
                        when (ui.mode) {
                            RunV3Mode.Flash -> stringResource(R.string.post_cat_flash)
                            RunV3Mode.Solo -> stringResource(R.string.rv3_chip_solo)
                            else -> ui.crewName
                        },
                        style = StepUpUi.type.rowTitle.copy(fontWeight = FontWeight.ExtraBold), color = accent, maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text(ui.time, style = numberFont.copy(fontSize = 112.sp, lineHeight = 112.sp), color = c.label, maxLines = 1, softWrap = false)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(44.dp)) {
                    LockStatV3(ui.distance, "km")
                    LockStatV3(ui.pace, stringResource(R.string.run_label_pace))
                }
                val goal = ui.lockGoal
                if (goal != null && goal.second > 0) {
                    Spacer(Modifier.height(30.dp))
                    val f = (goal.first / goal.second).toFloat().coerceIn(0f, 1f)
                    Box(Modifier.fillMaxWidth().height(14.dp).clip(RoundedCornerShape(7.dp)).background(accent.copy(alpha = .14f))) {
                        if (f > 0f) Box(Modifier.fillMaxWidth(f).fillMaxHeight().clip(RoundedCornerShape(7.dp)).background(accent))
                    }
                    Spacer(Modifier.height(8.dp))
                    Row(Modifier.fillMaxWidth()) {
                        Text("0", style = StepUpUi.type.caption.copy(fontSize = 15.sp), color = c.secondaryLabel)
                        Spacer(Modifier.weight(1f))
                        Text(stringResource(R.string.rv3_goal_km, kmShort(goal.second)), style = StepUpUi.type.caption.copy(fontSize = 15.sp),
                            color = c.secondaryLabel)
                    }
                }
                Spacer(Modifier.weight(1f))
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    val pauseLabel = stringResource(if (ui.paused) R.string.rv3_resume else R.string.run_pause)
                    Row(
                        Modifier.weight(1f).height(64.dp).pressable(onClick = onPrimary).clip(RoundedCornerShape(32.dp)).background(c.primary)
                            .stepUpRim(RoundedCornerShape(32.dp), RimKind.Primary)
                            .semantics(mergeDescendants = true) { contentDescription = pauseLabel; role = Role.Button }
                            .testTag("run-lock-primary"),
                        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(if (ui.paused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause, null, tint = c.onPrimary, modifier = Modifier.size(24.dp))
                        Spacer(Modifier.width(10.dp))
                        Text(pauseLabel, style = StepUpUi.type.button.copy(fontSize = 19.sp), color = c.onPrimary)
                    }
                    Spacer(Modifier.width(14.dp))
                    UnlockCircle(onUnlock)
                }
            }
        }
    }
}

@Composable
private fun LockStatV3(value: String, caption: String) {
    val c = StepUpUi.colors
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = numberFont.copy(fontSize = 46.sp, lineHeight = 48.sp), color = c.label, maxLines = 1)
        Text(caption, style = StepUpUi.type.caption.copy(fontSize = 15.sp), color = c.secondaryLabel)
    }
}

/** 길게 눌러 풀기 — 흰 동그라미 · 파란 자물쇠, 누르는 동안 둘레가 찬다 */
@Composable
private fun UnlockCircle(onUnlock: () -> Unit) {
    val c = StepUpUi.colors
    val scope = rememberCoroutineScope()
    val progress = remember { Animatable(0f) }
    val done by rememberUpdatedState(onUnlock)
    val label = stringResource(R.string.run_unlock_hold)
    Box(
        Modifier.size(70.dp)
            .semantics {
                role = Role.Button
                contentDescription = label
                onLongClick(label = label) { done(); true }
            }
            .pointerInput(Unit) {
                detectTapGestures(onPress = {
                    val job = scope.launch {
                        progress.animateTo(1f, tween(1_000, easing = LinearEasing))
                        done()
                    }
                    tryAwaitRelease()
                    if (progress.value < 1f) {
                        job.cancel()
                        scope.launch { progress.animateTo(0f, tween(160)) }
                    }
                })
            }
            .drawBehind {
                val w = 4.dp.toPx()
                drawArc(c.fill, -90f, 360f, false, style = Stroke(w), topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w))
                drawArc(c.primary, -90f, 360f * progress.value, false, style = Stroke(w, cap = StrokeCap.Round),
                    topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w))
            }
            .padding(6.dp).clip(CircleShape).background(c.card)
            .testTag("run-unlock"),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Outlined.LockOpen, null, tint = c.primary, modifier = Modifier.size(24.dp))
    }
}

// ── 도착(after-11 · after-12) ────────────────────────────────────────

/**
 * 도착 — 번개러닝은 내가 고른 거리에 닿으면 내 러닝은 끝(멈춘 채 이 화면, "결과 보기"가 저장하고 마친다), 크루 만나서는 코스를 다 돌면.
 * 위 카드(트랙 바탕 · 거리 아치 · 색종이 · 스댕이, 크루면 함께 출발한 사람 얼굴) → 제목 → 시간 · 평균 페이스 → 결과 보기.
 */
@Composable
internal fun RunV3Arrival(
    ui: RunV3Ui,
    goalKm: Double,
    title: String,
    others: List<RunV3Runner>,
    onResult: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = StepUpUi.colors
    val accent = RunV3Colors.accent(ui.mode, c.dark)
    Column(
        modifier.fillMaxSize().background(c.background).statusBarsPadding().navigationBarsPadding()
            .padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp).testTag("run-arrival"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val shape = RoundedCornerShape(30.dp)
        BoxWithConstraints(Modifier.fillMaxWidth().weight(1f).clip(shape).background(Color(0xFF8EC5F5))) {
            // 트랙 그림 전체를 바탕으로(위는 하늘 · 아래는 트랙)
            val dark = c.dark
            Image(
                if (dark) cropPainter(R.drawable.home_pup_night, 0, 0, 941, 700) else cropPainter(R.drawable.home_pup_track, 0, 1225, 941, 447),
                contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop,
            )
            Confetti(Modifier.fillMaxWidth().height(maxHeight * .5f))
            val archTop = maxHeight * .27f
            val archW = maxWidth * .76f
            val postBottom = maxHeight * .86f
            // 기둥 둘
            Box(Modifier.offset(x = (maxWidth - archW) / 2 + 2.dp, y = archTop + 30.dp).size(width = 12.dp, height = postBottom - archTop - 30.dp)
                .clip(RoundedCornerShape(6.dp)).background(Color.White))
            Box(Modifier.offset(x = (maxWidth + archW) / 2 - 14.dp, y = archTop + 30.dp).size(width = 12.dp, height = postBottom - archTop - 30.dp)
                .clip(RoundedCornerShape(6.dp)).background(Color.White))
            // 거리 아치
            Box(
                Modifier.offset(x = (maxWidth - archW) / 2, y = archTop).width(archW).height(62.dp).clip(RoundedCornerShape(31.dp))
                    .background(accent).drawBehind {
                        drawRect(Color.Black.copy(alpha = .16f), topLeft = Offset(0f, size.height - 6.dp.toPx()), size = Size(size.width, 6.dp.toPx()))
                    },
                contentAlignment = Alignment.Center,
            ) {
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(kmShort(goalKm), style = numberFont.copy(fontSize = 40.sp, lineHeight = 42.sp), color = Color.White,
                        modifier = Modifier.alignByBaseline())
                    Spacer(Modifier.width(6.dp))
                    Text("km", style = StepUpUi.type.rowTitle.copy(fontSize = 20.sp), color = Color.White, modifier = Modifier.alignByBaseline())
                }
            }
            val pup = minOf(maxWidth * .42f, maxHeight * .36f)
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = maxHeight * .12f)) {
                RunPupFace(pup, Color.White)
            }
            // 함께 출발한 사람(크루) — 스댕이 둘레에
            val spots = listOf(-.36f to .80f, .36f to .72f, .30f to .86f, -.30f to .66f)
            others.take(spots.size).forEachIndexed { i, r ->
                val (dx, y) = spots[i]
                val s = maxWidth * .17f
                Box(Modifier.offset(x = maxWidth / 2 + maxWidth * dx - s / 2, y = maxHeight * y - s / 2)) { RunFaceDot(r.id, s) }
            }
            ChipOnPhoto(ui, Modifier.padding(14.dp))
        }
        Spacer(Modifier.height(22.dp))
        Text(title, style = StepUpUi.type.largeTitle.copy(fontSize = 30.sp), color = c.label, maxLines = 2,
            modifier = Modifier.testTag("run-arrival-title"))
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(46.dp)) {
            ArrivalStat(ui.time, stringResource(R.string.stat_time))
            ArrivalStat(ui.pace, stringResource(R.string.run_label_pace))
        }
        Spacer(Modifier.height(22.dp))
        PrimaryButton(stringResource(R.string.rv3_show_result), onResult, Modifier.fillMaxWidth().testTag("run-arrival-result"))
    }
}

@Composable
private fun ChipOnPhoto(ui: RunV3Ui, modifier: Modifier) = ModeChip(ui.copy(paused = true), modifier)

@Composable
private fun ArrivalStat(value: String, caption: String) {
    val c = StepUpUi.colors
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = numberFont.copy(fontSize = 40.sp, lineHeight = 42.sp), color = c.label, maxLines = 1)
        Text(caption, style = StepUpUi.type.caption.copy(fontSize = 14.sp), color = c.secondaryLabel)
    }
}

/** 색종이 — 늘 같은 자리(씨앗 고정) */
@Composable
private fun Confetti(modifier: Modifier) {
    val colors = listOf(Color(0xFFFF6B6B), Color(0xFFFFC93C), Color(0xFF3DDC97), Color(0xFF7B5CFF), Color(0xFF2A55E6), Color(0xFFFF9F43))
    Canvas(modifier) {
        val rnd = java.util.Random(7)
        repeat(34) {
            val x = rnd.nextFloat() * size.width
            val y = size.height * (.12f + rnd.nextFloat() * .7f)
            val w = 9.dp.toPx()
            val h = 15.dp.toPx()
            rotate(rnd.nextFloat() * 120f - 60f, Offset(x, y)) {
                drawRoundRect(colors[it % colors.size], topLeft = Offset(x - w / 2, y - h / 2), size = Size(w, h), cornerRadius = CornerRadius(3.dp.toPx()))
            }
        }
    }
}
