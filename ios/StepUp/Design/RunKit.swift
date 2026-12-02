import SwiftUI

// 안드로이드 화면 코드를 한 줄씩 옮길 때 쓰는 부품 — `ui/components/RunStyle.kt` · `StepUpUi.kt` 의 같은 이름 · 같은 값.
// dp → pt 1:1, sp → pt 1:1. 색은 밝게 · 어둡게 한 쌍(StepUpColors.pair).

/// 러닝 화면 색(안드로이드 `NavyRunTone` · `LightRunTone`)
enum RunTone {
    static let screen = StepUpColors.pair(light: 0xFFF2F2F7, dark: 0xFF000000)
    static let panel = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let panelEdge = StepUpColors.pair(light: 0x1A10192C, dark: 0x24FFFFFF)
    static let inset = StepUpColors.pair(light: 0xFFEFEFF4, dark: 0xFF151C2D)
    static let text = StepUpColors.pair(light: 0xFF000000, dark: 0xFFFFFFFF)
    static let label = StepUpColors.pair(light: 0xFF848489, dark: 0xFF969CAA)
    static let muted = StepUpColors.pair(light: 0xFF9C9CA2, dark: 0xFF6E7586)
    static let cobalt = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF2F6BFF)
    static let cobaltText = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let secondaryFace = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF202736)
    static let secondaryInk = StepUpColors.pair(light: 0xFF000000, dark: 0xFFFFFFFF)
    static let dangerText = StepUpColors.pair(light: 0xFFFF3B30, dark: 0xFFFF453A)
    static let disabledFace = StepUpColors.pair(light: 0xFFE8E8ED, dark: 0xFF141A27)
    static let disabledInk = StepUpColors.pair(light: 0xFFA9A9AE, dark: 0xFF5D6371)
    static let divider = StepUpColors.pair(light: 0x293C3C43, dark: 0x17FFFFFF)
    static let track = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF222A3D)
    static let sheet = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let handle = StepUpColors.pair(light: 0x4D3C3C43, dark: 0x4DE2E8F5)
    static let chipInk = StepUpColors.pair(light: 0xFF3C3C43, dark: 0xFFE2E8F5)
    static let warnFace = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let warnIcon = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let errorFace = StepUpColors.pair(light: 0xFFFFECEB, dark: 0xFF2A1219)
    static let errorIcon = StepUpColors.pair(light: 0xFFFF3B30, dark: 0xFFFF453A)

    static let gutter: CGFloat = 16
    static let cardRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 28
    static let gap: CGFloat = 12
}

extension View {
    /// 머티리얼 `Text` 기본(bodyLarge — 줄 높이 1.375em · 자간 −0.025em)에 크기 · 굵기만 바꾼 글자(안드로이드 `Text(fontSize = , fontWeight = )`)
    func ktext(_ size: CGFloat, _ weight: StepUpFont.Weight = .regular, line: CGFloat? = nil, tracking: CGFloat = -0.025) -> some View {
        let height = line ?? size * 1.375
        return font(StepUpFont.sans(size, weight))
            .tracking(tracking * size)
            .lineSpacing(max(0, height - size * 1.2))
    }

    /// 안드로이드 `runTextStyle(size, color, weight, height)` — 13 이하는 자간 −0.02em, 그 위는 −0.03em
    func runText(_ size: CGFloat, _ weight: StepUpFont.Weight = .regular, height: CGFloat = 1.4) -> some View {
        font(StepUpFont.sans(size, weight))
            .tracking((size <= 13 ? -0.02 : -0.03) * size)
            .lineSpacing(max(0, (height - 1.2) * size))
    }

    /// 안드로이드 `runNumberStyle` · 숫자 글꼴(Saira Condensed)
    func runNumber(_ size: CGFloat) -> some View {
        font(StepUpFont.number(size)).tracking(0)
    }
}

/// 둘레 선 종류(안드로이드 `RimKind`)
enum RimKind {
    case surface, control, primary, photo, glass

