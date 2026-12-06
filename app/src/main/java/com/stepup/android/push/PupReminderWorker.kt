package com.stepup.android.push

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.stepup.android.MainActivity
import com.stepup.android.R
import com.stepup.android.core.ServiceLocator
import com.stepup.android.domain.PupReminder
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.flow.first

/**
 * 스댕이 키우기 기기 알림(기획서 17장 · 25.5) — 서버 푸시가 아니다. 기본 꺼짐, 켠 사람만(UserPrefs.pupNotify).
 * 12:30 공이 2개 이상 쌓였으면 · 19:30 오늘 받을 것이 남았으면 한 번씩, 하루 2번까지, 21:00 ~ 08:00 은 보내지 않는다.
 * 받을 것이 없으면 울리지 않는다. 알림 글에 스댕이 이름은 넣지 않는다(잠금 화면).
 * 한 번 돌면 다음 차례(가장 가까운 12:30 · 19:30)를 다시 건다 — 하루 주기 일은 늦게 깨면 시각이 밀린다.
 */
class PupReminderWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        var keep = true
        try {
            keep = remind()
        } finally {
            if (keep) schedule(applicationContext)
        }
        return Result.success()
    }

    /** false 면 꺼졌다 — 다음 차례를 걸지 않는다 */
    private suspend fun remind(): Boolean {
        ServiceLocator.init(applicationContext)
        val owner = runCatching { ServiceLocator.sessionHolder.recordingOwner() }.getOrNull() ?: return false
        if (ServiceLocator.userPrefs.pupNotify(owner) != true) return false
        if (runCatching { !ServiceLocator.userPrefs.notifyPrefs.first().push }.getOrDefault(false)) return true
        val now = LocalTime.now()
        if (PupReminder.quietHour(now.hour)) return true
        val repo = ServiceLocator.pup
        if (runCatching { ServiceLocator.sessionHolder.isSignedIn() }.getOrDefault(false)) {
            runCatching { kotlinx.coroutines.withTimeoutOrNull(15_000) { repo.refresh() } }
        }
        val sent = sentToday(applicationContext)
        val due = PupReminder.due(repo.economy.value, now.hour, now.minute, sent) ?: return true
        if (show(applicationContext, due)) markSent(applicationContext, due)
        return true
    }

    companion object {
        private const val WORK_NAME = "pup-reminder"
        const val CHANNEL_ID = "pup_daily"
        private const val STORE = "pup_reminder"

        /** 다음 12:30 · 19:30 에 한 번 — 켤 때 · 키우기 방에 들어올 때 · 돌고 나서 부른다 */
        fun schedule(context: Context) {
            val now = LocalTime.now()
            val (_, minutes) = PupReminder.next(now.hour, now.minute)
            val delayMs = minutes * 60_000L - now.second * 1000L
            val request = OneTimeWorkRequestBuilder<PupReminderWorker>()
                .setInitialDelay(delayMs.coerceAtLeast(60_000L), TimeUnit.MILLISECONDS)
                .build()
            runCatching { WorkManager.getInstance(context).enqueueUniqueWork(WORK_NAME, ExistingWorkPolicy.REPLACE, request) }
        }

        fun cancel(context: Context) {
            runCatching { WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME) }
        }

        fun createChannel(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, context.getString(R.string.pup_notify_setting_t), NotificationManager.IMPORTANCE_DEFAULT),
            )
        }

        private fun prefs(context: Context) = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)

        internal fun sentToday(context: Context): Set<PupReminder> {
            val p = prefs(context)
            if (p.getString("day", null) != LocalDate.now().toString()) return emptySet()
            return p.getStringSet("sent", emptySet()).orEmpty().mapNotNull { n -> PupReminder.entries.firstOrNull { it.name == n } }.toSet()
        }

        private fun markSent(context: Context, r: PupReminder) {
            val set = sentToday(context).map { it.name }.toSet() + r.name
            prefs(context).edit().putString("day", LocalDate.now().toString()).putStringSet("sent", set).apply()
        }

        private fun show(context: Context, r: PupReminder): Boolean {
            val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
            if (!allowed) return false
            createChannel(context)
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            com.stepup.android.core.LinkToken.stamp(context, intent)
            val pending = PendingIntent.getActivity(context, WORK_NAME.hashCode(), intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val body = context.getString(if (r == PupReminder.PILE) R.string.pup_push_pile else R.string.pup_push_evening)
            val n = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_walk)
                .setContentTitle(context.getString(R.string.app_name))
                .setContentText(body)
                .setAutoCancel(true)
                .setContentIntent(pending)
                .build()
            return runCatching { NotificationManagerCompat.from(context).notify(WORK_NAME.hashCode(), n) }.isSuccess
        }
    }
}
