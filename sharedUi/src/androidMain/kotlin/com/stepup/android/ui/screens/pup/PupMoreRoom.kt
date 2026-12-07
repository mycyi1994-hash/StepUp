package com.stepup.android.ui.screens.pup

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.ui.res.*
import com.stepup.android.core.AppServices
import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupEconomy
import com.stepup.android.domain.PupGive
import com.stepup.android.domain.PupQuest
import com.stepup.android.push.PupReminderWorker
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/*
 * 키우기 방에 1-b 갈래(이번 주 도장 · 도전 과제 · 알림 묻기)를 끼운다 — LocalPupRoomExtras 에 앞 갈래(꾸미기)가 넣은 값은 그대로 두고 더한다.
 */

private enum class MoreSheet { WEEK, QUESTS }

private sealed interface MorePopup {
    data class Got(val gives: List<PupGive>) : MorePopup
}

@Composable
internal fun PupMoreRoom(e: PupEconomy, content: @Composable () -> Unit) {
    val repo = PupMore.repository
    val week by repo.week.collectAsStateWithLifecycle()
    val quests by repo.quests.collectAsStateWithLifecycle()
    val prev = LocalPupRoomExtras.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var sheet by remember { mutableStateOf<MoreSheet?>(null) }
    var popup by remember { mutableStateOf<MorePopup?>(null) }
    var busy by remember { mutableStateOf(false) }
    var toast by remember { mutableStateOf<String?>(null) }
    var ask by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        runCatching { repo.refreshWeek() }
        runCatching { repo.refreshQuests() }
    }
    LaunchedEffect(Unit) {
        ask = runCatching { PupNotifyAsk.shouldAsk(context) }.getOrDefault(false)
        runCatching { PupNotifyAsk.keep(context) }
    }
    LaunchedEffect(toast) { if (toast != null) { delay(2_000); toast = null } }
    val failed = stringResource(Res.string.pup_quest_fail)

    fun after(r: PupCall<com.stepup.android.domain.PupMoreReply>, onOk: () -> Unit) {
        val v = (r as? PupCall.Ok)?.value
        if (v != null && v.ok) onOk() else toast = failed
    }

    fun claimQuest(q: PupQuest) {
        if (busy) return
        busy = true
        scope.launch {
            val r = repo.questClaim(q.code)
            busy = false
            after(r) { popup = MorePopup.Got(q.reward) }
        }
    }

    fun claimWeek(monday: String, n: Int) {
        if (busy) return
        busy = true
        scope.launch {
            val r = repo.weekClaim(monday, n)
            busy = false
            after(r) {}
        }
    }

    val questsLeft = quests?.claimable ?: 0
    val extras = prev.copy(
        onQuests = { sheet = MoreSheet.QUESTS; scope.launch { runCatching { repo.refreshQuests() } } },
        questDot = prev.questDot || questsLeft > 0 || e.questsClaimable > 0,
        missionFooter = { close ->
            PupWeekEntry(week) { close(); sheet = MoreSheet.WEEK; scope.launch { runCatching { repo.refreshWeek() } } }
        },
        overlay = {
            prev.overlay?.invoke()
            when (sheet) {
                MoreSheet.WEEK -> PupWeekSheet(
                    week, busy, onClose = { sheet = null },
                    onClaim = ::claimWeek,
                    onClaimPrev = {
                        val w = week
                        val m = w?.prevMonday
                        if (!busy && w != null && m != null) {
                            busy = true
                            scope.launch {
                                var ok = true
                                w.prevClaimable.forEach { n -> val r = repo.weekClaim(m, n); if ((r as? PupCall.Ok)?.value?.ok != true) ok = false }
                                busy = false
                                if (!ok) toast = failed
                            }
                        }
                    },
                    onMission = { m ->
                        if (!busy) {
                            busy = true
                            scope.launch { val r = repo.weekMissionClaim(m.code); busy = false; after(r) {} }
                        }
                    },
                    onGo = { sheet = null },
                )
                MoreSheet.QUESTS -> PupQuestSheet(quests, busy, onClose = { sheet = null }, onClaim = ::claimQuest)
                null -> Unit
            }
            when (val pop = popup) {
                is MorePopup.Got -> {
                    val thing = pop.gives.filterIsInstance<PupGive.Thing>().firstOrNull()
                    val deco = prev.onDeco.takeIf { thing != null }
                    PupThingPopup(
                        art = { PupGiveArt(pop.gives) },
                        title = pupGiveTitle(context, pop.gives),
                        line = when (thing?.kind) {
                            "DECO" -> com.stepup.android.ui.components.stringNow(Res.string.pup_got_item_neck)
                            "ROOM", "THEME" -> com.stepup.android.ui.components.stringNow(Res.string.pup_got_item_room)
                            else -> null
                        }.takeIf { deco != null },
                        primary = if (deco != null) com.stepup.android.ui.components.stringNow(Res.string.pup_pill_deco) else com.stepup.android.ui.components.stringNow(Res.string.pup_ok),
                        onPrimary = { popup = null; if (deco != null) { sheet = null; deco() } },
                        secondary = if (deco != null) com.stepup.android.ui.components.stringNow(Res.string.pup_close) else null,
                        onSecondary = { popup = null },
                        tag = "pup-quest-got",
                    )
                }
                null -> Unit
            }
            if (ask && sheet == null && popup == null) PupNotifyAskSheet(onDone = { ask = false })
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                Box(Modifier.navigationBarsPadding().padding(bottom = 120.dp)) { PupToast(toast) }
            }
        },
    )
    CompositionLocalProvider(LocalPupRoomExtras provides extras) { content() }
}

