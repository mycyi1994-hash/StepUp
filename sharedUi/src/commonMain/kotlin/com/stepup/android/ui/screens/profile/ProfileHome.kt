package com.stepup.android.ui.screens.profile

import kotlinx.datetime.toLocalDateTime
import com.stepup.android.domain.minusYearsKx
import com.stepup.android.domain.plusYearsKx
import com.stepup.android.domain.minusMonthsKx
import com.stepup.android.domain.plusMonthsKx
import com.stepup.android.domain.minusWeeksKx
import com.stepup.android.domain.plusWeeksKx
import com.stepup.android.domain.minusDaysKx
import com.stepup.android.domain.plusDaysKx
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.outlined.AccountBalanceWallet
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Pets
import androidx.compose.material.icons.outlined.SwapHoriz
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.data.prefs.UserPrefs
import com.stepup.android.ui.components.GroupedList
import com.stepup.android.ui.components.NavListRow
import com.stepup.android.ui.components.SecondaryButton
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.domain.RunnerLevel
import com.stepup.android.ui.components.ShoeArtFull
import com.stepup.android.ui.components.ShoeArtThumbnail
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.formatSupDown
import com.stepup.android.ui.components.rememberCustomAvatar
import com.stepup.android.ui.components.AvatarEmojis
import com.stepup.android.ui.components.avatarEmoji
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.guide.GuideTour
import com.stepup.android.ui.guide.guideTarget
import com.stepup.android.ui.components.StopBrush
import com.stepup.android.ui.screens.records.RecordCrew
import com.stepup.android.ui.screens.records.RecordKind
import com.stepup.android.ui.screens.records.kind
import com.stepup.android.ui.screens.settings.StripeLabel
import com.stepup.android.ui.screens.settings.StripedBlueCard
import com.stepup.android.ui.screens.settings.V3Group
import com.stepup.android.ui.screens.settings.V3IconTile
import com.stepup.android.ui.screens.settings.V3NavRow
import com.stepup.android.ui.screens.settings.V3Number
import com.stepup.android.ui.screens.settings.V3Tint
import com.stepup.android.ui.screens.settings.v3Card
import com.stepup.android.ui.screens.settings.v3Edge
import com.stepup.android.ui.screens.settings.v3Face
import kotlin.time.Instant
import kotlinx.datetime.LocalDate

/**
 * 내 정보 첫 화면 3판(2026-12-01 — docs/redesign/profile-2026-12-01 01). 머리(로고 · 알림 종 · 설정 톱니)와 아래 탭은 앱 셸의 것.
 *
 * 사진 · 이름 · 연필(프로필 수정) · 러너 레벨 칩과 막대(서버 `runner_me` — 없으면 숨김) → 파란 빗금 카드(지금까지 달린 거리 · 러닝 수 ·
 * 이번 주 거리 · 달리는 스댕이) → 지갑 · 업적 두 칸 → 최근 러닝 셋(혼자 · 크루 · 번개, "전체 보기"는 내 러닝 기록).
 * 숫자는 저장된 러닝 · 서버 값이다. 읽는 중은 "—", 못 읽으면 카드 안에서 다시 시도(0 으로 보이지 않는다).
 */
