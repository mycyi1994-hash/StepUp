import SwiftUI
import UIKit

/// 앱 묶음 안 그림(안드로이드 drawable-nodpi 의 webp 그대로 — Resources/Shoes · Resources/Items)
@MainActor
enum BundleImage {
    private static var cache: [String: UIImage] = [:]

    private static var trimmed: [String: UIImage] = [:]

    /// 알파 24 넘는 칸만 남긴 그림(안드로이드 `visibleBounds` · `ALPHA_FLOOR` 24)
    static func visible(_ name: String) -> UIImage? {
        if let hit = trimmed[name] { return hit }
        guard let image = named(name), let cg = image.cgImage else { return nil }
        let w = cg.width
        let h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return image }
        var top = -1, bottom = -1, left = w, right = -1
        for y in 0..<h {
            var any = false
            let row = y * w * 4
            for x in 0..<w where pixels[row + x * 4 + 3] > 24 {
                any = true
                if x < left { left = x }
                if x > right { right = x }
            }
            if any {
                if top < 0 { top = y }
                bottom = y
            }
        }
        guard top >= 0, let crop = cg.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)) else {
            trimmed[name] = image
            return image
        }
        let out = UIImage(cgImage: crop, scale: image.scale, orientation: image.imageOrientation)
        trimmed[name] = out
        return out
    }

    static func named(_ name: String, ext: String = "webp") -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let path = Bundle.main.path(forResource: name, ofType: ext),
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
    /// 둘레의 빈(투명) 자리를 잘라 그림 칸을 채운다(안드로이드 `ShoeArtThumbnail` 의 visible). false 면 원본 그대로(`SneakerVisual`)
    var trim = true
    let modelId: Int?
    let faction: String
    let rarity: ShoeRarity
    let variant: Int

    init(_ shoe: ServerSneaker, trim: Bool = true) {
        self.trim = trim
        modelId = shoe.modelId
        faction = shoe.faction
        rarity = shoe.rarity
        variant = shoe.variant
    }

    init(modelId: Int?, faction: String = "NONE", rarity: ShoeRarity, variant: Int, trim: Bool = true) {
        self.trim = trim
        self.modelId = modelId
        self.faction = faction
        self.rarity = rarity
        self.variant = variant
    }

    var body: some View {
        let name = ShoeArt.imageName(modelId: modelId, faction: faction, rarity: rarity, variant: variant)
        if let image = trim ? BundleImage.visible(name) : BundleImage.named(name) {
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
