package com.stepup.android.ui.screens.pup

import android.content.Context
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.data.repo.PupDecoRepository
import com.stepup.android.domain.PupAutoPicker
import com.stepup.android.domain.PupDecoCatalog
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupLook
import com.stepup.android.domain.PupPropAction
import com.stepup.android.domain.PupPropActions
import com.stepup.android.ui.screens.pup.anim.LocalPupColor
import com.stepup.android.ui.screens.pup.anim.LocalPupDress
import com.stepup.android.ui.screens.pup.anim.PupAssetStore
import com.stepup.android.ui.theme.StepUpColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * 키우기 방에 꾸미기(1-b, 기획서 14장 · 30장)를 끼운다 — PupRoomScreen 은 그대로 두고 [LocalPupRoomExtras] 로:
 *  - 방 층: 테마 방 · 방 색 · 놓인 소품 · 밥그릇 받침 · 이름표(PupDecoArt), 입은 것은 [LocalPupDress]
 *  - 메뉴 「꾸미기」 칸 → P-24 시트(PupDecoSheet), 성격 P-38 · 첫 테마 P-41 은 때가 되면 한 번
 *  - 소품 누름(P-44) · 스스로 하는 행동(P-43, 30.6 가중 라운드로빈) · 처음 놓은 소품(P-45) · 밤에 누르면 잠깐 깸(P-46)
 * 서버에 꾸미기 함수가 없거나(0141 전) 답에 꾸미기 칸이 없으면 아무것도 끼우지 않는다.
 */

private enum class DecoPopup { DECO, PERSONA, THEME_PICK }

/** 소품 행동 데이터 · 말풍선(앱 assets) */
private object PupPropData {
    @Volatile private var actions: Map<String, PupPropAction>? = null
    private val lines = java.util.concurrent.ConcurrentHashMap<String, Map<String, String>>()

    fun actions(context: Context): Map<String, PupPropAction> = actions ?: PupPropActions.parse(read(context, "docs/pup14/theme_action/items_actions.json").orEmpty()).also { actions = it }

    /** 소품 대사 — 앱 언어의 파일(lines.json 은 한국어, 보충 납품 12-08 의 lines_en · ja · zh) */
    fun lines(context: Context): Map<String, String> {
        val path = "docs/pup14/theme_action/lines${PupLines.langSuffix(context.resources.configuration.locales[0].language)}.json"
        lines[path]?.let { return it }
        return runCatching {
            (Json.parseToJsonElement(read(context, path)!!) as JsonObject)
                .mapNotNull { (k, v) -> (v as? JsonPrimitive)?.takeIf { it.isString }?.content?.let { k to it } }.toMap()
        }.getOrDefault(emptyMap()).also { lines[path] = it }
    }

    private fun read(context: Context, rel: String): String? = runCatching {
        (PupAssetStore.open(context, rel) ?: context.assets.open("pup14/$rel")).use { it.readBytes().decodeToString() }
    }.getOrNull()
}

private fun repoOrNull(): PupDecoRepository? = runCatching { ServiceLocator.pupDeco }.getOrNull()