@Composable
fun ProfileHome(
    state: ProfileViewModel.UiState,
    records: RunRecordState,
    onRetryRecords: () -> Unit,
    onEditProfile: () -> Unit,
    onOpenRecords: () -> Unit,
    onOpenWallet: () -> Unit,
    /** 이번 주(월요일부터) 달린 거리(m) — 모르면 null */
    weekMeters: Double? = null,
    /** 최근 러닝 셋 — 읽기 전 null */
    recent: List<RunRecordRow>? = null,
    crewOf: (String) -> RecordCrew? = { null },
    onOpenRun: (Long) -> Unit = {},
    /** 업적(모은 수 to 전체) — 모르면 null */
    achievements: Pair<Int, Int>? = null,
    /** 러너 레벨(서버 0121) — 서버가 주지 않으면 null(칩 · 막대를 두지 않는다) */
    runnerLevel: RunnerLevel? = null,
    onOpenRunnerLevel: () -> Unit = {},
    onOpenAchievements: () -> Unit = {},
    onOpenPup: (() -> Unit)? = null,
    /** LITE 계정으로 바꾸기(2026-12-01) — LITE 를 쓸 수 있는 빌드(테스트 판)에만 */
    onSwitchLite: (() -> Unit)? = null,
) {
    Column(Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter)) {
        Spacer(Modifier.height(10.dp))
        ProfileRow(state, onEditProfile, runnerLevel, onOpenRunnerLevel)
        Spacer(Modifier.height(18.dp))
        RecordCard(records, weekMeters, onRetryRecords)
        Spacer(Modifier.height(14.dp))
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            HomeTile(
                Icons.Outlined.AccountBalanceWallet, V3Tint.Blue, stringResource(Res.string.me_path_wallet), onOpenWallet,
                Modifier.weight(1f).fillMaxHeight().testTag("profile-wallet"),
            ) {
                // 읽기 전에 "0 SUP"을 보이면 잔액이 사라진 것처럼 읽힌다
                val c = StepUpUi.colors
                V3Number(
                    if (state.loaded) formatSupDown(state.balance) else "—", if (state.loaded) "SUP" else null,
                    c.label, c.label, 30.sp, 17.sp,
                )
            }
            HomeTile(
                Icons.Outlined.EmojiEvents, V3Tint.Amber, stringResource(Res.string.v12_achievements), onOpenAchievements,
                Modifier.weight(1f).fillMaxHeight().testTag("profile-achievements"),
            ) {
                val c = StepUpUi.colors
                if (achievements == null) {
                    V3Number("—", null, c.label, c.label, 30.sp, 17.sp)
                } else {
                    Row(verticalAlignment = Alignment.Bottom) {
                        V3Number(achievements.first.toString(), null, c.label, c.label, 30.sp, 17.sp, modifier = Modifier.alignByBaseline())
                        Text(
                            " / ${achievements.second}", style = StepUpUi.type.numberStat.copy(fontSize = 21.sp, lineHeight = 24.sp),
                            color = c.tertiaryLabel, modifier = Modifier.alignByBaseline(),
                        )
                    }
                }
            }
        }
        RecentRuns(recent, crewOf, onOpenRecords, onOpenRun)
        if (onOpenPup != null) {
            Spacer(Modifier.height(14.dp))
            V3Group {
                V3NavRow(
                    stringResource(Res.string.pup_title), onOpenPup, icon = Icons.Outlined.Pets, tint = V3Tint.Violet,
                    modifier = Modifier.testTag("profile-pup"),
                )
            }
        }
        if (onSwitchLite != null) {
            Spacer(Modifier.height(14.dp))
            V3Group {
                V3NavRow(
                    stringResource(Res.string.lsh_to_lite_row), onSwitchLite, icon = Icons.Outlined.SwapHoriz, tint = V3Tint.Blue,
                    modifier = Modifier.testTag("profile-to-lite"),
                )
            }
        }
        Spacer(Modifier.height(20.dp))
    }
}

/** 누적 러닝 — 불러오는 중 · 값 · 실패. 실패를 0km 로, 불러오는 중을 0회로 보이지 않는다 */
sealed interface RunRecordState {
    data object Loading : RunRecordState
    data class Ready(val meters: Double, val runs: Int) : RunRecordState
    data object Failed : RunRecordState
}

