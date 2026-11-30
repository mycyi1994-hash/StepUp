package com.stepup.android.core

import android.app.LocaleManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import com.stepup.android.data.remote.AccessStatusRow
import com.stepup.android.push.PushService
import java.util.Locale

/*
 * 공용 화면(sharedUi)의 core 값에 안드로이드만의 일을 잇는 곳(2026-11-03 C8) — 화면 코드는 공용 AppLocale · InviteLinks · AccessGate 를 쓰고,
 * 액티비티 · 인텐트 · 설정 파일을 다루는 일만 여기 둔다(예전 app/core 의 같은 이름 함수들 그대로).
 */

/** 앱 언어 — 공용 [AppLocale] 의 값을 안드로이드에 적용한다 */
object AndroidLocale {
    /** 앱 시작 시 저장된 선택을 프로세스에 적용한다 */
    fun bootstrap(context: Context, saved: String) {
        AppLocale.bootstrap(saved)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) applyLanguageToProcess(context, AppLocale.tag)
        // 공용 화면 글자는 프로세스 기본 언어로 고른다 — 13+ 도 앱 언어로 맞춘다
        else setProcessLocale(AppLocale.tag)
    }

    /** 시스템이 기억하고 있는 값을 읽어 언어를 맞춘다 (API 33+ 전용) */
    fun syncFromSystem(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val locales = context.getSystemService(LocaleManager::class.java)?.applicationLocales
        AppLocale.bootstrap(locales?.takeIf { !it.isEmpty }?.get(0)?.language.orEmpty())
        setProcessLocale(AppLocale.tag)
    }

    /** 액티비티가 붙기 전 베이스 컨텍스트를 선택한 언어로 감싼다 (API 33 미만) */
    fun wrap(base: Context): Context {
        val tag = AppLocale.tag
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU || tag.isEmpty()) return base
        val config = Configuration(base.resources.configuration)
        val locale = Locale.forLanguageTag(tag)
        config.setLocale(locale)
        config.setLocales(LocaleList(locale))
        return base.createConfigurationContext(config)
    }
}

/**
 * 화면(MainActivity)이 받은 인텐트를 한 번만 읽는다 — 최근 앱 목록에서 다시 연 것이면 읽지 않고, 읽은 뒤에는
 * 링크 칸(알림 링크 · 주소 · 표)을 비워 같은 화면이 다시 읽지 않게 한다. [expectedToken] 은 이 설치의 표([LinkToken.of]) —
 * 못 읽었으면 null(링크 칸은 읽지 않고 주소만 읽는다). 규칙은 공용 [InviteLinks](trustsExtras · handleLinks).
 */
fun InviteLinks.handleOnce(intent: Intent?, expectedToken: String?) {
    intent ?: return
    if (launchedFromHistory(intent.flags)) return
    handle(intent, trustsExtras(intent.action, intent.categories, intent.getStringExtra(LinkToken.EXTRA), expectedToken))
    intent.removeExtra(PushService.EXTRA_LINK)
    intent.removeExtra("link")
    intent.removeExtra(LinkToken.EXTRA)
    if (intent.data != null) intent.data = null
}

/** 앱을 연 인텐트를 본다 — 알림의 링크 칸은 [trusted] 일 때만 읽는다(아니면 우리 주소만) */
fun InviteLinks.handle(intent: Intent?, trusted: Boolean) {
    intent ?: return
    handleLinks(
        intent.dataString,
        if (trusted) intent.getStringExtra(PushService.EXTRA_LINK) else null,
        if (trusted) intent.getStringExtra("link") else null,
    )
}

/** 접속 문 상태를 이 폰에 남긴다(설정 파일 stepup_access — 예전 AccessGate 와 같은 이름 · 같은 칸) */
object AndroidAccess {
    private const val FILE = "stepup_access"

    /** 앱이 켜질 때 — 마지막으로 안 상태를 먼저 보이고, 받은 상태를 남기게 잇는다 */
    fun load(context: Context) {
        val app = context.applicationContext
        val p = app.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        AccessGate.persist = { row, checked ->
            app.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit()
                .putString("mode", row.mode).putBoolean("granted", row.granted).putBoolean("checked", checked).apply()
        }
        // 로그인 화면이 로그인 직후 하는 일과 같다 — 푸시 주소 · 잔고 · 신발 · 남은 러닝 올리기
        AccessGate.afterGranted = {
            runCatching { ServiceLocator.pushRegistrar.syncInBackground() }
            runCatching { ServiceLocator.refreshEconomyInBackground() }
            runCatching { com.stepup.android.sync.SessionUploadWorker.schedule(app) }
        }
        val mode = p.getString("mode", null) ?: return
        // 예전 앱은 "checked" 를 적지 않았다 — 권한 값이 남아 있으면 받은 적이 있는 것으로 본다
        AccessGate.restore(AccessStatusRow(mode = mode, granted = p.getBoolean("granted", true)), p.getBoolean("checked", p.contains("granted")))
    }

    /** 로그아웃 · 다른 계정 — 앞 계정의 권한을 들고 있지 않게 */
    fun forget(context: Context) {
        AccessGate.forget()
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().remove("granted").remove("checked").apply()
    }
}

/**
 * 러닝에 필요한데 아직 허용되지 않은 권한(안드로이드 이름) — [api] 판 기준. 걸음(29+) · 알림(33+) · 위치(정확 · 대략 함께).
 * 공용 화면은 권한 창을 하나씩 띄우고, 이 목록은 판별 규칙 검사(StepPermissionsTest)가 본다.
 */
fun com.stepup.android.ui.StepPermissions.requiredPermissions(api: Int, granted: (String) -> Boolean): Array<String> {
    val needed = mutableListOf<String>()
    if (api >= Build.VERSION_CODES.Q && !granted(android.Manifest.permission.ACTIVITY_RECOGNITION)) {
        needed += android.Manifest.permission.ACTIVITY_RECOGNITION
    }
    if (api >= Build.VERSION_CODES.TIRAMISU && !granted(android.Manifest.permission.POST_NOTIFICATIONS)) {
        needed += android.Manifest.permission.POST_NOTIFICATIONS
    }
    if (!granted(android.Manifest.permission.ACCESS_FINE_LOCATION) && !granted(android.Manifest.permission.ACCESS_COARSE_LOCATION)) {
        // Android 12+ may ignore FINE by itself. Respect an existing approximate grant.
        needed += android.Manifest.permission.ACCESS_FINE_LOCATION
        needed += android.Manifest.permission.ACCESS_COARSE_LOCATION
    }
    return needed.toTypedArray()
}

/**
 * 함께 뛰기 출발 순간에 꼭 있어야 하는 권한 — 걸음 · 위치. 알림 권한은 뺀다: 출발 순간에 권한 창이 뜨면 답할 때까지 러닝이
 * 늦게 켜진다(2026-11-18 점검 — 알림은 대기실에서 준비할 때 묻는다).
 */
fun com.stepup.android.ui.StepPermissions.startPermissions(api: Int, granted: (String) -> Boolean): Array<String> =
    requiredPermissions(api, granted).filter { it != android.Manifest.permission.POST_NOTIFICATIONS }.toTypedArray()
