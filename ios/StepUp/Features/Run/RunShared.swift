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
