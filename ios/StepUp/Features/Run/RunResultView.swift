import StoreKit
import SwiftUI

/// 러닝 결과 — 기록(거리 · 시간 · 페이스 · 걸음)이 주인공이고, 보상은 **서버가 답한 뒤에만** 금액을 보인다.
/// 서버 확인 전에는 "확인 중" · "정산 대기"만(앱이 셈한 금액 · "적립 완료"를 미리 쓰지 않는다).
struct RunResultView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.requestReview) private var requestReview
    let run: SavedRun

    @State private var reviewAsked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("lite_run_result_title"))
                    .stepUpText(StepUpType.largeTitle)
                    .foregroundStyle(StepUpColors.label)
                    .padding(.top, 24)

                if run.overspeedStopped {
                    Text(L("run_overspeed_result"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.live)
                }
                if run.shoeWornOut == true {
                    Text(model.run.home.wornPercent.map { L("roots_run_worn_result", $0) } ?? L("run_shoe_worn_result"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }

                VStack(spacing: 4) {
                    Text(String(format: "%.2f", run.distanceMeters / 1000))
                        .stepUpText(StepUpType.numberPoster)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("lite_run_km"))
                        .stepUpText(StepUpType.unit)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 0) {
                    stat(L("lite_run_time"), RunClockText.text(seconds: run.elapsedSec))
                    stat(L("lite_run_pace"), RunPace.text(secPerKm: RunPace.secPerKm(seconds: run.elapsedSec, meters: run.distanceMeters)))
                    stat(L("lite_run_steps"), "\(run.countedSteps)")
                }
                .padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))

                RunRewardCard(run: run)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("run-reward")
            }
            .padding(.horizontal, StepUpMetrics.gutter)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: L("lite_run_done"), arrow: false) { model.run.dismissResult() }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 12)
        }
        // 서버가 적립을 확인한 러닝 · 확인된 러닝 3번 이상 · 30일에 한 번(내 정보 묶음의 `ReviewRequest`)
        .onChange(of: run.upload, initial: true) { _, upload in askReview(upload) }
    }

    private func askReview(_ upload: SavedRun.Upload) {
        guard !reviewAsked, upload == .signed else { return }
        let confirmed = model.run.myRuns.filter { $0.upload == .signed }.count
        guard ReviewRequest.shouldAskAfterRun(runs: confirmed, confirmed: true) else { return }
        reviewAsked = true
        ReviewRequest.markShown()
        Task {
            // 금액이 먼저 보이게 잠깐 뒤에
            try? await Task.sleep(for: .seconds(1.5))
            requestReview()
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .stepUpText(StepUpType.numberStat)
                .foregroundStyle(StepUpColors.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .stepUpText(StepUpType.unit)
                .foregroundStyle(StepUpColors.secondaryLabel)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// 보상 칸 — 서버 답(signed · rejected)이 있을 때만 금액 · "적립 완료". 결과 화면 · 기록 상세가 함께 쓴다
struct RunRewardCard: View {
    @Environment(AppModel.self) private var model
    let run: SavedRun

    var body: some View {
        reward
    }

    private var status: RunRewardStatus {
        RunRewardStatus.of(run, uploading: model.run.uploading, online: model.run.online, needsSignIn: model.run.needsSignIn)
    }

    @ViewBuilder private var reward: some View {
        switch status {
        case .confirmed(let points, let reasons):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_done"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Text(L("dr_tick_goal", SupText.earned(points)))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                reasonLine(reasons, zero: points <= 0)
            }
        case .rejected(let reasons):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_rejected"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                reasonLine(reasons, zero: true)
            }
        case .voided(let mock):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_void"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(mock ? L("run_reason_mock") : L("run_reason_none"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                Text(L("run_checking"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
            }
        case .waiting:
            Text(L("result_settle_pending"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
        case .signIn:
            Text(L("onb_login_again_title"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
        }
    }

    @ViewBuilder private func reasonLine(_ kinds: [RunVerdictReason.Kind], zero: Bool) -> some View {
        let sentences = kinds.map { L($0.stringKey) }.joined(separator: " ")
        if zero {
            Text(sentences.isEmpty ? L("run_reason_none") : L("run_reason_zero", sentences))
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
        } else if !sentences.isEmpty {
            Text(sentences)
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
        }
    }

}

/// 결과 화면의 보상 칸 — 서버 답(signed · rejected)이 있을 때만 금액 · "적립 완료"
enum RunRewardStatus: Equatable {
    case confirmed(points: Double, reasons: [RunVerdictReason.Kind])
    case rejected(reasons: [RunVerdictReason.Kind])
    /// 폰이 무효로 보아 서버로 보내지 않는 러닝
    case voided(mock: Bool)
    case checking
    /// 끊겨 나중에 보낸다
    case waiting
    case signIn

    static func of(_ run: SavedRun, uploading: Bool, online: Bool, needsSignIn: Bool) -> RunRewardStatus {
        switch run.upload {
        case .signed:
            let points = run.pointsAwarded ?? 0
            return .confirmed(points: points, reasons: RunVerdictReason.signedNote(points: points, verdictReason: run.verdictReason ?? "")?.kinds ?? [])
        case .rejected:
            return .rejected(reasons: RunVerdictReason.rejectedNote(uploadError: run.uploadError).kinds)
        case .pending, .failed:
            if !run.needsUpload { return .voided(mock: run.mockLocation) }
            if needsSignIn { return .signIn }
            if uploading { return .checking }
            if !online || run.upload == .failed { return .waiting }
            return .checking
        }
    }
}

/// 받은 SUP 글 — 서버 소수 4자리로 맞춘 뒤 소수 1자리로 내린다(안드로이드 `formatSupDown` — 올려 보이지 않는다)
enum SupText {
    static func earned(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let ledger = (value * 10_000).rounded() / 10_000
        let down = (ledger * 10).rounded(.down) / 10
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        formatter.roundingMode = .down
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: down)) ?? String(format: "%.1f", down)
    }
}
