import SwiftUI

// 내 정보 · 설정 3판 부품 — 안드로이드 `ui/screens/settings/SettingsV3Kit.kt` · `components/BlueSettingsParts.kt` · `RunStyle.kt` 를 한 줄씩 옮긴 것.
// dp → pt 1 : 1, 글자는 `runTextStyle`(Paperlogy · 자간 −0.03em · 줄 높이 배수)과 같게. 값을 바꾸면 두 앱을 함께.

// MARK: - 러닝 톤(안드로이드 `RunTone` — NavyRunTone · LightRunTone)

enum RunTone {
    static let screen = StepUpColors.pair(light: 0xFFF2F2F7, dark: 0xFF000000)
    static let text = StepUpColors.pair(light: 0xFF000000, dark: 0xFFFFFFFF)
    static let label = StepUpColors.pair(light: 0xFF848489, dark: 0xFF969CAA)
    static let muted = StepUpColors.pair(light: 0xFF9C9CA2, dark: 0xFF6E7586)
    static let cobalt = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF2F6BFF)
    static let cobaltText = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let cyan = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let dangerText = StepUpColors.pair(light: 0xFFFF3B30, dark: 0xFFFF453A)
    static let divider = StepUpColors.pair(light: 0x293C3C43, dark: 0x17FFFFFF)
    static let track = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF222A3D)
    /// 파란 목록 면(`blueListColors().face`)
    static let listFace = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let skeleton = StepUpColors.pair(light: 0xFFE9E9EE, dark: 0xFF151C2D)
}

/// 안드로이드 `runTextStyle(size, color, weight, height)` — Paperlogy, 자간 −0.03em(13 이하 −0.02em), 줄 높이 = 크기 × height
struct RunTextStyle: ViewModifier {
    let size: CGFloat
    let weight: StepUpFont.Weight
    let height: CGFloat

    func body(content: Content) -> some View {
        content
            .font(StepUpFont.sans(size, weight))
            .tracking(size * (size <= 13 ? -0.02 : -0.03))
            .lineSpacing(max(0, size * (height - 1.18)))
    }
}

extension View {
    /// `runTextStyle` — 색은 따로(.foregroundStyle). 굵기 이름은 안드로이드 FontWeight 그대로(SemiBold · Bold · ExtraBold)
    func runText(_ size: CGFloat, _ weight: StepUpFont.Weight = .regular, height: CGFloat = 1.4) -> some View {
        modifier(RunTextStyle(size: size, weight: weight, height: height))
    }

    /// 숫자 글꼴(Saira) — `StepUpUi.type.numberStat.copy(fontSize)`
    func numberText(_ size: CGFloat) -> some View {
        font(StepUpFont.number(size))
    }
}

// MARK: - 색 칸(V3Tint)

enum V3Tint {
    case blue, violet, green, amber, gray

    private var inkARGB: UInt32 {
        switch self {
        case .blue: return 0xFF2453E6
        case .violet: return 0xFF7B5CFF
        case .green: return 0xFF14A37F
        case .amber: return 0xFFE39B1D
        case .gray: return 0xFF5B6478
        }
    }

    private var lightFaceARGB: UInt32 {
        switch self {
        case .blue: return 0xFFEAF0FF
        case .violet: return 0xFFF0ECFF
        case .green: return 0xFFE6F7F1
        case .amber: return 0xFFFFF4E0
        case .gray: return 0xFFF0F2F6
        }
    }

    /// 연한 면 — 어두운 테마는 진한 색 20%
    var face: Color {
        let ink = inkARGB & 0x00FFFFFF
        return StepUpColors.pair(light: lightFaceARGB, dark: 0x33000000 | ink)
    }

    /// 아이콘 · 글자 색 — 어두운 테마는 밝힌 색(r · g + 0.25, b + 0.1)
    var tint: Color {
        let r = (inkARGB >> 16) & 0xFF, g = (inkARGB >> 8) & 0xFF, b = inkARGB & 0xFF
        func up(_ v: UInt32, _ by: Double) -> UInt32 { UInt32(min(255, Double(v) + by * 255)) }
        let dark = 0xFF000000 | (up(r, 0.25) << 16) | (up(g, 0.25) << 8) | up(b, 0.1)
        return StepUpColors.pair(light: inkARGB, dark: dark)
    }
}

