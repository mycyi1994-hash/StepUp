package com.stepup.android.ui.screens.rewards

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import com.stepup.android.core.AndroidHost
import com.stepup.android.domain.WalletApp

/**
 * 지갑 앱을 연다 — 앱 안 브라우저로 바로 여는 링크가 있으면 그것, 없으면(Rabby) 연결 페이지 주소를 복사하고 앱을 연다.
 * 앱이 없으면 플레이 스토어로.
 *
 * 연결 페이지 주소에는 일회용 확인 번호가 들어 있다(2026-11-22 보안 점검) — 바로 여는 링크는 그 지갑 앱에만 보내고(패키지를 정한다 —
 * okx:// · 같은 주소를 받겠다는 다른 앱이 가로채지 않게, 그 앱이 없으면 플레이 스토어로), 복사한 링크는 민감한 값으로 표시한다
 * (클립보드 미리보기 · 기록에 보이지 않게).
 */
actual fun openWallet(app: WalletApp, page: String): WalletPickPhase {
    val context: Context = AndroidHost.app
    fun view(url: String, pkg: String? = null): Boolean = try {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (pkg != null) intent.setPackage(pkg)
        context.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
    fun store(): WalletPickPhase {
        app.storeUrl()?.let { view(it) }
        return WalletPickPhase.Pick
    }
    val pkg = app.packageName ?: return WalletPickPhase.Failed
    val direct = app.openUrl(page)
    if (direct != null) return if (view(direct, pkg)) WalletPickPhase.Opened else store()
    val launch = context.packageManager.getLaunchIntentForPackage(pkg) ?: return store()
    (context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager)
        ?.setPrimaryClip(sensitiveClip(page))
    return try {
        context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        WalletPickPhase.Copied
    } catch (_: ActivityNotFoundException) {
        store()
    }
}

/** 클립보드에 넣을 민감한 글(연결 링크) — 안드로이드 13+ 는 미리보기에서 가린다, 그 아래는 같은 이름의 값을 읽는 키보드 · 기기가 가린다 */
private fun sensitiveClip(text: String): ClipData = ClipData.newPlainText("STEPUP", text).apply {
    description.extras = PersistableBundle().apply {
        putBoolean(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) ClipDescription.EXTRA_IS_SENSITIVE else "android.content.extra.IS_SENSITIVE",
            true,
        )
    }
}
