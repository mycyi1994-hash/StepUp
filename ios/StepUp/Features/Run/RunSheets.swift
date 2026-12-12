import SwiftUI
import UIKit

// MARK: - 오늘의 활동(안드로이드 HomeScreen.kt TodayActivity · TodayRewards · RewardTrackA · RewardRulesSheet · EarnTimeSheet)

/// 오늘의 활동 시트(2026-12-09 셋째 — 안드로이드 A안, 사용자 "설명 문구 다 지워"). 오늘의 보상(0118)이 있으면 큰 걸음 / 목표 · 상자 눈금 막대
/// (누르면 말풍선) · 이번 주 · 연속 두 줄 · 목표 바꾸기만, 제목 옆 ⓘ = 보상 받는 법([RewardRulesSheet]).
/// 없으면 예전처럼 하루 걸음 · 목표 · 막대 · 거리 | 러닝 시간 · 오늘의 SUP(서버 확인 값) · "더 보기"(최근 7일 · 에너지).
struct RunTodaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var goalSheet = false
    @State private var rulesSheet = false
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
                    HStack(spacing: 4) {
                        Text(L("home_activity_title")).ktext(24, .extraBold).foregroundStyle(RunTone.text)
                            .accessibilityAddTraits(.isHeader)
                        if bar != nil {
                            Button { rulesSheet = true } label: {
                                Image(systemName: "info.circle").font(.system(size: 20, weight: .regular)).foregroundStyle(RunTone.label)
                                    .frame(width: 36, height: 36)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("dr_rules_title"))
                            .accessibilityIdentifier("home-activity-rules")
                        }
                    }
                    Spacer().frame(height: 12)
                    if let bar {
                        rewards(bar, daily: home.rewards)
                    } else {
                        plain(allDay)
                        Spacer().frame(height: 12)
                        statRow(runs, allDay: allDay)
                        Spacer().frame(height: 12)
                        supRow(runs)
                        Text(L("home_activity_sup_note")).runText(13).foregroundStyle(RunTone.label)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 4)
                        more(allDay)
                    }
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
        .sheet(isPresented: $rulesSheet) {
            if let bar { RewardRulesSheet(bar: bar, daily: home.rewards) }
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

    /// 오늘의 보상(안드로이드 `TodayRewards`) — 모든 수는 서버 상태 그대로
    @ViewBuilder private func rewards(_ bar: RunDailyBar, daily: RunDailyRewards?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(bar.known ? RunGrouped.text(bar.rewardSteps) : "—").font(StepUpFont.number(60)).foregroundStyle(RunTone.text)
                .lineLimit(1)
                .accessibilityIdentifier("home-activity-steps")
            Text(" / " + (bar.goal > 0 ? RunGrouped.text(bar.goal) : "—")).ktext(18, .semibold).foregroundStyle(RunTone.label)
                .lineLimit(1)
                .accessibilityIdentifier("home-activity-goal")
        }
        .minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        Spacer().frame(height: 22)
        RewardTrackA(bar: bar, hole: RunTone.sheet)
            .zIndex(1)
        if let daily, bar.known {
            let weekRow = daily.weekTarget > 0
            if weekRow || daily.streak != nil {
                Spacer().frame(height: 18)
                VStack(spacing: 0) {
                    if weekRow {
                        SheetRow(label: L("dr_week_title"),
                                 value: daily.weekGot ? L("boxes_got")
                                     : "\(RunGrouped.text(min(daily.stepsWeek, daily.weekTarget))) / \(RunGrouped.text(daily.weekTarget))",
                                 tag: "home-activity-week", last: daily.streak == nil)
                    }
                    if let streak = daily.streak {
                        SheetRow(label: L("dr_streak_label"),
                                 value: L("dr_streak_value", Self.streakInWeek(streak, paidToday: daily.goalPaid != nil)),
                                 tag: "home-activity-streak", last: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 2)
                .runPanel()
                .accessibilityIdentifier("home-activity-week-group")
            }
        }
        Spacer().frame(height: 10)
        Button { goalSheet = true } label: {
            Text(L("dr_goal_change")).ktext(15, .bold).foregroundStyle(RunTone.cobaltText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-activity-change-goal")
    }

    /// 이번 주 칸의 연속 날(안드로이드 `DailyRewardsBar.streakInWeek`) — 오늘 받았으면 오늘까지, 아직이면 어제까지 · 7일마다 다시
    static func streakInWeek(_ streak: Int, paidToday: Bool) -> Int {
        let done = max(0, paidToday ? streak : streak - 1)
        return done == 0 ? 0 : (done - 1) % 7 + 1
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

/// 시트의 카드 안 한 줄(안드로이드 `SheetRow`) — 이름(왼쪽) · 값(오른쪽), [last] 가 아니면 아래 가는 선
struct SheetRow: View {
    let label: String
    let value: String
    let tag: String
    var last = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(label).ktext(15, .medium).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty {
                    Text(value).ktext(15, .bold).foregroundStyle(RunTone.text).lineLimit(1).multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("\(tag)-value")
                }
            }
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(tag)
            if !last { RunDivider() }
        }
    }
}

/// 시트의 묶음 카드(안드로이드 `SheetGroup`) — 위 작은 제목 · 안에 이름 | 값 줄
struct SheetGroup<Content: View>: View {
    let title: String?
    let tag: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).ktext(17, .bold).foregroundStyle(RunTone.text)
                    .padding(.leading, 4).padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 16).padding(.vertical, 2)
                .runPanel()
                .accessibilityIdentifier(tag)
        }
    }
}

