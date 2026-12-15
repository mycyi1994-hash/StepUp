import SwiftUI

/// 첫 화면 갈래 — 안드로이드 `StepUpRoot` 의 차례: 시작 → (강제 업데이트) → 로그인 → 접속 답 기다림 → 접속 코드 → 아래 탭.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 첫 설정(PRO · LITE 고르기)을 봤는가 — 안드로이드 stage 3
    @AppStorage(EditionChooserView.seenKey) private var setupSeen = false

    var body: some View {
        ZStack {
            StepUpColors.background.ignoresSafeArea()
            switch model.stage {
            case .launching: LaunchView()
            case .accessWaiting: LaunchView(showsProgress: true)
            case .updateRequired: UpdateRequiredView()
            case .login: LoginView()
            case .accessCode: AccessCodeHost()
            case .main:
                if setupSeen { MainTabView() } else { EditionChooserView(onDone: { setupSeen = true }) }
            }
        }
        // 앱 진입은 불투명도 180ms(시작 · 로그인 · 첫 사용 v1) — 동작 줄이기면 바로 바뀐다
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.stage)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            // 앱으로 돌아올 때마다 접속 상태를 다시 묻는다
            if phase == .active { Task { await model.refreshAccess() } }
        }
    }
}
