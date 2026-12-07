package com.stepup.android.ui.screens.walk

import com.stepup.android.core.AndroidHost

/** 이 앱이 배터리 최적화(절전) 대상인가(main FreeRunStart.batteryRestricted 그대로) */
actual fun batteryRestricted(): Boolean =
    runCatching {
        val context = AndroidHost.app
        val pm = context.getSystemService(android.content.Context.POWER_SERVICE) as android.os.PowerManager
        pm.isIgnoringBatteryOptimizations(context.packageName).not()
    }.getOrDefault(false)