/// 눈금의 보상 글 — 상자 · +N SUP · 둘 다(목표 4,000 = 둘째 상자). 금액을 모르면 "목표"(안드로이드 `tickReward`)
enum RewardTick {
    static func reward(_ slot: RunDailyBar.Slot, _ bar: RunDailyBar) -> String {
        let amount = (slot.got ? bar.goalPaid : nil) ?? bar.goalBonus
        let sup = amount.map { RunDailyBar.supText($0) }
        if slot.box && slot.goal { return sup.map { L("dr_tick_box_goal", $0) } ?? L("dr_tick_box_goal_plain") }
        if slot.goal { return sup.map { L("dr_tick_goal", $0) } ?? L("dr_tick_goal_plain") }
        return L("dr_tick_box")
    }
}

/// 오늘의 활동 막대(안드로이드 `RewardTrackA`) — 눈금 자리에 상자 그림(받았으면 파란 체크), 아래는 걸음 수만.
/// 진한 구간 = 서버가 확인한 걸음, 옅은 구간 = 확인 중. 눈금을 누르면 그 자리 아래 말풍선 한 줄("2,000보 상자"), 다시 누르면 닫힌다.
struct RewardTrackA: View {
    let bar: RunDailyBar
    let hole: Color
    @State private var open: Int?
    @State private var bubbleWidth: CGFloat = 0

