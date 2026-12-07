package com.stepup.android.ui.screens.records

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.domain.RunLuckResult
import com.stepup.android.domain.StatV5Live
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.components.runTone
import androidx.compose.ui.text.intl.Locale
import com.stepup.android.ui.components.joinShown

/**
 * "이번 러닝의 행운"(능력치 대격변, 서버 0130) — 서버가 기록한 러닝의 착화감 · 행운 · 크루 행운 · 주운 것 · 손상.
 * 5판이 꺼져 있거나 서버에 0130 이 없거나 아직 서버가 기록하지 않았으면(시작 시각으로 찾는다) 아무것도 그리지 않는다.
 */
@Composable
fun RunLuckV5Lines(startedAtMillis: Long, signed: Boolean) {
    val on = StatV5Live.state.collectAsState().value?.on == true
    var result by remember(startedAtMillis) { mutableStateOf<RunLuckResult?>(null) }
    LaunchedEffect(startedAtMillis, on, signed) {
        result = if (on && signed) runCatching { AppServices.statV5.runLuck(startedAtMillis) }.getOrNull() else null
    }
    val r = result ?: return
    val t = runTone()
    val lines = buildList {
        if (r.damagedShoe) add(stringResource(Res.string.v5_run_luck_damaged_shoe))
        if (r.comfort > 0) add(stringResource(Res.string.v5_run_luck_comfort, sup(r.comfort)))
        if (r.rewardSup > 0) add(stringResource(Res.string.v5_run_luck_reward, sup(r.rewardSup)))
        if (r.crewSup > 0) add(stringResource(Res.string.v5_run_luck_crew, sup(r.crewSup)))
        r.startBuff?.let {
            add(stringResource(when (it) { "ENERGY" -> Res.string.v5_buff_energy; "WEAR" -> Res.string.v5_buff_wear; else -> Res.string.v5_buff_luck }))
        }
        if (r.xpMult > 1) add(stringResource(Res.string.v5_run_xp_mult, r.xpMult))
        if (r.xp > 0) add(stringResource(Res.string.v5_run_xp, "${com.stepup.android.domain.formatGrouped((r.xp).toLong())}"))
        if (r.levels > 0) add(stringResource(Res.string.v5_run_levels, r.levels))
        if (r.bottle > 0) add(stringResource(Res.string.v5_run_bottle, "${com.stepup.android.domain.formatGrouped((r.bottle).toLong())}"))
        if (r.limitPoints > 0) add(stringResource(Res.string.v5_run_limit, r.limitPoints))
        if (r.finds.isNotEmpty()) {
            // 주운 것 — 이름까지(달리는 중에는 서버가 아직 모른다 — 끝난 뒤 서버가 굴린 값)
            add(stringResource(Res.string.cj_label_value, stringResource(Res.string.v5_run_luck_finds, r.finds.size),
                r.finds.joinShown { com.stepup.android.ui.screens.items.lootName(it) }))
        }
        if (r.boxes > 0) add(stringResource(Res.string.v5_run_luck_boxes, r.boxes))
        if (r.damaged) add(stringResource(Res.string.v5_run_luck_damaged))
    }
    if (lines.isEmpty()) return
    Column(Modifier.padding(top = 8.dp).testTag("run-luck-v5")) {
        Text(stringResource(Res.string.v5_run_luck_title), style = runTextStyle(14.sp, t.text, FontWeight.Bold))
        lines.forEach { Text(it, style = runTextStyle(14.sp, t.label, FontWeight.Medium)) }
    }
}

private fun sup(v: Double): String = "${com.stepup.android.domain.formatFixed((v).toDouble(), 2)}"