/** 사진(84) · 이름 · 연필, 아래 러너 레벨 칩 · 막대 · "걸음 / 레벨 걸음". 사진 · 이름 · 연필은 프로필 수정 */
@Composable
private fun ProfileRow(state: ProfileViewModel.UiState, onEditProfile: () -> Unit, level: RunnerLevel?, onOpenLevel: () -> Unit) {
    val c = StepUpUi.colors
    val edit = stringResource(Res.string.profile_row_edit)
    Row(Modifier.fillMaxWidth().heightIn(min = 88.dp), verticalAlignment = Alignment.CenterVertically) {
        ProfileAvatar(
            state, size = 84.dp,
            modifier = Modifier.shadow(8.dp, CircleShape, clip = false).clip(CircleShape)
                .feedbackClickable(onClick = onEditProfile)
                .semantics { contentDescription = edit }.guideTarget(GuideTour.Targets.PROFILE_AVATAR),
        )
        Spacer(Modifier.width(16.dp))
        Column(Modifier.weight(1f)) {
            Row(
                Modifier.clip(RoundedCornerShape(10.dp)).feedbackClickable(role = Role.Button, onClick = onEditProfile)
                    .semantics(mergeDescendants = true) { contentDescription = edit }.testTag("profile-edit"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    state.nickname.ifBlank { stringResource(Res.string.me_default_name) },
                    style = StepUpUi.type.navTitle.copy(fontSize = 27.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-0.03).em),
                    color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false).semantics { heading() }.testTag("profile-name"),
                )
                Spacer(Modifier.width(8.dp))
                Icon(Icons.Outlined.Edit, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(22.dp))
            }
            if (level != null) {
                Spacer(Modifier.height(8.dp))
                LevelLine(level, onOpenLevel)
            }
        }
    }
}

private val LevelViolet = Color(0xFF7B5CFF)

/** "Lv.3" 보라 칩 · 보라 막대 · "4,200 / 10,000"(이 레벨 안에서 간 걸음 / 이 레벨의 걸음). 누르면 러너 레벨 시트 */
@Composable
private fun LevelLine(level: RunnerLevel, onOpen: () -> Unit) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 40.dp).clip(RoundedCornerShape(12.dp))
            .feedbackClickable(role = Role.Button, onClick = onOpen).semantics(mergeDescendants = true) {}
            .testTag("profile-runner-level"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.clip(RoundedCornerShape(50)).background(LevelViolet).padding(horizontal = 12.dp, vertical = 4.dp)
                .testTag("profile-level"),
        ) {
            Text("Lv.${level.level}", style = StepUpUi.type.numberStat.copy(fontSize = 19.sp, lineHeight = 22.sp), color = Color.White)
        }
        Spacer(Modifier.width(10.dp))
        Box(Modifier.weight(1f).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.fill).testTag("profile-runner-bar")) {
            Box(Modifier.fillMaxWidth(level.progress).height(8.dp).clip(RoundedCornerShape(4.dp)).background(LevelViolet))
        }
        val span = level.nextAt?.let { it - level.levelFrom }
        if (span != null && span > 0) {
            Spacer(Modifier.width(10.dp))
            val into = (level.steps - level.levelFrom).coerceIn(0L, span)
            Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.testTag("profile-runner-next")) {
                Text(steps(into), style = StepUpUi.type.numberStat.copy(fontSize = 17.sp, lineHeight = 20.sp), color = c.secondaryLabel)
                Text(" / ${steps(span)}", style = StepUpUi.type.numberStat.copy(fontSize = 17.sp, lineHeight = 20.sp), color = c.tertiaryLabel)
            }
        }
    }
}

private fun steps(n: Long): String = "${com.stepup.android.domain.formatGrouped((n).toLong())}"

/** 내 정보 머리의 얼굴 — 내 사진 · 고른 기본 이미지(이모지) · 신은 신발 · 빈 원 */
internal enum class ProfileFace { PHOTO, EMOJI, SHOE, EMPTY }

/**
 * 머리에 무엇을 그릴까 — 고른 것이 먼저다. 내 사진을 골랐고 파일이 있으면 사진, 기본 이미지를 골랐으면 그 이모지,
 * 아무것도 고르지 않았으면 신은 신발(없으면 빈 원). 예전에는 기본 이미지를 골라도 신발이 그대로였다(2026-12-02 테스터).
 */
internal fun profileFace(avatarId: Int, picked: Boolean, hasPhoto: Boolean, hasShoe: Boolean): ProfileFace = when {
    avatarId == UserPrefs.AVATAR_CUSTOM && hasPhoto -> ProfileFace.PHOTO
    picked && avatarId in AvatarEmojis.indices -> ProfileFace.EMOJI
    hasShoe -> ProfileFace.SHOE
    else -> ProfileFace.EMPTY
}

