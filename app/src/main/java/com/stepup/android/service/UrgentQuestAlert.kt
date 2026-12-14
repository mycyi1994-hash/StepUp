package com.stepup.android.service

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.stepup.android.MainActivity
import com.stepup.android.R
import com.stepup.android.domain.UrgentQuest

/**
 * 긴급 퀘스트 출발 알람(서버 0146 — 사용자 "알람 주는 거 매우 좋아").
 *
 * 참여하면 이 폰에 출발 시각 알람을 맞춘다. 그 시각에 앱이 앞에 없거나 · 화면이 꺼져 있으면 소리 나는 알림을 띄운다 —
 * 뒤에 있는 앱은 위치 러닝을 켤 수 없으므로(안드로이드 12+) 눌러서 앱을 열면 UrgentQuestStartHost 가 늦은 출발 창 안에서 러닝을 켠다.
 * 서버도 출발 때 이 폰이 30초 넘게 조용하면 푸시(QUEST_START)를 보낸다 — 둘은 같은 꼬리표 `quest` · 번호 0 이라 겹치지 않고
 * 나중 것이 앞의 것을 바꾼다(서버 push-send 가 링크 `quest` 에 꼬리표를 단다). 늦은 출발 창이 끝나면 저절로 사라진다.
 * 정확한 알람 권한은 묻지 않는다 — 있으면 정확히, 없으면 안드로이드가 허락하는 가장 가까운 때(조금 늦을 수 있다 · 푸시가 함께 간다).
 */
object UrgentQuestAlert {
    const val CHANNEL_ID = "urgent_quest"
    const val TAG = "quest"
    private const val ID = 0
    private const val ACTION = "com.stepup.android.URGENT_QUEST_START"
    private const val EXTRA_ID = "quest"
    private const val EXTRA_LATE = "late_until"

    /** 참여한 퀘스트의 출발 시각(이 폰 시계)에 알람 — 다시 맞추면 앞의 것을 바꾼다 */
    fun schedule(context: Context, quest: UrgentQuest) {
        if (!quest.isJoined) return
        val at = quest.startLocal
        if (at <= System.currentTimeMillis()) return
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val pi = pending(context, quest.id, quest.lateUntilLocal)
        runCatching {
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
            if (exact) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    /** 참여를 취소했다 · 계정이 바뀌었다 — 알람 · 알림을 거둔다 */
    fun cancel(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        runCatching { alarms?.cancel(pending(context, 0L, 0L)) }
        dismiss(context)
    }

    /** 러닝이 켜졌다 · 앱을 열었다 — 띄운 출발 알림(과 같은 꼬리표의 서버 푸시)을 거둔다 */
    fun dismiss(context: Context) {
        runCatching { NotificationManagerCompat.from(context).cancel(TAG, ID) }
    }

    private fun pending(context: Context, id: Long, lateUntil: Long): PendingIntent {
        val intent = Intent(context, UrgentQuestAlarmReceiver::class.java).setAction(ACTION)
            .putExtra(EXTRA_ID, id).putExtra(EXTRA_LATE, lateUntil)
        return PendingIntent.getBroadcast(context, 0x5A17, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** 알람이 울렸다 — 앱이 앞에 있거나 이미 달리는 중이면 띄우지 않는다(화면이 출발을 보인다) */
    internal fun fire(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val lateUntil = intent.getLongExtra(EXTRA_LATE, 0L)
        val now = System.currentTimeMillis()
        if (lateUntil in 1..now) return
        // 그사이 참여를 취소했다(다른 기기 · 서버 답) — 앱이 아는 같은 퀘스트에 참여하지 않았으면 띄우지 않는다
        val id = intent.getLongExtra(EXTRA_ID, 0L)
        if (com.stepup.android.data.repo.UrgentQuestStore.quest?.let { it.id == id && !it.isJoined } == true) return
        if (CrewStartAlert.appInForeground || WalkSessionService.state.value.isActive) return
        post(context, (if (lateUntil > now) lateUntil - now else 10 * 60_000L).coerceAtLeast(30_000L))
    }

    private fun post(context: Context, timeoutMs: Long) {
        val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (!allowed) return
        createChannel(context)
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("link", TAG)
        }
        // 우리 알림이라는 표(LinkToken — 표가 없는 링크 칸은 앱이 읽지 않는다)
        com.stepup.android.core.LinkToken.stamp(context, open)
        val content = PendingIntent.getActivity(context, 0x5A18, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_walk)
            .setContentTitle(context.getString(R.string.uq_alert_start_title))
            .setContentText(context.getString(R.string.uq_alert_start_body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setTimeoutAfter(timeoutMs)
            .setContentIntent(content)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(TAG, ID, n)
        } catch (_: SecurityException) {
            // 그사이 알림 권한을 거뒀다
        }
    }

    private fun createChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, context.getString(R.string.uq_channel), NotificationManager.IMPORTANCE_HIGH)
                .apply { lockscreenVisibility = Notification.VISIBILITY_PUBLIC },
        )
    }
}

/** 출발 알람을 받는다(매니페스트에 내보내지 않은 받는 곳) */
class UrgentQuestAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        UrgentQuestAlert.fire(context.applicationContext, intent)
    }
}
