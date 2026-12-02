import SwiftUI

/// 내 정보 · 설정 3판 부품(안드로이드 `ui/screens/settings/SettingsV3Kit.kt`) — 흰 카드(둥근 24 · 옅은 둘레) 안 줄 목록,
/// 줄 사이는 안쪽으로 들인 가는 선, 왼쪽 색 칸 아이콘(파랑 · 보라 · 초록 · 주황 · 회색).
enum SettingsTint {
    case blue, violet, green, amber, gray, red

    var color: Color {
        switch self {
        case .blue: return StepUpColors.primary
        case .violet: return Color(red: 0x7B / 255, green: 0x5C / 255, blue: 1)
        case .green: return StepUpColors.success
        case .amber: return Color(red: 1, green: 0x9F / 255, blue: 0x0A / 255)
        case .gray: return Color(white: 0.55)
        case .red: return StepUpColors.live
        }
    }
}

/// 묶음 카드
struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .padding(.leading, 6)
            }
            VStack(spacing: 0) {
                content
            }
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
            .clipShape(RoundedRectangle(cornerRadius: 24))
        }
    }
}

/// 줄 사이에 안쪽으로 들인 선(아이콘 칸만큼 들인다)
struct SettingsDivider: View {
    var inset: CGFloat = 70

    var body: some View {
        Rectangle().fill(StepUpColors.separator).frame(height: 1).padding(.leading, inset)
    }
}

/// 색 칸 아이콘
struct SettingsIcon: View {
    let systemImage: String
    let tint: SettingsTint
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3).fill(tint.color))
            .accessibilityHidden(true)
    }
}

/// 누르는 줄 — 아이콘 · 이름 · (값) · ›
struct SettingsNavRow: View {
    let title: String
    var systemImage: String?
    var tint: SettingsTint = .blue
    var value: String?
    var destructive = false
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let systemImage { SettingsIcon(systemImage: systemImage, tint: tint) }
                Text(title)
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(destructive ? StepUpColors.live : StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(value).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel)
                }
            }
            .padding(.horizontal, 18)
            .frame(minHeight: StepUpMetrics.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 길로 넘어가는 줄(NavigationLink)
struct SettingsLinkRow<Destination: View>: View {
    let title: String
    var systemImage: String?
    var tint: SettingsTint = .blue
    var value: String?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                if let systemImage { SettingsIcon(systemImage: systemImage, tint: tint) }
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(value).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: StepUpMetrics.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 스위치 줄 — 이름 · 한 줄 설명
struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    var enabled = true

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                if let subtitle {
                    Text(subtitle).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
        }
        .tint(StepUpColors.primary)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(minHeight: StepUpMetrics.rowMinHeight)
    }
}

/// 설정 화면 바탕 — 스크롤 · 여백 · 제목
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.vertical, 16)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 한 줄 알림(실패 · 안내)
struct SettingsNote: View {
    let text: String
    var isError = false

    var body: some View {
        Text(text)
            .stepUpText(StepUpType.caption)
            .foregroundStyle(isError ? StepUpColors.live : StepUpColors.secondaryLabel)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
    }
}

/// 큰 숫자 + 작은 단위(숫자 글꼴은 숫자에만)
struct NumberWithUnit: View {
    let value: String
    var unit: String?
    var size: CGFloat = 30
    var color: Color = StepUpColors.label

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(StepUpFont.number(size)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
            if let unit {
                Text(unit).font(StepUpFont.sans(size * 0.5, .semibold)).foregroundStyle(color.opacity(0.85))
            }
        }
    }
}
