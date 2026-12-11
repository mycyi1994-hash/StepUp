package com.stepup.android.ui.screens.profile

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.android.R
import com.stepup.android.domain.Achievement
import com.stepup.android.domain.AchievementBook
import com.stepup.android.domain.AchievementCategory
import com.stepup.android.domain.AchievementGrade
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.joinShown
import com.stepup.android.ui.experience.feedbackClickable
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlin.math.cos
import kotlin.math.sin

/**
 * 업적 2판(2026-12-11 챌린지 · 업적 시안 D안 「리스트형」) — 카드 없이 면 한 장 · 구분선. 메달은 육각형 안 단계 숫자(등급 색), 어느 화면이나 같은 그림.
 * 값은 [AchievementsViewModel] 이 센 실제 값, 딴 날은 이 폰에 적은 날(적기 전에 딴 것은 날짜를 비운다).
 */

/** 새 업적 시트의 "업적 보기"가 열 카테고리 — 업적 화면이 들어올 때 한 번 읽고 비운다 */
object AchievementFocus {
    @Volatile var category: String? = null

    fun take(): String? = category.also { category = null }
}

// ── 메달 ─────────────────────────────────────────────────────────────

private data class MedalColors(val fill: Color, val edge: Color, val inner: Color, val number: Color)

private fun medalColors(grade: AchievementGrade?, dark: Boolean): MedalColors = when (grade) {
    AchievementGrade.BRONZE -> MedalColors(Color(0xFFE9A66A), Color(0xFFC0743A), Color(0xFFF8D9B4), Color(0xFF3A2414))
    AchievementGrade.SILVER -> MedalColors(Color(0xFFAEB8C9), Color(0xFF7A869B), Color(0xFFE4E8EF), Color(0xFF1B2232))
    AchievementGrade.GOLD -> MedalColors(Color(0xFFF2C53A), Color(0xFFCF9B12), Color(0xFFFCE8A6), Color(0xFF3A2C04))
    AchievementGrade.PLATINUM -> MedalColors(Color(0xFF8FD4CB), Color(0xFF3B9D90), Color(0xFFDDF3F0), Color(0xFF0E2C28))
    AchievementGrade.DIAMOND -> MedalColors(Color(0xFFB99CF3), Color(0xFF7955D6), Color(0xFFEBE0FD), Color(0xFF24144A))
    null -> if (dark) {
        MedalColors(Color(0xFF172236), Color(0xFF2A3550), Color(0xFF121C2E), Color(0xFF5E6A80))
    } else {
        MedalColors(Color(0xFFEEF0F4), Color(0xFFD6DBE4), Color(0xFFF7F8FA), Color(0xFFA6AEBB))
    }
}

/** 업적 메달 — 육각형(위가 뾰족) · 안쪽 원 · 단계 숫자. [grade] 가 null 이면 아직 못 딴 회색 */
@Composable
fun AchievementMedal(number: Int?, grade: AchievementGrade?, size: Dp, modifier: Modifier = Modifier) {
    val m = medalColors(grade, StepUpUi.colors.dark)
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val r = this.size.minDimension / 2f
            val stroke = r * 0.09f
            val hex = Path().apply {
                for (i in 0 until 6) {
                    val a = Math.toRadians(-90.0 + 60.0 * i)
                    val x = center.x + (r - stroke / 2f) * cos(a).toFloat()
                    val y = center.y + (r - stroke / 2f) * sin(a).toFloat()
                    if (i == 0) moveTo(x, y) else lineTo(x, y)
                }
                close()
            }
            drawPath(hex, m.fill)
            drawPath(hex, m.edge, style = Stroke(stroke, join = androidx.compose.ui.graphics.StrokeJoin.Round))
            drawCircle(m.inner, radius = r * 0.56f, center = center)
            drawCircle(m.edge, radius = r * 0.56f, center = center, style = Stroke(r * 0.07f))
        }
        if (number != null) Text(
            number.toString(),
            style = TextStyle(
                fontFamily = StepUpUi.type.rowTitle.fontFamily, fontWeight = FontWeight.ExtraBold,
                fontSize = (size.value * 0.34f).sp, lineHeight = (size.value * 0.38f).sp,
            ),
            color = m.number, maxLines = 1,
        )
    }
}

/** 메달 하나 — 업적의 단계(1부터) · 딴 것이면 등급 색 */
@Composable
fun AchievementMedal(achievement: Achievement, size: Dp, modifier: Modifier = Modifier, lit: Boolean = achievement.unlocked) {
    AchievementMedal(achievement.tier + 1, if (lit) achievement.grade else null, size, modifier)
}

