package com.stepup.android.ui.screens.setup

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.RunMode
import com.stepup.android.ui.components.RunBackdrop
import com.stepup.android.ui.components.RunNotice
import com.stepup.android.ui.components.RunNoticeKind
import com.stepup.android.ui.components.RunSpinner
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.screens.onboarding.BlueHeadline
import com.stepup.android.ui.screens.onboarding.BluePlainButton
import com.stepup.android.ui.screens.onboarding.BlueTextButton
import com.stepup.android.ui.screens.onboarding.BlueTitleBar
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.launch

/**
 * 첫 설정(파란 톤 v4 ONB23/25 모드) — 로그인한 새 회원에게 한 번.
 *
 * 키 · 몸무게 · 목표 몸무게는 묻지 않는다(2026-12-02 사용자 "빼자" — 신체 정보 화면을 지웠고 다이어트 모드는 잠겨 있다).
 * 예전에 저장한 몸 정보는 그대로 둔다.
 * - 계속은 고른 모드와 "첫 설정 봤음"을 저장한 **뒤에** 나간다. 저장하는 동안 다시 누를 수 없고, 실패하면 머물며 알린다.
 * - 건너뛰기는 임시 선택을 버리고 저장된 모드(처음은 라이트)를 그대로 둔다.
 * 내 정보 › 설정에서 다시 여는 모드([ModeSettingsScreen])는 건너뛰기가 없는 다른 맥락이다.
 */
@Composable
fun S2SetupFlow(onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    val prefs = ServiceLocator.userPrefs
    val storedMode by remember { prefs.runMode.catch { } }.collectAsState(initial = null)
    var picked by rememberSaveable { mutableStateOf<RunMode?>(null) }
    val mode = picked ?: storedMode ?: RunMode.LITE
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }

    /** 저장이 끝나야 나간다 — 연타는 막고, 실패하면 머문다 */
    fun persist(work: suspend () -> Unit) {
        if (saving) return
        saving = true
        saveFailed = false
        scope.launch {
            try {
                work()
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

    Box(Modifier.fillMaxSize().testTag("s2-setup")) {
        RunBackdrop(Modifier.fillMaxSize())
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            SetupTitleBar(title = stringResource(R.string.setup_first_title), onBack = null)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                ModeStep(
                    mode = mode, onMode = { picked = it },
                    primaryLabel = stringResource(R.string.setup_continue),
                    onPrimary = {
                        val chosen = mode
                        persist {
                            prefs.setRunMode(chosen)
                            prefs.setS2SetupSeen()
                        }
                    },
                    endLabel = stringResource(R.string.setup_skip),
                    // 모드를 건너뛰면 저장된 모드(처음은 라이트) 그대로 — 고른 값을 버리고 모드를 쓰지 않는다
                    onEnd = {
                        picked = null
                        persist { prefs.setS2SetupSeen() }
                    },
                    busy = saving, failed = saveFailed,
                )
            }
        }
    }
}

/** 내 정보 › 설정 › 모드 — 고른 뒤 저장 */
@Composable
fun ModeSettingsScreen(onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val prefs = ServiceLocator.userPrefs
    val stored by remember { prefs.runMode.catch { } }.collectAsState(initial = null)
    var picked by rememberSaveable { mutableStateOf<RunMode?>(null) }
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxSize().testTag("settings-mode")) {
        RunBackdrop(Modifier.fillMaxSize())
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            SetupTitleBar(stringResource(R.string.settings_mode), onBack = onBack)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                val loaded = stored
                if (loaded == null) {
                    SetupWaiting()
                } else {
                    val mode = picked ?: loaded
                    ModeStep(
                        mode = mode, onMode = { picked = it },
                        primaryLabel = stringResource(R.string.setup_save),
                        onPrimary = {
                            if (!saving) {
                                saving = true
                                saveFailed = false
                                scope.launch {
                                    try {
                                        prefs.setRunMode(mode)
                                        onBack()
                                    } catch (cancelled: CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) {
                                        saveFailed = true
                                    } finally {
                                        saving = false
                                    }
                                }
                            }
                        },
                        endLabel = null, onEnd = {},
                        busy = saving, failed = saveFailed,
                    )
                }
            }
        }
    }
}

// ── 머리 · 틀 ───────────────────────────────────────────────────

/** 가운데 제목, 뒤로(있을 때만) */
@Composable
private fun SetupTitleBar(title: String, onBack: (() -> Unit)?) {
    BlueTitleBar(title = title, onBack = onBack, backTag = "setup-back")
}

/**
 * 한 단계의 틀 — 큰 제목 · 내용(넘김) · 아래 주 버튼 하나와 글자 보조 행동. 버튼은 넘기지 않아도 늘 보인다.
 * 큰 글씨 · 작은 화면이면 내용만 넘긴다(잘라 맞추지 않는다).
 */