    private let node: CGFloat = 28

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let half = node / 2
            let inner = max(1, width - node)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let h: CGFloat = 8
                    let w = max(1, size.width - node)
                    let top = size.height / 2 - h / 2
                    func capsule(_ length: CGFloat) -> Path { Path(roundedRect: CGRect(x: half, y: top, width: length, height: h), cornerRadius: h / 2) }
                    context.fill(capsule(w), with: .color(StepUpColors.separator))
                    if bar.pendingFraction > bar.confirmedFraction {
                        context.fill(capsule(w * bar.pendingFraction), with: .color(StepUpColors.primary.opacity(0.3)))
                    }
                    if bar.confirmedFraction > 0 { context.fill(capsule(w * bar.confirmedFraction), with: .color(StepUpColors.primary)) }
                }
                .frame(width: width, height: node)
                .accessibilityHidden(true)
                ForEach(Array(bar.slots.enumerated()), id: \.offset) { _, slot in
                    Text(RunGrouped.text(slot.steps)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1).fixedSize()
                        .position(x: half + inner * slot.position, y: node + 6 + 9)
                        .accessibilityHidden(true)
                }
                ForEach(Array(bar.slots.enumerated()), id: \.offset) { index, slot in
                    tick(index, slot)
                        .offset(x: inner * slot.position)
                }
                if let open, open < bar.slots.count {
                    let slot = bar.slots[open]
                    let center = half + inner * slot.position
                    bubble(slot)
                        .background(GeometryReader { b in
                            Color.clear
                                .onAppear { bubbleWidth = b.size.width }
                                .onChange(of: b.size.width) { _, w in bubbleWidth = w }
                        })
                        .offset(x: min(max(0, center - bubbleWidth / 2), max(0, width - bubbleWidth)), y: node + 26)
                        .onTapGesture { self.open = nil }
                }
            }
        }
        .frame(height: node + 6 + 18)
        .onChange(of: bar.slots) { _, _ in open = nil }
        .accessibilityIdentifier("home-reward-bar")
    }

    private func tick(_ index: Int, _ slot: RunDailyBar.Slot) -> some View {
        let got = slot.got && bar.known
        let reward = RewardTick.reward(slot, bar)
        return Button { open = open == index ? nil : index } label: {
            ZStack {
                Circle().fill(got ? StepUpColors.primary : hole)
                if !got { Circle().strokeBorder(StepUpColors.separator, lineWidth: 2) }
                Image(systemName: got ? "checkmark" : "gift")
                    .font(.system(size: 14, weight: got ? .bold : .regular))
                    .foregroundStyle(got ? StepUpColors.onPrimary : StepUpColors.tertiaryLabel)
            }
            .frame(width: node, height: node)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(got ? "dr_tick_got_cd" : "dr_tick_open_cd", RunGrouped.text(slot.steps), reward))
        .accessibilityIdentifier("home-reward-tick-\(slot.steps)")
    }

    private func bubble(_ slot: RunDailyBar.Slot) -> some View {
        let got = slot.got && bar.known
        let text = L("dr_tick_bubble", RunGrouped.text(slot.steps), RewardTick.reward(slot, bar))
        return Text(got ? text + " ✓" : text)
            .font(StepUpFont.sans(13, .semibold)).foregroundStyle(.white)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0x10 / 255, green: 0x19 / 255, blue: 0x2C / 255)))
            .accessibilityIdentifier("home-reward-bubble")
    }
}

/// 보상 받는 법 — 오늘의 활동 제목 옆 ⓘ(안드로이드 `RewardRulesSheet`). 오늘(눈금마다 걸음 | 보상) · 이번 주(상급 상자 · 스텝 서지) · 연속 상자.
/// 서버가 준 줄만 그린다.
struct RewardRulesSheet: View {
    let bar: RunDailyBar
    let daily: RunDailyRewards?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        RunSheetPanel(onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("dr_rules_title")).ktext(22, .extraBold).foregroundStyle(RunTone.text)
                    .padding(.trailing, 40)
                    .accessibilityAddTraits(.isHeader)
                if !bar.slots.isEmpty {
                    Spacer().frame(height: 16)
                    SheetGroup(title: L("dr_today_title"), tag: "home-rules-today") {
                        ForEach(Array(bar.slots.enumerated()), id: \.offset) { index, slot in
                            SheetRow(label: L("dr_steps_value", RunGrouped.text(slot.steps)), value: RewardTick.reward(slot, bar),
                                     tag: "home-rules-tick-\(slot.steps)", last: index == bar.slots.count - 1)
                        }
                    }
                }
                if let daily {
                    let rows = weekRows(daily)
                    if !rows.isEmpty {
                        Spacer().frame(height: 16)
                        SheetGroup(title: L("dr_week_title"), tag: "home-rules-week-group") {
                            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                                SheetRow(label: row.label, value: row.value, tag: row.tag, last: index == rows.count - 1)
                            }
                        }
                    }
                }
                Spacer().frame(height: 18)
                PrimaryButton(title: L("common_ok")) { dismiss() }
                    .accessibilityIdentifier("home-reward-rules-ok")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("home-reward-rules")
        .fitSheet()
    }

    private func weekRows(_ daily: RunDailyRewards) -> [(label: String, value: String, tag: String)] {
        var rows: [(label: String, value: String, tag: String)] = []
        if daily.weekTarget > 0 {
            rows.append((L("dr_steps_value", RunGrouped.text(daily.weekTarget)), L("dr_week_box_short"), "home-rules-week"))
        }
        if let target = daily.surgeTarget, target > 0, let reward = daily.surgeReward {
            rows.append((L("dr_steps_value", RunGrouped.text(Int(target))), L("dr_tick_goal", RunDailyBar.supText(reward)), "home-rules-surge"))
        }
        if daily.streak != nil {
            rows.append((L("dr_rules_streak"), L("dr_tick_box"), "home-rules-streak"))
        }
        return rows
    }
}

