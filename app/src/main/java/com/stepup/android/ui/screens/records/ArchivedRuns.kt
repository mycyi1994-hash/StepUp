package com.stepup.android.ui.screens.records

import android.app.Activity
import android.app.KeyguardManager
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.localDate
import com.stepup.android.ui.components.RunSpec
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import java.time.ZoneId

/** Historical rows have no account identity. A fresh device credential opens only local summaries. */
@Suppress("DEPRECATION")
@Composable
internal fun ArchiveEntry(onVerified: () -> Unit) {
    val available by remember { ServiceLocator.database.walkSessionDao().hasArchivedRuns() }
        .collectAsStateWithLifecycle(initialValue = false)
    if (!available) return
    val context = LocalContext.current
    val title = stringResource(R.string.run_archive)
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        if (it.resultCode == Activity.RESULT_OK) onVerified()
    }
    HeaderLink(title, "records-archive") {
        val intent = context.getSystemService(KeyguardManager::class.java)
            ?.takeIf { it.isDeviceSecure }?.createConfirmDeviceCredentialIntent(title, null)
        if (intent == null || runCatching { launcher.launch(intent) }.isFailure) {
            Toast.makeText(context, R.string.run_archive_auth, Toast.LENGTH_SHORT).show()
        }
    }
}

@Composable
internal fun ArchivedRuns(onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) onClose()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    var limit by remember { mutableIntStateOf(50) }
    val rows by remember(limit) { ServiceLocator.database.walkSessionDao().archivedRuns(limit + 1) }
        .collectAsStateWithLifecycle(initialValue = emptyList())
    val zone = remember { ZoneId.systemDefault() }
    RecordsFrame(onClose, crumb = stringResource(R.string.run_archive)) {
        LazyColumn(
            contentPadding = PaddingValues(RunSpec.Gutter),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Text(stringResource(R.string.run_archive_note),
                    style = runTextStyle(15.sp, StepUpUi.colors.secondaryLabel, FontWeight.Medium))
            }
            items(rows.take(limit), key = { it.id }) { row ->
                val date = rememberFormatter(R.string.run_rec_row_date_year).format(row.startedAt.localDate(zone))
                val distance = if (row.distanceMeters > 0) "${km2(row.distanceMeters)} km" else "—"
                Text("$date  ·  $distance  ·  ${clockText(row.durationSec)}",
                    Modifier.padding(vertical = 5.dp),
                    style = runTextStyle(16.sp, StepUpUi.colors.label, FontWeight.SemiBold))
            }
            if (rows.size > limit) item {
                HeaderLink(stringResource(R.string.run_archive_more), "archive-more") { limit += 50 }
            }
        }
    }
}