    var color: Color {
        switch self {
        case .surface: return StepUpColors.rim
        case .control: return StepUpColors.rimControl
        case .primary: return StepUpColors.rimPrimary
        case .photo: return StepUpColors.rimPhoto
        case .glass: return StepUpColors.pair(light: 0x80FFFFFF, dark: 0x80FFFFFF)
        }
    }

    var width: CGFloat { self == .primary || self == .photo ? StepUpMetrics.photoRimWidth : StepUpMetrics.rimWidth }
}

/// 흰 테두리(안드로이드 `Modifier.stepUpRim`) — 밝은 테마의 파란 버튼 · 사진은 안쪽으로 들여 그린다
private struct StepUpRim<S: InsettableShape>: ViewModifier {
    let shape: S
    let kind: RimKind
    var enabled = true
    var darkOnly = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let inset: CGFloat = dark ? 0 : (kind == .primary ? 2 : (kind == .photo ? 1.5 : 0))
        content.overlay {
            if enabled && (!darkOnly || dark) {
                shape.inset(by: inset + kind.width / 2).stroke(kind.color, lineWidth: kind.width)
            }
        }
    }
}

extension View {
    func stepUpRim<S: InsettableShape>(_ shape: S, _ kind: RimKind, enabled: Bool = true, darkOnly: Bool = false) -> some View {
        modifier(StepUpRim(shape: shape, kind: kind, enabled: enabled, darkOnly: darkOnly))
    }
}

/// 시트 면(안드로이드 `RunSheetPanel`) — 위 모서리 28 · 손잡이 36×5 · 오른쪽 위 닫기(30 원). 시트는 `.presentationBackground` 로 이 면을 쓴다
struct RunSheetPanel<Content: View>: View {
    var onClose: (() -> Void)?
    var closeTag = "run-sheet-close"
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3).fill(RunTone.handle).frame(width: 36, height: 5)
                Spacer().frame(height: 18)
                content()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            if let onClose {
                Button(action: onClose) {
                    ZStack {
                        Circle().fill(StepUpColors.fill).frame(width: 30, height: 30)
                        Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(RunTone.label)
                    }
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
                }
                .padding(.top, 10)
                .padding(.trailing, 10)
                .accessibilityLabel(L("common_close"))
                .accessibilityIdentifier(closeTag)
            }
        }
        .background(RunTone.sheet.ignoresSafeArea())
    }
}

extension View {
    /// 안드로이드 `RunSheet` 처럼 — 내용 높이만큼 올라오는 시트, 면은 RunTone.sheet · 위 모서리 28, 시스템 손잡이 없음
    func runSheetChrome() -> some View {
        presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(RunTone.sheetRadius)
            .presentationBackground(RunTone.sheet)
    }
}

/// 가운데 창의 면(안드로이드 `RunDialogPanel`) — 양옆 28 · 최대 460 · 모서리 24 · 안쪽 20/24
struct RunDialogPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0, content: content)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(RunTone.sheet))
            .padding(.horizontal, 28)
    }
}

/// 가운데 창 겹(안드로이드 `Dialog`) — 어둡게 덮고 가운데 창. 바깥을 누르면 [onDismiss]
struct CenterDialog<Content: View>: View {
    let onDismiss: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            StepUpColors.sheetScrim.ignoresSafeArea()
                .onTapGesture { onDismiss?() }
                .accessibilityHidden(true)
            content()
        }
        .transition(.opacity)
    }
}

enum RunNoticeKind { case info, warn, error }

/// 안내 띠(안드로이드 `RunNotice`) — 아이콘 22 · 제목 15 굵게 · 설명 13 · 오른쪽 작은 버튼
struct RunNotice: View {
    let title: String
    var detail: String?
    var kind: RunNoticeKind = .info
    var action: String?
    var onAction: (() -> Void)?
    var systemImage: String?

