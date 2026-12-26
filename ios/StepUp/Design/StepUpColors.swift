import SwiftUI
import UIKit

/// 통합안 색(안드로이드 `ui/components/StepUpUi.kt` 의 `DarkBlueUi` · `WhiteBlueUi`) — 값을 바꾸면 두 앱을 함께.
/// 테마는 기기 설정을 따른다(안드로이드 기본 `ThemeMode.SYSTEM` 과 같다). 화면 코드는 `StepUpColors.primary` 처럼 읽는다.
enum StepUpColors {
    static let background = pair(light: 0xFFF4F5FA, dark: 0xFF000000)
    static let card = pair(light: 0xFFFFFFFF, dark: 0xFF0F1829)
    static let elevated = pair(light: 0xFFFFFFFF, dark: 0xFF152036)
    static let fill = pair(light: 0xFFE9ECF2, dark: 0xFF172236)
    static let fillSecondary = pair(light: 0xFFF0F2F6, dark: 0xFF121C2E)
    static let label = pair(light: 0xFF10192C, dark: 0xFFF6F7FA)
    static let secondaryLabel = pair(light: 0xFF606A7B, dark: 0xFFA7AFBC)
    static let tertiaryLabel = pair(light: 0x99606A7B, dark: 0x80A7AFBC)
    static let onDisabled = pair(light: 0x99606A7B, dark: 0x80A7AFBC)
    static let separator = pair(light: 0xFFDFE3EB, dark: 0xFF20283D)
    static let primary = pair(light: 0xFF2458E9, dark: 0xFF3D74FA)
    static let primaryPressed = pair(light: 0xFF1D49C4, dark: 0xFF3A6AE6)
    static let onPrimary = pair(light: 0xFFFFFFFF, dark: 0xFFFFFFFF)
    static let accentText = pair(light: 0xFF2458E9, dark: 0xFF7DA2FF)
    static let segmentThumb = pair(light: 0xFF10192C, dark: 0xFFF6F7FA)
    static let segmentOn = pair(light: 0xFFFFFFFF, dark: 0xFF000000)
    static let live = pair(light: 0xFFB12A3E, dark: 0xFFFF8B9A)
    static let success = pair(light: 0xFF1E8E3E, dark: 0xFF32D74B)
    static let tabBar = pair(light: 0xF2FAFBFF, dark: 0xF208090B)
    static let mapBackground = pair(light: 0xFFECEEF1, dark: 0xFF0A0B0D)
    static let errorFill = pair(light: 0x1AB12A3E, dark: 0x29FF8B9A)
    static let sheetScrim = pair(light: 0x40000000, dark: 0x8C000000)
    static let handle = pair(light: 0x4D3C3C43, dark: 0x4DF6F7FA)
    /// 흰 테두리(2026-11-07) — 카드 · 회색 버튼 · 파란 주 버튼 · 사진
    static let rim = pair(light: 0x1A10192C, dark: 0x24FFFFFF)
    static let rimControl = pair(light: 0xFFFFFFFF, dark: 0x2EFFFFFF)
    static let rimPrimary = pair(light: 0x99FFFFFF, dark: 0x59FFFFFF)
    static let rimPhoto = pair(light: 0xE6FFFFFF, dark: 0xD9FFFFFF)

    /// 안드로이드 `Color(0xAARRGGBB)` 와 같은 값으로 밝게 · 어둡게 한 쌍
    static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(argb: dark) : UIColor(argb: light) })
    }
}

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255
        )
    }
}
