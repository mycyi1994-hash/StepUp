package com.stepup.android.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

/**
 * 화면 테마 — 사용자가 고른다.
 *
 * 기기 설정을 따르는 것이 기본이다. 다만 따로 고른 사람도 있다 — 기기는
 * 다크인데 러닝 앱만 밝게 쓰고 싶거나, 그 반대이거나.
 */
enum class ThemeMode {
    /** 기기 설정을 따른다 */
    SYSTEM,

    /** 흰 바탕 */
    LIGHT,

    /** 검은 바탕 */
    DARK;

    /** @param systemDark 기기가 지금 다크인지 */
    fun isDark(systemDark: Boolean): Boolean = when (this) {
        SYSTEM -> systemDark
        LIGHT -> false
        DARK -> true
    }

    companion object {
        /**
         * 저장된 이름을 테마로. 아직 고른 적이 없으면 **기기 설정을 따른다** — UI 최종 통합안(2026-10-25)의 두 벌
         * (다크블루 / 화이트블루)이 시스템 다크 모드를 따라 바뀐다. 2026-10-21 부터 이날까지는 밝게가 기본이었다.
         * 한 번 고른 사람(밝게 · 어둡게 · 기기 설정)은 그 값이 그대로 남는다.
         */
        fun of(name: String?): ThemeMode =
            entries.firstOrNull { it.name == name } ?: SYSTEM
    }
}

private fun schemeOf(p: StepUpPalette) = if (p.dark) {
    darkColorScheme(
        primary = p.volt,
        onPrimary = p.onVolt,
        primaryContainer = p.carbonHigh,
        onPrimaryContainer = p.voltSoft,
        secondary = p.voltSoft,
        onSecondary = p.onVolt,
        secondaryContainer = p.carbonHigh,
        onSecondaryContainer = p.snow,
        tertiary = p.volt,
        onTertiary = p.onVolt,
        background = p.night,
        onBackground = p.snow,
        surface = p.carbon,
        onSurface = p.snow,
        surfaceVariant = p.carbonHigh,
        onSurfaceVariant = p.silver,
        surfaceContainer = p.carbon,
        surfaceContainerHigh = p.carbonHigh,
        surfaceContainerHighest = p.carbonHigh,
        error = p.alert,
        onError = p.onVolt,
        outline = p.edge,
        outlineVariant = p.hairline, // 구분선 — 흰 테두리(edge)와 따로 예전 값
        scrim = p.night,
    )
} else {
    lightColorScheme(
        primary = p.volt,
        onPrimary = p.onVolt,
        primaryContainer = p.carbonHigh,
        onPrimaryContainer = p.voltDeep,
        secondary = p.voltSoft,
        onSecondary = p.onVolt,
        secondaryContainer = p.carbonHigh,
        onSecondaryContainer = p.snow,
        tertiary = p.volt,
        onTertiary = p.onVolt,
        background = p.night,
        onBackground = p.snow,
        surface = p.carbon,
        onSurface = p.snow,
        surfaceVariant = p.carbonHigh,
        onSurfaceVariant = p.silver,
        surfaceContainer = p.carbon,
        surfaceContainerHigh = p.carbonHigh,
        surfaceContainerHighest = p.carbonHigh,
        error = p.alert,
        onError = p.onVolt,
        outline = p.edge,
        outlineVariant = p.hairline, // 구분선 — 흰 테두리(edge)와 따로 예전 값
        scrim = p.snow,
    )
}

/**
 * 고른 테마의 팔레트를 꽂고 화면을 그린다.
 *
 * 팔레트를 [content] 보다 **먼저** 꽂는 것이 중요하다. 나중에 꽂으면 테마를
 * 바꾼 첫 프레임이 옛 색으로 한 번 그려졌다가 바뀌어, 눈에 깜빡임으로 남는다.
 */
@Composable
fun StepUpTheme(mode: ThemeMode = ThemeMode.SYSTEM, content: @Composable () -> Unit) {
    val palette = if (mode.isDark(isSystemInDarkTheme())) DarkPalette else LightPalette
    applyPalette(palette)
    applyFonts()
    ProvidePlatformResources {
        MaterialTheme(
            colorScheme = schemeOf(palette),
            typography = stepUpTypography(),
            shapes = StepUpShapes,
            content = content,
        )
    }
}

/**
 * 화면 글자 · 그림(Compose 리소스)이 고를 언어 · 밤낮 · 밀도 — 기기마다. 안드로이드는 화면의 설정(LocalConfiguration)을 따른다
 * (예전 안드로이드 stringResource 와 같다 — 앱 언어 · 검사가 넣은 언어). iOS 는 기본값 그대로.
 */
@Composable
expect fun ProvidePlatformResources(content: @Composable () -> Unit)
