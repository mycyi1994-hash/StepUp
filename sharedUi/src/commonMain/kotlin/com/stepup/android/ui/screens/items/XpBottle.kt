package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.StatV5Live
import com.stepup.android.ui.components.RunButton
import com.stepup.android.ui.components.RunSheet
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import com.stepup.android.ui.experience.feedbackClickable
import kotlinx.coroutines.launch

/*
 * 경험치 병(능력치 대격변, 서버 0131) — 만렙 신발이 주운 경험치. 아이템 탭에 한 장, 누르면 붓을 신발을 고른다(만렙 · 예전 신발은 빼고).
 * 5판이 아니거나 병이 비었으면 아무것도 그리지 않는다. 부은 뒤 신발 값은 동기화로 다시 받는다.
 */
@Composable
fun XpBottleCard(modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val state = StatV5Live.state.collectAsState().value
    val xp = state?.takeIf { it.on }?.bottleXp ?: 0
    if (xp <= 0) return
    var open by remember { mutableStateOf(false) }
    Column(
        modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.card)
            .feedbackClickable(role = Role.Button, onClick = { open = true })
            .padding(16.dp).testTag("xp-bottle"),
    ) {
        Text(stringResource(Res.string.v5_bottle_title), color = c.label, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        Text(stringResource(Res.string.v5_bottle_body, "${com.stepup.android.domain.formatGrouped((xp).toLong())}"), color = c.secondaryLabel, fontSize = 14.sp,
            modifier = Modifier.padding(top = 4.dp))
    }
    if (open) XpBottleSheet(onClose = { open = false })
}

@Composable
private fun XpBottleSheet(onClose: () -> Unit) {
    val t = runTone()
    val scope = rememberCoroutineScope()
    val shoes by AppServices.sneakerRepository.inventory.collectAsState(initial = emptyList())
    val targets = shoes.filter { s -> s.server?.let { it.upgradable && s.level < it.maxLevel } == true }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val failed = stringResource(Res.string.v5_bottle_failed)
    val doneFmt = stringResource(Res.string.v5_bottle_done)
    RunSheet(onDismiss = { if (!busy) onClose() }, modifier = Modifier.testTag("xp-bottle-sheet"), dismissible = !busy) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(Res.string.v5_bottle_pick), style = runTextStyle(20.sp, t.text, FontWeight.ExtraBold))
            if (targets.isEmpty()) {
                Text(stringResource(Res.string.v5_bottle_none), style = runTextStyle(14.sp, t.label, FontWeight.Medium))
            }
            targets.forEach { shoe ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                        .feedbackClickable(enabled = !busy, role = Role.Button, onClick = {
                            busy = true
                            scope.launch {
                                val r = runCatching { AppServices.statV5.pourBottle(shoe.id) }.getOrNull()
                                if (r?.ok == true) {
                                    runCatching { AppServices.economySync.refresh() }
                                    message = com.stepup.android.domain.fillPattern(doneFmt, "${com.stepup.android.domain.formatGrouped((r.poured).toLong())}")
                                } else {
                                    message = failed
                                }
                                busy = false
                            }
                        })
                        .padding(vertical = 10.dp).testTag("xp-bottle-shoe-${shoe.id}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(shoe.nameAndNumber(), style = runTextStyle(15.sp, t.text, FontWeight.SemiBold), modifier = Modifier.weight(1f))
                    Text("Lv.${shoe.level}", style = runTextStyle(14.sp, t.label, FontWeight.Medium))
                }
            }
            message?.let { Text(it, style = runTextStyle(14.sp, t.cyan, FontWeight.SemiBold), modifier = Modifier.testTag("xp-bottle-message")) }
            RunButton(stringResource(Res.string.care_done), onClose, enabled = !busy, modifier = Modifier.testTag("xp-bottle-close"))
        }
    }
}
