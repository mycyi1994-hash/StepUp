import SwiftUI
import UIKit

extension Notification.Name {
    /// 다른 탭으로 — object 는 MainTabView.Tab 의 rawValue("shoes" 등). 러닝 홈의 수리 · 신발 고르기가 신발 탭을 연다
    static let stepUpOpenTab = Notification.Name("stepUpOpenTab")
}

enum RunTabLinks {
    @MainActor static func openShoes() {
        NotificationCenter.default.post(name: .stepUpOpenTab, object: "shoes")
    }
}

/// 러닝 홈(안드로이드 `HomeContent`, 시안 C1) — 러너 레벨 · 오늘 적립 남은 시간 · 오늘 걸음 카드 → 오늘의 보상 막대 → 지금 신은 신발 → 러닝 시작.
/// 숫자는 모두 서버 값(모르면 "—"). 주 행동은 러닝 시작 하나 — 누르면 러닝 시작 메뉴.
struct RunHomeView: View {
    @Environment(AppModel.self) private var model
    let onStart: () -> Void

    private var run: RunController { model.run }
    private var home: RunHomeModel { model.run.home }

    @State private var todayShown = false
    @State private var levelInfoShown = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let problem = run.problem {
                        RunProblemCard(problem: problem)
                    }
                    RunLevelCard(level: home.level, earnMinutes: home.earnMinutes, energyFraction: home.energyFraction,
                                 bar: home.bar(pendingSteps: run.pendingStepsToday),
                                 onLevelInfo: home.runnerLevel == nil ? nil : { levelInfoShown = true },
                                 onToday: { todayShown = true })
                    if let need = run.stepBoxNews {
                        RunNoticeLine(title: L("step_box_notice_title"), detail: L("step_box_notice_body", need)) {
                            run.stepBoxNews = nil
                        }
                    }
                    if let bar = home.bar(pendingSteps: run.pendingStepsToday) {
                        RunRewardBarCard(bar: bar)
                    }
                    RunShoeCard(shoe: home.shoe, loaded: home.shoesLoaded)
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            PrimaryButton(title: L(run.isRecording ? "home_continue_run" : "home_start_run"), action: onStart)
                .accessibilityIdentifier("home-start-run")
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .refreshable { await run.refreshHome() }
        .sheet(isPresented: $todayShown) {
            RunTodaySheet().environment(model)
        }
        .sheet(isPresented: $levelInfoShown) {
            if let level = home.runnerLevel { RunnerLevelSheet(level: level) }
        }
    }
}

// MARK: - 카드

private struct RunCardBackground: ViewModifier {
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(StepUpColors.rim, lineWidth: StepUpMetrics.rimWidth))
    }
}

extension View {
    func runCard(radius: CGFloat = 24) -> some View { modifier(RunCardBackground(radius: radius)) }
}