/**
 * 프로필 사진 — 프로필 수정에서 고른 것(내 사진 · 기본 이미지), 고르지 않았으면 지금 신은 신발(옅은 원 위). 신은 신발도 없으면 빈 원
 * (기본 사람 아이콘 · 이니셜을 쓰지 않는다).
 */
@Composable
fun ProfileAvatar(state: ProfileViewModel.UiState, size: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val photo = rememberCustomAvatar(state.avatarRev)
    Box(
        modifier.size(size).clip(CircleShape).background(if (c.dark) Color(0xFF18213A) else Color(0xFFEAF0FF))
            .border(4.dp, if (c.dark) Color(0xFF20283D) else Color.White, CircleShape)
            .testTag("profile-avatar"),
        contentAlignment = Alignment.Center,
    ) {
        val shoe = state.equipped.takeIf { state.loaded }
        when (profileFace(state.avatarId, state.avatarPicked, photo != null, shoe != null)) {
            ProfileFace.PHOTO -> if (photo != null) {
                Image(photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            }
            ProfileFace.EMOJI -> Text(avatarEmoji(state.avatarId), fontSize = (size.value * 0.42f).sp, modifier = Modifier.testTag("profile-avatar-emoji"))
            ProfileFace.SHOE -> if (shoe != null) {
                ShoeArtThumbnail(shoe, sample = ShoeArtFull, modifier = Modifier.fillMaxSize().padding(size * .1f))
            }
            ProfileFace.EMPTY -> Unit
        }
    }
}

/** 다음 기록 — 누적 거리보다 큰 다음 이정표(km). 실제 누적 거리에서만 정한다 */
fun nextMilestoneKm(km: Double): Int {
    val steps = listOf(10, 25, 50, 100, 150, 200, 300, 500, 750, 1000, 1500, 2000, 3000, 5000)
    return steps.firstOrNull { it > km } ?: ((km / 1000).toInt() + 1) * 1000
}

/** 파란 빗금 카드 — 지금까지 달린 거리 · 러닝 수 · 이번 주 거리 · 오른쪽 달리는 스댕이 원 */
@Composable
internal fun RecordCard(records: RunRecordState, weekMeters: Double?, onRetry: () -> Unit) {
    val ready = records as? RunRecordState.Ready
    StripedBlueCard(Modifier.testTag("profile-record-card")) {
        Row(
            Modifier.fillMaxWidth().padding(start = 24.dp, end = 16.dp, top = 22.dp, bottom = 22.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(Res.string.profile_distance_hero), style = runTextStyle(17.sp, StripeLabel, FontWeight.SemiBold))
                if (records is RunRecordState.Failed) {
                    Text(
                        stringResource(Res.string.me_path_failed), style = runTextStyle(18.sp, Color.White, FontWeight.Bold),
                        modifier = Modifier.padding(top = 12.dp).testTag("profile-record-failed"),
                    )
                    Box(
                        Modifier.padding(top = 12.dp).heightIn(min = 44.dp).clip(RoundedCornerShape(50))
                            .border(1.5.dp, Color.White.copy(alpha = .7f), RoundedCornerShape(50))
                            .feedbackClickable(role = Role.Button, onClick = onRetry)
                            .padding(horizontal = 18.dp).testTag("profile-record-retry"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(stringResource(Res.string.me_path_retry), style = runTextStyle(15.sp, Color.White, FontWeight.Bold))
                    }
                    return@Column
                }
                V3Number(
                    ready?.let { "${com.stepup.android.domain.formatGrouped((it.meters / 1000).toDouble(), 1)}" } ?: "—",
                    if (ready != null) "km" else null, Color.White, Color.White, 68.sp, 24.sp,
                    modifier = Modifier.padding(top = 2.dp),
                    valueModifier = Modifier.testTag("profile-distance"),
                    fit = true,
                )
                if (records is RunRecordState.Loading) {
                    Text(
                        stringResource(Res.string.me_path_loading), style = runTextStyle(14.sp, StripeLabel, FontWeight.Medium),
                        modifier = Modifier.padding(top = 10.dp).testTag("profile-record-loading"),
                    )
                } else if (ready != null) {
                    // 칸이 모자라면(큰 글씨 · 좁은 폰) 이번 주를 아랫줄로 — 예전엔 한 줄에 두어 "8.2…"처럼 잘렸다
                    @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
                    androidx.compose.foundation.layout.FlowRow(
                        Modifier.padding(top = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(22.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        CardStat(stringResource(Res.string.pv3_runs), ready.runs.toString(), stringResource(Res.string.pv3_unit_times), "profile-runs")
                        if (weekMeters != null) {
                            CardStat(
                                stringResource(Res.string.pv3_this_week), "${com.stepup.android.domain.formatFixed((weekMeters / 1000).toDouble(), 2)}", "km",
                                "profile-week",
                            )
                        }
                    }
                }
            }
            PupBadge(Modifier.size(if (with(androidx.compose.ui.platform.LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.width.toDp().value.toInt() } < 360) 96.dp else 122.dp))
        }
    }
}

@Composable
private fun CardStat(label: String, value: String, unit: String, tag: String) {
    Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.semantics(mergeDescendants = true) {}.testTag(tag)) {
        Text(label, style = runTextStyle(16.sp, StripeLabel, FontWeight.SemiBold), modifier = Modifier.alignByBaseline())
        Spacer(Modifier.width(8.dp))
        V3Number(value, unit, Color.White, StripeLabel, 24.sp, 14.sp, modifier = Modifier.weight(1f, fill = false).alignByBaseline(), fit = true)
    }
}

/** 달리는 스댕이 원 — 낮 트랙(어두운 테마는 밤) 그림에서 스댕이 둘레만 잘라 흰 테두리 원에 담는다. 장식 */
@Composable
private fun PupBadge(modifier: Modifier) {
    val bitmap = ImageBitmap.imageResource(if (StepUpUi.colors.dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track)
    val painter = remember(bitmap) {
        val side = (bitmap.width * .78f).toInt().coerceAtMost(bitmap.height)
        val x = (bitmap.width * .5f - side / 2f).toInt().coerceIn(0, bitmap.width - side)
        val y = (bitmap.height * .58f - side / 2f).toInt().coerceIn(0, bitmap.height - side)
        BitmapPainter(bitmap, IntOffset(x, y), IntSize(side, side))
    }
    Image(
        painter, contentDescription = null, contentScale = ContentScale.Crop,
        modifier = modifier.clip(CircleShape).border(5.dp, Color.White, CircleShape),
    )
}

/** 지갑 · 업적 칸 — 위 색 칸 아이콘, 이름, 큰 숫자 */
@Composable
private fun HomeTile(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    tint: V3Tint,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier,
    value: @Composable () -> Unit,
) {
    val c = StepUpUi.colors
    Column(
        modifier.v3Card(v3Face(), v3Edge(), 26.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}.padding(horizontal = 18.dp, vertical = 18.dp),
    ) {
        V3IconTile(icon, tint, size = 46.dp)
        Spacer(Modifier.height(14.dp))
        Text(label, style = runTextStyle(17.sp, c.secondaryLabel, FontWeight.SemiBold))
        Spacer(Modifier.height(4.dp))
        value()
    }
}

/** 최근 러닝 셋 — 머리(최근 러닝 · 전체 보기 ›)와 카드 하나 안의 줄들. 기록이 없으면 첫 러닝 안내 한 줄 */
@Composable
private fun RecentRuns(recent: List<RunRecordRow>?, crewOf: (String) -> RecordCrew?, onOpenRecords: () -> Unit, onOpenRun: (Long) -> Unit) {
    val c = StepUpUi.colors
    Column(Modifier.fillMaxWidth().padding(top = 22.dp).testTag("profile-recent")) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(Res.string.d26_pf_recent), style = StepUpUi.type.section.copy(fontSize = 23.sp), color = c.label,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            Row(
                Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp)).feedbackClickable(role = Role.Button, onClick = onOpenRecords)
                    .padding(start = 8.dp).testTag("profile-records"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(Res.string.d26_pf_all), style = runTextStyle(16.sp, c.secondaryLabel, FontWeight.SemiBold))
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = c.secondaryLabel, modifier = Modifier.size(20.dp))
            }
        }
        Spacer(Modifier.height(10.dp))
        when {
            recent == null -> Unit
            recent.isEmpty() -> Text(
                stringResource(Res.string.pf_first_run), style = runTextStyle(16.sp, c.secondaryLabel, FontWeight.Medium),
                modifier = Modifier.fillMaxWidth().v3Card(v3Face(), v3Edge()).padding(horizontal = 20.dp, vertical = 22.dp)
                    .testTag("profile-first-run"),
            )
            else -> {
                val zone = remember { kotlinx.datetime.TimeZone.currentSystemDefault() }
                V3Group {
                    recent.forEach { row -> RecentRow(row, crewOf, zone) { onOpenRun(row.id) } }
                }
            }
        }
    }
}

