package com.stepup.android.ui.screens.community

import kotlinx.datetime.toLocalDateTime
import kotlinx.datetime.toInstant
import androidx.compose.ui.text.intl.Locale
import com.stepup.android.domain.plusDaysKx
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.draw.clip
import androidx.compose.material.icons.outlined.Schedule
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.stepup.ui.res.*
import com.stepup.android.domain.PostLimits
import com.stepup.android.domain.PostCategory
import com.stepup.android.ui.components.BottomActionBar
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.FormField
import com.stepup.android.ui.components.GroupedList
import com.stepup.android.ui.components.NumberStepper
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpTabs
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.rememberCurrentLocation

/**
 * 글쓰기 — UI 최종 통합안(2026-10-25) `compose` · `compose_flash`. 위 ← · "글쓰기" → 분류 세그먼트(번개러닝 · 자유 · 꿀팁) →
 * 칸 안에 이름이 있는 입력칸(제목 · 내용, 번개러닝은 만나는 곳) → 번개러닝이면 [−][값][+] 줄(달릴 거리 · 출발까지 · 정원) → 아래 올리기 하나.
 * 숫자는 조절 버튼으로만 바꿔 범위를 벗어나지 않는다(거리 0.5 ~ 50km · 출발 5분 ~ 24시간 · 정원 2 ~ 200명, 서버 규칙 그대로).
 * 번개러닝은 달리는 방식(같이 뛰기 · 원격 뛰기, 0076)을 고른다 — 원격 뛰기는 만나는 곳 없이 같은 시각에 각자의 자리에서.
 * 함께 뛰기 탭의 "함께 뛰기 만들기 → 누구나"로 오면 번개러닝으로 열린다([startFlash]).
 * 크루 없이([crewId] 비어 있음) 열리면 분류 탭 없이 번개러닝만 쓴다(2026-11-07) — 자유 · 꿀팁은 크루 게시판(CrewBoardScreen)에서.
 */
