package com.stepup.android.ui.screens.items

import com.stepup.android.domain.codePointLength
import com.stepup.android.domain.offsetOfCodePoints
import com.stepup.android.core.AppServices
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import com.stepup.android.domain.tier
import com.stepup.android.ui.experience.feedbackClickable
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.Sneaker
import kotlinx.coroutines.launch

/**
 * 신발 이름 바꾸기(2026-10-17, 3판 2026-12-01 — 시안 09-rename) — 이 폰에서만 바뀐다(설정 저장소, domain/ShoeNickname). 비우고 저장하거나
 * "원래 이름으로"를 누르면 모델 이름으로 돌아간다. 거래소 · 다른 사람에게는 늘 원래 이름이다.
 * 위 파란 카드에 바꾼 이름이 치는 대로 바로 보이고(비우면 원래 이름), 아래 입력 칸 · 글자 수(N/20) · 저장.
 */
@Composable
fun ShoeRenameSheet(shoe: Sneaker, onDone: () -> Unit) {
    val nicknames = com.stepup.android.ui.components.LocalShoeNicknames.current
    val current = nicknames[shoe.id]
    // 원래 이름 — 내가 붙인 이름을 빼고 읽는다
    val original = shoe.modelShoeName()
    var draft by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(current ?: original) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    fun save(name: String?) {
        scope.launch {
            AppServices.userPrefs.setShoeNickname(shoe.id, name?.takeIf { it.trim() != original })
            onDone()
        }
    }
    com.stepup.android.ui.components.RunSheet(onDismiss = onDone, modifier = Modifier.testTag("shoe-rename-sheet")) {
        ShoeRenameContent(
            shoe = shoe, original = original, draft = draft, hasNickname = current != null,
            onDraft = { draft = it }, onSave = { save(draft) }, onReset = { save(null) },
        )
    }
}

/** [ShoeRenameSheet] 의 안 — 화면 검사가 창 없이 그린다 */
@Composable
internal fun ShoeRenameContent(
    shoe: Sneaker,
    original: String,
    draft: String,
    hasNickname: Boolean,
    onDraft: (String) -> Unit,
    onSave: () -> Unit,
    onReset: () -> Unit,
) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val max = com.stepup.android.domain.ShoeNickname.MAX_LENGTH
    androidx.compose.foundation.layout.Column(Modifier.fillMaxWidth()) {
        Text(
            stringResource(Res.string.shoe_rename_title), color = c.label, fontSize = 24.sp,
            fontWeight = androidx.compose.ui.text.font.FontWeight.ExtraBold,
            modifier = Modifier.padding(end = 48.dp).semantics { heading() },
        )
        Spacer(Modifier.height(16.dp))
        // 바꾼 이름이 바로 — 비우면 원래 이름
        val shown = draft.trim().ifEmpty { original }
        val shape = androidx.compose.foundation.shape.RoundedCornerShape(24.dp)
        androidx.compose.foundation.layout.Box(
            Modifier.fillMaxWidth().height(136.dp).clip(shape)
                .shoeStage(lightAt = androidx.compose.ui.geometry.Offset(.7f, .4f), ring = androidx.compose.ui.geometry.Offset(.74f, .84f), ringWidth = .2f)
                .testTag("shoe-rename-preview"),
        ) {
            com.stepup.android.ui.components.ShoeArtThumbnail(
                shoe, Modifier.align(Alignment.BottomEnd).padding(end = 8.dp, bottom = 14.dp).fillMaxWidth(.46f).height(100.dp),
                failedTint = androidx.compose.ui.graphics.Color.White.copy(alpha = .6f), sample = com.stepup.android.ui.components.ShoeArtFull,
            )
            androidx.compose.foundation.layout.Column(
                Modifier.align(Alignment.CenterStart).padding(start = 22.dp).fillMaxWidth(.52f),
            ) {
                TierChip(shoe.tier, onStage = true, small = true)
                Spacer(Modifier.height(8.dp))
                Text(
                    shown, color = androidx.compose.ui.graphics.Color.White, fontSize = if (shown.length > 10) 19.sp else 23.sp,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.ExtraBold, maxLines = 2,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("shoe-rename-live"),
                )
            }
        }
        Spacer(Modifier.height(18.dp))
        com.stepup.android.ui.components.RunTextField(
            value = draft,
            onValueChange = { next ->
                // 글자 수 상한까지만 받는다(이모지 등은 한 글자로 센다)
                onDraft(
                    if (next.codePointLength() <= max) next
                    else next.substring(0, next.offsetOfCodePoints(max)),
                )
            },
            placeholder = original,
            clearLabel = stringResource(Res.string.run_course_clear_text),
            onImeAction = onSave,
            fieldTag = "shoe-rename-field",
        )
        Text(
            numberWithUnit(stringResource(Res.string.shoe_rename_count, draft.codePointLength(), max).replace(" ", ""), null, 15.sp),
            color = c.secondaryLabel, textAlign = TextAlign.End,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp, end = 4.dp).testTag("shoe-rename-count"),
        )
        Spacer(Modifier.height(18.dp))
        com.stepup.android.ui.components.PrimaryButton(
            stringResource(Res.string.shoe_rename_save), onSave, arrow = false,
            modifier = Modifier.fillMaxWidth().testTag("shoe-rename-save"),
        )
        if (hasNickname) {
            Text(
                stringResource(Res.string.shoe_rename_reset), color = c.secondaryLabel, fontSize = 15.sp,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 6.dp)
                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
                    .feedbackClickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onReset)
                    .padding(horizontal = 16.dp, vertical = 12.dp).testTag("shoe-rename-reset"),
            )
        }
    }
}