    var body: some View {
        let face: Color = kind == .error ? RunTone.errorFace : (kind == .warn ? RunTone.warnFace : RunTone.panel)
        let tint: Color = kind == .error ? RunTone.errorIcon : (kind == .warn ? RunTone.warnIcon : RunTone.cobaltText)
        HStack(spacing: 0) {
            Image(systemName: systemImage ?? (kind == .info ? "info.circle" : "exclamationmark.circle"))
                .font(.system(size: 19))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).runText(15, .bold).foregroundStyle(kind == .error ? RunTone.errorIcon : RunTone.text)
                if let detail {
                    Text(detail).runText(13).foregroundStyle(kind == .error ? RunTone.errorIcon.opacity(0.85) : RunTone.label)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let action, let onAction {
                Spacer().frame(width: 8)
                SmallButton(title: action, action: onAction)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: RunTone.cardRadius).fill(face))
    }
}

/// 작은 버튼(안드로이드 `SmallButton`) — 회색 알약 32 · 14 굵게
struct SmallButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.label)
                .padding(.horizontal, 14)
                .frame(minHeight: StepUpMetrics.smallButtonHeight)
                .background(Capsule().fill(StepUpColors.fill))
                .stepUpRim(Capsule(), .control)
        }
        .buttonStyle(PressScale())
    }
}

/// 가는 선(안드로이드 `RunDivider`)
struct RunDivider: View {
    var body: some View { Rectangle().fill(RunTone.divider).frame(height: 1) }
}

/// 둥근 막대 — 바탕 [track] 위에 [fill] 몫
struct RoundBar: View {
    let fraction: Double
    let fill: AnyShapeStyle
    var track: Color = StepUpColors.fill
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                let f = min(1, max(0, fraction))
                if f > 0 { Capsule().fill(fill).frame(width: proxy.size.width * f) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// 안드로이드 drawable-nodpi 그림(Resources/Run · Shoes · Items 의 webp · png)
struct BundleArt: View {
    let name: String
    var mode: ContentMode = .fit

    var body: some View {
        if let image = BundleImage.named(name) ?? UIImage(named: name) {
            Image(uiImage: image).resizable().aspectRatio(contentMode: mode)
        } else {
            Color.clear
        }
    }
}

/// 보이는 조각 잇기(안드로이드 `TextJoin.kt`) — 한 · 영 ", " · 일 「、」 · 중 「，」, 문장은 `cj_sentence_sep`
enum TextJoin {
    static var shownSep: String {
        switch Locale.current.language.languageCode?.identifier {
        case "ja": return "、"
        case "zh": return "，"
        default: return ", "
        }
    }

    static func shown(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: shownSep)
    }

    /// 앞 문장 끝의 마침표는 구분이 대신한다
    static func sentences(_ parts: [String?]) -> String {
        let list = parts.compactMap { $0 }.filter { !$0.isEmpty }
        let sep = L("cj_sentence_sep")
        return list.enumerated().map { index, part -> String in
            guard index < list.count - 1 else { return part }
            var trimmed = part
            while let last = trimmed.last, last == "." || last == "。" { trimmed.removeLast() }
            return trimmed
        }.joined(separator: sep)
    }
}

/// 시트 · 창의 글(안드로이드 `RunSheetText`) — 왼쪽 정렬 제목 24 · 800(오른쪽 위 ✕ 자리 40 비움) · 본문 15 · 짧은 덧말 13.5
struct RunSheetText: View {
    let title: String
    var body_: String? = nil
    var note: String? = nil

    init(_ title: String, body: String? = nil, note: String? = nil) {
        self.title = title
        self.body_ = body
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).runText(24, .extraBold, height: 1.3).tracking(-0.96).foregroundStyle(RunTone.text)
                .padding(.trailing, 40)
                .accessibilityAddTraits(.isHeader)
            if let body_ {
                Text(body_).runText(15, .regular, height: 1.45).foregroundStyle(RunTone.text).padding(.top, 8)
            }
            if let note {
                Text(note).runText(13.5, .regular, height: 1.45).foregroundStyle(RunTone.label).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