@Composable
fun PostComposeScreen(
    crewId: String = "",
    crewName: String = "",
    startFlash: Boolean = false,
    onBack: () -> Unit = {},
    viewModel: CommunityViewModel = viewModel(factory = CommunityViewModel.Factory),
) {
    // 크루 밖(전체 게시판)에서는 번개러닝만 쓴다(2026-11-07) — 자유 · 꿀팁 글은 크루 게시판에서. 분류 탭은 크루 글쓰기에만
    val inCrew = crewId.isNotBlank()
    var category by rememberSaveable { mutableStateOf(if (startFlash || !inCrew) PostCategory.FLASH.id else PostCategory.FREE.id) }
    var remote by rememberSaveable { mutableStateOf(false) }
    var title by rememberSaveable { mutableStateOf("") }
    var body by rememberSaveable { mutableStateOf("") }
    var place by rememberSaveable { mutableStateOf("") }
    var distance by rememberSaveable { mutableDoubleStateOf(1.0) }
    // 고른 출발 시각 그 자체(epoch ms) — 올릴 때 그대로 보낸다(#4). "N분 뒤"는 보여 주기만
    var meetAt by rememberSaveable { mutableLongStateOf(FlashMeetTime.initial(com.stepup.android.domain.epochMillis())) }
    // 고른 시각이 너무 가까워 가장 이른 시각(5분 뒤)으로 맞췄다 — 칸 아래에 알린다
    var meetClamped by rememberSaveable { mutableStateOf(false) }
    var capacity by rememberSaveable { mutableIntStateOf(6) }
    // 글쓰기 화면마다 한 요청 키 — 응답을 못 받고 다시 올려도 서버(0062)가 같은 글 번호를 돌려준다(번개 모임이 둘이 되지 않게)
    var clientKey by rememberSaveable { mutableStateOf(com.stepup.android.domain.randomUuid()) }
    // 번개러닝 제목은 기본 제목 10개 중 하나로 채워 둔다 — 치지 않고 바로 올릴 수 있게(2026-10-26). 고친 제목은 그대로 쓴다
    val templates = org.jetbrains.compose.resources.stringArrayResource(Res.array.flash_title_templates)
    val pick by rememberSaveable { mutableIntStateOf(kotlin.random.Random.nextInt(FLASH_TITLE_TEMPLATES)) }
    val template = templates[pick % templates.size]

    val selected = if (inCrew) PostCategory.of(category) else PostCategory.FLASH
    val flash = selected == PostCategory.FLASH
    androidx.compose.runtime.LaunchedEffect(flash) {
        if (flash && title.isBlank()) title = template
        // 자유 · 꿀팁으로 바꾸면 번개 제목은 걷는다(직접 쓴 제목은 둔다)
        if (!flash && title == template) title = ""
    }
    // 번개러닝은 쓰는 자리가 모임 장소다. 읽는 사람의 폰이 이 좌표에서 거리를 잰다.
    val here = rememberCurrentLocation(enabled = flash && !remote)
    val posting by viewModel.posting.collectAsStateWithLifecycle()
    val canSubmit = !posting && (flash || title.isNotBlank()) && (!flash || remote || place.isNotBlank())
    val c = StepUpUi.colors

    // 올리지 못했으면(로그인·연결) 이유를 띄운다. 화면은 닫지 않아 쓴 글이 남는다.
    BoardNoticeToast(viewModel)

    Column(Modifier.fillMaxSize().imePadding().testTag("post-compose")) {
        // v12 "← 제목"(왼쪽 정렬, 2026-11-28 디자인 점검 — 예전 원 뒤로 · 가운데 제목)
        com.stepup.android.ui.components.NavHeader(
            stringResource(if (flash) Res.string.d26_flash_header else Res.string.post_write), onBack = onBack,
        )
        if (inCrew) {
            val categories = PostCategory.entries
            StepUpTabs(
                categories.map { it.label() }, categories.indexOf(selected), { category = categories[it].id },
                Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter).padding(top = 6.dp),
                tags = categories.map { "post-cat-${it.id.lowercase(Locale.ROOT)}" },
            )
        }
        Column(
            Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(top = 14.dp).testTag("form-content"),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (crewName.isNotBlank()) {
                Text(crewName, style = StepUpUi.type.rowSubtitle, color = c.secondaryLabel, modifier = Modifier.padding(horizontal = StepUpUi.TitleGutter))
            }
            FormField(
                stringResource(Res.string.post_field_title), title, { title = PostLimits.cap(it, PostLimits.TITLE) },
                Modifier.padding(horizontal = StepUpUi.Gutter).testTag("post-title"),
                placeholder = if (flash) template else stringResource(Res.string.post_field_title_hint),
            )
            if (!flash) {
                FormField(
                    stringResource(Res.string.post_field_body), body, { body = PostLimits.cap(it, PostLimits.BODY) },
                    Modifier.padding(horizontal = StepUpUi.Gutter), placeholder = stringResource(Res.string.post_field_body_hint),
                    minLines = 8, minHeight = 240.dp,
                )
            } else {
                // 2026-10-26 시안 compose — 달리는 방식 → 만나는 곳(같이 뛰기만) → 출발 시각(지금부터 5분 ~ 24시간, 서버 규칙 그대로) →
                // 거리 · 정원 → 함께 뛰는 분께(선택)
                Text(
                    stringResource(Res.string.d26_create_mode), style = StepUpUi.type.rowSubtitle, color = c.secondaryLabel,
                    modifier = Modifier.padding(horizontal = StepUpUi.TitleGutter),
                )
                StepUpTabs(
                    listOf(stringResource(Res.string.d26_mode_together), stringResource(Res.string.d26_mode_remote)),
                    if (remote) 1 else 0, { remote = it == 1 },
                    Modifier.fillMaxWidth().padding(horizontal = StepUpUi.Gutter),
                    tags = listOf("post-mode-together", "post-mode-remote"),
                )
                if (remote) {
                    Text(
                        stringResource(Res.string.tg_flash_remote_hint), style = StepUpUi.type.caption, color = c.secondaryLabel,
                        modifier = Modifier.padding(horizontal = StepUpUi.TitleGutter).testTag("post-remote-hint"),
                    )
                } else {
                    FormField(
                        stringResource(Res.string.post_field_place), place, { place = PostLimits.cap(it, PostLimits.PLACE) },
                        Modifier.padding(horizontal = StepUpUi.Gutter), placeholder = stringResource(Res.string.post_field_place_hint),
                    )
                }
                FlashTimeField(
                    meetAt, clamped = meetClamped,
                    onPick = { pick -> meetAt = pick.atMillis; meetClamped = pick.clamped },
                    modifier = Modifier.padding(horizontal = StepUpUi.Gutter),
                )
                Spacer(Modifier.height(4.dp))
                GroupedList(
                    rows = listOf(
                        {
                            StepperRow(stringResource(Res.string.post_field_distance_short), "${com.stepup.android.domain.formatFixed((distance).toDouble(), 1)}", "km",
                                onMinus = { distance = (distance - 0.5).coerceAtLeast(0.5) }, onPlus = { distance = (distance + 0.5).coerceAtMost(50.0) },
                                minus = distance > 0.5, plus = distance < 50.0, tag = "post-distance")
                        },
                        {
                            StepperRow(stringResource(Res.string.post_field_capacity), capacity.toString(), stringResource(Res.string.post_unit_people),
                                onMinus = { capacity = (capacity - 1).coerceAtLeast(2) }, onPlus = { capacity = (capacity + 1).coerceAtMost(200) },
                                minus = capacity > 2, plus = capacity < 200, tag = "post-capacity")
                        },
                    ),
                )
                FormField(
                    stringResource(Res.string.d26_flash_note) + " · " + stringResource(Res.string.d26_flash_optional), body, { body = PostLimits.cap(it, PostLimits.BODY) },
                    Modifier.padding(horizontal = StepUpUi.Gutter), placeholder = stringResource(Res.string.d26_flash_note_hint),
                    minLines = 3, minHeight = 96.dp,
                )
                if (!remote) {
                    Text(
                        stringResource(if (here != null) Res.string.post_flash_hint else Res.string.post_flash_no_location),
                        style = StepUpUi.type.caption, color = c.secondaryLabel,
                        modifier = Modifier.padding(horizontal = StepUpUi.TitleGutter),
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
        }
        BottomActionBar {
            PrimaryButton(
                stringResource(Res.string.post_submit),
                onClick = {
                    // 화면을 오래 열어 두어 출발이 5분 안으로 들어왔다 — 가장 이른 시각으로 맞추고 알린 뒤 다시 누르게 한다
                    if (flash) {
                        val checked = FlashMeetTime.beforeSubmit(meetAt, com.stepup.android.domain.epochMillis())
                        if (checked.clamped) {
                            meetAt = checked.atMillis
                            meetClamped = true
                            return@PrimaryButton
                        }
                    }
                    viewModel.writePost(
                        category = selected,
                        title = if (flash) title.ifBlank { template } else title,
                        body = body,
                        crewId = crewId,
                        place = if (flash && remote) "" else place,
                        distanceKm = if (flash) distance else 0.0,
                        meetAtMillis = if (flash) meetAt else 0L,
                        capacity = if (flash) capacity else 0,
                        lat = if (remote) null else here?.lat,
                        lng = if (remote) null else here?.lng,
                        clientKey = clientKey,
                        remote = flash && remote,
                        onDone = {
                            // 올라갔다 — 이 화면에서 또 쓰면 새 글이다
                            clientKey = com.stepup.android.domain.randomUuid()
                            onBack()
                        },
                    )
                },
                state = when {
                    posting -> ButtonState.Loading
                    !canSubmit -> ButtonState.Disabled
                    else -> ButtonState.Idle
                },
                modifier = Modifier.weight(1f).testTag("post-submit"),
            )
        }
    }
}

/**
 * 출발 시각 칸 — 고른 시각 그 자체를 보인다(예전에는 "지금부터 N분"을 다시 더해 19:00 이 18:59 로 보였다). 아래에 "오늘 오후 7:00 · 23분 뒤 출발".
 * 너무 가까운 시각을 고르면 가장 이른 시각(5분 뒤)으로 맞추고 그렇게 알린다 — 말없이 내일로 넘기지 않는다.
 */
@Composable
private fun FlashTimeField(atMillis: Long, clamped: Boolean, onPick: (FlashMeetTime.Pick) -> Unit, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val context = androidx.compose.ui.platform.LocalContext.current
    val zone = kotlinx.datetime.TimeZone.currentSystemDefault()
    // "N분 뒤"가 화면을 열어 둔 동안에도 줄어들게
    val nowMillis by androidx.compose.runtime.produceState(com.stepup.android.domain.epochMillis()) {
        while (true) {
            kotlinx.coroutines.delay(15_000L)
            value = com.stepup.android.domain.epochMillis()
        }
    }
    val at = kotlin.time.Instant.fromEpochMilliseconds(atMillis).toLocalDateTime(zone)
    val is24 = android.text.format.DateFormat.is24HourFormat(context)
    val time = com.stepup.android.domain.PatternFormatter(if (is24) "HH:mm" else "a h:mm", androidx.compose.ui.text.intl.Locale.current.language).format(at)
    val day = if (at.date == kotlin.time.Instant.fromEpochMilliseconds(nowMillis).toLocalDateTime(zone).date) stringResource(Res.string.d26_when_today, time)
        else stringResource(Res.string.d26_when_tomorrow, time)
    val minutes = FlashMeetTime.minutesLeft(atMillis, nowMillis)
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp)
    Column(modifier.fillMaxWidth()) {
        Text(stringResource(Res.string.d26_flash_time), style = StepUpUi.type.rowSubtitle, color = c.secondaryLabel)
        Spacer(Modifier.height(8.dp))
        androidx.compose.foundation.layout.Row(
            Modifier.fillMaxWidth().height(56.dp).clip(shape).background(c.card, shape)
                .border(1.dp, c.separator, shape)
                .feedbackClickable {
                    // 잠금 화면 덮개가 덮이면 닫힌다(LockCover)
                    com.stepup.android.ui.components.LockCover.show(
                        android.app.TimePickerDialog(
                            context,
                            { _, h, m -> onPick(FlashMeetTime.pick(h, m, java.time.ZonedDateTime.now(zone))) },
                            at.hour, at.minute, is24,
                        ),
                    )
                }
                .padding(horizontal = 16.dp).testTag("post-starts"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(day, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp), color = c.label, modifier = Modifier.weight(1f))
            androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Outlined.Schedule, contentDescription = null, tint = c.label)
        }
        Text(
            if (minutes < 60) stringResource(Res.string.d26_flash_when, day, minutes)
            else stringResource(Res.string.d26_flash_when_hours, day, minutes / 60, minutes % 60),
            style = StepUpUi.type.caption, color = c.accentText, modifier = Modifier.padding(top = 8.dp).testTag("post-starts-line"),
        )
        if (clamped) {
            Text(
                stringResource(Res.string.fxc_flash_time_earliest),
                style = StepUpUi.type.caption, color = c.secondaryLabel, modifier = Modifier.padding(top = 4.dp).testTag("post-starts-earliest"),
            )
        }
    }
}

