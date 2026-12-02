import SwiftUI
import UIKit

// 크루 화면이 함께 쓰는 부품 — 안드로이드 `walk/CrewV3Kit.kt` · `crew/CrewDetailV3.kt` 의 같은 이름을 옮겼다(크기 dp → pt 그대로).

/// 크루 화면 색 — 앱 테마(밝게 · 어둡게)를 따른다(안드로이드 `crewV3Ink`)
struct CrewV3Ink {
    let screen: Color
    let card: Color
    let label: Color
    let sub: Color
    let faint: Color
    let line: Color
    let violet: Color
    let violetText: Color
    let violetSoft: Color
    let chip: Color
    let seat: Color
    let dark: Bool

    static func of(_ scheme: ColorScheme) -> CrewV3Ink {
        if scheme == .dark {
            return CrewV3Ink(screen: StepUpColors.background, card: StepUpColors.card, label: StepUpColors.label, sub: StepUpColors.secondaryLabel,
                             faint: StepUpColors.tertiaryLabel, line: StepUpColors.separator, violet: CrewV3.violet,
                             violetText: tvHex(0xFFA996FF), violetSoft: tvHex(0xFF241F45), chip: tvHex(0xFF172236),
                             seat: tvHex(0xFF2C3349), dark: true)
        }
        return CrewV3Ink(screen: tvHex(0xFFF2F2F7), card: .white, label: StepUpColors.label, sub: StepUpColors.secondaryLabel,
                         faint: StepUpColors.tertiaryLabel, line: StepUpColors.separator, violet: CrewV3.violet,
                         violetText: CrewV3.violet, violetSoft: tvHex(0xFFEFEAFF), chip: .white, seat: tvHex(0xFFF7F6FF), dark: false)
    }
}

extension View {
    /// 안드로이드 `v3Text(size, color, weight, height)` — Paperlogy · 자간 −0.02em
    func v3Text(_ size: CGFloat, _ color: Color, _ weight: StepUpFont.Weight = .medium, _ height: CGFloat = 1.35) -> some View {
        stepUpText(StepUpTextStyle(size: size, weight: weight, trackingEm: -0.02, lineHeight: height, isNumber: false, italic: false))
            .foregroundStyle(color)
    }
}

/// 스댕이 그림 한 조각 — 그림 파일의 [src] 네모(픽셀)를 잘라 칸에 채운다(안드로이드 `PupCrop`)
struct PupCrop: View {
    let name: String
    let src: CGRect

    var body: some View {
        if let image = BundleImage.named(name)?.cgImage?.cropping(to: src) {
            Image(decorative: image, scale: 1).resizable()
        } else {
            Color.clear
        }
    }
}

/// 동그란 스댕이 얼굴 — 밝은 테마는 달리는 스댕이, 어두운 테마는 밤의 스댕이(안드로이드 `PupFace`)
struct PupFace: View {
    let size: CGFloat
    var ring: Color? = CrewV3.violet
    var ringWidth: CGFloat = 3
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let crop = dark ? CGRect(x: 233, y: 640, width: 560, height: 560) : CGRect(x: 152, y: 650, width: 580, height: 580)
        PupCrop(name: dark ? "home_pup_night" : "home_pup_track", src: crop)
            .clipShape(Circle())
            .padding(ring != nil ? ringWidth : 0)
            .background(Circle().fill(ring ?? .clear))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 트랙 그림 — 크루 머리 그림(안드로이드 `TrackScene`)
struct TrackScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PupCrop(name: scheme == .dark ? "home_pup_night" : "home_pup_track", src: CGRect(x: 0, y: 1250, width: 941, height: 330))
            .accessibilityHidden(true)
    }
}

/// 크루 상징 — 머리 그림 위 큰 상징(흰 테두리 · 아래 두께, 안드로이드 `CrewEmblem(raised = true)`)
struct CrewEmblemRaised: View {
    let monogram: String
    let color: Color
    let size: CGFloat

    var body: some View {
        let radius = size * 0.26
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius + 4).fill(Color.white).frame(width: size + 8, height: size + 8).offset(y: 6)
            RoundedRectangle(cornerRadius: radius)
                .fill(color == CrewV3.violet ? CrewV3.violetDeep : color.opacity(0.85))
                .frame(width: size, height: size).offset(x: 4, y: 10)
            RoundedRectangle(cornerRadius: radius + 4).fill(Color.white).frame(width: size + 8, height: size + 8)
                .overlay(
                    RoundedRectangle(cornerRadius: radius).fill(color).padding(4)
                        .overlay(Text(String(monogram.prefix(1))).v3Text(size * 0.42, .white, .extraBold, 1.1))
                )
        }
        .frame(width: size + 8, height: size + 14, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// 크루 머리 — 트랙 그림 · 스댕이 얼굴 · 크루 상징(안드로이드 `CrewCoverV3`, 카드 안 미리보기 모양)
struct CrewCoverV3: View {
    let name: String
    let bg: Int
    var height: CGFloat = 206
    var inCard: Bool = false

    var body: some View {
        let emblem: CGFloat = inCard ? 96 : 112
        ZStack(alignment: .bottomLeading) {
            ZStack(alignment: .bottomTrailing) {
                TrackScene().frame(maxWidth: .infinity).frame(height: height).clipped()
                PupFace(size: inCard ? 96 : 110, ring: .white, ringWidth: 5)
                    .padding(.trailing, 18)
                    .padding(.bottom, 14)
            }
            .frame(height: height)
            .frame(maxHeight: .infinity, alignment: .top)
            CrewEmblemRaised(monogram: name.trimmingCharacters(in: .whitespaces), color: CrewV3.emblem(bg), size: emblem)
                .padding(.leading, 16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height + emblem / 2)
    }
}

/// 흰 카드(안드로이드 `CrewV3Card`) — 둥근 22 · 1pt 선
struct CrewV3Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: Content

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        let shape = RoundedRectangle(cornerRadius: 22)
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ink.card)
            .clipShape(shape)
            .overlay(shape.inset(by: 0.5).stroke(ink.line.opacity(ink.dark ? 1 : 0.7), lineWidth: 1))
    }
}

/// 칸 이름(안드로이드 `CrewV3Label`)
struct CrewV3Label: View {
    let text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .v3Text(15, CrewV3Ink.of(scheme).sub, .bold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.top, 16)
            .padding(.bottom, 8)
    }
}

/// 크루 화면 머리 — 뒤로 · 가운데 제목(안드로이드 `CrewV3Top`)
struct CrewV3Top: View {
    let title: String
    let onBack: (() -> Void)?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CrewV3Ink.of(scheme)
        HStack(spacing: 0) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(ink.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("cd_back"))
            } else {
                Spacer().frame(width: 12)
            }
            Text(title).v3Text(22, ink.label, .extraBold, 1.25).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.leading, 4)
        .padding(.trailing, 8)
        .frame(minHeight: 64)
    }
}

