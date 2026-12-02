import SwiftUI

/// 시작 · 첫 답 기다리기 — 로고 하나(안드로이드 `SplashScreen` · `LaunchScene(Loading)` 의 자리)
struct LaunchView: View {
    var showsProgress = false

    var body: some View {
        VStack(spacing: 24) {
            Text("StepUp")
                .font(StepUpFont.sans(34, .black, relativeTo: .largeTitle))
                .italic()
                .foregroundStyle(StepUpColors.label)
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
            PrimaryButton(
                title: L("tb_update_action"),
                state: model.service.config.appStoreURL == nil ? .disabled : .idle
            ) {
                if let url = model.service.config.appStoreURL { openURL(url) }
            }
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 24)
        .background(StepUpColors.background.ignoresSafeArea())
    }
}
