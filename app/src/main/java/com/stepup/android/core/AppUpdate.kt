package com.stepup.android.core

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.core.net.toUri

/** 업데이트하러(main UpdateRequiredScreen.openUpdate 그대로) — 테스트 APK 는 앱 안 새 빌드 받기, 아니면 Google Play 의 이 앱(Play 앱이 없으면 웹) */
object AppUpdate {
    fun open(context: Context) {
        if (TestUpdates.requestUpdate(context)) return
        openStoreListing(context)
    }

    /** Google Play 의 이 앱 쪽 — Play 앱이 있으면 그 앱으로, 없으면 브라우저로 */
    fun openStoreListing(context: Context) {
        val id = com.stepup.android.BuildConfig.APPLICATION_ID
        val web = com.stepup.android.ui.screens.splash.storeWebUrl(id)
        val market = Intent(Intent.ACTION_VIEW, "market://details?id=$id".toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(market)
        } catch (_: ActivityNotFoundException) {
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, web.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        } catch (_: SecurityException) {
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, web.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }
}
