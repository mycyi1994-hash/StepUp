import Combine
import SwiftUI

/// 아래 탭 다섯 — 러닝 · 함께 뛰기 · 신발 · 아이템 · 내 정보(안드로이드 `Screen` 의 Run · Community · Customize · Bag · Profile 차례).
/// 스토어 판이라 지갑 · 출금 · 체인 화면은 없다(안드로이드 `BuildConfig.WEB3 = false` 와 같다).
struct MainTabView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case run, together, shoes, items, me

        var id: String { rawValue }

        /// 안드로이드 문자열 키
        var titleKey: String {
            switch self {
            case .run: return "tab_run"
            case .together: return "tab_community"
            case .shoes: return "tab_customize"
            case .items: return "tab_items"
            case .me: return "tab_me"
            }
        }

        var systemImage: String {
            switch self {
            case .run: return "figure.run"
            case .together: return "person.3.fill"
            case .shoes: return "shoe.fill"
            case .items: return "shippingbox"
            case .me: return "person.fill"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var selection: Tab = .run

    var body: some View {
        TabView(selection: $selection) {
            ForEach(Tab.allCases) { tab in
                screen(for: tab)
                    .tabItem { Label(L(tab.titleKey), systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        .tint(StepUpColors.primary)
        // 내 정보 묶음(Features/Profile): 푸시 등록 · 링크로 고른 탭
        .modifier(AccountBoot(selection: $selection))
        // 크루 · 번개가 출발하면 러닝 화면은 러닝 탭이 덮는다
        .onChange(of: model.together.runTabRequest) { _, _ in selection = .run }
        // 크루 · 번개 출발 연출(3 · 2 · 1 · StepUP!) — 끝나는 때가 서버 출발 시각
        .overlay {
            if let from = model.together.launchOverlayFrom {
                RunCountdownOverlay(startedAt: from) {
                    if model.together.launchOverlayFrom == from { model.together.launchOverlayFrom = nil }
                }
                .transition(.opacity)
            }
        }
        // 되살린 모임 러닝 — 대기실 · 박동을 다시 잇는다
        .task { model.together.adoptRecoveredRun() }
        .onChange(of: model.run.group?.partyId) { _, _ in model.together.adoptRecoveredRun() }
        // 러닝 홈의 수리 · 신발 고르기 → 신발 탭
        .onReceive(NotificationCenter.default.publisher(for: .stepUpOpenTab)) { note in
            if let raw = note.object as? String, let tab = Tab(rawValue: raw) { selection = tab }
        }
    }

    @ViewBuilder private func screen(for tab: Tab) -> some View {
        switch tab {
        case .run: RunTabView()
        case .shoes: ShoesTabView()
        case .items: ItemsTabView()
        case .me: ProfileView()
        case .together: TogetherTabView()
        default: PlaceholderScreen(title: L(tab.titleKey))
        }
    }
}

/// 화면을 만들기 전 자리 — 제목만(예시 숫자 · 가짜 잔액을 그리지 않는다)
struct PlaceholderScreen: View {
    let title: String

    var body: some View {
        NavigationStack {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StepUpColors.background.ignoresSafeArea())
                .navigationTitle(title)
        }
    }
}