// ── 글 ──────────────────────────────────────────────────────────────

@Composable
internal fun AchievementCategory.name2(): String = stringResource(
    when (this) {
        AchievementCategory.STEPS -> R.string.ach_cat_steps
        AchievementCategory.DISTANCE -> R.string.ach_cat_distance
        AchievementCategory.SESSIONS -> R.string.ach_cat_sessions
        AchievementCategory.STREAK -> R.string.ach_cat_streak
        AchievementCategory.SUP -> R.string.ach_cat_sup
        AchievementCategory.MINT -> R.string.ach_cat_draw_store
        AchievementCategory.COLLECTION -> R.string.ach_cat_collection
        AchievementCategory.UPGRADE -> R.string.ach_cat_upgrade
        AchievementCategory.PARTY -> R.string.ach_cat_party
        AchievementCategory.EVENT -> R.string.ach_cat_event
        AchievementCategory.CREW -> R.string.ach_cat_crew
        AchievementCategory.POST -> R.string.ach_cat_post
        AchievementCategory.LEVEL -> R.string.ach_cat_level
    },
)

/** 업적 이름 — "거리 V" */
@Composable
internal fun Achievement.title2(): String = stringResource(R.string.ach2_name, category.name2(), AchievementBook.roman(tier))

/** 숫자 — 정수면 쉼표, 적립은 소수 둘, 그 밖은 소수 하나 */
internal fun achNumber(category: AchievementCategory, v: Double): String = when {
    v == Math.floor(v) -> String.format(Locale.ROOT, "%,d", v.toLong())
    category == AchievementCategory.SUP -> String.format(Locale.ROOT, "%,.2f", Math.floor(v * 100) / 100)
    else -> String.format(Locale.ROOT, "%,.1f", Math.floor(v * 10) / 10)
}

/** 양 — "12번" · "250 km" · "Lv.5" */
@Composable
internal fun AchievementCategory.amount(v: Double): String {
    val n = achNumber(this, v)
    return stringResource(
        when (this) {
            AchievementCategory.STEPS -> R.string.ach2_amt_steps
            AchievementCategory.DISTANCE -> R.string.ach2_amt_km
            AchievementCategory.SESSIONS -> R.string.ach2_amt_runs
            AchievementCategory.STREAK -> R.string.ach2_amt_days
            AchievementCategory.SUP -> R.string.ach2_amt_sup
            AchievementCategory.MINT -> R.string.ach2_amt_draws
            AchievementCategory.COLLECTION -> R.string.ach2_amt_slots
            AchievementCategory.UPGRADE -> R.string.ach2_amt_times
            AchievementCategory.PARTY -> R.string.ach2_amt_times
            AchievementCategory.EVENT -> R.string.ach2_amt_times
            AchievementCategory.CREW -> R.string.ach2_amt_count
            AchievementCategory.POST -> R.string.ach2_amt_count
            AchievementCategory.LEVEL -> R.string.ach2_amt_level
        },
        n,
    )
}

/** 지금 / 목표 — "10 / 12번" · 레벨은 "Lv.3 / Lv.5" */
@Composable
internal fun AchievementCategory.progressText(current: Double, goal: Double): String {
    val now = minOf(current, goal)
    val left = if (this == AchievementCategory.LEVEL) amount(now) else achNumber(this, now)
    return "$left / ${amount(goal)}"
}

/** 단계 이름 — "누적 100 km" */
@Composable
internal fun Achievement.goal2(): String {
    val n = achNumber(category, threshold)
    return stringResource(
        when (category) {
            AchievementCategory.STEPS -> R.string.ach2_goal_steps
            AchievementCategory.DISTANCE -> R.string.ach2_goal_km
            AchievementCategory.SESSIONS -> R.string.ach2_goal_runs
            AchievementCategory.STREAK -> R.string.ach2_goal_streak
            AchievementCategory.SUP -> R.string.ach2_goal_sup
            AchievementCategory.MINT -> R.string.ach2_goal_draws
            AchievementCategory.COLLECTION -> R.string.ach2_goal_slots
            AchievementCategory.UPGRADE -> R.string.ach2_goal_upgrade
            AchievementCategory.PARTY -> R.string.ach2_goal_party
            AchievementCategory.EVENT -> R.string.ach2_goal_event
            AchievementCategory.CREW -> R.string.ach2_goal_crew
            AchievementCategory.POST -> R.string.ach2_goal_post
            AchievementCategory.LEVEL -> R.string.ach2_goal_level
        },
        n,
    )
}

// ── 화면 틀 ────────────────────────────────────────────────────────

