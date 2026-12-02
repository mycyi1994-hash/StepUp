import SwiftUI

/// 러닝 통계(안드로이드 `RecordStatsScreen` H04 · H05 · H06 · H15) — 내 기록의 "통계 ›". 고른 달의 월간으로 시작하고 주간 · 월간을 오간다.
/// 주간 막대는 날짜별 거리, 월간 막대는 날짜 구간(1–7 · 8–14 · 15–21 · 22–28 · 29–말일). 아직 오지 않은 칸은 막대를 그리지 않는다.
/// 막대를 누르면 그 날(구간)의 거리 · 횟수 · 기록. 기록이 하나도 없으면 빈 축과 "—"만.
struct RunStatsView: View {
    @Environment(AppModel.self) private var model
    let start: Date
    let onBack: () -> Void
    let onOpenRun: (Int64) -> Void
    let onStart: () -> Void
    /// 걸음 통계(예전 통계 — 걸음 · 기록 지도)
    var onOpenStepStats: () -> Void = {}

    @State private var window: StatWindow?

    var body: some View {
        let items = model.run.myRuns.map { RecordItem($0) }
        let today = Date()
        let w = window ?? .month(min(RecordPeriod.monthStart(start), RecordPeriod.monthStart(today)))
        RunStatsContent(
            ui: StatsUi.of(window: w, all: items, today: today),
            onBack: onBack,
            onWeekly: { if case .month(let m) = w { window = .week(StatWindow.weekForMonth(m, today: today)) } },
            onMonthly: { if case .week(let d) = w { window = .month(StatWindow.monthForWeek(d, today: today)) } },
            onPrevious: { window = w.previous },
            onNext: { window = w.next(today: today) },
            onStart: onStart,
            onOpenRun: onOpenRun,
            onOpenStepStats: onOpenStepStats
        )
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 통계 창 — 주(월요일 시작) 또는 달(1일)
enum StatWindow: Equatable, Hashable {
    case week(Date)
    case month(Date)

    private static var c: Calendar { RecordPeriod.calendar }

    var isWeek: Bool { if case .week = self { return true } else { return false } }

    var period: RecordPeriod {
        switch self {
        case .week(let d): return .week(d)
        case .month(let m): return .month(m)
        }
    }

    var previous: StatWindow {
        switch self {
        case .week(let d): return .week(Self.c.date(byAdding: .day, value: -7, to: d) ?? d)
        case .month(let m): return .month(Self.c.date(byAdding: .month, value: -1, to: m) ?? m)
        }
    }

    func canGoNext(today: Date) -> Bool {
        switch self {
        case .week(let d): return (Self.c.date(byAdding: .day, value: 7, to: d) ?? d) <= Self.c.startOfDay(for: today)
        case .month(let m): return (Self.c.date(byAdding: .month, value: 1, to: m) ?? m) <= RecordPeriod.monthStart(today)
        }
    }

    func next(today: Date) -> StatWindow {
        guard canGoNext(today: today) else { return self }
        switch self {
        case .week(let d): return .week(Self.c.date(byAdding: .day, value: 7, to: d) ?? d)
        case .month(let m): return .month(Self.c.date(byAdding: .month, value: 1, to: m) ?? m)
        }
    }

    /// 월간 → 주간: 이번 달이면 이번 주, 지난 달이면 그 달의 마지막 날이 들어 있는 주
    static func weekForMonth(_ month: Date, today: Date) -> Date {
        if month == RecordPeriod.monthStart(today) { return RecordPeriod.monday(of: today) }
        let end = c.date(byAdding: DateComponents(month: 1, day: -1), to: month) ?? month
        return RecordPeriod.monday(of: min(end, today))
    }

    /// 주간 → 월간: 그 주의 마지막 날(미래면 오늘)의 달
    static func monthForWeek(_ monday: Date, today: Date) -> Date {
        RecordPeriod.monthStart(min(c.date(byAdding: .day, value: 6, to: monday) ?? monday, today))
    }
}

/// 막대 하나(안드로이드 `RunBar`)
struct StatBar: Equatable {
    var first: Date
    var last: Date
    var meters: Double
    var runs: Int
    var future: Bool
}

/// 통계 화면 값(안드로이드 `StatsUi`)
struct StatsUi: Equatable {
    var window: StatWindow
    var totals: RecordTotals
    var bars: [StatBar]
    var canGoNext: Bool
    var thisMonth: Date
    var marks: [RecordItem]
    var best: StatBar?
    var anyRecords: Bool

    static func of(window: StatWindow, all: [RecordItem], today: Date) -> StatsUi {
        let c: Calendar = RecordPeriod.calendar
        let period: RecordPeriod = window.period
        let marks: [RecordItem] = all.filter { item in period.contains(item.date) && !item.void }
        let day: Date = c.startOfDay(for: today)
        func sum(_ items: [RecordItem]) -> Double {
            var total = 0.0
            for item in items { total += max(0, item.meters) }
            return total
        }
        func bar(_ first: Date, _ last: Date) -> StatBar {
            let inside: [RecordItem] = marks.filter { item in
                let d: Date = c.startOfDay(for: item.date)
                return d >= first && d <= last
            }
            return StatBar(first: first, last: last, meters: sum(inside), runs: inside.count, future: first > day)
        }
        var bars: [StatBar] = []
        switch window {
        case .week(let monday):
            for i in 0..<7 {
                let d: Date = c.date(byAdding: .day, value: i, to: monday) ?? monday
                bars.append(bar(d, d))
            }
        case .month(let first):
            let length: Int = c.range(of: .day, in: .month, for: first)?.count ?? 30
            let ranges: [(Int, Int)] = [(1, 7), (8, 14), (15, 21), (22, 28), (29, length)]
            for (s, e) in ranges where s <= length {
                let a: Date = c.date(byAdding: .day, value: s - 1, to: first) ?? first
                let b: Date = c.date(byAdding: .day, value: e - 1, to: first) ?? first
                bars.append(bar(a, b))
            }
        }
        // 가장 많이 달린 날 — 거리가 있는 날만, 같으면 앞선 날
        let grouped: [Date: [RecordItem]] = Dictionary(grouping: marks) { c.startOfDay(for: $0.date) }
        var best: StatBar?
        for d in grouped.keys.sorted() {
            let inside: [RecordItem] = grouped[d] ?? []
            let meters: Double = sum(inside)
            guard meters > 0 else { continue }
            if best == nil || meters > best!.meters {
                best = StatBar(first: d, last: d, meters: meters, runs: inside.count, future: false)
            }
        }
        return StatsUi(window: window, totals: .of(marks), bars: bars, canGoNext: window.canGoNext(today: today),
                       thisMonth: RecordPeriod.monthStart(today), marks: marks, best: best,
                       anyRecords: all.contains { !$0.void })
    }
}

/// 통계 그림(상태 없음 — 캡처가 견본 값으로 그린다)
struct RunStatsContent: View {
    let ui: StatsUi
    var onBack: () -> Void = {}
    var onWeekly: () -> Void = {}
    var onMonthly: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    var onStart: () -> Void = {}
    var onOpenRun: (Int64) -> Void = { _ in }
    var onOpenStepStats: () -> Void = {}
    var initialSelection: Int? = nil

    @State private var selected: Int?
    @State private var selectedFor: StatWindow?

    var body: some View {
        let totals = ui.totals
        let empty = totals.runs == 0
        let unknown = totals.runs > 0 && totals.measured == 0
        let pick = selectedFor == ui.window ? selected : initialSelection
        let chosen = pick.flatMap { !empty && ui.bars.indices.contains($0) && !ui.bars[$0].future ? $0 : nil }
        let weekly = ui.window.isWeek
        VStack(spacing: 0) {
            RunCrumbBar(title: "", onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("rec_stats_title")).runText(35, .extraBold, height: 1.2).tracking(-1.05).foregroundStyle(RunTone.text)
                        .accessibilityAddTraits(.isHeader)
                    StepUpTabs(items: [L("rec_weekly"), L("rec_monthly")], selected: weekly ? 0 : 1,
                               onSelect: { $0 == 0 ? onWeekly() : onMonthly() })
                        .padding(.top, 14)
                    windowRow
                    if weekly {
                        VStack(alignment: .leading, spacing: 18) {
                            totalsRow(totals, empty: empty, unknown: unknown)
                            StatBarChart(bars: ui.bars, weekly: true, pick: chosen, onSelect: select, empty: empty ? emptyMessage : nil)
                        }
                        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
                        .runPanel()
                        .padding(.top, 4)
                    } else {
                        totalsStack(totals, empty: empty, unknown: unknown)
                            .padding(.horizontal, 18).padding(.vertical, 16)
                            .runPanel()
                            .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L("run_rec_week_chart")).runText(16, .bold).foregroundStyle(RunTone.text)
                                Spacer()
                                Text(L("run_rec_km_axis")).runText(12, .medium).foregroundStyle(RunTone.label)
                            }
                            StatBarChart(bars: ui.bars, weekly: false, pick: chosen, onSelect: select, empty: empty ? emptyMessage : nil, axis: false)
                        }
                        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
                        .runPanel()
                        .padding(.top, 12)
                    }
                    if empty {
                        if !ui.anyRecords {
                            PrimaryButton(title: L("run_rec_start"), arrow: false, action: onStart)
                                .padding(.top, 22)
                                .accessibilityIdentifier("stats-start-run")
                        }
                    } else if let chosen {
                        dayCard(ui.bars[chosen], weekly: weekly)
                    } else if let best = ui.best {
                        bestCard(best)
                    }
                    if !empty {
                        timeAndPace(totals)
                        Text(L("rec_stats_note")).runText(13, .medium).foregroundStyle(RunTone.muted).padding(.top, 14)
                    }
                    // 예전 통계(걸음 · 기록 지도)는 지우지 않고 안쪽에 둔다
                    RunLinkRow(label: L("rec_steps_stats"), action: onOpenStepStats)
                        .padding(.top, 14)
                        .accessibilityIdentifier("stats-steps")
                }
                .padding(.horizontal, RunTone.gutter)
                .padding(.top, 2)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("stats-screen")
    }

    private func select(_ index: Int?) {
        selected = index
        selectedFor = ui.window
    }

    private var windowRow: some View {
        let weekly = ui.window.isWeek
        let label: String = {
            switch ui.window {
            case .week(let monday):
                let sunday = RecordPeriod.calendar.date(byAdding: .day, value: 6, to: monday) ?? monday
                let sameMonth = RecordPeriod.calendar.component(.month, from: sunday) == RecordPeriod.calendar.component(.month, from: monday)
                return RecordText.format(monday, key: "date_month_day") + " – " +
                    RecordText.format(sunday, key: sameMonth ? "run_rec_day_only" : "date_month_day")
            case .month(let m):
                return RecordText.format(m, key: "rec_month_pattern")
            }
        }()
        return HStack(spacing: 0) {
            arrow("chevron.left", L(weekly ? "rec_prev_week" : "rec_prev_month"), true, onPrevious, "stats-prev")
            Text(label).runText(20, .bold).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("stats-window")
            arrow("chevron.right", L(weekly ? "rec_next_week" : "rec_next_month"), ui.canGoNext, onNext, "stats-next")
        }
        .padding(.vertical, 8)
    }

    private func arrow(_ icon: String, _ label: String, _ enabled: Bool, _ action: @escaping () -> Void, _ tag: String) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                .foregroundStyle(enabled ? RunTone.text : RunTone.muted.opacity(0.45))
                .frame(width: 48, height: 48).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(tag)
    }

    private func runsUnit(_ n: Int) -> String { L("run_rec_runs_unit", n) }

    private func totalsRow(_ totals: RecordTotals, empty: Bool, unknown: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_rec_total")).runText(15, .semibold).foregroundStyle(RunTone.label)
                RunBigNumber(value: empty || unknown ? "—" : RecordText.km(totals.meters), unit: "km", size: 58, unitSize: 22)
                    .accessibilityIdentifier("stats-distance")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1.15)
            Rectangle().fill(RunTone.divider).frame(width: 1.5, height: 64).padding(.horizontal, 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("rec_runs_label")).runText(15, .semibold).foregroundStyle(RunTone.label)
                RunBigNumber(value: empty ? "—" : "\(totals.runs)", unit: runsUnit(totals.runs), size: 52, unitSize: 17)
                    .accessibilityIdentifier("stats-runs")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func totalsStack(_ totals: RecordTotals, empty: Bool, unknown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("run_rec_total")).runText(15, .semibold).foregroundStyle(RunTone.label)
            RunBigNumber(value: empty || unknown ? "—" : RecordText.km(totals.meters), unit: "km", size: 72, unitSize: 26)
                .accessibilityIdentifier("stats-distance")
            Rectangle().fill(RunTone.divider).frame(height: 1).padding(.vertical, 10)
            Text(L("run_rec_total_runs")).runText(15, .semibold).foregroundStyle(RunTone.label)
            RunBigNumber(value: empty ? "—" : "\(totals.runs)", unit: runsUnit(totals.runs), size: 58, unitSize: 19)
                .accessibilityIdentifier("stats-runs")
        }
    }

    private func emptyTitle(_ month: Date?) -> String {
        guard let month else { return L("rec_stats_empty_week") }
        if month == ui.thisMonth { return L("rec_stats_empty_month") }
        return L("rec_stats_empty_named_month", RecordText.format(month, key: "rec_month_name_pattern"))
    }

    private var emptyMessage: AnyView {
        let month: Date? = { if case .month(let m) = ui.window { return m } else { return nil } }()
        return AnyView(VStack(spacing: 0) {
            Image(systemName: "chart.bar").font(.system(size: 28)).foregroundStyle(RunTone.label)
            Spacer().frame(height: 10)
            if !ui.anyRecords {
                Text(L("run_rec_stats_empty")).runText(15, .semibold, height: 1.45).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
            } else {
                Text(emptyTitle(month))
                    .runText(15, .semibold, height: 1.45).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                Text(L(ui.window.isWeek ? "rec_stats_empty_week_body" : "rec_stats_empty_month_body"))
                    .runText(13, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
            }
        }
        .accessibilityIdentifier("stats-empty"))
    }

    private func dayCard(_ bar: StatBar, weekly: Bool) -> some View {
        let c = RecordPeriod.calendar
        let runs = ui.marks.filter { c.startOfDay(for: $0.date) >= bar.first && c.startOfDay(for: $0.date) <= bar.last }
            .sorted { $0.startedAt < $1.startedAt }
        let single = runs.count == 1 ? runs.first?.id : nil
        let label = weekly ? RecordText.format(bar.first, key: "run_rec_day_pattern")
            : L("rec_bar_range", c.component(.day, from: bar.first), c.component(.day, from: bar.last))
        return VStack(alignment: .leading, spacing: 0) {
            Button { if let single { onOpenRun(single) } } label: {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(label).runText(15, .bold).foregroundStyle(RunTone.text)
                        RunBigNumber(value: RecordText.km(bar.meters), unit: "km", size: 46, unitSize: 20, color: RunTone.cobaltText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(RunTone.divider).frame(width: 1.5, height: 52).padding(.horizontal, 12)
                    RunBigNumber(value: "\(bar.runs)", unit: runsUnit(bar.runs), size: 40, unitSize: 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if single != nil {
                        Image(systemName: "chevron.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(RunTone.label)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(single == nil)
            .accessibilityIdentifier("stats-day")
            if runs.count > 1 {
                Spacer().frame(height: 8)
                ForEach(runs) { mark in
                    Button { onOpenRun(mark.id) } label: {
                        HStack(spacing: 0) {
                            Text(weekly ? RecordText.format(mark.date, key: "rec_time_pattern")
                                 : RecordText.format(mark.date, key: "run_rec_row_date") + " " + RecordText.format(mark.date, key: "rec_time_pattern"))
                                .runText(15, .semibold).foregroundStyle(RunTone.label)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(mark.meters > 0 ? "\(RecordText.km2(mark.meters)) km" : "—").runText(16, .bold).foregroundStyle(RunTone.text)
                            Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
                        }
                        .padding(.horizontal, 4)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("stats-run-\(mark.id)")
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .runPanel()
        .padding(.top, 12)
        .accessibilityIdentifier("stats-day-card")
    }

    private func bestCard(_ best: StatBar) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "calendar").font(.system(size: 15)).foregroundStyle(RunTone.cobaltText)
                    Text(L("run_rec_best_day")).runText(15, .semibold).foregroundStyle(RunTone.label)
                }
                Text(RecordText.format(best.first, key: "date_month_day")).font(StepUpFont.sans(32, .extraBold).italic())
                    .tracking(-0.64).foregroundStyle(RunTone.text).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1.2)
            Rectangle().fill(RunTone.divider).frame(width: 1.5, height: 52).padding(.horizontal, 12)
            RunBigNumber(value: RecordText.km(best.meters), unit: "km", size: 44, unitSize: 20, color: RunTone.cobaltText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .runPanel()
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stats-best")
    }

    private func timeAndPace(_ totals: RecordTotals) -> some View {
        let pace: String? = {
            guard totals.pacedSeconds > 0, totals.pacedMeters > 0 else { return nil }
            let total = Int64((Double(totals.pacedSeconds) / (totals.pacedMeters / 1000)).rounded())
            return String(format: "%ld'%02ld\" /km", total / 60, total % 60)
        }()
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_label_time")).runText(14, .semibold).foregroundStyle(RunTone.label)
                Text(Self.duration(totals.seconds)).runText(19, .bold).foregroundStyle(RunTone.text).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("stats-time")
            Rectangle().fill(RunTone.divider).frame(width: 1.5, height: 40).padding(.horizontal, 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_label_pace")).runText(14, .semibold).foregroundStyle(RunTone.label)
                Text(pace ?? "—").runText(19, .bold).foregroundStyle(RunTone.text).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("stats-pace")
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .runPanel()
        .padding(.top, 12)
    }

    /// 안드로이드 `durationText` — 1시간 43분 · 22분 24초 · 45초
    static func duration(_ seconds: Int64) -> String {
        let s = max(0, seconds)
        if s >= 3600 { return L("rec_hours_minutes", Int(s / 3600), Int((s % 3600) / 60)) }
        if s >= 60 { return L("rec_minutes_seconds", Int(s / 60), Int(s % 60)) }
        return L("rec_seconds", Int(s))
    }
}

/// 막대 그림(안드로이드 `BarChart` · `Bar`) — 칸 전체가 누르는 곳. 고르면 그 막대만 시안 색 + 값 말풍선
private struct StatBarChart: View {
    let bars: [StatBar]
    let weekly: Bool
    let pick: Int?
    let onSelect: (Int?) -> Void
    let empty: AnyView?
    var axis = true

    private let chartHeight: CGFloat = 196
    private let labelHeight: CGFloat = 34

    var body: some View {
        let maxKm = bars.map { $0.meters / 1000 }.max() ?? 0
        let step = empty != nil ? 2.0 : StatBarChart.niceStep(maxKm)
        let top = empty != nil ? 8.0 : StatBarChart.chartTop(maxKm, step)
        let ticks = (0...Int(top / step)).map { Double($0) * step }
        let axisWidth: CGFloat = axis ? 26 : 0
        VStack(alignment: .leading, spacing: 0) {
            if axis {
                Text(L("run_rec_km_axis")).runText(12, .medium).foregroundStyle(RunTone.label).padding(.bottom, 14)
            }
            HStack(spacing: 0) {
                if axis {
                    ZStack(alignment: .topLeading) {
                        ForEach(ticks, id: \.self) { value in
                            Text(value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value))
                                .runText(12, .medium, height: 1.1).foregroundStyle(RunTone.label)
                                .offset(y: chartHeight * (1 - CGFloat(value / top)) - 8)
                        }
                    }
                    .frame(width: axisWidth, height: chartHeight + labelHeight, alignment: .topLeading)
                }
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        for value in ticks {
                            let y = chartHeight * (1 - CGFloat(value / top))
                            var p = Path()
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: size.width, y: y))
                            ctx.stroke(p, with: .color(RunTone.divider), style: StrokeStyle(lineWidth: 1, dash: value == 0 ? [] : [4, 4]))
                        }
                        if axis {
                            var p = Path()
                            p.move(to: .zero)
                            p.addLine(to: CGPoint(x: 0, y: chartHeight))
                            ctx.stroke(p, with: .color(RunTone.divider), lineWidth: 1)
                        }
                    }
                    .frame(height: chartHeight)
                    HStack(spacing: 0) {
                        ForEach(bars.indices, id: \.self) { index in
                            column(index, top: top)
                        }
                    }
                    if let empty {
                        empty.frame(maxWidth: .infinity).frame(height: chartHeight).padding(.horizontal, 8)
                    }
                }
                .frame(height: chartHeight + labelHeight, alignment: .top)
            }
        }
        .accessibilityIdentifier("stats-chart")
    }

    private func column(_ index: Int, top: Double) -> some View {
        let bar = bars[index]
        let on = pick == index
        let c = RecordPeriod.calendar
        let label = weekly ? RecordText.format(bar.first, pattern: "EEE")
            : L("rec_bar_range", c.component(.day, from: bar.first), c.component(.day, from: bar.last))
        let spoken = weekly ? RecordText.format(bar.first, key: "date_month_day") : label
        return Button { onSelect(on ? nil : index) } label: {
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    Color.clear
                    if empty == nil && !bar.future { barView(bar, top: top, on: on) }
                }
                .frame(height: chartHeight)
                Text(label).runText(13, on ? .bold : .medium, height: 1.1)
                    .foregroundStyle(bar.future ? RunTone.muted.opacity(0.55) : (on ? RunTone.text : RunTone.label))
                    .lineLimit(1)
                    .frame(height: labelHeight)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(empty != nil || bar.future)
        .accessibilityLabel(bar.future ? L("rec_bar_future_cd", spoken) : L("rec_bar_cd", spoken, RecordText.km(bar.meters)))
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("stats-bar-\(index)")
    }

    private func barView(_ bar: StatBar, top: Double, on: Bool) -> some View {
        let km = bar.meters / 1000
        let value = km <= 0 ? "0" : String(format: "%.1f", km)
        let height: CGFloat = km <= 0 ? 3 : chartHeight * CGFloat(min(1, max(0.03, km / top)))
        let shape = UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 5)
        return VStack(spacing: 4) {
            if on {
                VStack(spacing: 0) {
                    Text(value).runText(14, .extraBold, height: 1.1).foregroundStyle(Color(argb: 0xFF041A33))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7).fill(RunTone.cobaltText))
                        .accessibilityIdentifier("stats-tip")
                    Path { p in
                        p.move(to: .zero)
                        p.addLine(to: CGPoint(x: 12, y: 0))
                        p.addLine(to: CGPoint(x: 6, y: 6))
                        p.closeSubpath()
                    }
                    .fill(RunTone.cobaltText)
                    .frame(width: 12, height: 6)
                }
            } else {
                Text(value).runText(13, .bold, height: 1.1).foregroundStyle(RunTone.text)
            }
            shape.fill(LinearGradient(colors: on ? [Color(argb: 0xFF7EE8FF), Color(argb: 0xFF29BFF0)] : [Color(argb: 0xFF2E7BFF), Color(argb: 0xFF0754FF)],
                                      startPoint: .top, endPoint: .bottom))
                .frame(width: weekly ? 26 : 34, height: height)
        }
    }

    /// 눈금 간격 — 칸은 셋 이하, 맨 위는 가장 큰 막대보다 10% 이상 높게, 그중 맨 위가 가장 낮은 것(같으면 칸이 적은 것)
    static func niceStep(_ maxKm: Double) -> Double {
        guard maxKm > 0 else { return 0.5 }
        let steps = [0.5, 1, 2, 3, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000]
        var best: Double?
        for step in steps {
            let cells: Double = (maxKm / step).rounded(.up)
            let top: Double = chartTop(maxKm, step)
            guard cells <= 3, top >= maxKm * 1.1 else { continue }
            if let b = best {
                let bTop: Double = chartTop(maxKm, b)
                if top < bTop || (top == bTop && step > b) { best = step }
            } else {
                best = step
            }
        }
        return best ?? 1000
    }

    static func chartTop(_ maxKm: Double, _ step: Double) -> Double { step * max(1, (maxKm / step).rounded(.up)) }
}