enum V3 {
    static let radius: CGFloat = 24
    /// 카드 면 · 둘레 · 줄 사이 선(`v3Face` · `v3Edge` · `v3Divider`)
    static let face = StepUpColors.card
    static let edge = StepUpColors.pair(light: 0xFFE6E8EE, dark: 0x24FFFFFF)
    static let divider = StepUpColors.pair(light: 0xFFEDEEF2, dark: 0x17FFFFFF)
    static let danger = Color(red: 0xE5 / 255, green: 0x48 / 255, blue: 0x4D / 255)
    /// 파란 빗금 카드(두 테마 같은 파랑)
    static let stripeBlue = Color(red: 0x24 / 255, green: 0x53 / 255, blue: 0xE6 / 255)
    static let stripeLabel = Color(red: 0xD5 / 255, green: 0xE0 / 255, blue: 1)
    static let gutter: CGFloat = 16
}

extension View {
    /// `Modifier.v3Card(face, edge, radius)`
    func v3Card(radius: CGFloat = V3.radius, face: Color = V3.face, edge: Color = V3.edge) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(face))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(edge, lineWidth: 1))
    }
}

/// 묶음 이름 — "러닝" · "앱"(15 SemiBold · 위 10 · 아래 10 · 왼쪽 4)
struct V3GroupLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .runText(15, .semibold)
            .foregroundStyle(StepUpColors.secondaryLabel)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.vertical, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 줄 묶음 — 카드 안에 줄을 쌓고 줄 사이에 안쪽(좌우 20)으로 들인 1pt 선. 줄 사이 선은 [V3Divider] 로 넣는다
struct V3Group<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .v3Card()
    }
}

/// 묶음 안 줄 사이 선(좌우 20 들임)
struct V3Divider: View {
    var inset: CGFloat = 20

    var body: some View {
        Rectangle().fill(V3.divider).frame(height: 1).padding(.horizontal, inset)
    }
}

/// 왼쪽 색 칸 아이콘(44) — 모서리 32%, 아이콘 52%
struct V3IconTile: View {
    let systemImage: String
    let tint: V3Tint
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(tint.tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32).fill(tint.face))
            .accessibilityHidden(true)
    }
}

/// 줄 글 — 이름 18 Bold(줄 1.3) · 설명 14 Medium(줄 1.4), 사이 3
struct V3Texts: View {
    let title: String
    var description: String?
    var titleColor: Color = StepUpColors.label

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).runText(18, .bold, height: 1.3).foregroundStyle(titleColor)
            if let description {
                Text(description).runText(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 들어가는 줄 — (아이콘) · 이름 · (값) · ›. 높이 72(아이콘 · 설명) 또는 62, 안쪽 왼 20 · 오른 16 · 위아래 12
struct V3NavRow: View {
    let title: String
    var description: String?
    var value: String?
    var systemImage: String?
    var tint: V3Tint = .blue
    var danger = false
    var enabled = true
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let systemImage { V3IconTile(systemImage: systemImage, tint: tint) }
                V3Texts(title: title, description: description,
                        titleColor: danger ? V3.danger : (enabled ? StepUpColors.label : StepUpColors.tertiaryLabel))
                if let value {
                    Text(value).runText(17, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1).frame(maxWidth: 170, alignment: .trailing)
                }
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 24, height: 24)
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, 16)
            .padding(.vertical, 12)
            .frame(minHeight: description != nil || systemImage != nil ? 72 : 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 길로 들어가는 줄(NavigationLink 판)
struct V3LinkRow<Destination: View>: View {
    let title: String
    var value: String?
    var systemImage: String?
    var tint: V3Tint = .blue
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                if let systemImage { V3IconTile(systemImage: systemImage, tint: tint) }
                V3Texts(title: title)
                if let value {
                    Text(value).runText(17, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1).frame(maxWidth: 170, alignment: .trailing)
                }
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StepUpColors.tertiaryLabel).frame(width: 24, height: 24)
            }
            .padding(.leading, 20)
            .padding(.trailing, 16)
            .padding(.vertical, 12)
            .frame(minHeight: systemImage != nil ? 72 : 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 스위치 모양 — 58 × 34, 켜짐 파란 길 · 오른쪽 흰 점(28), 꺼짐 회색 길
struct V3Switch: View {
    let checked: Bool
    var enabled = true

    var body: some View {
        let off = StepUpColors.pair(light: 0xFFD6D9E0, dark: 0xFF2A3348)
        ZStack(alignment: checked ? .trailing : .leading) {
            Capsule().fill(checked ? StepUpColors.primary : off)
            Circle().fill(Color.white).frame(width: 28, height: 28).padding(3)
        }
        .frame(width: 58, height: 34)
        .opacity(enabled ? 1 : 0.45)
        .animation(.easeOut(duration: 0.15), value: checked)
    }
}

/// 스위치 줄 — 줄 전체가 스위치. 높이 80(설명) · 66, 안쪽 왼 20 · 오른 18
struct V3SwitchRow: View {
    let title: String
    var description: String?
    @Binding var isOn: Bool
    var enabled = true

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                V3Texts(title: title, description: description)
                V3Switch(checked: isOn, enabled: enabled)
            }
            .padding(.leading, 20)
            .padding(.trailing, 18)
            .padding(.vertical, 12)
            .frame(minHeight: description != nil ? 80 : 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? Text(L("set_perm_allowed")) : Text(""))
    }
}

