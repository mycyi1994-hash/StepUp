import SwiftUI
import UIKit

/// 앱 묶음 안 그림(안드로이드 drawable-nodpi 의 webp 그대로 — Resources/Shoes · Resources/Items)
@MainActor
enum BundleImage {
    private static var cache: [String: UIImage] = [:]

    static func named(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let path = Bundle.main.path(forResource: name, ofType: "webp"),
              let image = UIImage(contentsOfFile: path) else { return nil }
        cache[name] = image
        return image
    }
}

extension ShoeRarity {
    /// 등급 색(밝은 · 어두운 테마 같은 값)
    var color: Color {
        switch self {
        case .common: return StepUpColors.pair(light: 0xFF7A8494, dark: 0xFFA7AFBC)
        case .rare: return StepUpColors.pair(light: 0xFF2458E9, dark: 0xFF7DA2FF)
        case .epic: return StepUpColors.pair(light: 0xFF7B3FE4, dark: 0xFFB48CFF)
        case .legendary: return StepUpColors.pair(light: 0xFFD9822B, dark: 0xFFFFB45C)
        case .redline: return StepUpColors.pair(light: 0xFFD62D3E, dark: 0xFFFF6B78)
        case .finish: return StepUpColors.pair(light: 0xFFB8912F, dark: 0xFFF2CF6B)
        }
    }

    var title: String { L(nameKey) }
}

/// 신발 그림 한 장 — 그림이 없으면 신발 아이콘
struct ShoeImage: View {
    let modelId: Int?
    let faction: String
    let rarity: ShoeRarity
    let variant: Int

    init(_ shoe: ServerSneaker) {
        modelId = shoe.modelId
        faction = shoe.faction
        rarity = shoe.rarity
        variant = shoe.variant
    }

    init(modelId: Int?, faction: String = "NONE", rarity: ShoeRarity, variant: Int) {
        self.modelId = modelId
        self.faction = faction
        self.rarity = rarity
        self.variant = variant
    }

    var body: some View {
        if let image = BundleImage.named(ShoeArt.imageName(modelId: modelId, faction: faction, rarity: rarity, variant: variant)) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        } else {
            Image(systemName: "shoe.fill")
                .resizable()
                .scaledToFit()
                .padding(16)
                .foregroundStyle(rarity.color)
                .accessibilityHidden(true)
        }
    }
}

/// 등급 무대(안드로이드 `SneakerImage` 등급 프레임 v8) — 440 × 418 한 좌표계: 팔각 무대 면 → 뒤 효과 → 신발 → 앞 효과 → 프레임.
/// [small] 은 목록 칸(1배 그림 · 무대 면 + 신발 + 프레임만).
struct GradeStage: View {
    let shoe: ServerSneaker
    var small = false

    static let ratio: CGFloat = 440 / 418

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let art = ShoeArt.grade(shoe.rarity, small: small)
            ZStack(alignment: .topLeading) {
                GradeOctagon()
                    .fill(Color(red: 8 / 255, green: 19 / 255, blue: 32 / 255))
                if !small { layer(art.back) }
                ShoeImage(shoe)
                    .frame(width: w * (small ? 296 : 320) / 440, height: h * (small ? 296 : 320) / 418)
                    .offset(x: w * (small ? 69 : 61) / 440, y: h * (small ? 69 : 58) / 418)
                if !small, let front = art.front { layer(front) }
                layer(art.frame)
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func layer(_ name: String) -> some View {
        if let image = BundleImage.named(name) {
            Image(uiImage: image).resizable()
        }
    }
}

/// 프레임 바깥 팔각형 — 무대 면을 이 모양으로 깔면 프레임 띠가 가장자리를 덮는다
struct GradeOctagon: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.width / 440
        let y = rect.height / 418
        var path = Path()
        path.move(to: CGPoint(x: 53 * x, y: 25 * y))
        path.addLine(to: CGPoint(x: 387 * x, y: 25 * y))
        path.addLine(to: CGPoint(x: 415 * x, y: 53 * y))
        path.addLine(to: CGPoint(x: 415 * x, y: 365 * y))
        path.addLine(to: CGPoint(x: 387 * x, y: 393 * y))
        path.addLine(to: CGPoint(x: 53 * x, y: 393 * y))
        path.addLine(to: CGPoint(x: 25 * x, y: 365 * y))
        path.addLine(to: CGPoint(x: 25 * x, y: 53 * y))
        path.closeSubpath()
        return path
    }
}

/// 등급 알약
struct RarityTag: View {
    let rarity: ShoeRarity

    var body: some View {
        Text(rarity.title)
            .stepUpText(StepUpType.unit)
            .foregroundStyle(rarity.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(rarity.color.opacity(0.14)))
    }
}

/// 막대 하나(내구도 · 경험치)
struct ThinBar: View {
    let fraction: Double
    var tint: Color = StepUpColors.primary

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(StepUpColors.fill)
                Capsule().fill(tint).frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// 카드 바탕(흰 테두리 포함)
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).stroke(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
    }
}

extension View {
    func stepUpCard() -> some View { modifier(CardBackground()) }
}

/// 이름 | 값 한 줄
struct ValueRow: View {
    let title: String
    let value: String
    var valueColor: Color = StepUpColors.label

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
            Spacer(minLength: 12)
            Text(value)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 회색 보조 버튼
struct SecondaryButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .stepUpText(StepUpType.button)
                .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                .foregroundStyle(enabled ? StepUpColors.label : StepUpColors.onDisabled)
                .background(Capsule().fill(StepUpColors.fill))
                .overlay(Capsule().stroke(StepUpColors.rimControl, lineWidth: StepUpMetrics.rimWidth))
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
    }
}

/// 불러오는 중 · 실패 · 로그인 안내 한 칸
struct StateMessage: View {
    let title: String
    var detail: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.accentText)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// 짧은 알림 띠(몇 초 뒤 사라진다)
struct ToastText: View {
    let text: String

    var body: some View {
        Text(text)
            .stepUpText(StepUpType.rowSubtitle)
            .foregroundStyle(StepUpColors.onPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color.black.opacity(0.82)))
            .padding(.bottom, 16)
            .transition(.opacity)
            .accessibilityAddTraits(.isStaticText)
    }
}
