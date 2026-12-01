package com.stepup.android.ui.screens.community.crew

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.CrewCard
import com.stepup.android.domain.CrewDraft
import com.stepup.android.domain.CrewImageChoice
import com.stepup.android.domain.CrewRules
import com.stepup.android.ui.components.ButtonState
import com.stepup.android.ui.components.PrimaryButton
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.screens.walk.CrewV3
import com.stepup.android.ui.screens.walk.CrewV3Card
import com.stepup.android.ui.screens.walk.CrewV3Label
import com.stepup.android.ui.screens.walk.CrewV3Page
import com.stepup.android.ui.screens.walk.CrewV3Top
import com.stepup.android.ui.screens.walk.crewV3Ink
import com.stepup.android.ui.screens.walk.v3Text
import java.util.UUID
import kotlinx.coroutines.launch

/*
 * 크루 만들기(2026-12-01 시안 crew-05) — 입력은 넷: 색 · 이름 · 소개 · 가입 방식(바로 / 승인 후). 위에 미리보기 카드.
 * 활동 지역 · 달리는 때 · 페이스는 묻지 않는다(크루가 실제로 달린 기록에서 채운다 — 그 기능은 서버에 아직 없다, 처음엔 그 줄을 숨긴다).
 *
 * 크루 색 = 서버의 크루 바탕 번호(image_bg 0 ~ 3)라 넷이다. 정원은 서버가 꼭 받는 값이라 [DEFAULT_CAPACITY] 로 보낸다(크루장이 관리에서 바꾼다).
 * 가입 방식은 만든 뒤 한 번 더 보낸다(만들기 함수가 받지 않는다 — 크루는 승인 후 가입으로 생긴다).
 */

/** 새 크루의 정원 — 서버가 꼭 받는다(1 ~ 9999) */
internal const val DEFAULT_CAPACITY = 50