/** 머리 — 뒤로 화살표 한 줄(제목은 아래 큰 글자로) */
@Composable
private fun AchBack(onBack: () -> Unit) {
    val c = StepUpUi.colors
    Box(
        Modifier.padding(top = 4.dp).size(48.dp).clip(RoundedCornerShape(24.dp))
            .feedbackClickable(cue = com.stepup.android.ui.experience.FeedbackCue.Back, onClick = onBack).testTag("blue-back"),
        contentAlignment = Alignment.Center,
    ) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.cd_back), tint = c.label, modifier = Modifier.size(24.dp)) }
}

@Composable
private fun AchDivider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(StepUpUi.colors.separator))
}

/** 진행 막대 — 파랑 · 4dp */
@Composable
private fun AchBar(progress: Float, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(c.fill)) {
        if (progress > 0f) {
            Box(Modifier.fillMaxWidth(progress.coerceIn(0f, 1f)).height(4.dp).clip(RoundedCornerShape(2.dp)).background(c.primary))
        }
    }
}

// ── 02 업적 전체 ──────────────────────────────────────────────────

@Composable
internal fun AchievementsHome(
    achievements: List<Achievement>,
    onOpen: (AchievementCategory) -> Unit,
    onBack: () -> Unit,
) {
    val c = StepUpUi.colors
    val tracks = remember(achievements) { AchievementBook.tracks(achievements) }
    val ordered = remember(tracks) { AchievementBook.byProgress(tracks) }
    val closest = remember(tracks) { AchievementBook.closest(tracks) }
    val unlocked = achievements.count { it.unlocked }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("ach-home"),
        contentPadding = PaddingValues(bottom = 28.dp),
    ) {
        item(key = "back") { AchBack(onBack) }
        item(key = "head") {
            Column(Modifier.fillMaxWidth().padding(top = 8.dp).semantics(mergeDescendants = true) {}.testTag("ach-summary")) {
                Text(
                    stringResource(R.string.v12_achievements), style = StepUpUi.type.section.copy(fontSize = 24.sp), color = c.label,
                    modifier = Modifier.semantics { heading() },
                )
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        if (achievements.isEmpty()) "—" else unlocked.toString(),
                        style = StepUpUi.type.numberStat.copy(fontSize = 48.sp, lineHeight = 50.sp), color = c.label,
                        modifier = Modifier.alignByBaseline(),
                    )
                    if (achievements.isNotEmpty()) {
                        Text(
                            " / ${achievements.size}", style = StepUpUi.type.numberStat.copy(fontSize = 24.sp, lineHeight = 26.sp),
                            color = c.secondaryLabel, modifier = Modifier.alignByBaseline(),
                        )
                    }
                }
                val grades = AchievementGrade.entries.map { g -> g to achievements.count { it.unlocked && it.grade == g } }.filter { it.second > 0 }
                if (grades.isNotEmpty()) {
                    Spacer(Modifier.height(10.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        grades.forEach { (g, n) ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                AchievementMedal(null, g, 16.dp)
                                Spacer(Modifier.width(5.dp))
                                Text(g.label(), style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel)
                                Spacer(Modifier.width(5.dp))
                                Text(n.toString(), style = StepUpUi.type.rowTitle.copy(fontSize = 15.sp), color = c.label)
                            }
                        }
                    }
                }
            }
        }
        if (closest != null) {
            item(key = "closest") {
                val shape = RoundedCornerShape(16.dp)
                Column(
                    Modifier.padding(top = 22.dp).fillMaxWidth().clip(shape).background(c.fillSecondary)
                        .feedbackClickable(role = Role.Button) { onOpen(closest.category) }
                        .padding(horizontal = 18.dp, vertical = 16.dp).testTag("ach-closest"),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        AchievementMedal(closest, 36.dp)
                        Spacer(Modifier.width(12.dp))
                        Column {
                            Text(stringResource(R.string.ach2_closest), style = StepUpUi.type.caption, color = c.secondaryLabel)
                            Text(closest.title2(), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label)
                        }
                    }
                    Spacer(Modifier.height(14.dp))
                    AchBar(closest.progress)
                    Spacer(Modifier.height(8.dp))
                    Text(
                        closest.category.progressText(closest.current, closest.threshold),
                        style = StepUpUi.type.rowSubtitle, color = c.secondaryLabel,
                    )
                }
            }
        }
        item(key = "all") {
            Text(
                stringResource(R.string.post_cat_all), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label,
                modifier = Modifier.padding(top = 26.dp, bottom = 4.dp).semantics { heading() },
            )
        }
        items(ordered, key = { it.category.name }) { track ->
            TrackRow(track, onClick = { onOpen(track.category) })
            AchDivider()
        }
    }
}