/// 적립 시간 — 홈 카드의 오늘 적립 남은 시간 칸 ›(안드로이드 `EarnTimeSheet`). 남은 분 / 하루 분 · 막대,
/// 러너 레벨이 켜져 있으면 다음 레벨의 하루 분.
struct EarnTimeSheet: View {
    let earn: HomeEarnTime
    let level: RunnerLevel?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        RunSheetPanel(onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("hc1_earn_left")).ktext(22, .extraBold).foregroundStyle(RunTone.text)
                    .padding(.trailing, 40)
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(earn.minutesLeft.map(String.init) ?? "—").font(StepUpFont.number(60)).foregroundStyle(RunTone.text)
                        .lineLimit(1)
                        .accessibilityIdentifier("home-earn-sheet-left")
                    Text(earn.dailyMinutes.map { " / " + L("dr_minutes_value", $0) } ?? " " + L("hc1_min_unit"))
                        .ktext(18, .semibold).foregroundStyle(RunTone.label).lineLimit(1)
                }
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                Spacer().frame(height: 18)
                RunMeter(fraction: earn.minutesLeft != nil ? earn.fraction : 0, height: 10)
                if let next = level.flatMap({ $0.enabled ? $0.nextEnergyMinutes : nil }),
                   let now = earn.dailyMinutes ?? level?.energyMinutes, next > now {
                    Spacer().frame(height: 18)
                    SheetRow(label: L("et_next_level"), value: L("dr_minutes_value", next), tag: "home-earn-next", last: true)
                        .padding(.horizontal, 16).padding(.vertical, 2)
                        .runPanel()
                        .accessibilityIdentifier("home-earn-sheet-next")
                }
                Spacer().frame(height: 20)
                PrimaryButton(title: L("common_ok")) { dismiss() }
                    .accessibilityIdentifier("home-earn-sheet-ok")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("home-earn-sheet")
        .fitSheet()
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

    /// 안드로이드 `RunnerLevelNoticeSheet` — 시트 글(제목 · Lv 줄) · 왼쪽 정렬 줄(에너지 · 상자 · 배지) · 확인
    var body: some View {
        RunSheetPanel(onClose: onClose) {
            switch notice {
            case .levelUp(let from, let to, _, _, _, _, _, _):
                RunSheetText(L("rl_up_title"), body: L("rl_up_levels", from, to))
                let extra = Array(lines.dropFirst())
                if !extra.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(extra, id: \.self) { line in
                            Text(line).runText(15, .semibold).foregroundStyle(RunTone.text).padding(.vertical, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
                    .accessibilityIdentifier("runner-level-notice-lines")
                }
            case .welcome:
                RunSheetText(L("rl_welcome_title"), body: lines.first, note: L("rl_welcome_note"))
            }
            Spacer().frame(height: 20)
            PrimaryButton(title: L("common_ok"), arrow: false, action: onClose)
                .accessibilityIdentifier("runner-level-notice-ok")
        }
        .fitSheet()
        .accessibilityIdentifier("runner-level-notice")
        // 러너 레벨이 올랐다 — 업적 소리(배치표 sfx_achievement), 창이 뜰 때 한 번
        .onAppear { if case .levelUp = notice { FeedbackCue.achievement.play() } }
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