/** 최근 러닝 한 줄 — 종류 칸(혼자 회색 · 크루 보라 · 번개 파랑) · 이름 · 날짜와 시각 · 거리 · 시간 */
@Composable
private fun RecentRow(row: RunRecordRow, crewOf: (String) -> RecordCrew?, zone: kotlinx.datetime.TimeZone, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val kind = row.kind
    val title = when (kind) {
        RecordKind.CREW -> crewOf(row.crewId)?.name ?: stringResource(Res.string.hv3_rec_crew)
        RecordKind.FLASH -> stringResource(Res.string.hv3_rec_flash)
        RecordKind.SOLO -> stringResource(Res.string.hv3_rec_solo)
    }
    val (icon, tint) = when (kind) {
        RecordKind.CREW -> Icons.Outlined.Groups to V3Tint.Violet
        RecordKind.FLASH -> Icons.Filled.Bolt to V3Tint.Blue
        RecordKind.SOLO -> Icons.AutoMirrored.Filled.DirectionsRun to V3Tint.Gray
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 84.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = 18.dp, vertical = 14.dp).testTag("profile-recent-${row.id}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        V3IconTile(icon, tint, size = 50.dp)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = runTextStyle(19.sp, c.label, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(whenText(row.startedAt, zone), style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.Medium), maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End) {
            if (row.distanceMeters > 0) {
                V3Number("${com.stepup.android.domain.formatFixed((row.distanceMeters / 1000).toDouble(), 2)}", "km", c.label, c.label, 24.sp, 15.sp)
            }
            Text(
                clock(row.durationSec), style = StepUpUi.type.numberStat.copy(fontSize = 16.sp, lineHeight = 20.sp),
                color = c.secondaryLabel, modifier = Modifier.padding(top = 2.dp),
            )
        }
    }
}