/** 카테고리 한 줄 — 딴 마지막 단계 메달(없으면 회색 1) · 이름 · 지금 / 다음 목표 · 막대 */
@Composable
private fun TrackRow(track: AchievementBook.Track, onClick: () -> Unit) {
    val c = StepUpUi.colors
    val reached = track.reached
    val shownGoal = track.next ?: track.tiers.last()
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}.padding(vertical = 12.dp)
            .testTag("ach-${track.category.name.lowercase()}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (reached != null) AchievementMedal(reached, 36.dp) else AchievementMedal(1, null, 36.dp)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    track.category.name2(), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
                )
                Text(
                    track.category.progressText(track.current, shownGoal.threshold),
                    style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold),
                    color = c.secondaryLabel, maxLines = 1,
                )
            }
            Spacer(Modifier.height(8.dp))
            AchBar(track.progress)
        }
    }
}

// ── 03 한 가지 업적 ────────────────────────────────────────────────

@Composable
internal fun AchievementTrackPage(
    track: AchievementBook.Track,
    dates: Map<String, Long>,
    onBack: () -> Unit,
) {
    BackHandler(onBack = onBack)
    val c = StepUpUi.colors
    val reached = track.reached
    val datePattern = stringResource(R.string.pv3_date)
    val dateFormat = remember(datePattern) { DateTimeFormatter.ofPattern(datePattern, Locale.getDefault()) }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = StepUpUi.Gutter).testTag("ach-track-${track.category.name.lowercase()}"),
        contentPadding = PaddingValues(bottom = 28.dp),
    ) {
        item(key = "back") { AchBack(onBack) }
        item(key = "head") {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    if (reached != null) {
                        Text(reached.grade.label(), style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel)
                    }
                    Text(
                        reached?.title2() ?: track.category.name2(), style = StepUpUi.type.section.copy(fontSize = 24.sp), color = c.label,
                        modifier = Modifier.semantics { heading() },
                    )
                    Spacer(Modifier.height(8.dp))
                    AmountBig(track.category, track.current)
                }
                Spacer(Modifier.width(12.dp))
                if (reached != null) AchievementMedal(reached, 96.dp) else AchievementMedal(1, null, 96.dp)
            }
        }
        item(key = "tiers-head") {
            Row(Modifier.fillMaxWidth().padding(top = 26.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(R.string.ach2_tiers), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                Text("${track.unlockedCount} / ${track.tiers.size}", style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel)
            }
        }
        items(track.tiers, key = { it.tier }) { a ->
            val isNext = a == track.next
            val faded = !a.unlocked && !isNext
            Row(
                Modifier.fillMaxWidth().heightIn(min = 60.dp).semantics(mergeDescendants = true) {}.padding(vertical = 10.dp)
                    .testTag("ach-tier-${a.tier}"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                AchievementMedal(a, 36.dp)
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            a.goal2(), style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp),
                            color = if (faded) c.tertiaryLabel else c.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        if (isNext) {
                            Spacer(Modifier.width(6.dp))
                            Text(a.grade.label(), style = StepUpUi.type.caption, color = c.tertiaryLabel, maxLines = 1)
                        }
                        Spacer(Modifier.weight(1f))
                        Spacer(Modifier.width(8.dp))
                        val right = when {
                            a.unlocked -> dates[AchievementBook.key(a)]?.takeIf { it != AchievementBook.UNKNOWN_DAY }
                                ?.let { LocalDate.ofEpochDay(it).format(dateFormat) }.orEmpty()
                            isNext -> a.category.progressText(a.current, a.threshold)
                            else -> a.grade.label()
                        }
                        if (right.isNotEmpty()) {
                            Text(
                                right, style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp, fontWeight = if (isNext) FontWeight.SemiBold else FontWeight.Normal),
                                color = if (isNext) c.label else c.secondaryLabel, maxLines = 1,
                            )
                        }
                    }
                    if (isNext) {
                        Spacer(Modifier.height(8.dp))
                        AchBar(a.progress)
                    }
                }
            }
            AchDivider()
        }
    }
}

