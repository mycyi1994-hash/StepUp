import SwiftUI

enum RunDateText {
    /// 안드로이드 날짜 모양(rec_row_date_pattern 등)을 이 기기 언어로
    static func text(_ ms: Int64, patternKey: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L(patternKey)
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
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
