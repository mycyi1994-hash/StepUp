package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.data.remote.PupCall
import com.stepup.android.data.repo.PupDecoRepository
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupLook
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.launch

/*
 * P-38 성격 고르기 · P-39 성격 바꾸기(30.5) · P-41 첫 테마 고르기(30.1, 꼬물이 단계).
 * 성격은 놀이 차례에만 쓰인다(행동 무게 · 말투) — 보상과 상관없다.
 */

/** 성격마다 미리보기에서 보일 동작 */
private fun personaClip(code: String): String = when (code) {
    "CALM" -> "lie"
    "SHY" -> "shy_peek"
    "PLAYFUL" -> "tug"
    else -> "catch"
}

@Composable
fun PupPersonaSheet(e: PupEconomy, look: PupLook, repo: PupDecoRepository, onClose: () -> Unit, onLater: () -> Unit, onSaved: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val scope = rememberCoroutineScope()
    val change = look.persona != null
    var pick by remember { mutableStateOf(look.persona ?: look.lastPersona) }
    var busy by remember { mutableStateOf(false) }
    var fail by remember { mutableStateOf(false) }
    val name = e.name.orEmpty()
    val stage = e.stage.coerceIn(1, 7)
    PupSheet(
        if (change) stringResource(R.string.pup_persona_change_title) else pupJosa(context, stringResource(R.string.pup_persona_title, name), name),
        onClose = if (change) onClose else onLater, tag = if (change) "pup-persona-change" else "pup-persona",
    ) {
        Text(stringResource(if (!change && look.lastPersona != null) R.string.pup_persona_last else R.string.pup_persona_desc), color = p.sub, fontSize = 14.sp)
        PupSpacer(12.dp)
        // 강아지 로티 상자는 방 판의 크기 그대로 — 발이 칸 가운데 아래에 오게 옮겨 자른다
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(18.dp)).background(p.stage(stage))) {
            val g = PupStageGeo.of(stage)
            Box(
                Modifier.wrapContentSize(Alignment.TopStart, unbounded = true)
                    .offset(x = maxWidth / 2 - (g.footX - g.left).dp, y = maxHeight - 14.dp - (g.footY - g.top).dp)
                    .requiredSize(g.lottie.dp, g.lottie.dp),
            ) { PupDog(stage, pick?.let(::personaClip) ?: "idle_loop", Modifier.fillMaxSize(), loop = true) }
        }
        PupSpacer(12.dp)
        PupDecoCatalog.PERSONAS.forEach { code ->
            val on = pick == code
            Row(
                Modifier.fillMaxWidth().padding(bottom = 8.dp).clip(RoundedCornerShape(18.dp)).background(p.fill)
                    .border(if (on) 2.dp else 0.dp, if (on) p.text else Color.Transparent, RoundedCornerShape(18.dp))
                    .clickable { pick = code; fail = false; fx.cue(PupCue.TAP) }.padding(horizontal = 18.dp, vertical = 12.dp).testTag("pup-persona-$code"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PupPersonaTile(code, stage, 44.dp, Modifier.padding(end = 12.dp))
                Column(Modifier.weight(1f)) {
                    Text(stringResource(pupPersonaName(code)), color = p.text, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold)
                    Text(stringResource(pupPersonaDesc(code)), color = p.sub, fontSize = 14.sp)
                }
            }
        }
        if (fail) Text(stringResource(R.string.pup_save_fail), color = p.error, fontSize = 13.sp, modifier = Modifier.padding(top = 4.dp))
        PupSpacer(10.dp)
        PupWideButton(
            stringResource(if (change) R.string.pup_persona_change else R.string.pup_persona_ok),
            enabled = pick != null && pick != look.persona, busy = busy, tag = "pup-persona-ok",
        ) {
            val code = pick ?: return@PupWideButton
            busy = true
            scope.launch {
                val r = repo.persona(code)
                busy = false
                if (r is PupCall.Ok && r.value.ok) { fx.haptic("place"); onSaved() } else { fail = true; fx.haptic("error") }
            }
        }
        if (!change) PupTextButton(stringResource(R.string.pup_persona_later), onClick = onLater)
    }
}

/** P-41 첫 테마 — 강변 공원 · 숲 트레일 가운데 하나(받으면 그 테마 소품이 함께 온다) */
@Composable
fun PupThemePickSheet(e: PupEconomy, repo: PupDecoRepository, onLater: () -> Unit, onDone: (String) -> Unit) {
    val p = pupPalette()
    val dark = StepUpColors.dark
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val scope = rememberCoroutineScope()
    var pick by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var fail by remember { mutableStateOf(false) }
    PupSheet(stringResource(R.string.pup_theme_pick_title), onLater, "pup-theme-pick") {
        Text(stringResource(R.string.pup_theme_pick_desc), color = p.sub, fontSize = 14.sp)
        PupSpacer(14.dp)
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PupDecoCatalog.THEME_PICK.forEach { code ->
                val on = pick == code
                Column(Modifier.weight(1f).clickable { pick = code; fail = false; fx.cue(PupCue.TAP) }.testTag("pup-theme-pick-$code")) {
                    PupImage(
                        pupThemeRoomBand(code, e.stage.coerceIn(1, 7), dark, withProp = true),
                        Modifier.fillMaxWidth().aspectRatio(720f / 465f).clip(RoundedCornerShape(16.dp))
                            .border(if (on) 2.5.dp else 1.dp, if (on) p.text else p.cardRim, RoundedCornerShape(16.dp)),
                        ContentScale.Crop,
                    ) { Box(Modifier.fillMaxSize().background(p.fill)) }
                    Text(pupThemeName(code)?.let { stringResource(it) } ?: "", color = p.text, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(top = 8.dp))
                    pupThemeDesc(code)?.let { Text(stringResource(it), color = p.sub, fontSize = 13.sp) }
                }
            }
        }
        if (fail) Text(stringResource(R.string.pup_theme_fail), color = p.error, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp))
        PupSpacer(16.dp)
        PupWideButton(stringResource(R.string.pup_theme_pick_ok), enabled = pick != null, busy = busy, tag = "pup-theme-pick-ok") {
            val code = pick ?: return@PupWideButton
            busy = true
            scope.launch {
                val r = repo.themePick(code)
                busy = false
                if (r is PupCall.Ok && r.value.ok) {
                    // 함께 온 테마 소품이 방에 놓였으면 P-42 토스트, 자리가 없으면 보관함
                    repo.theme(code)
                    val prop = r.value.got?.prop ?: PupDecoCatalog.THEME_PROP[code]
                    val propName = prop?.let { pupItemName(it) }?.let(context::getString).orEmpty()
                    val placed = r.value.got?.spot != null
                    fx.cue(PupCue.PLACE); fx.haptic("place")
                    onDone(pupJosa(context, context.getString(if (placed) R.string.pup_theme_prop_placed else R.string.pup_theme_prop_nospace, propName), propName))
                } else { fail = true; fx.haptic("error") }
            }
        }
        PupTextButton(stringResource(R.string.pup_theme_pick_later), onClick = onLater)
    }
}
