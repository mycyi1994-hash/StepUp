import SwiftUI
import UIKit

/// 달리는 중 — 시간 · 거리 · 페이스 · 걸음, 버튼은 일시정지(다시 달리기) · 정지(1초 길게).
/// 보상 · SUP 글은 두지 않는다(안드로이드 자유 러닝 화면과 같다 — 서버가 확인하기 전 금액을 말하지 않는다).
struct RunningView: View {
    @Environment(AppModel.self) private var model
    let engine: RunEngine
    let now: Int64

    @State private var holdFill: CGFloat = 0
    @State private var stopped = false
    @State private var showTip = false

    var body: some View {
        VStack(spacing: 16) {
            Text(L("hv3_solo"))
                .stepUpText(StepUpType.navTitle)
                .foregroundStyle(StepUpColors.label)
                .padding(.top, 8)

            bands

            Spacer(minLength: 0)

            VStack(spacing: 4) {
                Text(String(format: "%.2f", engine.liveKm))
                    .stepUpText(StepUpType.numberPoster)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityIdentifier("run-distance")
                Text(L("lite_run_km"))
                    .stepUpText(StepUpType.unit)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }

            HStack(spacing: 0) {
                stat(L("lite_run_time"), RunClockText.text(seconds: engine.elapsedSec(now: now)))
                stat(L("lite_run_pace"), RunPace.text(secPerKm: engine.paceSecPerKm(now: now)))
                stat(L("lite_run_steps"), "\(engine.steps)")
            }
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.card))

            Spacer(minLength: 0)

            if showTip {
                Text(L("lite_run_hold_tip"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .transition(.opacity)
            }

            HStack(spacing: 12) {
                pauseButton
                stopButton
            }
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 띠(과속 · 멈춤 · 일시정지)

    @ViewBuilder private var bands: some View {
        if let streak = engine.liveOverspeed(now: now) {
            band(L("run_overspeed_band", RunOverspeed.secondsLeft(streak, now: now)), body: L("run_overspeed_body"), alert: true)
        } else if engine.paused {
            band(L("run_status_paused"), body: nil, alert: false)
        } else if engine.isStill(now: now) {
            band(L("run_still_title"), body: L("run_still_body"), alert: false)
        }
    }

    private func band(_ title: String, body: String?, alert: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(alert ? StepUpColors.live : StepUpColors.label)
            if let body {
                Text(body)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(alert ? StepUpColors.errorFill : StepUpColors.card))
        .accessibilityElement(children: .combine)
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

    // MARK: - 버튼

    private var pauseButton: some View {
        Button {
            if engine.paused { model.run.resume() } else { model.run.pause() }
        } label: {
            Label(engine.paused ? L("lite_run_resume") : L("lite_run_pause"),
                  systemImage: engine.paused ? "play.fill" : "pause.fill")
                .stepUpText(StepUpType.button)
                .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                .foregroundStyle(StepUpColors.onPrimary)
                .background(Capsule().fill(StepUpColors.primary))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("run-pause")
    }

    /// 정지 — 1초 꾹 눌러야 끝난다(짧게 누르면 안내만, 안드로이드 `run-finish`)
    private var stopButton: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(StepUpColors.fill)
            GeometryReader { proxy in
                Capsule()
                    .fill(StepUpColors.live.opacity(0.35))
                    .frame(width: proxy.size.width * holdFill)
            }
            Label(L("lite_run_hold_end"), systemImage: "stop.fill")
                .stepUpText(StepUpType.button)
                .foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight, maxHeight: StepUpMetrics.buttonHeight)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: 1, maximumDistance: 40) {
            stopped = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            model.run.stop()
        } onPressingChanged: { pressing in
            withAnimation(pressing ? .linear(duration: 1) : .easeOut(duration: 0.15)) {
                holdFill = pressing ? 1 : 0
            }
            if !pressing && !stopped {
                withAnimation { showTip = true }
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    withAnimation { showTip = false }
                }
            }
        }
        .accessibilityLabel(L("lite_run_hold_end"))
        .accessibilityHint(L("lite_run_hold_tip"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.run.stop() }
        .accessibilityIdentifier("run-finish")
    }
}
