package com.stepup.android.ui.components

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.WindowManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.platform.LocalView

/*
 * 키보드가 열릴 때 창을 밀어 올리지 않는다(2026-12-02 — 크루 채팅 입력칸이 화면 맨 위로 튀고 대화가 사라지던 것).
 *
 * MainActivity 는 windowSoftInputMode 를 적지 않아 시스템이 "밀어 올리기"(adjustPan)를 고른다. 그러면 키보드가 열릴 때 창 전체가
 * 키보드 높이만큼 위로 밀리고, 화면의 imePadding 도 같은 높이를 한 번 더 비운다 — 바닥에 붙은 입력칸이 두 배로 올라가 머리 바로 밑까지
 * 가고, 그 사이 대화 목록(weight 1)은 높이가 0 이 된다. 이 화면이 보이는 동안만 "줄이기"(adjustResize)로 바꿔 창은 그대로 두고
 * imePadding 하나로만 비운다. 나가면 앞의 값으로 돌린다 — imePadding 이 없는 다른 화면은 예전처럼 밀어 올린다.
 */
@Composable
fun ResizeForKeyboard() {
    val view = LocalView.current
    DisposableEffect(view) {
        val window = view.context.activity()?.window
        if (window == null) {
            onDispose { }
        } else {
            val before = window.attributes.softInputMode
            window.setSoftInputMode(adjustResizeOf(before))
            onDispose { window.setSoftInputMode(before) }
        }
    }
}

/** 키보드 상태 칸(state)은 그대로 두고 조절 칸(adjust)만 adjustResize 로 */
@Suppress("DEPRECATION")
internal fun adjustResizeOf(mode: Int): Int =
    (mode and WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST.inv()) or WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}
