import SwiftUI
import UIKit

// MARK: - 오늘의 활동(안드로이드 HomeScreen.kt TodayActivity · TodayRewards · RewardTrack)

/// 오늘의 활동 시트 — 오늘의 보상(0118)이 있으면 러닝 걸음 · 목표 · 막대 · 하루 전체 걸음 · 이번 주 · 연속 · 목표 바꾸기,
/// 없으면 하루 걸음 · 목표 · 막대. 아래 거리 | 러닝 시간, 오늘의 SUP(서버 확인 값), "더 보기"(최근 7일 · 에너지), 확인.
struct RunTodaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var goalSheet = false
    @State private var week: [Int]?

    private var home: RunHomeModel { model.run.home }

    var body: some View {
        let today = RunGameDay.of(RunController.nowMs())
        let runs = model.run.myRuns.filter { RunGameDay.of($0.startedAt) == today }
        let bar = home.bar(pendingSteps: model.run.pendingStepsToday)
        let allDay = model.run.dailySteps.todaySteps
        RunSheetPanel(onClose: { dismiss() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("home_activity_title")).ktext(24, .extraBold).foregroundStyle(RunTone.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer().frame(height: 12)
                    if let bar {
                        rewards(bar, daily: home.rewards, allDay: allDay)
                    } else {
                        plain(allDay)
                    }
                    Spacer().frame(height: 12)
                    statRow(runs, allDay: bar == nil ? allDay : allDay)
                    Spacer().frame(height: 12)
                    supRow(runs)
                    Text(L("home_activity_sup_note")).runText(13).foregroundStyle(RunTone.label)
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 4)
                    more(allDay)
                }
                .accessibilityIdentifier("home-activity")
            }
            .scrollIndicators(.hidden)
            Spacer().frame(height: 14)
            PrimaryButton(title: L("home_activity_ok")) { dismiss() }
                .accessibilityIdentifier("home-details-ok")
        }
        .runSheetChrome()
        .sheet(isPresented: $goalSheet, onDismiss: { Task { await home.refresh() } }) {
            RunGoalSheet().environment(model)
        }
        .task { week = await model.run.dailySteps.lastSevenDays() }
    }

    // 오늘의 보상이 없을 때 — 하루 걸음 · 목표 · 막대 · %
    @ViewBuilder private func plain(_ steps: Int?) -> some View {
        let goal = home.goalRule.defaultGoal
        RunBigNumber(value: steps.map { RunGrouped.text($0) } ?? "—", unit: L("home_steps_unit"), size: 56, unitSize: 22)
            .frame(maxWidth: .infinity)
        Text(L("home_activity_goal", RunGrouped.text(goal))).runText(15).foregroundStyle(RunTone.label)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        Spacer().frame(height: 10)
        HStack(spacing: 10) {
            RunMeter(fraction: steps.map { min(1, Double($0) / Double(max(1, goal))) } ?? 0, height: 12)
            Text(steps.map { "\($0 * 100 / max(1, goal))%" } ?? "—").ktext(16, .extraBold).foregroundStyle(RunTone.cobaltText)
        }
        if let steps {
            Text(steps >= goal ? L("home_activity_done") : L("home_activity_left", RunGrouped.text(goal - steps)))
                .runText(13).foregroundStyle(RunTone.label).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 4)
        }
    }

    @ViewBuilder private func rewards(_ bar: RunDailyBar, daily: RunDailyRewards?, allDay: Int?) -> some View {
        RunBigNumber(value: bar.known ? RunGrouped.text(bar.rewardSteps) : "—", unit: L("home_steps_unit"), size: 56, unitSize: 22)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("home-activity-steps")
        Text(L("dr_sheet_today", bar.goal > 0 ? RunGrouped.text(bar.goal) : "—")).runText(15).foregroundStyle(RunTone.label)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        if let next = daily?.goalNext, bar.known {
            Text(L("dr_goal_next", RunGrouped.text(next))).ktext(13, .semibold).foregroundStyle(RunTone.cobaltText)
                .frame(maxWidth: .infinity).padding(.top, 2)
        }
        Spacer().frame(height: 12)
        RewardTrack(bar: bar, hole: RunTone.sheet)
        Spacer().frame(height: 6)
        Text(RewardLine.text(bar)).ktext(13).foregroundStyle(RunTone.label)
        Spacer().frame(height: 8)
        HStack {
            Text(L("dr_all_day_label")).ktext(15, .semibold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
            Text(allDay.map { RunGrouped.text($0) } ?? "—").ktext(15, .semibold).foregroundStyle(RunTone.label)
        }
        Text(L("dr_all_day_note")).ktext(12).foregroundStyle(RunTone.muted)
        if let daily, bar.known {
            Spacer().frame(height: 12)
            RunDivider()
            Spacer().frame(height: 10)
            Text(L("dr_week_title")).ktext(16, .bold).foregroundStyle(RunTone.text)
            if daily.weekTarget > 0 {
                weekRow(L("dr_week_box", RunGrouped.text(daily.weekTarget)),
                        daily.weekGot ? L("boxes_got") : L("boxes_steps_progress", RunGrouped.text(min(daily.stepsWeek, daily.weekTarget)), RunGrouped.text(daily.weekTarget)),
                        daily.weekGot ? 1 : Double(daily.stepsWeek) / Double(daily.weekTarget))
            }
            if let target = daily.surgeTarget, target > 0, let reward = daily.surgeReward {
                let steps = min(daily.surgeSteps ?? 0, target)
                weekRow(L("dr_surge", RunGrouped.text(target), RunDailyBar.supText(reward)),
                        daily.surgeClaimed ? L("boxes_got") : L("boxes_steps_progress", RunGrouped.text(steps), RunGrouped.text(target)),
                        daily.surgeClaimed ? 1 : Double(steps) / Double(target))
            }
            if let streak = daily.streak {
                Spacer().frame(height: 10)
                Text(L("dr_streak_title")).ktext(16, .bold).foregroundStyle(RunTone.text)
                let done = max(0, daily.goalPaid != nil ? streak : streak - 1)
                let inWeek = done == 0 ? 0 : (done - 1) % 7 + 1
                weekRow(L("dr_streak_week", inWeek),
                        daily.streakBoxIn.map { $0 <= 0 ? L("dr_streak_box_today") : L("dr_streak_box_in", $0) } ?? "",
                        Double(inWeek) / 7)
                if let best = daily.streakBest, best > 0 {
                    Text(L("dr_streak_best", best)).ktext(13).foregroundStyle(RunTone.label)
                }
            }
        }
        Spacer().frame(height: 10)
        Button { goalSheet = true } label: {
            HStack {
                Text(L("dr_goal_change")).ktext(15, .semibold).foregroundStyle(RunTone.cobaltText).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(RunTone.label)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-activity-change-goal")
    }

    private func weekRow(_ label: String, _ value: String, _ fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).ktext(14, .medium).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { Text(value).ktext(13, .semibold).foregroundStyle(RunTone.label) }
            }
            RunMeter(fraction: fraction, height: 6)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    /// 거리 | 러닝 시간 — 묶음 면(안드로이드 `RunStatRow(framed = true, valueSize = 30.sp)`)
    private func statRow(_ runs: [SavedRun], allDay: Int?) -> some View {
        let seconds = runs.filter { $0.localVerdict != .void }.reduce(Int64(0)) { $0 + max(0, $1.elapsedSec) }
        let km = allDay.map { String(format: "%.1f", RunStride.distanceMeters(steps: $0) / 1000) } ?? "—"
        return RunStatRow(stats: [
            RunStat(label: L("stat_distance"), value: km, unit: "km", tag: "home-activity-distance"),
            RunStat(label: L("home_activity_run_time"), value: "\(seconds / 60)", unit: L("home_activity_minutes"), tag: "home-activity-time"),
        ], framed: true, valueSize: 30)
    }

    /// 오늘의 SUP — 서버가 확인한 러닝의 적립만, 올리는 중이면 "확인 중"
    private func supRow(_ runs: [SavedRun]) -> some View {
        let signed = runs.filter { $0.upload == .signed }
        let earned = signed.isEmpty ? nil : signed.reduce(0) { $0 + ($1.pointsAwarded ?? 0) }
        return HStack(spacing: 8) {
            Text(L("home_activity_sup")).ktext(16, .bold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
            Text(earned.map { "+" + RunDailyBar.supText($0) } ?? "—").font(StepUpFont.number(28)).foregroundStyle(RunTone.cobaltText)
                .accessibilityIdentifier("home-activity-sup-value")
            if runs.contains(where: \.needsUpload) {
                Text(L("home_activity_checking")).runText(13, .semibold).foregroundStyle(RunTone.label)
                    .accessibilityIdentifier("home-activity-pending")
            }
        }
        .accessibilityIdentifier("home-activity-sup")
    }

    /// 더 보기 — 최근 7일 걸음 · 오늘 더 적립할 걸음(에너지)
    @ViewBuilder private func more(_ today: Int?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer().frame(height: 4)
            RunDivider()
            Text(L("home_activity_more")).ktext(14, .semibold).foregroundStyle(RunTone.label)
            RecordWeek(values: week)
            EnergyLine(steps: home.energySteps)
        }
        .padding(.top, 12)
    }
}

/// 막대 아래 한 줄(안드로이드 `rewardLineText`)
enum RewardLine {
    static func text(_ bar: RunDailyBar) -> String {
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
        return TextJoin.shown([head.isEmpty ? nil : head, tail])
    }
}

/// 보상 막대(안드로이드 `RewardTrack`) — 구간 같은 너비 · 진한 = 확인된 걸음 · 옅은 = 확인 중 · 받은 눈금 ✓, 아래 눈금 글
struct RewardTrack: View {
    let bar: RunDailyBar
    let hole: Color

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, size in
                let r: CGFloat = 9
                let h: CGFloat = 8
                let w = max(1, size.width - 2 * r)
                let top = size.height / 2 - h / 2
                func capsule(_ width: CGFloat) -> Path { Path(roundedRect: CGRect(x: r, y: top, width: width, height: h), cornerRadius: h / 2) }
                context.fill(capsule(w), with: .color(StepUpColors.separator))
                if bar.pendingFraction > bar.confirmedFraction {
                    context.fill(capsule(w * bar.pendingFraction), with: .color(StepUpColors.primary.opacity(0.3)))
                }
                if bar.confirmedFraction > 0 { context.fill(capsule(w * bar.confirmedFraction), with: .color(StepUpColors.primary)) }
                let cy = size.height / 2
                for slot in bar.slots {
                    let x = r + w * slot.position
                    let circle = Path(ellipseIn: CGRect(x: x - r, y: cy - r, width: 2 * r, height: 2 * r))
                    if slot.got {
                        context.fill(circle, with: .color(StepUpColors.primary))
                        var check = Path()
                        check.move(to: CGPoint(x: x - r * 0.42, y: cy + r * 0.02))
                        check.addLine(to: CGPoint(x: x - r * 0.1, y: cy + r * 0.34))
                        check.addLine(to: CGPoint(x: x + r * 0.46, y: cy - r * 0.32))
                        context.stroke(check, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    } else {
                        context.fill(circle, with: .color(hole))
                        context.stroke(Path(ellipseIn: CGRect(x: x - r + 1, y: cy - r + 1, width: 2 * r - 2, height: 2 * r - 2)),
                                       with: .color(StepUpColors.tertiaryLabel), lineWidth: 2)
                    }
                }
            }
            .frame(height: 18)
            HStack(spacing: 0) {
                ForEach(bar.slots, id: \.steps) { slot in
                    let reward = Self.reward(slot, bar)
                    let got = slot.got && bar.known
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(RunGrouped.text(slot.steps)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                        Text(got ? reward + " ✓" : reward).font(StepUpFont.sans(13, .semibold)).foregroundStyle(got ? StepUpColors.accentText : StepUpColors.label)
                            .lineLimit(2).multilineTextAlignment(.trailing)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L(got ? "dr_tick_got_cd" : "dr_tick_open_cd", RunGrouped.text(slot.steps), reward))
                }
            }
            .padding(.leading, 18)
        }
        .accessibilityIdentifier("home-reward-bar")
    }

    static func reward(_ slot: RunDailyBar.Slot, _ bar: RunDailyBar) -> String {
        let amount = (slot.got ? bar.goalPaid : nil) ?? bar.goalBonus
        let sup = amount.map { RunDailyBar.supText($0) }
        if slot.box && slot.goal { return sup.map { L("dr_tick_box_goal", $0) } ?? L("dr_tick_box_goal_plain") }
        if slot.goal { return sup.map { L("dr_tick_goal", $0) } ?? L("dr_tick_goal_plain") }
        return L("dr_tick_box")
    }
}

