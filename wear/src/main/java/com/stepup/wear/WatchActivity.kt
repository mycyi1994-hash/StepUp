package com.stepup.wear

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.mutableStateOf
import androidx.lifecycle.lifecycleScope
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.Wearable
import com.stepup.watchlink.WatchLink
import com.stepup.watchlink.WatchRun
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 워치 화면 하나 — 폰 앱이 적어 둔 러닝([WatchLink.RUN_PATH])을 읽어 그리고, 버튼은 폰에 메시지로 보낸다.
 * 화면이 떠 있는 동안만 듣는다(워치 배터리).
 */
class WatchActivity : ComponentActivity(), DataClient.OnDataChangedListener {

    private val run = mutableStateOf<WatchRun?>(null)
    private val phoneNear = mutableStateOf(true)
    private val heard = mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            WatchApp(
                run = run.value,
                heard = heard.value,
                phoneNear = phoneNear.value,
                onCommand = ::send,
            )
        }
    }

    override fun onResume() {
        super.onResume()
        Wearable.getDataClient(this).addListener(this)
        lifecycleScope.launch { readCurrent() }
        lifecycleScope.launch {
            // 폰이 가까이 있는지 가끔 다시 본다
            while (true) {
                checkPhone()
                delay(15_000L)
            }
        }
    }

    override fun onPause() {
        super.onPause()
        Wearable.getDataClient(this).removeListener(this)
    }

    override fun onDataChanged(events: DataEventBuffer) {
        events.forEach { e ->
            if (e.type == DataEvent.TYPE_CHANGED && e.dataItem.uri.path == WatchLink.RUN_PATH) {
                WatchRun.decode(e.dataItem.data)?.let { show(it) }
            }
        }
    }

    private suspend fun readCurrent() {
        val items = runCatching { withContext(Dispatchers.IO) { com.google.android.gms.tasks.Tasks.await(Wearable.getDataClient(this@WatchActivity).dataItems) } }.getOrNull()
        items?.use { buf ->
            buf.forEach { item -> if (item.uri.path == WatchLink.RUN_PATH) WatchRun.decode(item.data)?.let { show(it) } }
        }
        heard.value = true
    }

    private suspend fun checkPhone() {
        val nodes = runCatching {
            withContext(Dispatchers.IO) { com.google.android.gms.tasks.Tasks.await(Wearable.getNodeClient(this@WatchActivity).connectedNodes) }
        }.getOrNull()
        phoneNear.value = !nodes.isNullOrEmpty()
    }

    private fun show(r: WatchRun) {
        // 같은 항목이 늦게 와도 더 옛 값으로 되돌리지 않는다
        val cur = run.value
        if (cur != null && r.at < cur.at) return
        run.value = r
        heard.value = true
        if (r.active) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun send(path: String) {
        lifecycleScope.launch(Dispatchers.IO) {
            val nodes = runCatching { com.google.android.gms.tasks.Tasks.await(Wearable.getNodeClient(this@WatchActivity).connectedNodes) }
                .getOrNull().orEmpty()
            phoneNear.value = nodes.isNotEmpty()
            nodes.forEach { node ->
                runCatching { com.google.android.gms.tasks.Tasks.await(Wearable.getMessageClient(this@WatchActivity).sendMessage(node.id, path, null)) }
            }
        }
    }
}
