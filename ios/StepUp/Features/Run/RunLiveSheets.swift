import SwiftUI

/// 러닝 정보 시트(안드로이드 `RunDetailsContent` E03 — 자유 러닝 몫): 시간 | 거리, 목표와 달성률(수정), 선택한 코스, 현재 속도 | 내구도, 까닭 줄.
/// 자유 러닝에는 보상 칸이 없다. 멈춘 뒤에는 "저장하지 않고 종료"가 아래에.
struct RunDetailsUi: Equatable {
    var time: String
    var km: String
    var goalKm: Double
    var goalFraction: Double
    var speed: String
    var durability: String
    var reasons: [String] = []
    /// 고른 코스 이름 — 없으면 "코스 없음"
    var courseName: String? = nil
    /// 목표를 고칠 수 있는가(코스 러닝은 코스 거리가 목표)
    var goalEditable = true
}

struct RunDetailsSheet: View {
    let ui: RunDetailsUi
    var canDiscard = false
    let onEditGoal: () -> Void
    let onDiscard: () -> Void
    let onClose: () -> Void
    /// "코스 고르기 / 코스 보기"(안드로이드 `onCourse`)
    var onCourse: (() -> Void)? = nil

    var body: some View {
        RunSheetPanel(onClose: onClose) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("run_details_title")).runText(24, .extraBold).foregroundStyle(RunTone.text)
                    Spacer().frame(height: 14)
                    RunStatRow(stats: [RunStat(label: L("run_label_time"), value: ui.time),
                                       RunStat(label: L("run_label_distance"), value: ui.km, unit: "km")], valueSize: 34)
                    Spacer().frame(height: 14)
                    goalCard
                    Spacer().frame(height: 10)
                    courseCard
                    Spacer().frame(height: 10)
                    RunStatRow(stats: [RunStat(label: L("run_speed_now"), value: ui.speed, unit: "km/h", tag: "run-speed"),
                                       RunStat(label: L("run_durability"), value: ui.durability, unit: "%", tag: "run-durability")],
                               framed: true, valueSize: 26)
                    ForEach(ui.reasons, id: \.self) { reason in
                        RunNotice(title: reason, kind: .warn).padding(.top, 10).accessibilityIdentifier("run-details-reason")
                    }
                    if canDiscard {
                        Button(action: onDiscard) {
                            Text(L("run_discard_from_details")).runText(15, .medium).foregroundStyle(StepUpColors.live)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("run-details-discard")
                    }
                }
                .accessibilityIdentifier("run-details")
            }
            .frame(maxHeight: 560)
            .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 14)
            PrimaryButton(title: L("run_close"), arrow: false, action: onClose)
                .accessibilityIdentifier("run-details-close")
        }
        .fitSheet()
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("run_goal_distance")).runText(14, .medium).foregroundStyle(RunTone.label)
                    RunBigNumber(value: String(format: "%.1f", ui.goalKm), unit: "km", size: 34)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(L("run_goal_rate")).runText(13, .medium).foregroundStyle(RunTone.label)
                        if ui.goalEditable {
                            Button(action: onEditGoal) {
                                Text(L("run_goal_edit")).runText(13, .semibold).foregroundStyle(RunTone.text)
                                    .padding(.horizontal, 12).padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("run-details-goal-edit")
                        }
                    }
                    RunBigNumber(value: "\(Int(ui.goalFraction * 100))", unit: "%", size: 34, color: RunTone.cobaltText, unitColor: RunTone.cobaltText)
                }
            }
            RunMeter(fraction: ui.goalFraction, height: 10)
        }
        .padding(16)
        .runPanel()
        .accessibilityIdentifier("run-details-goal")
    }

    /// 선택한 코스 — 이름(없으면 "코스 없음") · 코스 고르기 / 코스 보기
    private var courseCard: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_selected_course")).runText(13, .medium).foregroundStyle(RunTone.label)
                Text(ui.courseName ?? L("course_none_title")).runText(18, .bold).foregroundStyle(RunTone.text).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onCourse {
                Button(action: onCourse) {
                    Text(L(ui.courseName != nil ? "run_view_course" : "run_pick_course")).runText(14, .semibold).foregroundStyle(RunTone.text)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RunTone.panelEdge, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("run-details-course-open")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .runPanel()
        .accessibilityIdentifier("run-details-course")
    }
}

