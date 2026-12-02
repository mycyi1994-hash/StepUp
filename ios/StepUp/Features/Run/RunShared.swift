import SwiftUI
import UIKit

extension Notification.Name {
    /// 다른 탭으로 — object 는 MainTabView.Tab 의 rawValue("shoes" 등). 러닝 홈의 수리 · 신발 고르기가 신발 탭을 연다
    static let stepUpOpenTab = Notification.Name("stepUpOpenTab")
}

enum RunTabLinks {
    @MainActor static func openShoes() { open("shoes") }

    @MainActor static func open(_ tab: String) {
        NotificationCenter.default.post(name: .stepUpOpenTab, object: tab)
    }
}

// MARK: - 카드

private struct RunCardBackground: ViewModifier {
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
    }
}

extension View {
    func runCard(radius: CGFloat = 24) -> some View { modifier(RunCardBackground(radius: radius)) }
}

/// 둥근 막대
struct RunBar: View {
    let fraction: Double
    var color: Color = StepUpColors.primary
    var secondary: Double? = nil
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(StepUpColors.fill)
                if let secondary, secondary > fraction {
                    Capsule().fill(color.opacity(0.3)).frame(width: proxy.size.width * min(1, max(0, secondary)))
                }
                if fraction > 0 {
                    Capsule().fill(color).frame(width: max(height, proxy.size.width * min(1, max(0, fraction))))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

enum RunShoeText {
    /// 도감 이름(shoe_<모델>) — 없으면 등급 이름
    static func name(_ shoe: RunShoe) -> String {
        if let key = shoe.nameKey {
            let name = L(key)
            if name != key { return name }
        }
        return L(shoe.tierKey)
    }
}

/// 한 줄 알림(눌러 닫음)
struct RunNoticeLine: View {
    let title: String
    let detail: String?
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "gift.fill").foregroundStyle(StepUpColors.accentText)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                if let detail {
                    Text(detail).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(StepUpColors.secondaryLabel)
            }
            .accessibilityLabel(L("common_close"))
        }
        .padding(16)
        .runCard(radius: 18)
    }
}

/// 시작하지 못한 까닭 한 장 — 권한이면 설정 열기
struct RunProblemCard: View {
    let problem: RunController.Problem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            if let detail {
                Text(detail)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if opensSettings {
                Button(L("run_pm_open_settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.accentText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.errorFill))
    }

    private var title: String {
        switch problem {
        case .locationDenied: return L("run_free_pm_no_location_title")
        case .approximateLocation: return L("lite_run_notice_precise")
        case .motionDenied: return L("run_free_pm_denied_title")
        case .banned(let minutes): return L("run_overspeed_ban", minutes)
        case .notSignedIn: return L("onb_login_again_title")
        }
    }

    private var detail: String? {
        switch problem {
        case .locationDenied: return L("run_free_pm_no_location_body")
        case .motionDenied: return L("run_free_pm_denied_body")
        default: return nil
        }
    }

    private var opensSettings: Bool {
        switch problem {
        case .locationDenied, .approximateLocation, .motionDenied: return true
        default: return false
        }
    }
}