/// 고름 동그라미 — 30, 고르면 파란 면 · 흰 체크, 아니면 2pt 회색 둘레
struct V3Check: View {
    let selected: Bool

    var body: some View {
        ZStack {
            if selected {
                Circle().fill(StepUpColors.primary)
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            } else {
                Circle().stroke(StepUpColors.pair(light: 0xFFD3D7DF, dark: 0xFF3A4257), lineWidth: 2)
            }
        }
        .frame(width: 30, height: 30)
    }
}

/// 하나만 고르는 줄
struct V3ChoiceRow: View {
    let title: String
    var description: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                V3Texts(title: title, description: description)
                V3Check(selected: selected)
            }
            .padding(.leading, 20)
            .padding(.trailing, 18)
            .padding(.vertical, 12)
            .frame(minHeight: description != nil ? 78 : 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// 작은 칩 — 연한 면 · 진한 글자(15 Bold)
struct V3Chip: View {
    let text: String
    let tint: V3Tint

    var body: some View {
        Text(text).runText(15, .bold).foregroundStyle(tint.tint).lineLimit(1)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(tint.face))
    }
}

/// 상태 줄 — 스위치가 아니다(허용됨 · 정확한 위치 초록, 허용 안 됨 주황)
struct V3StatusRow: View {
    let title: String
    var description: String?
    let status: String
    var strong = true

    var body: some View {
        HStack(spacing: 12) {
            V3Texts(title: title, description: description)
            V3Chip(text: status, tint: strong ? .green : .amber)
        }
        .padding(.leading, 20)
        .padding(.trailing, 18)
        .padding(.vertical, 12)
        .frame(minHeight: description != nil ? 80 : 64)
        .accessibilityElement(children: .combine)
    }
}

/// 파란 테두리 넓은 버튼(보조 행동) — 높이 60, 둘레 2, 글 18 Bold
struct V3OutlinedButton: View {
    let text: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text).runText(18, .bold)
                .foregroundStyle(enabled ? StepUpColors.accentText : StepUpColors.tertiaryLabel)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Capsule().fill(V3.face))
                .overlay(Capsule().stroke(enabled ? StepUpColors.primary : StepUpColors.separator, lineWidth: 2))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
    }
}

/// 숫자(Saira) 뒤 작은 한글 단위 — "42.3 km". 단위 글은 SemiBold, 사이 4
struct V3Number: View {
    let value: String
    var unit: String?
    var color: Color = StepUpColors.label
    var unitColor: Color = StepUpColors.label
    var size: CGFloat = 30
    var unitSize: CGFloat = 17

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).numberText(size).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
            if let unit, !unit.isEmpty {
                Text(unit).runText(unitSize, .semibold).foregroundStyle(unitColor).lineLimit(1)
            }
        }
    }
}

/// 파란 빗금 카드 — 모서리 30, 46pt 마다 폭 20 의 흰 7% 빗금(기울기 0.45)
struct StripedBlueCard<Content: View>: View {
    var color: Color = V3.stripeBlue
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                GeometryReader { geo in
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))
                        var x = -size.height
                        while x < size.width + size.height {
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: size.height))
                            path.addLine(to: CGPoint(x: x + 20, y: size.height))
                            path.addLine(to: CGPoint(x: x + 20 + size.height * 0.45, y: 0))
                            path.addLine(to: CGPoint(x: x + size.height * 0.45, y: 0))
                            path.closeSubpath()
                            context.fill(path, with: .color(.white.opacity(0.07)))
                            x += 46
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 30))
    }
}