@Composable
fun PupDecoRoom(e: PupEconomy, content: @Composable () -> Unit) {
    val repo = repoOrNull()
    val look = e.look
    if (repo == null || look == null) { content(); return }
    val missing by repo.missing.collectAsStateWithLifecycle()
    if (missing) { content(); return }
    val context = LocalContext.current
    val fx = LocalPupFx.current
    val dark = StepUpColors.dark
    val scope = rememberCoroutineScope()
    val stage = e.stage.coerceIn(1, 7)
    val today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul")).toString()
    val outer = LocalPupRoomExtras.current

    var popup by remember { mutableStateOf<DecoPopup?>(null) }
    var covered by remember { mutableStateOf(false) }
    var touchedAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val queue = remember { mutableStateListOf<String>() }
    var autonomous by remember { mutableStateOf(false) }
    var clipNo by remember { mutableIntStateOf(0) }
    var bubble by remember { mutableStateOf<String?>(null) }
    var toast by remember { mutableStateOf<String?>(null) }
    var selfCount by remember { mutableIntStateOf(0) }
    val picker = remember { PupAutoPicker() }
    val visits = remember { HashMap<String, Int>() }

    LaunchedEffect(Unit) { repo.refreshList() }
    LaunchedEffect(look.roomTheme) {
        // 받기 예약이 안 되는 곳(일꾼이 없는 시험 환경 등)에서도 방은 그대로 그린다 — 띠 그림으로 대신한다
        if (look.roomTheme != "RT_BASE") runCatching { PupAssetStore.ensureBundle(context, "theme_${look.roomTheme}") }
    }
    // 나갈 때 소품 쓴 횟수를 보낸다
    androidx.compose.runtime.DisposableEffect(Unit) {
        onDispose { kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch { repo.flushUses() } }
    }
    // 성격(P-38) — 눈 뜬 아기부터, 아직 안 골랐고 오늘 「나중에」를 누르지 않았으면 한 번. 그다음 첫 테마(P-41)
    LaunchedEffect(stage, look.persona, look.themePickReady, popup) {
        if (popup != null) return@LaunchedEffect
        delay(1_200)
        if (stage >= 2 && look.persona == null && repo.personaLaterDay != today) popup = DecoPopup.PERSONA
        else if (look.themePickReady && repo.themeLaterDay != today) popup = DecoPopup.THEME_PICK
    }
    LaunchedEffect(toast) { if (toast != null) { delay(2_000); toast = null } }
    LaunchedEffect(bubble) { if (bubble != null) { delay(PupLines.SHOWN_MS); bubble = null } }

    fun play(code: String, self: Boolean, night: Boolean) {
        val act = PupPropData.actions(context)[code]
        val n = visits.getOrDefault(code, 0); visits[code] = n + 1
        val clips = if (night) listOf("wake", "yawn")
        else act?.flow(stage, n)?.resolved(propLeft = propLeftOf(context, look, code, stage))?.let(::collapse) ?: listOf("sniff", "proud")
        queue.clear(); queue.addAll(clips); clipNo++
        autonomous = self
        repo.uses.add(today, code, self)
        if (!self) { touchedAt = System.currentTimeMillis(); fx.cue(PupCue.PROP_TAP, stage) }
        if (night) toast = context.getString(R.string.pup_mood_wake)
        // 말풍선(스댕이 목소리) — 앱 언어의 대사
        if (!self && act?.linePrefix != null) {
            val persona = (look.persona ?: "CALM").lowercase()
            val first = repo.freshlyPlaced(code, System.currentTimeMillis()) && n == 0
            val lines = PupPropData.lines(context)
            val sit = if (night) "night" else if (first) "first" else "use"
            bubble = lines["${act.linePrefix}${sit}_$persona"] ?: lines["${act.linePrefix}use_$persona"]
        }
    }

    // 한 클립이 끝나지 않으면(그림 없음) 8초 뒤 다음으로
    LaunchedEffect(clipNo, queue.size) {
        if (queue.isEmpty()) return@LaunchedEffect
        delay(8_000)
        if (queue.isNotEmpty()) queue.removeAt(0)
    }
    // 스스로 하는 행동(30.6) — 방이 비어 있고 밤이 아니고 5분 안에 만졌을 때. 세 번 하면 30초 쉰다
    LaunchedEffect(covered, e.night, look.placed.keys, popup) {
        if (covered || e.night || popup != null) return@LaunchedEffect
        while (true) {
            delay(PupDecoCatalog.waitIdles(look.persona) * 4_000L)
            if (queue.isNotEmpty()) continue
            if (System.currentTimeMillis() - touchedAt > 300_000L) break
            if (selfCount >= 3) { selfCount = 0; delay(30_000); continue }
            val actions = PupPropData.actions(context)
            val now = System.currentTimeMillis()
            val cands = (look.placed.values.map { it.code } + look.wear.values.map { it.code }).distinct().mapNotNull { code ->
                val a = actions[code] ?: return@mapNotNull null
                val usable = a.flows.any { stage in it.from..it.to }
                val w = PupAutoPicker.weight(a.group, look.persona, look.favProp == code, usable) * (if (repo.freshlyPlaced(code, now)) 3.0 else 1.0)
                code to w
            }.toMap()
            val pick = picker.next(cands) ?: break
            play(pick, self = true, night = false)
            selfCount++
        }
    }

    val extras = outer.copy(
        onDeco = { fx.cue(PupCue.TAP); popup = DecoPopup.DECO },
        decoDot = look.themePickReady || (stage >= 2 && look.persona == null),
        backdrop = { shift -> PupDecoBackdrop(look, stage, dark, e.name, shift); outer.backdrop?.invoke(shift) },
        front = { shift ->
            PupDecoFront(look, stage, shift, onProp = { code -> play(code, self = false, night = e.night) })
            outer.front?.invoke(shift)
        },
        dogClip = queue.firstOrNull(),
        autonomous = autonomous,
        onDogEnd = { if (queue.isNotEmpty()) queue.removeAt(0) },
        onTouch = { touchedAt = System.currentTimeMillis(); selfCount = 0; outer.onTouch?.invoke() },
        onCovered = { covered = it; if (it) queue.clear(); outer.onCovered?.invoke(it) },
        overlay = {
            outer.overlay?.invoke()
            Box(Modifier.fillMaxSize()) {
                bubble?.takeIf { popup == null }?.let { PupBubble(it, Modifier.align(Alignment.TopCenter).offset(y = 236.dp)) { bubble = null } }
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(bottom = 200.dp), contentAlignment = Alignment.Center) { PupToast(toast) }
                when (popup) {
                    DecoPopup.DECO -> PupDecoSheet(e, look, repo, onClose = { popup = null }, onPersona = { popup = DecoPopup.PERSONA })
                    DecoPopup.PERSONA -> PupPersonaSheet(e, look, repo, onClose = { popup = null }, onLater = { repo.personaLaterDay = today; popup = null },
                        onSaved = { toast = context.getString(R.string.pup_persona_saved); popup = null })
                    DecoPopup.THEME_PICK -> PupThemePickSheet(e, repo, onLater = { repo.themeLaterDay = today; popup = null },
                        onDone = { msg -> toast = msg; popup = null })
                    null -> Unit
                }
            }
        },
    )
    CompositionLocalProvider(LocalPupRoomExtras provides extras, LocalPupDress provides look.dress, LocalPupColor provides look.color) { content() }
}

/** 같은 클립이 이어지면 한 번만(로티는 같은 이름을 다시 틀지 않는다) */
private fun collapse(clips: List<String>): List<String> = clips.fold(ArrayList()) { acc, c -> if (acc.lastOrNull() != c) acc.add(c); acc }

/** 소품이 강아지 발보다 왼쪽인가(_lr 클립 고르기) */
private fun propLeftOf(context: Context, look: PupLook, code: String, stage: Int): Boolean {
    val spot = look.spotOf(code) ?: return false
    if (spot == "bowl_mat") return true
    val cell = PupSpotData.of(context)[stage].orEmpty().firstOrNull { it.id == spot } ?: return spot.endsWith("_l")
    val foot = FOOT_X[stage.coerceIn(1, 7) - 1]
    return cell.x < foot
}

private val FOOT_X = floatArrayOf(352.8f, 352.8f, 352.8f, 352.8f, 362.9f, 360.7f, 367.2f)
