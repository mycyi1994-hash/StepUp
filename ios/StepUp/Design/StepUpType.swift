import SwiftUI

/// 글꼴 — Paperlogy(한글 · 글) · Saira Condensed SemiBold(큰 숫자). 파일은 Resources/Fonts(안드로이드 res/font 와 같은 파일),
/// 등록은 Info.plist 의 UIAppFonts. 굵기는 안드로이드 `StepUpSans` 와 같게 짝짓는다(SemiBold → 5Medium · Bold → 6SemiBold …).
enum StepUpFont {
    enum Weight {
        case regular, medium, semibold, bold, extraBold, black

        /// 안드로이드 theme/Type.kt 의 FontWeight → 파일
        var paperlogy: String {
            switch self {
            case .regular: return "Paperlogy-4Regular"
            case .medium, .semibold: return "Paperlogy-5Medium"
            case .bold: return "Paperlogy-6SemiBold"
            case .extraBold: return "Paperlogy-7Bold"
            case .black: return "Paperlogy-8ExtraBold"
            }
        }
    }

    /// 숫자 글꼴은 한 굵기 파일뿐 — 어느 굵기로 불러도 같은 파일(가짜 굵게를 만들지 않는다)
    static let numbers = "SairaCondensed-SemiBold"

    static func sans(_ size: CGFloat, _ weight: Weight, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(weight.paperlogy, size: size, relativeTo: style)
    }

    static func number(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom(numbers, size: size, relativeTo: style).monospacedDigit()
    }
}

/// 글자 단계 하나 — 크기 · 굵기 · 자간(em) · 줄 높이(배수)
struct StepUpTextStyle {
    let size: CGFloat
    let weight: StepUpFont.Weight
    let trackingEm: CGFloat
    let lineHeight: CGFloat
    let isNumber: Bool
    let italic: Bool

    var font: Font {
        let base = isNumber ? StepUpFont.number(size) : StepUpFont.sans(size, weight)
        return italic ? base.italic() : base
    }

    static func kr(_ size: CGFloat, _ weight: StepUpFont.Weight, _ tracking: CGFloat, _ height: CGFloat = 1.4, italic: Bool = false) -> StepUpTextStyle {
        StepUpTextStyle(size: size, weight: weight, trackingEm: tracking, lineHeight: height, isNumber: false, italic: italic)
    }

    static func num(_ size: CGFloat) -> StepUpTextStyle {
        StepUpTextStyle(size: size, weight: .bold, trackingEm: 0, lineHeight: 0.95, isNumber: true, italic: false)
    }
}

/// 통합안 글자 단계(안드로이드 `StepUpUiTypeScale`, tokens.json type) — 값을 바꾸면 두 앱을 함께
enum StepUpType {
    static let largeTitle = StepUpTextStyle.kr(34, .extraBold, -0.045, 1.15)
    static let navTitle = StepUpTextStyle.kr(17, .bold, -0.04)
    static let section = StepUpTextStyle.kr(20, .extraBold, -0.035)
    static let rowTitle = StepUpTextStyle.kr(16.5, .bold, -0.03)
    static let rowSubtitle = StepUpTextStyle.kr(13.5, .regular, -0.03)
    static let body = StepUpTextStyle.kr(16, .regular, -0.025)
    static let caption = StepUpTextStyle.kr(13, .regular, -0.03)
    static let button = StepUpTextStyle.kr(17, .bold, -0.04)
    static let smallButton = StepUpTextStyle.kr(14, .bold, -0.03)
    static let segment = StepUpTextStyle.kr(14, .semibold, -0.04)
    static let tabLabel = StepUpTextStyle.kr(10.5, .semibold, -0.02, 1.2)
    static let liveCaption = StepUpTextStyle.kr(13.5, .extraBold, 0.01, italic: true)
    static let unit = StepUpTextStyle.kr(12, .semibold, -0.02, 1.2)
    static let numberHero = StepUpTextStyle.num(132)
    static let numberPoster = StepUpTextStyle.num(104)
    static let numberLarge = StepUpTextStyle.num(88)
    static let numberStat = StepUpTextStyle.num(34)
    static let numberRow = StepUpTextStyle.num(26)
    static let numberCard = StepUpTextStyle.num(40)
}

/// 화면 여백 · 크기(안드로이드 `StepUpUi.Gutter` …)
enum StepUpMetrics {
    static let gutter: CGFloat = 16
    static let titleGutter: CGFloat = 20
    static let rowMinHeight: CGFloat = 64
    static let buttonHeight: CGFloat = 54
    /// 큰 주 버튼(러닝 시작 · 이 신발로 출발 · 수리 · 출발 확인 — 안드로이드 `StepUpUi.LargeButtonHeight`)
    static let largeButtonHeight: CGFloat = 66
    static let smallButtonHeight: CGFloat = 32
    static let posterRadius: CGFloat = 24
    static let groupedRadius: CGFloat = 16
    static let fieldRadius: CGFloat = 14
    static let sheetRadius: CGFloat = 28
    static let rimWidth: CGFloat = 1
    static let photoRimWidth: CGFloat = 1.5
}

extension View {
    /// 글자 단계 입히기 — 자간은 em × 크기, 줄 높이는 배수에서 글꼴 기본 줄 간격을 뺀 만큼
    func stepUpText(_ style: StepUpTextStyle) -> some View {
        font(style.font)
            .tracking(style.trackingEm * style.size)
            .lineSpacing(max(0, (style.lineHeight - 1.2) * style.size))
    }
}