/// 달리는 스댕이 그림 카드 — 설정 화면 아래 빈 곳(장식). 밝게 = 낮 트랙, 어둡게 = 밤. 가운데(세로 56%) 둘레를 가로 : 세로 [ratio] 로 자른다
struct PupSceneCard: View {
    var ratio: CGFloat = 0.92
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay(
                GeometryReader { geo in
                    if let image = BundleImage.named(scheme == .dark ? "home_pup_night" : "home_pup_track") {
                        let scale = geo.size.width / image.size.width
                        let shownHeight = image.size.height * scale
                        let y = min(0, max(geo.size.height - shownHeight, geo.size.height / 2 - shownHeight * 0.56))
                        Image(uiImage: image).resizable().frame(width: geo.size.width, height: shownHeight).offset(y: y)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: V3.radius))
            .accessibilityHidden(true)
    }
}

// MARK: - 설정 상세 틀(BluePage · BluePageHeader)

/// "← 제목" 한 줄 — 높이 60, 뒤로 48 원(왼쪽으로 −12), 제목 21 ExtraBold(줄 1.25, 왼쪽 −8)
struct BluePageHeader: View {
    let title: String
    var subtitle: String?
    var onBack: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(RunTone.text).frame(width: 48, height: 48).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("cd_back"))
                    .offset(x: -12)
                }
                Text(title).runText(21, .extraBold, height: 1.25).foregroundStyle(RunTone.text).lineLimit(2)
                    .offset(x: onBack != nil ? -8 : 0)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 60)
            if let subtitle {
                Text(subtitle).runText(15, .medium).foregroundStyle(RunTone.label).padding(.bottom, 4)
            }
        }
    }
}

/// 설정 상세 — 좌우 16, 머리 아래 목록만 넘어간다(위 8 · 아래 28, 사이 14). 시스템 머리줄은 숨긴다
struct BluePage<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BluePageHeader(title: title, subtitle: subtitle, onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }
                    .padding(.top, 8)
                    .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, V3.gutter)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 안내 글 — intro 면 17 SemiBold, 아니면 15 Medium(줄 1.5)
struct BlueNote: View {
    let text: String
    var intro = false

    var body: some View {
        Text(text)
            .runText(intro ? 17 : 15, intro ? .semibold : .medium, height: intro ? 1.4 : 1.5)
            .foregroundStyle(RunTone.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// 안내 칸 — 모서리 16, 안쪽 20 · 18. 제목 19 Bold(아이콘이면 16), 본문 14 Medium. 행동은 오른쪽 칩 또는 아래 파란 버튼
struct BlueNotice: View {
    enum ActionStyle { case primary, chip }

    let title: String
    var body_: String?
    var actionLabel: String?
    var actionStyle: ActionStyle = .chip
    var actionEnabled = true
    var systemImage: String?
    var onAction: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 26)).foregroundStyle(RunTone.cyan).frame(width: 30, height: 30)
                        .padding(.trailing, 16)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).runText(systemImage != nil ? 16 : 19, .bold, height: 1.3).foregroundStyle(RunTone.text)
                    if let body_ { Text(body_).runText(14, .medium, height: 1.5).foregroundStyle(RunTone.label) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let actionLabel, actionStyle == .chip {
                    Button(action: onAction) {
                        Text(actionLabel).runText(15, .semibold).foregroundStyle(actionEnabled ? RunTone.text : RunTone.muted)
                            .lineLimit(1).padding(.horizontal, 14).frame(minHeight: 48)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(actionEnabled ? Color.clear : RunTone.divider, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(!actionEnabled)
                    .padding(.leading, 12)
                }
            }
            if let actionLabel, actionStyle == .primary {
                PrimaryButton(title: actionLabel, state: actionEnabled ? .idle : .disabled, arrow: false, action: onAction)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.listFace))
        .accessibilityElement(children: actionLabel == nil ? .combine : .contain)
    }
}

/// 짧은 오류 — 제목 16 Bold 빨강 · 본문 15 Medium
struct BlueInlineError: View {
    let title: String
    var body_: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).runText(16, .bold).foregroundStyle(RunTone.dangerText)
            if let body_ { Text(body_).runText(15, .medium).foregroundStyle(RunTone.label) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

/// 처리 중 한 줄 — 도는 표시와 글
struct SavingLine: View {
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView().tint(RunTone.cyan)
            Text(text).runText(15, .medium).foregroundStyle(RunTone.label)
        }
        .padding(.horizontal, 4)
    }
}