/** 알림 묻기(P-29) — 처음 방에 들어온 다음 날 한 번. 이 폰에만 적는다 */
internal object PupNotifyAsk {
    private const val STORE = "pup_reminder"

    suspend fun shouldAsk(context: Context): Boolean {
        val owner = runCatching { AppServices.sessionHolder.recordingOwner() }.getOrNull() ?: return false
        if (AppServices.userPrefs.pupNotify(owner) != null) return false
        val p = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val key = "first_room:$owner"
        val today = kotlinx.datetime.com.stepup.android.domain.todayIn().toString()
        val first = p.getString(key, null)
        if (first == null) {
            p.edit().putString(key, today).apply()
            return false
        }
        return first < today
    }

    /** 켠 사람은 방에 올 때마다 다음 차례를 다시 건다(일꾼이 지워졌을 때) */
    suspend fun keep(context: Context) {
        val owner = runCatching { AppServices.sessionHolder.recordingOwner() }.getOrNull() ?: return
        if (AppServices.userPrefs.pupNotify(owner) == true) PupReminderWorker.schedule(context)
    }

    suspend fun answer(context: Context, on: Boolean) {
        val owner = runCatching { AppServices.sessionHolder.recordingOwner() }.getOrNull() ?: return
        AppServices.userPrefs.setPupNotify(owner, on)
        if (on) PupReminderWorker.schedule(context) else PupReminderWorker.cancel(context)
    }
}

@Composable
private fun PupNotifyAskSheet(onDone: () -> Unit) {
    val p = pupPalette()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { onDone() }
    fun yes() {
        scope.launch {
            PupNotifyAsk.answer(context, true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) runCatching { permission.launch(Manifest.permission.POST_NOTIFICATIONS) }.onFailure { onDone() }
            else onDone()
        }
    }
    PupSheet(null, onClose = { scope.launch { PupNotifyAsk.answer(context, false); onDone() } }, tag = "pup-notify-ask") {
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(p.fill).padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(40.dp).clip(RoundedCornerShape(10.dp)).background(Color.White), contentAlignment = Alignment.Center) {
                androidx.compose.material3.Icon(painterResource(Res.drawable.ic_stat_walk), null, Modifier.size(24.dp), tint = p.blue)
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(Res.string.app_name), color = p.text, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    Text("12:30", color = p.sub, fontSize = 12.sp)
                }
                Text(stringResource(Res.string.pup_push_pile), color = p.text, fontSize = 13.sp)
            }
        }
        Spacer(Modifier.height(22.dp))
        Text(stringResource(Res.string.pup_notify_ask_t), color = p.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold,
            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(4.dp))
        Text(stringResource(Res.string.pup_notify_ask_s), color = p.sub, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(22.dp))
        PupWideButton(stringResource(Res.string.pup_notify_yes), tag = "pup-notify-yes", onClick = ::yes)
        Spacer(Modifier.height(4.dp))
        PupTextButton(stringResource(Res.string.pup_notify_no), Modifier.testTag("pup-notify-no")) { scope.launch { PupNotifyAsk.answer(context, false); onDone() } }
    }
}

/** 설정 › 알림의 「스댕이 키우기 알림」 줄(P-29) — 스댕이 화면이 열린 사람에게만. 켜면 다음 12:30 · 19:30 일꾼을 건다 */
@Composable
actual fun PupNotifySettingRow(modifier: Modifier, enabled: Boolean) {
    val state by AppServices.pup.state.collectAsStateWithLifecycle()
    val economy by AppServices.pup.economy.collectAsStateWithLifecycle()
    if (!PupFeature.shown(state, economy)) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var on by remember { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(Unit) {
        val owner = runCatching { AppServices.sessionHolder.recordingOwner() }.getOrNull()
        on = owner?.let { AppServices.userPrefs.pupNotify(it) } ?: false
    }
    val checked = on ?: return
    com.stepup.android.ui.screens.settings.V3SwitchRow(
        stringResource(Res.string.pup_notify_setting_t), stringResource(Res.string.pup_notify_setting_s),
        checked, { v -> on = v; scope.launch { PupNotifyAsk.answer(context, v) } }, modifier.testTag("notif-pup"), enabled,
    )
}
