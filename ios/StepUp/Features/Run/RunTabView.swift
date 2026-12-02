import SwiftUI
import UIKit

/// 러닝 탭 — 혼자 러닝 시작(안드로이드 러닝 홈의 큰 주 버튼 하나). 달리는 동안 · 결과는 전체 화면으로 덮는다.
struct RunTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var starting = false

    private var run: RunController { model.run }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Spacer()
                Text(L("hv3_solo"))
                    .stepUpText(StepUpType.largeTitle)
                    .foregroundStyle(StepUpColors.label)
                if let problem = run.problem {
                    ProblemCard(problem: problem)
                }
                PrimaryButton(title: L("dv2_run_start"), state: starting ? .loading : .idle) {
                    starting = true
                    Task {
                        await run.start()
                        starting = false
                    }
                }
                .accessibilityIdentifier("run-start")
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(StepUpColors.background.ignoresSafeArea())
            .navigationTitle(L("tab_run"))
        }
        .fullScreenCover(isPresented: Binding(
            get: { run.isRecording || run.result != nil },
            set: { shown in if !shown { run.dismissResult() } }
        )) {
            RunSessionView()
                .environment(model)
        }
        .alert(
            L("lite_run_recovery_title"),
            isPresented: Binding(
                get: { run.recovery != nil && !run.isRecording },
                set: { _ in }
            )
        ) {
            Button(L("lite_run_recovery_resume")) { run.resumeRecovered() }
            Button(L("lite_run_recovery_finish"), role: .cancel) { run.finishRecovered() }
        } message: {
            Text(L("lite_run_recovery_body"))
        }
        .task { await run.uploadPending() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await run.uploadPending() } }
        }
    }
}

/// 시작하지 못한 까닭 한 장 — 권한이면 설정 열기
private struct ProblemCard: View {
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
        .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))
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

/// 달리는 중이면 러닝 화면, 끝났으면 결과
struct RunSessionView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let engine = model.run.engine {
                RunningView(engine: engine, now: model.run.now)
            } else if let result = model.run.result {
                RunResultView(run: result)
            } else {
                Color.clear
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }
}