/** "오늘 07:12" · "어제 07:12" · "11월 29일 19:30"(올해가 아니면 연도까지) */
@Composable
private fun whenText(startedAt: Long, zone: kotlinx.datetime.TimeZone): String {
    val at = kotlin.time.Instant.fromEpochMilliseconds(startedAt).toLocalDateTime(zone)
    val time = "${com.stepup.android.domain.zeroPad((at.hour).toLong(), 2)}:${com.stepup.android.domain.zeroPad((at.minute).toLong(), 2)}"
    val today = com.stepup.android.domain.todayIn(zone)
    val day = at.date
    val locale = androidx.compose.ui.text.intl.Locale.current
    return when (day) {
        today -> stringResource(Res.string.pv3_today_at, time)
        today.minusDaysKx(1) -> stringResource(Res.string.pv3_yesterday_at, time)
        else -> {
            val pattern = stringResource(if (day.year == today.year) Res.string.pv3_date else Res.string.pv3_date_year)
            com.stepup.android.domain.PatternFormatter(pattern, (locale).language).format(at) + " " + time
        }
    }
}

/** 달린 시간 "32:14" · 한 시간 넘으면 "1:05:20" */
private fun clock(totalSec: Long): String {
    val h = totalSec / 3600
    val m = totalSec % 3600 / 60
    val s = totalSec % 60
    return if (h > 0) "${h}:${com.stepup.android.domain.zeroPad((m).toLong(), 2)}:${com.stepup.android.domain.zeroPad((s).toLong(), 2)}" else "${m}:${com.stepup.android.domain.zeroPad((s).toLong(), 2)}"
}