/// 둥근 막대
struct RunBar: View {
    let fraction: Double
    var color: Color = StepUpColors.primary
    var secondary: Double? = nil
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(StepUpColors.fill)
                if let secondary, secondary > fraction {
                    Capsule().fill(color.opacity(0.3)).frame(width: proxy.size.width * min(1, max(0, secondary)))
                }
                if fraction > 0 {
                    Capsule().fill(color).frame(width: max(height, proxy.size.width * min(1, max(0, fraction))))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// 맨 위 카드 — 러너 레벨(서버에 없으면 그 줄 없음) · 오늘 적립 남은 시간 · 오늘 걸음
private struct RunLevelCard: View {
    let level: RunRunnerLevel?
    let earnMinutes: Int?
    let energyFraction: Double
    let bar: RunDailyBar?
    let onLevelInfo: (() -> Void)?
    let onToday: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let level {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L("rl_info_title"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                        Text(verbatim: "Lv.\(level.level)")
                            .stepUpText(StepUpType.numberRow)
                            .foregroundStyle(StepUpColors.label)
                            .accessibilityIdentifier("home-runner-level-value")
                        Spacer(minLength: 0)
                        if let onLevelInfo {
                            Button(action: onLevelInfo) {
                                Image(systemName: "info.circle")
                                    .foregroundStyle(StepUpColors.secondaryLabel)
                                    .frame(width: 44, height: 32)
                            }
                            .accessibilityLabel(L("rl_info_title"))
                            .accessibilityIdentifier("home-runner-level-info")
                        }
                    }
                    RunBar(fraction: level.progress, color: Color(red: 0.48, green: 0.36, blue: 1))
                    Text(level.stepsToNext.map { L("rl_card_to_next", RunGrouped.text($0)) } ?? L("rl_card_max"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .contain)
            }
            HStack(alignment: .top, spacing: 10) {
                tile(title: L("hc1_earn_left"), systemImage: "timer",
                     value: earnMinutes.map(String.init) ?? "—", unit: earnMinutes == nil ? nil : L("hc1_min_unit"),
                     fraction: earnMinutes == nil ? 0 : energyFraction, color: StepUpColors.primary,
                     foot: earnFoot)
                    .accessibilityIdentifier("home-earn-time")
                tile(title: L("home_total_steps"), systemImage: "figure.walk",
                     value: stepsValue, unit: nil, fraction: stepsFraction, color: StepUpColors.success,
                     foot: goalFoot)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onToday)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onToday() }
                    .accessibilityIdentifier("home-steps")
            }
        }
        .padding(18)
        .runCard(radius: 26)
    }

    private var earnFoot: String? {
        if earnMinutes == 0 { return L("hc1_refill") }
        if earnMinutes != nil, let minutes = level?.energyMinutes { return L("hc1_daily_minutes", minutes) }
        return nil
    }

    /// 오늘 걸음 — 서버가 센 러닝 걸음(오늘 상태일 때만)
    private var stepsValue: String {
        guard let bar, bar.known else { return "—" }
        return RunGrouped.text(bar.rewardSteps)
    }

    private var stepsFraction: Double {
        guard let bar, bar.known, bar.goal > 0 else { return 0 }
        return min(1, Double(bar.rewardSteps) / Double(bar.goal))
    }

    private var goalFoot: String? {
        guard let bar, bar.known, bar.goal > 0 else { return nil }
        return L("home_goal_short", RunGrouped.text(bar.goal))
    }

    private func tile(title: String, systemImage: String, value: String, unit: String?, fraction: Double, color: Color, foot: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .lineLimit(2)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value)
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .stepUpText(StepUpType.unit)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            RunBar(fraction: fraction, color: color, height: 6)
            if let foot {
                Text(foot)
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
    }
}

/// 오늘의 보상 막대(0118) — 눈금 · 받은 것은 서버 값, 확인 중 걸음은 옅게
private struct RunRewardBarCard: View {
    let bar: RunDailyBar

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .leading) {
                RunBar(fraction: bar.confirmedFraction, color: StepUpColors.primary, secondary: bar.pendingFraction, height: 10)
                GeometryReader { proxy in
                    ForEach(bar.slots, id: \.steps) { slot in
                        Image(systemName: slot.got ? "checkmark.circle.fill" : (slot.goal ? "flag.circle.fill" : "gift.circle.fill"))
                            .font(.system(size: 18))
                            .foregroundStyle(slot.got ? StepUpColors.success : StepUpColors.secondaryLabel)
                            .background(Circle().fill(StepUpColors.card))
                            .position(x: max(9, min(proxy.size.width - 9, proxy.size.width * slot.position)), y: proxy.size.height / 2)
                    }
                }
            }
            .frame(height: 22)
            HStack(alignment: .firstTextBaseline) {
                Text(lineText)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if bar.pendingSteps > 0 {
                    Text(L("dr_pending", RunGrouped.text(bar.pendingSteps)))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.accentText)
                }
            }
        }
        .padding(16)
        .runCard(radius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-reward-line")
    }

    /// 안드로이드 `rewardLineText` — 다음 보상 · 확인 중 · 모두 받음 + 연속
    private var lineText: String {
        guard bar.known else { return L("dr_loading") }
        var head = ""
        if let next = bar.next {
            let left = RunGrouped.text(next.stepsLeft)
            let sup = next.bonus.map { RunDailyBar.supText($0) }
            if next.box && next.goal, let sup { head = L("dr_next_box_goal", left, sup) }
            else if next.goal, let sup { head = L("dr_next_goal", left, sup) }
            else if next.goal { head = L("dr_next_goal_plain", left) }
            else { head = L("dr_next_box", left) }
        } else if bar.waiting {
            head = L("dr_waiting")
        } else if bar.allGot {
            head = L("dr_all_got")
        }
        var tail: String?
        if let streak = bar.streak, streak >= 2 {
            tail = bar.goalPaid != nil ? L("dr_streak_today", streak) : L("dr_streak_if", streak)
        }
        return [head.isEmpty ? nil : head, tail].compactMap { $0 }.joined(separator: ", ")
    }
}