@Composable
private fun SetupPage(
    headline: String,
    subtitle: String?,
    primaryLabel: String,
    onPrimary: () -> Unit,
    endLabel: String?,
    onEnd: () -> Unit,
    busy: Boolean,
    failed: Boolean,
    aboveButton: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp),
        ) {
            Spacer(Modifier.height(16.dp))
            BlueHeadline(headline, subtitle = subtitle, size = 34)
            Spacer(Modifier.height(26.dp))
            content()
            Spacer(Modifier.height(16.dp))
        }
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 6.dp, bottom = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (failed) {
                RunNotice(
                    stringResource(R.string.setup_save_failed), kind = RunNoticeKind.Error,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }, tag = "setup-save-failed",
                )
            }
            aboveButton?.invoke()
            BluePlainButton(primaryLabel, onPrimary, Modifier.fillMaxWidth().testTag("setup-primary"), busy = busy)
            if (endLabel != null) {
                BlueTextButton(endLabel, onEnd, Modifier.fillMaxWidth().testTag("setup-secondary"), enabled = !busy)
            }
        }
    }
}

/** 저장된 몸 정보를 읽는 동안 — 빈 값 · 예시값을 미리 보이지 않는다 */
@Composable
private fun SetupWaiting() {
    val t = runTone()
    Column(
        Modifier.fillMaxSize().testTag("setup-loading"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        RunSpinner(Modifier.size(36.dp))
        Spacer(Modifier.height(16.dp))
        Text(stringResource(R.string.setup_loading), style = runTextStyle(16.sp, t.label, FontWeight.Medium), textAlign = TextAlign.Center)
    }
}

// ── 단계 ────────────────────────────────────────────────────────

/** ONB23 · ONB25 — 라이트 · 러너 중 하나(라디오). 두 모드의 SUP 적립 규칙은 같다 */
@Composable
private fun ModeStep(
    mode: RunMode,
    onMode: (RunMode) -> Unit,
    primaryLabel: String,
    onPrimary: () -> Unit,
    endLabel: String?,
    onEnd: () -> Unit,
    busy: Boolean,
    failed: Boolean,
) {
    val t = runTone()
    SetupPage(
        headline = stringResource(R.string.setup_mode_title),
        subtitle = stringResource(R.string.setup_mode_subtitle),
        primaryLabel = primaryLabel, onPrimary = onPrimary, endLabel = endLabel, onEnd = onEnd, busy = busy, failed = failed,
        aboveButton = {
            Row(
                Modifier.fillMaxWidth().padding(bottom = 4.dp).semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(R.string.setup_mode_current), style = runTextStyle(16.sp, t.label, FontWeight.Medium))
                Spacer(Modifier.width(10.dp))
                Text(stringResource(modeName(mode)), style = runTextStyle(18.sp, t.cyan, FontWeight.ExtraBold))
            }
        },
    ) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            ModeCard(RunMode.LITE, R.string.setup_mode_lite_body, mode == RunMode.LITE) { onMode(RunMode.LITE) }
            ModeCard(RunMode.RUNNER, R.string.setup_mode_runner_body, mode == RunMode.RUNNER) { onMode(RunMode.RUNNER) }
            Spacer(Modifier.height(4.dp))
            Text(
                stringResource(R.string.setup_mode_note), style = runTextStyle(15.sp, t.label, FontWeight.Medium),
                textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

fun modeName(mode: RunMode): Int = when (mode) {
    RunMode.LITE -> R.string.setup_mode_lite
    RunMode.RUNNER -> R.string.setup_mode_runner
}

@Composable
private fun ModeCard(mode: RunMode, body: Int, picked: Boolean, onPick: () -> Unit) {
    val t = runTone()
    val shape = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape)
            .background(
                if (picked) Brush.verticalGradient(listOf(if (t.dark) Color(0xFF0A3B80) else Color(0xFFE3EDFF), t.panel))
                else Brush.verticalGradient(listOf(t.panelTop, t.panel)),
                shape,
            )
            .border(if (picked) 2.dp else 1.dp, if (picked) Color(0xFF2B6DFF) else t.panelEdge, shape)
            .selectable(selected = picked, role = Role.RadioButton, onClick = onPick)
            .testTag("mode-${mode.name.lowercase()}")
            .padding(horizontal = 22.dp, vertical = 22.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(modeName(mode)), style = runTextStyle(28.sp, t.text, FontWeight.ExtraBold, 1.2f))
            Text(stringResource(body), style = runTextStyle(16.sp, t.label, FontWeight.Medium, 1.5f))
        }
        Spacer(Modifier.width(12.dp))
        Box(
            Modifier.padding(top = 4.dp).size(30.dp).clip(CircleShape)
                .border(2.dp, if (picked) t.cyan else t.label.copy(alpha = 0.8f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (picked) Box(Modifier.size(16.dp).clip(CircleShape).background(t.cyan))
        }
    }
}