/** 큰 숫자 하나 — "102.4 km" */
@Composable
private fun AmountBig(category: AchievementCategory, value: Double) {
    val c = StepUpUi.colors
    val unit = when (category) {
        AchievementCategory.DISTANCE -> "km"
        AchievementCategory.SUP -> "SUP"
        else -> null
    }
    val number = if (category == AchievementCategory.LEVEL) "Lv.${achNumber(category, value)}" else achNumber(category, value)
    Row(verticalAlignment = Alignment.Bottom) {
        Text(number, style = StepUpUi.type.numberStat.copy(fontSize = 48.sp, lineHeight = 50.sp), color = c.label,
            modifier = Modifier.alignByBaseline().testTag("ach-track-value"))
        if (unit != null) {
            Text(" $unit", style = StepUpUi.type.numberStat.copy(fontSize = 22.sp, lineHeight = 24.sp), color = c.secondaryLabel,
                modifier = Modifier.alignByBaseline())
        }
    }
}

// ── 01 내 정보 칸의 메달 셋 ─────────────────────────────────────────

/** 최근 딴 메달 셋 — 내 정보 업적 칸 오른쪽 위 */
@Composable
internal fun RecentMedals(recent: List<Achievement>, modifier: Modifier = Modifier) {
    if (recent.isEmpty()) return
    Row(modifier.testTag("profile-ach-medals"), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        recent.forEach { AchievementMedal(it, 26.dp) }
    }
}

// ── 04 새 업적 시트 ───────────────────────────────────────────────

/**
 * 새로 딴 업적 — 앱 셸이 탭 첫 화면에서 한 번(러닝 중 · 러너 레벨 알림이 떠 있을 때는 미룬다). 여럿이면 가장 높은 것 하나를 보이고
 * 닫으면 모두 본 것으로(나머지는 업적 화면에 있다).
 */
@Composable
fun AchievementNewHost(allowed: Boolean, onOpenAchievements: () -> Unit) {
    val model: AchievementsViewModel = viewModel(factory = AchievementsViewModel.Factory)
    val fresh by model.fresh.collectAsStateWithLifecycle()
    val book by model.achievements.collectAsStateWithLifecycle()
    val running by remember {
        com.stepup.android.service.WalkSessionService.state.map { it.isActive }.distinctUntilChanged()
    }.collectAsStateWithLifecycle(initialValue = true)
    val runnerNotice = remember { runCatching { com.stepup.android.core.ServiceLocator.runnerLevel }.getOrNull() }
        ?.notice?.collectAsStateWithLifecycle()?.value
    if (!allowed || running || runnerNotice != null || fresh.isEmpty() || book.isEmpty()) return
    val shown = book.filter { AchievementBook.key(it) in fresh && it.unlocked }
        .maxWithOrNull(compareBy<Achievement> { it.grade.ordinal }.thenBy { it.tier }) ?: return
    val feedback = com.stepup.android.ui.experience.LocalFeedback.current
    androidx.compose.runtime.LaunchedEffect(AchievementBook.key(shown)) {
        feedback?.play(com.stepup.android.ui.experience.FeedbackCue.Achievement)
    }
    AchievementNewSheet(
        shown,
        onOpen = {
            model.freshSeen()
            AchievementFocus.category = shown.category.id
            onOpenAchievements()
        },
        onClose = model::freshSeen,
    )
}

@Composable
internal fun AchievementNewSheet(achievement: Achievement, onOpen: () -> Unit, onClose: () -> Unit) {
    val c = StepUpUi.colors
    com.stepup.android.ui.components.RunSheet(onDismiss = onClose, showClose = false, modifier = Modifier.testTag("ach-new-sheet")) {
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.ach2_new), style = StepUpUi.type.rowSubtitle.copy(fontSize = 14.sp), color = c.secondaryLabel)
                Text(achievement.title2(), style = StepUpUi.type.section.copy(fontSize = 24.sp), color = c.label)
                Spacer(Modifier.height(4.dp))
                Text(
                    listOf(achievement.grade.label(), achievement.goal2()).joinShown(),
                    style = StepUpUi.type.rowSubtitle.copy(fontSize = 15.sp), color = c.secondaryLabel,
                )
            }
            Spacer(Modifier.width(12.dp))
            AchievementMedal(achievement, 72.dp)
        }
        Spacer(Modifier.height(24.dp))
        com.stepup.android.ui.components.PrimaryButton(
            stringResource(R.string.ach2_view), onOpen, Modifier.fillMaxWidth().testTag("ach-new-open"), arrow = false,
        )
        Spacer(Modifier.height(4.dp))
        Text(
            stringResource(R.string.common_close), style = StepUpUi.type.button, color = c.secondaryLabel,
            modifier = Modifier.align(Alignment.CenterHorizontally).heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                .feedbackClickable(role = Role.Button, onClick = onClose).padding(horizontal = 20.dp, vertical = 13.dp)
                .testTag("ach-new-close"),
        )
    }
}
