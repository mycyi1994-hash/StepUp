package com.stepup.android.ui.screens.settings

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppTheme
import com.stepup.android.core.AppServices
import com.stepup.android.ui.components.BlueChoiceRow
import com.stepup.android.ui.components.BlueGroup
import com.stepup.android.ui.components.BlueInlineError
import com.stepup.android.ui.components.BlueNote
import com.stepup.android.ui.components.BluePage
import com.stepup.android.ui.components.RunNumber
import com.stepup.android.ui.components.blueListColors
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import androidx.compose.foundation.border
import androidx.compose.ui.graphics.Brush
import com.stepup.android.ui.theme.ThemeMode
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import com.stepup.android.ui.components.StopBrush

private data class ThemeOption(val mode: ThemeMode, val label: org.jetbrains.compose.resources.StringResource, val note: org.jetbrains.compose.resources.StringResource)

/** 시안 순서 — 기기 설정 따르기 · 어둡게 · 밝게. 저장 값(SYSTEM · DARK · LIGHT)은 그대로다 */
private val OPTIONS = listOf(
    ThemeOption(ThemeMode.SYSTEM, Res.string.set_theme_system, Res.string.set_theme_system_desc),
    ThemeOption(ThemeMode.DARK, Res.string.set_theme_dark, Res.string.set_theme_dark_desc),
    ThemeOption(ThemeMode.LIGHT, Res.string.set_theme_light, Res.string.set_theme_light_desc),
)

/**
 * 화면 테마(설정 v1 16 · 17 → 파란 톤 v4 SET16 · 17 · 38). 고르는 즉시 바뀐다 — 액티비티를 다시 만들지 않아 보던 자리가 그대로다.
 * 저장하지 못하면 직전 테마로 되돌리고 알린다(적용 중인 값과 저장된 값이 어긋난 채 두지 않는다).
 * 위 미리보기의 거리는 이 계정의 실제 누적 러닝 거리다 — 예시 숫자를 기록처럼 보이지 않는다.
 */
@Composable
fun ThemeScreen(onBack: () -> Unit = {}) {
    val scope = rememberCoroutineScope()
    val totals by AppServices.stepRepository.observeRunTotals().collectAsStateWithLifecycle(initialValue = null)
    var failed by remember { mutableStateOf(false) }
    ThemeContent(
        selected = AppTheme.mode, distanceMeters = totals?.meters, saveFailed = failed, onBack = onBack,
        onPick = { mode ->
            val previous = AppTheme.mode
            if (mode != previous) {
                AppTheme.change(mode)
                scope.launch {
                    failed = try {
                        AppServices.userPrefs.setThemeMode(mode.name)
                        false
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        AppTheme.change(previous)
                        true
                    }
                }
            }
        },
    )
}

@Composable
fun ThemeContent(
    selected: ThemeMode,
    distanceMeters: Double?,
    saveFailed: Boolean = false,
    onBack: () -> Unit = {},
    onPick: (ThemeMode) -> Unit = {},
) {
    BluePage(title = stringResource(Res.string.set_theme), onBack = onBack) {
        OPTIONS.forEach { option ->
            item(key = option.mode.name) {
                ThemeOptionCard(
                    option, selected = option.mode == selected, onClick = { onPick(option.mode) },
                    modifier = Modifier.testTag("theme-${option.mode.name.lowercase()}"),
                )
            }
        }
        if (saveFailed) {
            // SET38 — 직전 테마로 되돌린 뒤 알린다(별도 저장 · 다시 시도 버튼은 두지 않는다 — 다시 고르면 다시 저장)
            item {
                BlueInlineError(stringResource(Res.string.set_save_failed), stringResource(Res.string.set_save_failed_body),
                    Modifier.testTag("theme-save-failed"))
            }
        }
    }
}

/** 테마 하나 — 왼쪽 작은 화면 그림(밝게 · 어둡게 · 반반), 이름(기기 설정은 한 줄 설명), 오른쪽 고름 동그라미. 고른 카드는 파란 테두리 */
@Composable
private fun ThemeOptionCard(option: ThemeOption, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val c = com.stepup.android.ui.components.StepUpUi.colors
    val shape = RoundedCornerShape(V3Radius)
    Row(
        modifier.fillMaxWidth().clip(shape).background(v3Face(), shape)
            .border(if (selected) 2.dp else 1.dp, if (selected) c.primary else v3Edge(), shape)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ThemeSwatch(option.mode)
        Spacer(Modifier.width(18.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(option.label), style = runTextStyle(19.sp, c.label, FontWeight.Bold))
            if (option.mode == ThemeMode.SYSTEM) {
                Text(stringResource(Res.string.pv3_theme_system_desc), style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.Medium),
                    modifier = Modifier.padding(top = 2.dp))
            }
        }
        V3Check(selected)
    }
}

/** 작은 화면 그림 — 밝은 면 · 어두운 면 · 반반(장식) */
@Composable
private fun ThemeSwatch(mode: ThemeMode) {
    val light = Color(0xFFF2F2F7)
    val dark = Color(0xFF0E1424)
    val shape = RoundedCornerShape(16.dp)
    Box(
        Modifier.size(width = 72.dp, height = 102.dp).clip(shape)
            .background(if (mode == ThemeMode.DARK) dark else light)
            .border(1.dp, Color(0x1A10192C), shape),
    ) {
        if (mode == ThemeMode.SYSTEM) {
            Box(Modifier.fillMaxHeight().width(36.dp).align(Alignment.CenterEnd).background(dark))
        }
    }
}