@Composable
internal fun CrewMakeV3Screen(onBack: () -> Unit, onCreated: (String) -> Unit) {
    var bg by rememberSaveable { mutableIntStateOf(0) }
    var name by rememberSaveable { mutableStateOf("") }
    var intro by rememberSaveable { mutableStateOf("") }
    var open by rememberSaveable { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val key = rememberSaveable { UUID.randomUUID().toString() }
    val scope = rememberCoroutineScope()
    CrewMakeV3Content(
        bg = bg, name = name, intro = intro, open = open, busy = busy, failed = failed,
        onBg = { bg = it }, onName = { name = it; failed = false }, onIntro = { intro = it; failed = false }, onOpen = { open = it },
        onBack = onBack,
        onCreate = {
            if (busy || !CrewRules.nameOk(name)) return@CrewMakeV3Content
            busy = true
            failed = false
            scope.launch {
                val cards = ServiceLocator.crewCards
                val result = cards.create(
                    CrewDraft(name = name.trim(), tagline = intro.trim(), image = CrewImageChoice.Named(bg), capacity = DEFAULT_CAPACITY.toString(), clientKey = key),
                )
                when (result) {
                    is com.stepup.android.data.repo.CrewOutcome.Ok -> {
                        if (open) cards.setOpenJoin(result.value, true)
                        busy = false
                        onCreated(result.value)
                    }
                    is com.stepup.android.data.repo.CrewOutcome.Failed -> {
                        busy = false
                        failed = true
                    }
                }
            }
        },
    )
}

@Composable
internal fun CrewMakeV3Content(
    bg: Int,
    name: String,
    intro: String,
    open: Boolean,
    busy: Boolean,
    failed: Boolean,
    onBg: (Int) -> Unit,
    onName: (String) -> Unit,
    onIntro: (String) -> Unit,
    onOpen: (Boolean) -> Unit,
    onBack: () -> Unit,
    onCreate: () -> Unit,
) {
    val ink = crewV3Ink()
    CrewV3Page(
        modifier = Modifier.imePadding().testTag("crew-draft-create-identity"),
        top = { CrewV3Top(stringResource(R.string.crew3_make), onBack) },
        bottom = {
            if (failed) {
                Text(stringResource(R.string.crew3_make_failed), style = v3Text(14.sp, StepUpUi.colors.live, FontWeight.SemiBold),
                    modifier = Modifier.fillMaxWidth().testTag("crew-make-error"))
            }
            PrimaryButton(
                stringResource(R.string.crew3_make), onCreate,
                state = when {
                    busy -> ButtonState.Loading
                    !CrewRules.nameOk(name) -> ButtonState.Disabled
                    else -> ButtonState.Idle
                },
                modifier = Modifier.fillMaxWidth().testTag("crew-draft-primary"),
            )
        },
    ) {
        // 미리보기 — 크루 보기의 머리와 같은 모양
        CrewV3Card {
            val preview = CrewCard(id = "preview", name = name.ifBlank { " " }, imageBg = bg, memberCount = 1)
            Box(Modifier.fillMaxWidth()) {
                CrewCoverV3(preview, onBack = {}, onMore = null, height = 150.dp, inCard = true)
            }
            Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 18.dp)) {
                Text(
                    name.ifBlank { stringResource(R.string.crew3_make_name_hint) }, style = v3Text(24.sp, if (name.isBlank()) ink.faint else ink.label, FontWeight.ExtraBold),
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Text(stringResource(R.string.crew3_members_n, 1), style = v3Text(15.sp, ink.sub))
            }
        }
        CrewV3Label(stringResource(R.string.crew3_make_color))
        CrewV3Card {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                CrewV3.EmblemColors.forEachIndexed { i, color ->
                    val on = i == bg
                    Box(
                        Modifier.size(56.dp).clip(CircleShape).then(if (on) Modifier.border(3.dp, color, CircleShape) else Modifier)
                            .feedbackClickable(role = Role.RadioButton) { onBg(i) }.semantics { selected = on }
                            .padding(if (on) 6.dp else 4.dp).clip(CircleShape).background(color).testTag("crew-make-color-$i"),
                    )
                }
            }
        }
        CrewV3Label(stringResource(R.string.crew3_make_name))
        MakeField(name, { onName(it.take(CrewRules.NAME_MAX)) }, stringResource(R.string.crew3_make_name_hint), counter = "${name.length}/${CrewRules.NAME_MAX}",
            tag = "crew-draft-name")
        CrewV3Label(stringResource(R.string.crew3_make_intro))
        MakeField(intro, { onIntro(it.take(CrewRules.TAGLINE_MAX)) }, stringResource(R.string.crew3_make_intro_hint), counter = null, tag = "crew-draft-tagline",
            minHeight = 104.dp, single = false)
        CrewV3Label(stringResource(R.string.crew3_join_policy))
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(if (ink.dark) ink.chip else Color(0xFFE9EBF1)).padding(5.dp),
        ) {
            PolicyHalf(stringResource(R.string.crew3_join_open), stringResource(R.string.crew3_join_open_sub), open, { onOpen(true) }, Modifier.weight(1f), "crew-make-open")
            PolicyHalf(stringResource(R.string.crew3_join_approval), stringResource(R.string.crew3_join_approval_sub), !open, { onOpen(false) }, Modifier.weight(1f),
                "crew-make-approval")
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun PolicyHalf(title: String, sub: String, on: Boolean, onClick: () -> Unit, modifier: Modifier, tag: String) {
    val ink = crewV3Ink()
    Column(
        modifier.clip(RoundedCornerShape(16.dp)).background(if (on) ink.card else Color.Transparent)
            .feedbackClickable(role = Role.RadioButton, onClick = onClick).semantics { selected = on }
            .padding(vertical = 12.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(title, style = v3Text(17.sp, if (on) ink.label else ink.sub, FontWeight.ExtraBold))
        Text(sub, style = v3Text(13.sp, ink.sub))
    }
}

@Composable
private fun MakeField(
    value: String,
    onValue: (String) -> Unit,
    hint: String,
    counter: String?,
    tag: String,
    minHeight: androidx.compose.ui.unit.Dp = 60.dp,
    single: Boolean = true,
) {
    val ink = crewV3Ink()
    val shape = RoundedCornerShape(20.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = minHeight).clip(shape).background(ink.card).border(1.dp, ink.line, shape)
            .padding(horizontal = 20.dp, vertical = 16.dp),
        verticalAlignment = if (single) Alignment.CenterVertically else Alignment.Top,
    ) {
        BasicTextField(
            value = value, onValueChange = onValue, singleLine = single,
            textStyle = v3Text(18.sp, ink.label, FontWeight.Bold, 1.45f), cursorBrush = SolidColor(StepUpUi.colors.primary),
            keyboardOptions = KeyboardOptions(imeAction = if (single) ImeAction.Next else ImeAction.Default),
            modifier = Modifier.weight(1f).semantics { contentDescription = hint }.testTag(tag),
            decorationBox = { inner ->
                Box {
                    if (value.isEmpty()) Text(hint, style = v3Text(18.sp, ink.faint, FontWeight.Medium, 1.45f))
                    inner()
                }
            },
        )
        if (counter != null) {
            Spacer(Modifier.size(8.dp))
            Text(counter, style = v3Text(15.sp, ink.faint))
        }
    }
}
