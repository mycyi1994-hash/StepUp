import ActivityKit
import SwiftUI
import WidgetKit

/// 잠금화면 · 다이내믹 아일랜드의 러닝 현황 — 시간 · 거리 · 페이스, 일시정지면 그 글.
/// 버튼은 일시정지 / 다시 달리기 하나(안드로이드 러닝 알림과 같다 — 끝내기는 앱에서).
@main
struct StepUpLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        RunLiveActivityWidget()
    }
}

struct RunLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunActivityAttributes.self) { context in
            RunLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(red: 0.027, green: 0.043, blue: 0.078))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RunMetric(label: context.attributes.distanceLabel, value: context.state.distanceText)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RunMetric(label: context.attributes.paceLabel, value: context.state.paceText)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        RunClock(state: context.state)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        if context.state.paused {
                            Text(context.attributes.pausedLabel)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.orange)
                        }
                        Spacer(minLength: 0)
                        RunPauseButton(attributes: context.attributes, paused: context.state.paused)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.run")
            } compactTrailing: {
                RunClock(state: context.state)
                    .frame(maxWidth: 64)
            } minimal: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.run")
            }
        }
    }
}

private struct RunLockScreenView: View {
    let attributes: RunActivityAttributes
    let state: RunActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(attributes.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                if state.paused {
                    Text(attributes.pausedLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.orange)
                }
            }
            HStack(alignment: .bottom, spacing: 16) {
                RunPauseButton(attributes: attributes, paused: state.paused)
                VStack(alignment: .leading, spacing: 2) {
                    Text(attributes.timeLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                    RunClock(state: state)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 0)
                RunMetric(label: attributes.distanceLabel, value: state.distanceText)
                RunMetric(label: attributes.paceLabel, value: state.paceText)
            }
        }
        .padding(16)
    }
}

private struct RunMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

/// 달리는 중이면 스스로 흐르는 시계, 멈췄으면 멈춘 시간
private struct RunClock: View {
    let state: RunActivityAttributes.ContentState

    var body: some View {
        Group {
            if let since = state.runningSince, !state.paused {
                Text(timerInterval: since...Date.distantFuture, countsDown: false)
            } else {
                Text(RunActivityClock.text(state.elapsedSec))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// 일시정지 / 다시 달리기 — 앱 안에서 돈다(RunPauseIntent · RunResumeIntent)
private struct RunPauseButton: View {
    let attributes: RunActivityAttributes
    let paused: Bool

    var body: some View {
        Group {
            if paused {
                Button(intent: RunResumeIntent()) { label("play.fill", attributes.resumeLabel) }
            } else {
                Button(intent: RunPauseIntent()) { label("pause.fill", attributes.pauseLabel) }
            }
        }
        .buttonStyle(.plain)
    }

    private func label(_ systemImage: String, _ text: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color(red: 0.24, green: 0.45, blue: 0.98)))
            .accessibilityLabel(text)
    }
}
