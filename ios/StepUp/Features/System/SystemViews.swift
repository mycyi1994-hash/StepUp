import SwiftUI

/// 시작 · 첫 답 기다리기 — 로고 하나(안드로이드 `SplashScreen` · `LaunchScene(Loading)` 의 자리)
struct LaunchView: View {
    var showsProgress = false

    var body: some View {
        VStack(spacing: 24) {
            // 실행 화면(Info.plist UILaunchScreen)과 같은 로고 · 같은 크기 — 이어 보이게
            Image("Wordmark")
                .resizable()
                .scaledToFit()
                .frame(height: 52)
                .accessibilityLabel("StepUp")
            if showsProgress { ProgressView().tint(StepUpColors.secondaryLabel) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StepUpColors.background.ignoresSafeArea())
    }
}

/// 강제 업데이트(서버 0120) — 서버가 이 판을 더는 받지 않는다(안드로이드 `UpdateRequiredScreen`)
struct UpdateRequiredView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer()
            Text(L("tb_update_title")).stepUpText(StepUpType.largeTitle).foregroundStyle(StepUpColors.label)
            Text(L("tb_update_body")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
            Spacer()
            // App Store 앱으로(앱 번호가 아직 자리 값이면 App Store 검색)
            PrimaryButton(title: L("tb_update_action")) {
                openURL(model.service.config.updateURL)
            }
            .accessibilityIdentifier("update-open-store")
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 24)
        .background(StepUpColors.background.ignoresSafeArea())
    }
}