/// 큰 운동 숫자 + 단위(안드로이드 `RunNumber`) — 숫자 Saira, 단위 Paperlogy Medium
struct RunBigNumber: View {
    let value: String
    var unit: String?
    var size: CGFloat = 40
    var unitSize: CGFloat?
    var color: Color = RunTone.text
    var unitColor: Color = RunTone.label

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(value).font(StepUpFont.number(size)).foregroundStyle(color).lineLimit(1)
            if let unit {
                Text(" " + unit).runText(max(12, unitSize ?? size * 0.45), .medium, height: 1.1).foregroundStyle(unitColor).lineLimit(1)
            }
        }
        .minimumScaleFactor(0.5)
    }
}

/// 진행 막대(안드로이드 `RunMeter`) — 회색 길 위 블루 채움
struct RunMeter: View {
    let fraction: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(RunTone.track)
                let f = min(1, max(0, fraction))
                if f > 0 { Capsule().fill(RunTone.cobalt).frame(width: max(height, proxy.size.width * f)) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct RunStat {
    let label: String
    let value: String
    var unit: String?
    var tag: String?
    var accent = false
}

/// 수치 칸 줄(안드로이드 `RunStatRow`) — framed 면 RunCard(패널 · 16 · 둘레 선) 안에
struct RunStatRow: View {
    let stats: [RunStat]
    var framed = false
    var valueSize: CGFloat = 34

    var body: some View {
        let inner = HStack(alignment: .top, spacing: 12) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: 0) {
                    RunBigNumber(value: stat.value, unit: stat.unit, size: valueSize, unitSize: 12,
                                 color: stat.accent ? RunTone.cobaltText : RunTone.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(stat.tag ?? "")
                    Spacer().frame(height: 4)
                    Text(stat.label).runText(13).foregroundStyle(RunTone.label).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if framed {
            inner.padding(.horizontal, 16).padding(.vertical, 14).runPanel()
        } else {
            inner
        }
    }
}

extension View {
    /// 안드로이드 `RunCard` — 패널 면 · 모서리 16 · 둘레 선
    func runPanel(radius: CGFloat = RunTone.cardRadius) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: radius).fill(RunTone.panel))
            .stepUpRim(RoundedRectangle(cornerRadius: radius), .surface)
    }
}

