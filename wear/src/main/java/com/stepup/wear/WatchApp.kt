package com.stepup.wear

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import com.stepup.watchlink.WatchLink
import com.stepup.watchlink.WatchRun
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale

/** 폰 앱과 같은 남색 · 전기 파랑 */
private val Navy = Color(0xFF070B14)
private val Blue = Color(0xFF3D74FA)
private val Dim = Color(0xFF8A93A6)

/** 폰이 이만큼 소식이 없으면(달리는 중) 끊긴 것으로 본다 */
private const val STALE_MS = 90_000L

@Composable
fun WatchApp(run: WatchRun?, heard: Boolean, phoneNear: Boolean, onCommand: (String) -> Unit) {
    MaterialTheme {
        Box(Modifier.fillMaxSize().background(Navy), contentAlignment = Alignment.Center) {
            TimeText()
            var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
            LaunchedEffect(Unit) {
                while (true) {
                    now = System.currentTimeMillis()
                    delay(1_000L)
                }
            }
            when {
                run?.active == true -> Running(run, now, lost = !phoneNear && now - run.at > STALE_MS, onCommand = onCommand)
                run?.saving == true -> Message(stringResource(R.string.w_saving))
                !phoneNear -> Message(stringResource(R.string.w_no_phone))
                run == null -> Message(stringResource(if (heard) R.string.w_open_phone else R.string.w_loading))
                else -> Idle(run.todaySteps)
            }
        }
    }
}

@Composable
private fun Message(text: String) {
    Text(
        text,
        modifier = Modifier.padding(horizontal = 24.dp),
        textAlign = TextAlign.Center,
        color = Color.White,
        fontSize = 15.sp,
    )
}

@Composable
private fun Idle(todaySteps: Int) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(horizontal = 20.dp)) {
        Text(stringResource(R.string.w_today_steps), color = Dim, fontSize = 13.sp)
        Text(
            NumberFormat.getIntegerInstance(Locale.getDefault()).format(todaySteps),
            color = Color.White,
            fontSize = 34.sp,
            fontWeight = FontWeight.Bold,
        )
        Spacer(Modifier.height(8.dp))
        Text(stringResource(R.string.w_idle_hint), color = Dim, fontSize = 12.sp, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Running(run: WatchRun, now: Long, lost: Boolean, onCommand: (String) -> Unit) {
    val sec = run.elapsedAt(now)
    var stopHintAt by remember { mutableLongStateOf(0L) }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier.fillMaxSize().padding(top = 26.dp, bottom = 10.dp, start = 18.dp, end = 18.dp),
    ) {
        Text(
            when {
                lost -> stringResource(R.string.w_lost)
                run.paused -> stringResource(R.string.w_paused)
                else -> " "
            },
            color = if (lost) Color(0xFFFF8A80) else Blue,
            fontSize = 12.sp,
        )
        Text(clock(sec), color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.Bold)
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Stat(run.km, stringResource(R.string.w_km))
            Stat(run.pace.ifEmpty { "-" }, stringResource(R.string.w_pace))
        }
        Spacer(Modifier.height(8.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            RoundButton(
                label = stringResource(if (run.paused) R.string.w_resume else R.string.w_pause),
                symbol = if (run.paused) "▶" else "❚❚",
                filled = true,
                onClick = { onCommand(if (run.paused) WatchLink.CMD_RESUME else WatchLink.CMD_PAUSE) },
            )
            if (!run.group) {
                StopButton(
                    label = stringResource(R.string.w_stop),
                    onShortTap = { stopHintAt = System.currentTimeMillis() },
                    onStop = { onCommand(WatchLink.CMD_STOP) },
                )
            }
        }
        val hint = when {
            run.group -> stringResource(R.string.w_group_hint)
            now - stopHintAt < 2_500L -> stringResource(R.string.w_stop_hint)
            else -> null
        }
        if (hint != null) {
            Text(hint, color = Dim, fontSize = 11.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun Stat(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
        Text(label, color = Dim, fontSize = 11.sp)
    }
}

@Composable
private fun RoundButton(label: String, symbol: String, filled: Boolean, onClick: () -> Unit) {
    var sent by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    Box(
        Modifier
            .size(48.dp)
            .semantics { contentDescription = label; role = Role.Button }
            .clip(CircleShape)
            .background(if (filled) Blue else Color(0xFF20283D))
            .pointerInput(Unit) {
                detectTapGestures(onTap = {
                    if (sent) return@detectTapGestures
                    sent = true
                    onClick()
                    // 폰이 답할 때까지 두 번 보내지 않게 잠깐 막는다
                    scope.launch { delay(1_500L); sent = false }
                })
            },
        contentAlignment = Alignment.Center,
    ) {
        Text(symbol, color = Color.White, fontSize = 16.sp)
    }
}

/** 정지 — 1초 길게 눌러야 보낸다(폰 자유 러닝과 같다). 짧게 누르면 [onShortTap] 으로 안내만 */
@Composable
private fun StopButton(label: String, onShortTap: () -> Unit, onStop: () -> Unit) {
    val progress = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    Box(
        Modifier
            .size(48.dp)
            .semantics { contentDescription = label; role = Role.Button }
            .drawBehind {
                val stroke = 4.dp.toPx()
                drawArc(
                    color = Color.White,
                    startAngle = -90f,
                    sweepAngle = 360f * progress.value,
                    useCenter = false,
                    topLeft = Offset(stroke / 2, stroke / 2),
                    size = Size(size.width - stroke, size.height - stroke),
                    style = Stroke(stroke),
                )
            }
            .padding(4.dp)
            .clip(CircleShape)
            .background(Color(0xFF20283D))
            .pointerInput(Unit) {
                detectTapGestures(onPress = {
                    val hold = scope.launch {
                        progress.snapTo(0f)
                        progress.animateTo(1f, tween(WatchLink.STOP_HOLD_MS.toInt(), easing = LinearEasing))
                        onStop()
                    }
                    val released = tryAwaitRelease()
                    if (hold.isActive) {
                        hold.cancel()
                        if (released) onShortTap()
                    }
                    scope.launch { progress.snapTo(0f) }
                })
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(14.dp).background(Color(0xFFFF6B5E)))
    }
}

private fun clock(sec: Long): String {
    val s = sec.coerceAtLeast(0)
    return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    else String.format(Locale.US, "%d:%02d", s / 60, s % 60)
}