/** 출발까지 — 1시간 안은 5분씩, 그 뒤는 30분씩(5분 ~ 24시간) */
fun stepMinutes(now: Int, dir: Int): Int {
    val step = if (now < 60 || (now == 60 && dir < 0)) 5 else 30
    return (now + dir * step).coerceIn(5, 24 * 60)
}

/**
 * [−][값][+] 줄(시안 compose_flash) — 왼쪽 이름, 오른쪽 조절 칸. 이름은 한 줄로만 — 좁은 폰 · 큰 글자에서 조절 칸에 밀려
 * 이름이 한 글자씩 세로로 쪼개지던 것(2026-10-26 사용자 "세로로 나와서 이상함"). 한 줄에 둘이 들어가지 않으면 이름 아래에 조절 칸.
 */
@Composable
private fun StepperRow(
    label: String,
    value: String,
    unit: String,
    onMinus: () -> Unit,
    onPlus: () -> Unit,
    minus: Boolean,
    plus: Boolean,
    tag: String,
) {
    val labelStyle = StepUpUi.type.rowTitle.copy(fontSize = 16.sp)
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val density = androidx.compose.ui.platform.LocalDensity.current
    androidx.compose.foundation.layout.BoxWithConstraints(
        Modifier.fillMaxWidth().heightIn(min = 68.dp).padding(horizontal = 16.dp, vertical = 10.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        val labelWidth = with(density) { measurer.measure(label, labelStyle, maxLines = 1).size.width.toDp() }
        val stepper = @Composable { modifier: Modifier ->
            NumberStepper(
                value, unit, onMinus, onPlus, modifier, minusEnabled = minus, plusEnabled = plus,
                minusDescription = "$label ${stringResource(Res.string.post_stepper_less)}",
                plusDescription = "$label ${stringResource(Res.string.post_stepper_more)}",
                tag = tag,
            )
        }
        if (labelWidth + STEPPER_GAP + STEPPER_WIDTH <= maxWidth) {
            androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(label, style = labelStyle, color = StepUpUi.colors.label, maxLines = 1, softWrap = false, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(STEPPER_GAP))
                stepper(Modifier.width(STEPPER_WIDTH))
            }
        } else {
            Column(Modifier.fillMaxWidth()) {
                Text(label, style = labelStyle, color = StepUpUi.colors.label)
                Spacer(Modifier.height(8.dp))
                stepper(Modifier.fillMaxWidth())
            }
        }
    }
}

/** 기본 제목 수 — res 의 flash_titles.xml 항목 수와 같다 */
private const val FLASH_TITLE_TEMPLATES = 10

private val STEPPER_WIDTH = 176.dp
private val STEPPER_GAP = 12.dp