/// E02 — 러닝 목표 수정(안드로이드 `GoalEditContent`): − / 값 / +(0.5km, 1 ~ 42) · 적용 · 취소
struct RunGoalEditSheet: View {
    let km: Double
    let onMinus: () -> Void
    let onPlus: () -> Void
    let onApply: () -> Void
    let onCancel: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onCancel) {
            Text(L("run_goal_sheet_title")).runText(24, .extraBold).foregroundStyle(RunTone.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(L("run_goal_sheet_body")).runText(15, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 6)
            Spacer().frame(height: 16)
            HStack {
                step("−", L("run_goal_minus"), onMinus, "run-goal-minus")
                RunBigNumber(value: String(format: "%.1f", km), unit: "km", size: 56, unitSize: 26)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("run-goal-value")
                step("+", L("run_goal_plus"), onPlus, "run-goal-plus")
            }
            Text(L("run_goal_step_note")).runText(14).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 8)
            Spacer().frame(height: 20)
            PrimaryButton(title: L("run_goal_apply"), arrow: false, action: onApply).accessibilityIdentifier("run-goal-apply")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_cancel"), action: onCancel).accessibilityIdentifier("run-goal-cancel")
        }
        .fitSheet()
    }

    private func step(_ label: String, _ description: String, _ action: @escaping () -> Void, _ tag: String) -> some View {
        Button {
            FeedbackCue.stepper.play()
            action()
        } label: {
            Text(label).runText(32, .bold, height: 1.0).foregroundStyle(RunTone.text)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: 14).fill(RunTone.secondaryFace))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(description)
        .accessibilityIdentifier(tag)
    }
}

/// 지도 크게 보기(안드로이드 `RunFullMapContent`) — 머리 ← · 큰 제목 · 지도 · 달린 거리 | 시간 · 상태 · 러닝으로 돌아가기
struct RunFullMapView<Map: View>: View {
    let distance: String
    let time: String
    let paused: Bool
    let onClose: () -> Void
    @ViewBuilder let map: () -> Map

    var body: some View {
        VStack(spacing: 0) {
            RunCrumbBar(title: "", onBack: onClose)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_full_map_title")).runText(30, .extraBold, height: 1.25).tracking(-1.35).foregroundStyle(RunTone.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer().frame(height: 12)
                map()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: RunTone.cardRadius))
                    .stepUpRim(RoundedRectangle(cornerRadius: RunTone.cardRadius), .surface)
                Spacer().frame(height: 12)
                VStack(spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        RunStatRow(stats: [RunStat(label: L("run_label_run_distance"), value: distance, unit: "km"),
                                           RunStat(label: L("run_label_time"), value: time)], valueSize: 26)
                        VStack(spacing: 4) {
                            Text(L("run_state_label")).runText(13).foregroundStyle(RunTone.label)
                            HStack(spacing: 7) {
                                // 안드로이드는 멈춘 동안도 `RunPillKind.Live`(초록 점)
                                Circle().fill(StepUpColors.success).frame(width: 7, height: 7)
                                Text(L(paused ? "run_paused_title" : "run_status_recording")).runText(14, .medium).foregroundStyle(RunTone.text)
                                    .lineLimit(1)
                            }
                            .frame(minHeight: 28)
                        }
                    }
                    PrimaryButton(title: L("run_back_to_run"), arrow: false, action: onClose)
                        .accessibilityIdentifier("run-full-map-close")
                }
                .padding(16)
                .runPanel()
            }
            .padding(.horizontal, RunTone.gutter)
            Spacer().frame(height: 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("run-full-map")
    }
}

/// 저장하지 않고 끝낼까요?(안드로이드 `FreeDiscardSheetContent`) — 시간 · 거리 · 돌아가기 | 삭제(빨강)
struct RunDiscardSheet: View {
    let time: String
    let distance: String?
    let onDiscard: () -> Void
    let onCancel: () -> Void

    var body: some View {
        RunSheetPanel(onClose: nil) {
            RunSheetText(L("run_free_discard_title"), note: L("run_free_discard_body"))
            HStack(spacing: 16) {
                Text(time).runText(16, .semibold).foregroundStyle(RunTone.label)
                if let distance { Text("\(distance) km").runText(16, .semibold).foregroundStyle(RunTone.label) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            Spacer().frame(height: 18)
            HStack(spacing: 10) {
                SecondaryButton(title: L("runflow_discard_back"), action: onCancel).accessibilityIdentifier("run-discard-back")
                Button(action: onDiscard) {
                    Text(L("run_free_discard_confirm")).stepUpText(StepUpType.button).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .background(Capsule().fill(RunTone.dangerText))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-discard-confirm")
            }
        }
        .fitSheet()
        .accessibilityIdentifier("run-discard-dialog")
    }
}
