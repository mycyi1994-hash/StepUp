import SwiftUI

/// 내 러닝 기록(안드로이드 `RecordsScreen` 의 목록 몫) — 이 폰에 남은 이 계정의 러닝, 최근 것 먼저.
/// 금액은 서버가 확인한 러닝에만("+N SUP"), 그 밖은 확인 중 · 무효 · 거절 글.
struct RunHistoryView: View {
    @Environment(AppModel.self) private var model
    let onOpen: (Int64) -> Void

    var body: some View {
        // 올리기가 끝나면(서버 답) 목록을 다시 그린다
        let _ = model.run.uploading
        let runs = model.run.myRuns
        Group {
            if runs.isEmpty {
                VStack(spacing: 8) {
                    Text(L("rec_empty_title"))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("rec_empty_body"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(runs) { run in
                            Button { onOpen(run.startedAt) } label: { RunHistoryRow(run: run) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("run-history-row")
                        }
                    }
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.vertical, 12)
                }
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("rec_title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum RunDateText {
    /// 안드로이드 날짜 모양(rec_row_date_pattern 등)을 이 기기 언어로
    static func text(_ ms: Int64, patternKey: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L(patternKey)
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }
}

private struct RunHistoryRow: View {
    let run: SavedRun

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(RunDateText.text(run.startedAt, patternKey: "rec_row_date_pattern"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Text(String(format: "%.2f km", run.distanceMeters / 1000))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                Text(RunClockText.text(seconds: run.elapsedSec))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 0)
            Text(status)
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(run.upload == .signed ? StepUpColors.accentText : StepUpColors.secondaryLabel)
                .multilineTextAlignment(.trailing)
            Image(systemName: "chevron.right").foregroundStyle(StepUpColors.tertiaryLabel)
        }
        .padding(16)
        .runCard(radius: 18)
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        switch run.upload {
        case .signed: return L("dr_tick_goal", SupText.earned(run.pointsAwarded ?? 0))
        case .rejected: return L("result_settle_rejected")
        case .pending, .failed: return run.needsUpload ? L("result_settle_pending") : L("result_settle_void")
        }
    }
}

/// 러닝 상세 — 기록 · 보상(서버 확인 금액 · 판정 까닭) · 1km 구간 · 경로 지도
struct RunDetailView: View {
    @Environment(AppModel.self) private var model
    let startedAt: Int64

    var body: some View {
        let _ = model.run.uploading
        Group {
            if let run = model.run.myRuns.first(where: { $0.startedAt == startedAt }) {
                content(run)
            } else {
                Color.clear
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("rec_detail_title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ run: SavedRun) -> some View {
        let track = RunTrack.decode(run.track)
        let splits = RunLaps.splits(run.laps ?? [])
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(RunDateText.text(run.startedAt, patternKey: "rec_detail_date_pattern"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(String(format: "%.2f", run.distanceMeters / 1000))
                        .stepUpText(StepUpType.numberLarge)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("lite_run_km"))
                        .stepUpText(StepUpType.unit)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                HStack(spacing: 0) {
                    stat(L("lite_run_time"), RunClockText.text(seconds: run.elapsedSec))
                    stat(L("lite_run_pace"), RunPace.text(secPerKm: RunPace.secPerKm(seconds: run.elapsedSec, meters: run.distanceMeters)))
                    stat(L("lite_run_steps"), RunGrouped.text(run.countedSteps))
                }
                .padding(.vertical, 14)
                .runCard(radius: 18)

                RunRewardCard(run: run)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .runCard(radius: 18)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("run-detail-reward")

                if !splits.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("coach_splits_title"))
                            .stepUpText(StepUpType.rowTitle)
                            .foregroundStyle(StepUpColors.label)
                        ForEach(Array(splits.enumerated()), id: \.offset) { index, seconds in
                            Text(L("coach_split_cd", index + 1, RunPace.text(secPerKm: Double(seconds))))
                                .stepUpText(StepUpType.rowSubtitle)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .runCard(radius: 18)
                }

                if track.count >= 2 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("rec_route"))
                            .stepUpText(StepUpType.rowTitle)
                            .foregroundStyle(StepUpColors.label)
                        RunRouteMap(track: track)
                            .frame(height: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.vertical, 12)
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