/// 지금 신은 신발 — 이름 · 등급 · Lv · 신발 수명 %, 수리는 신발 탭에서
private struct RunShoeCard: View {
    let shoe: RunShoe?
    let loaded: Bool

    var body: some View {
        if let shoe {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(RunShoeText.name(shoe))
                        .stepUpText(StepUpType.section)
                        .foregroundStyle(StepUpColors.label)
                        .lineLimit(2)
                    Text(L("run_free_check_grade_level", L(shoe.tierKey), shoe.level))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L("hc1_shoe_life"))
                                .stepUpText(StepUpType.caption)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                            Spacer()
                            Text(verbatim: "\(shoe.percent)%")
                                .stepUpText(StepUpType.rowTitle)
                                .foregroundStyle(shoe.repairUrgent ? StepUpColors.live : StepUpColors.label)
                        }
                        RunBar(fraction: Double(shoe.percent) / 100, color: shoe.repairUrgent ? StepUpColors.live : StepUpColors.primary)
                    }
                    if shoe.percent < 100 {
                        Button(L("v12_repair_short")) { RunTabLinks.openShoes() }
                            .stepUpText(StepUpType.smallButton)
                            .foregroundStyle(shoe.repairUrgent ? StepUpColors.live : StepUpColors.label)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(Capsule().fill(StepUpColors.fill))
                            .accessibilityIdentifier("home-shoe-repair")
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .runCard()
            .accessibilityIdentifier("home-shoe")
        } else if loaded {
            Button { RunTabLinks.openShoes() } label: {
                HStack {
                    Text(L("v12_home_shoe_none"))
                        .stepUpText(StepUpType.body)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    Spacer()
                    Text(L("v12_home_shoe_pick"))
                        .stepUpText(StepUpType.smallButton)
                        .foregroundStyle(StepUpColors.accentText)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(StepUpColors.accentText)
                }
                .padding(20)
                .runCard(radius: 22)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home-shoe-none")
        }
    }
}

enum RunShoeText {
    /// 도감 이름(shoe_<모델>) — 없으면 등급 이름
    static func name(_ shoe: RunShoe) -> String {
        if let key = shoe.nameKey {
            let name = L(key)
            if name != key { return name }
        }
        return L(shoe.tierKey)
    }
}

/// 한 줄 알림(눌러 닫음)
struct RunNoticeLine: View {
    let title: String
    let detail: String?
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "gift.fill").foregroundStyle(StepUpColors.accentText)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                if let detail {
                    Text(detail).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(StepUpColors.secondaryLabel)
            }
            .accessibilityLabel(L("common_close"))
        }
        .padding(16)
        .runCard(radius: 18)
    }
}

/// 시작하지 못한 까닭 한 장 — 권한이면 설정 열기
struct RunProblemCard: View {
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
        .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.errorFill))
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