/// 최근 7일 걸음(안드로이드 `RecordWeek`) — 오늘은 파랑, 그 앞은 옅게
private struct RecordWeek: View {
    let values: [Int]?

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let shown = values ?? Array(repeating: 0, count: 7)
        let maximum = max(1, shown.max() ?? 1)
        let formatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale.current
            f.setLocalizedDateFormatFromTemplate("EEE")
            return f
        }()
        VStack(alignment: .leading, spacing: 4) {
            Text(L("home_recent_week")).ktext(17, .bold, line: 24, tracking: -0.03).foregroundStyle(StepUpColors.label)
            HStack(spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    let isToday = index == 6
                    VStack(spacing: 0) {
                        Text(values == nil ? "—" : RunGrouped.text(shown[index])).font(StepUpFont.number(12))
                            .foregroundStyle(isToday ? StepUpColors.accentText : StepUpColors.secondaryLabel).lineLimit(1).minimumScaleFactor(0.6)
                        ZStack(alignment: .bottom) {
                            Color.clear
                            UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
                                .fill(StepUpColors.primary.opacity(isToday ? 1 : 0.4))
                                .frame(height: values == nil ? 2 : max(2, 40 * CGFloat(shown[index]) / CGFloat(maximum)))
                                .padding(.horizontal, 4)
                        }
                        .frame(height: 44)
                        Text(formatter.string(from: day)).ktext(12, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// 오늘 더 적립할 수 있는 걸음(안드로이드 `EnergyLine`) — 다 썼으면 충전까지 남은 시간
private struct EnergyLine: View {
    let steps: Int?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let calendar = Calendar.current
            let left = Int(calendar.startOfDay(for: context.date).addingTimeInterval(86_400).timeIntervalSince(context.date))
            let countdown = String(format: "%02d:%02d", left / 3600, (left % 3600) / 60)
            let empty = (steps ?? 1) <= 0
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").font(.system(size: 14)).foregroundStyle(empty ? StepUpColors.live : StepUpColors.primary)
                Text(steps == nil ? L("home_energy_loading")
                     : empty ? TextJoin.sentences([L("home_energy_empty"), L("home_recharge_in", countdown)])
                     : L("home_energy_can", RunGrouped.text(steps!)))
                    .ktext(14).foregroundStyle(empty ? StepUpColors.live : StepUpColors.secondaryLabel).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - 하루 러닝 목표(안드로이드 settings DailyGoalSheet · GoalSheetBody)

struct RunGoalSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Int?
    @State private var failed = false
    @State private var saving: Task<Void, Never>?

    private var home: RunHomeModel { model.run.home }

    var body: some View {
        let rule = home.goalRule
        let state = home.rewards
        let today = RunGameDay.of(RunController.nowMs())
        let current = shown ?? state?.goalNext ?? state?.goal
        let note: String = {
            if failed { return L("set_goal_save_failed") }
            guard let state else { return L("set_goal_note") }
            if !state.isFor(today: today) { return L("dr_goal_rule") }
            if let next = state.goalNext { return L("dr_goal_next_saved", RunGrouped.text(next), RunGrouped.text(state.goal)) }
            if state.rewardStepsToday > 0 { return L("dr_goal_from_tomorrow_today", RunGrouped.text(state.goal)) }
            return L("dr_goal_from_today")
        }()
        RunSheetPanel(onClose: { dismiss() }) {
            Text(L("set_goal")).ktext(20, .extraBold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 16)
            VStack(spacing: 16) {
                HStack {
                    step("−", enabled: (current ?? 0) > rule.min && current != nil, primary: false) { change(current, -rule.step, rule) }
                        .accessibilityLabel(L("set_goal_decrease", RunGrouped.text(rule.step)))
                    VStack(spacing: 0) {
                        Text(current.map { RunGrouped.text($0) } ?? "—").font(StepUpFont.number(62)).foregroundStyle(StepUpColors.label)
                            .lineLimit(1).minimumScaleFactor(0.6).accessibilityIdentifier("goal-value")
                        Text(L("set_goal_steps")).runText(17, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity)
                    step("+", enabled: current != nil && current! < rule.max, primary: true) { change(current, rule.step, rule) }
                        .accessibilityLabel(L("set_goal_increase", RunGrouped.text(rule.step)))
                }
                HStack(spacing: 12) {
                    fact(L("pv3_goal_as_distance"), current.map { String(format: "%.1f", RunStride.distanceMeters(steps: $0) / 1000) }, "km", prefix: L("pv3_about"))
                    fact(L("pv3_goal_when_met"), current.map { "+" + RunDailyBar.supText((Double($0) / 1000 * 2.5 * 100).rounded() / 100) }, "SUP")
                }
                .padding(.top, 6)
                Text(note).runText(15, failed ? .semibold : .medium).foregroundStyle(failed ? RunTone.dangerText : StepUpColors.secondaryLabel)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityIdentifier("goal-note")
            }
            Spacer().frame(height: 20)
            PrimaryButton(title: L("common_ok")) { dismiss() }.accessibilityIdentifier("goal-close")
        }
        .runSheetChrome()
        .accessibilityIdentifier("goal-sheet")
    }

    private func change(_ current: Int?, _ delta: Int, _ rule: RunShoeRules.Goal) {
        guard let base = current else { return }
        let next = rule.fit(base + delta)
        guard next != base else { return }
        shown = next
        saving?.cancel()
        saving = Task {
            let saved = await home.setGoal(next)
            guard !Task.isCancelled else { return }
            if let saved { failed = false; if saved != next { shown = saved } } else { failed = true; shown = nil }
        }
    }

    private func step(_ label: String, enabled: Bool, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).runText(32, .bold)
                .foregroundStyle(!enabled ? StepUpColors.tertiaryLabel : (primary ? Color.white : StepUpColors.label))
                .frame(width: 64, height: 64)
                .background(Circle().fill(!enabled ? StepUpColors.fill.opacity(0.6) : (primary ? StepUpColors.primary : StepUpColors.fill)))
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
    }

    private func fact(_ label: String, _ value: String?, _ unit: String, prefix: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).runText(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let prefix, value != nil { Text(prefix).runText(19, .bold).foregroundStyle(StepUpColors.label) }
                RunBigNumber(value: value ?? "—", unit: value == nil ? nil : unit, size: 26, unitSize: 15, color: StepUpColors.label, unitColor: StepUpColors.label)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 러너 레벨 알림

/// 레벨업 · 처음 본 요약(안드로이드 `RunnerLevelUi` 의 알림 시트) — 닫아야 본 것으로 적는다
struct RunnerLevelNoticeSheet: View {
    let notice: RunnerLevelNotice
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "figure.run.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(RunnerLevelSheet.violet)
                .padding(.top, 28)
                .accessibilityHidden(true)
            Text(L(title)).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            VStack(spacing: 8) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
            }
            Spacer(minLength: 0)
            PrimaryButton(title: L("common_ok"), arrow: false, action: onClose)
                .accessibilityIdentifier("runner-level-notice-ok")
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(StepUpColors.elevated.ignoresSafeArea())
        .presentationDetents([.medium])
        .interactiveDismissDisabled()
    }

    private var title: String {
        if case .welcome = notice { return "rl_welcome_title" }
        return "rl_up_title"
    }

    private var lines: [String] {
        switch notice {
        case .welcome(let level, let free, let gift, _):
            let head: String
            if free > 0 && gift > 0 { head = L("rl_welcome_both", level, free, gift) }
            else if free > 0 { head = L("rl_welcome_free", level, free) }
            else if gift > 0 { head = L("rl_welcome_gift", level, gift) }
            else { head = L("rl_welcome_none", level) }
            return [head, L("rl_welcome_note")]
        case .levelUp(let from, let to, let energyFrom, let energyTo, let free, let gift, let badge, _):
            var out = [L("rl_up_levels", from, to)]
            if let energyFrom, let energyTo { out.append(L("rl_up_energy", energyFrom, energyTo)) }
            if free > 0 && gift > 0 { out.append(L("rl_up_boxes_both", free, gift)) }
            else if free > 0 { out.append(L("rl_up_boxes_free", free)) }
            else if gift > 0 { out.append(L("rl_up_boxes_gift", gift)) }
            if let badge { out.append(L("rl_up_badge", badge)) }
            return out
        }
    }
}

// MARK: - 신발 고르기(출발 전)

/// 출발 전 신발 바꾸기(안드로이드 `ShoePickList`) — 내 신발 목록, **1초 꾹** 눌러야 신는다(신발 탭과 같은 `sneaker_equip`).
/// 서버가 확인한 뒤 점검으로 돌아간다. 못 바꾸면 한 줄.
struct RunShoePickSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var pressing: Int64?
    @State private var busy = false
    @State private var failed = false

    private var store: ShoesStore { model.shoes }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("run_shoe_pick_title"))
                .stepUpText(StepUpType.navTitle)
                .foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            Text(failed ? L("run_shoe_pick_failed") : L("run_shoe_pick_hint"))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(failed ? StepUpColors.live : StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(store.sneakers.filter(\.inApp)) { shoe in
                        row(shoe)
                    }
                }
                .padding(.vertical, 8)
            }
            Button(L("run_free_check_back")) { dismiss() }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 12)
        .background(StepUpColors.elevated.ignoresSafeArea())
        .presentationDetents([.large])
        .task { if !store.loaded { await store.refresh() } }
    }

    private func row(_ shoe: ServerSneaker) -> some View {
        let held = pressing == shoe.id
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.name(shoe)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).lineLimit(2)
                Text(L("run_free_check_grade_level", L(shoe.rarity.nameKey), shoe.level))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 8)
            if shoe.equipped {
                Text(L("run_shoe_pick_wearing")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
            }
            Text(verbatim: "\(shoe.durabilityPercent)%").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
        }
        .padding(16)
        .background(alignment: .leading) {
            // 꾹 누르는 동안 1초에 걸쳐 차오른다
            GeometryReader { proxy in
                Rectangle().fill(StepUpColors.primary.opacity(0.18))
                    .frame(width: held ? proxy.size.width : 0)
                    .animation(held ? .linear(duration: 1) : .easeOut(duration: 0.15), value: held)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .runCard(radius: 18)
        .scaleEffect(held ? 0.97 : 1)
        .animation(.easeOut(duration: 0.15), value: held)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1, perform: {
            pressing = nil
            Task { await pick(shoe) }
        }, onPressingChanged: { down in
            pressing = down && !busy && !shoe.equipped ? shoe.id : nil
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(shoe.equipped ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { Task { await pick(shoe) } }
        .accessibilityIdentifier("run-shoe-pick-row")
    }

    private func pick(_ shoe: ServerSneaker) async {
        guard !busy else { return }
        if shoe.equipped {
            dismiss()
            return
        }
        busy = true
        defer { busy = false }
        failed = false
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        guard case .ok = await store.equip(shoe.id) else {
            failed = true
            return
        }
        await model.run.home.refresh()
        dismiss()
    }
}
