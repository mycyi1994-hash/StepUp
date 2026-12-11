import MapKit
import SwiftUI
import UIKit

/// 링크 한 줄(안드로이드 `RunLinkRow`) — 패널 · 굵은 이름 · 오른쪽 ›
struct RunLinkRow: View {
    let label: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: RunTone.cardRadius)
        Button(action: action) {
            HStack(spacing: 0) {
                Text(label).runText(16, .bold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.muted)
                    .frame(width: 22, height: 22)
            }
            .padding(.leading, 16).padding(.trailing, 10)
            .frame(minHeight: 54)
            .background(shape.fill(RunTone.panel))
            .stepUpRim(shape, .surface)
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
    }
}

/// 걸음 통계(안드로이드 `AnalyticsScreen`) — 주간 / 3개월. 걸음은 이 폰에 쌓은 하루 걸음(`DailyStepStore`), 러닝은 이 폰의 이 계정 러닝
struct RunAnalyticsView: View {
    @Environment(AppModel.self) private var model
    let onBack: () -> Void
    let onOpenHistoryMap: () -> Void
    @State private var rows: [DailyStepRow] = []

    var body: some View {
        RunAnalyticsContent(
            rows: rows,
            goal: (model.run.home.rewards?.goal).flatMap { $0 > 0 ? $0 : nil } ?? 6_000,
            runs: model.run.myRuns.sorted { $0.startedAt > $1.startedAt },
            today: RunDailyStepsPlan.epochDay(Date()),
            onBack: onBack,
            onOpenHistoryMap: onOpenHistoryMap
        )
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.run.refreshHome()
            if let owner = model.service.currentUserID { rows = model.run.dailySteps.history.days(owner: owner) }
        }
    }
}

struct RunAnalyticsContent: View {
    let rows: [DailyStepRow]
    let goal: Int
    /// 최근 러닝 먼저
    let runs: [SavedRun]
    let today: Int64
    let onBack: () -> Void
    let onOpenHistoryMap: () -> Void
    var initialTab = 0

    @State private var tab: Int?
    @State private var selectedDay: Int64?
    @State private var selectedWeek: Int?

    var body: some View {
        let current = tab ?? initialTab
        VStack(spacing: 0) {
            RunCrumbBar(title: L("analytics_title"), onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StepUpTabs(items: [L("analytics_tab_week"), L("analytics_tab_quarter")], selected: current, onSelect: { tab = $0 })
                    if current == 0 { weekTab } else { quarterTab }
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 6).padding(.bottom, 24)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("analytics")
    }

    // MARK: 주간

    @ViewBuilder private var weekTab: some View {
        let week = StepStats.week(rows, goal: goal, today: today)
        weekChart(week)
        AnalyticsCard {
            AnalyticsGrid(cells: [
                AnalyticsCell(icon: "figure.walk", label: L("stat_steps"), value: AnalyticsText.number(week.total)),
                AnalyticsCell(icon: "mappin.and.ellipse", label: L("stat_distance"), value: String(format: "%.1f km", StepStats.km(week.total))),
                AnalyticsCell(icon: "flame.fill", label: L("stat_calories"), value: AnalyticsText.number(Int64(StepStats.kcal(week.total).rounded()))),
                AnalyticsCell(icon: "checkmark.circle.fill", label: L("analytics_goal_days"), value: L("analytics_days_of", week.metDays, week.activeDays)),
            ])
        }
        HistoryMapEntry(onClick: onOpenHistoryMap)
        statGrid(week)
        AnalyticsSection(title: L("analytics_recent_runs"))
        recentRuns
    }

    private func weekChart(_ week: StepStats.Week) -> some View {
        AnalyticsCard(accent: true) {
            VStack(alignment: .leading, spacing: 3) {
                AnalyticsEyebrow(text: L("analytics_week"))
                Text(AnalyticsText.number(week.total)).font(StepUpFont.number(36)).foregroundStyle(StepUpColors.label)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(L("home_daily_goal", AnalyticsText.number(Int64(goal)))).stepUpText(StepUpTextStyle.kr(14, .regular, -0.02))
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Text(L("analytics_tap_hint")).stepUpText(StepUpTextStyle.kr(14, .regular, -0.02)).foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .padding(.bottom, 6)
            AnalyticsBars(
                values: week.steps.map { Int64($0) }, max: Int64(week.max), floor: 0.04, gap: 8, radius: 6,
                emphasized: week.days.firstIndex(of: today),
                selected: selectedDay.flatMap { week.days.firstIndex(of: $0) },
                goalLine: Double(goal) / Double(week.max),
                onTap: { index in
                    let day = week.days[index]
                    selectedDay = selectedDay == day ? nil : day
                }
            )
            .frame(height: 190)
            HStack(spacing: 8) {
                ForEach(week.days, id: \.self) { day in
                    let on = day == today || day == selectedDay
                    Text(AnalyticsText.narrowWeekday(day))
                        .stepUpText(StepUpTextStyle.kr(14, on ? .bold : .regular, 0))
                        .foregroundStyle(on ? StepUpColors.onPrimary : StepUpColors.secondaryLabel)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(Circle().fill(on ? StepUpColors.primary : .clear))
                        .frame(maxWidth: .infinity)
                }
            }
            if let day = selectedDay, week.days.contains(day) {
                let steps = Int64(week.steps[week.days.firstIndex(of: day) ?? 0])
                AnalyticsCallout(
                    title: AnalyticsText.dayTitle(day),
                    rate: StepStats.rate(steps, goal: Int64(goal)), reached: steps >= Int64(goal),
                    rows: [(L("stat_steps"), AnalyticsText.number(steps)),
                           (L("stat_distance"), String(format: "%.2f km", StepStats.km(steps))),
                           (L("stat_calories"), AnalyticsText.number(Int64(StepStats.kcal(steps).rounded())) + " kcal")]
                )
                .accessibilityIdentifier("analytics-day-details")
            }
        }
    }

    private func statGrid(_ week: StepStats.Week) -> some View {
        let month = monthSteps
        let lifetime = rows.reduce(Int64(0)) { $0 + Int64($1.steps) }
        return AnalyticsCard {
            AnalyticsGrid(cells: [
                AnalyticsCell(icon: "chart.line.uptrend.xyaxis", label: L("analytics_daily_avg"), value: AnalyticsText.number(week.dailyAvg)),
                AnalyticsCell(icon: "trophy.fill", label: L("analytics_best_day"), value: AnalyticsText.number(Int64(week.best))),
                AnalyticsCell(icon: "checkmark.circle.fill", label: L("analytics_goal_rate"), value: "\(week.goalRate)%"),
                AnalyticsCell(icon: "mappin.and.ellipse", label: L("stat_distance"), value: String(format: "%.2f km", StepStats.km(month))),
            ])
            Rectangle().fill(StepUpColors.separator).frame(height: 0.5)
            HStack(spacing: 5) {
                AnalyticsEyebrow(text: L("analytics_all"))
                Spacer(minLength: 0)
                Text(AnalyticsText.number(lifetime)).stepUpText(StepUpTextStyle.kr(14, .extraBold, 0)).foregroundStyle(StepUpColors.label)
                Text(L("goal_steps_suffix")).stepUpText(StepUpTextStyle.kr(14, .regular, 0)).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(.horizontal, 8)
        }
    }

    /// 이번 달(1일부터) 걸음
    private var monthSteps: Int64 {
        let first = AnalyticsText.monthStart(today)
        return rows.filter { $0.epochDay >= first && $0.epochDay <= today }.reduce(Int64(0)) { $0 + Int64($1.steps) }
    }

    @ViewBuilder private var recentRuns: some View {
        if runs.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "figure.walk").font(.system(size: 28)).foregroundStyle(StepUpColors.secondaryLabel)
                Text(L("analytics_no_runs")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 24)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(runs.prefix(5).enumerated()), id: \.element.startedAt) { pair in
                    if pair.offset > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 0.5) }
                    sessionRow(pair.element)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card))
            .stepUpRim(RoundedRectangle(cornerRadius: 16), .surface)
        }
    }

    private func sessionRow(_ run: SavedRun) -> some View {
        let duration = String(format: "%02d:%02d", Int(run.durationSec / 60), Int(run.durationSec % 60))
        // 서버가 확인한 러닝만 금액을 보인다 — 확인 전 · 거절은 "—"
        let confirmed = run.upload == .signed
        return HStack(spacing: 13) {
            Image(systemName: "figure.walk").font(.system(size: 18, weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10).fill(StepUpColors.fill))
            VStack(alignment: .leading, spacing: 2) {
                Text(AnalyticsText.sessionTime(run.startedAt)).stepUpText(StepUpTextStyle.kr(14, .regular, -0.02)).foregroundStyle(StepUpColors.label)
                Text(TextJoin.shown([duration, L("notification_steps", run.steps)])).stepUpText(StepUpTextStyle.kr(14, .regular, -0.02))
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(confirmed ? "+" + SupText.earned(run.pointsAwarded ?? 0) : "—")
                .stepUpText(StepUpTextStyle.kr(15, .extraBold, 0))
                .foregroundStyle(confirmed ? StepUpColors.accentText : StepUpColors.secondaryLabel)
        }
        .padding(.vertical, 12)
    }

    // MARK: 3개월

    @ViewBuilder private var quarterTab: some View {
        let quarter = rows.filter { $0.epochDay > today - 90 && $0.epochDay <= today }
        let buckets = StepStats.weekBuckets(quarter, today: today, weekdayFromMonday: AnalyticsText.weekdayFromMonday(today))
        quarterChart(buckets)
        quarterSummary(quarter)
        HistoryMapEntry(onClick: onOpenHistoryMap)
        AnalyticsSection(title: L("analytics_months"))
        monthly(quarter)
        AnalyticsSection(title: L("analytics_run_stats"))
        runStats
    }

    private func quarterChart(_ buckets: [StepStats.WeekBucket]) -> some View {
        let maxValue = max(buckets.map(\.steps).max() ?? 0, 1)
        let total = buckets.reduce(Int64(0)) { $0 + $1.steps }
        return AnalyticsCard(accent: true) {
            VStack(alignment: .leading, spacing: 3) {
                AnalyticsEyebrow(text: L("analytics_tab_quarter"))
                Text(AnalyticsText.number(total)).font(StepUpFont.number(36)).foregroundStyle(StepUpColors.label)
            }
            Text(L("analytics_tap_hint_week")).stepUpText(StepUpTextStyle.kr(14, .regular, -0.02)).foregroundStyle(StepUpColors.secondaryLabel)
                .padding(.bottom, 6)
            AnalyticsBars(values: buckets.map(\.steps), max: maxValue, floor: 0.03, gap: 3, radius: 4,
                          emphasized: buckets.count - 1, selected: selectedWeek, goalLine: nil,
                          onTap: { index in selectedWeek = selectedWeek == index ? nil : index })
                .frame(height: 190)
            HStack {
                Text(buckets.first.map { AnalyticsText.monthDay($0.start) } ?? "").stepUpText(StepUpTextStyle.kr(14, .regular, 0))
                Spacer()
                Text(L("analytics_this_week")).stepUpText(StepUpTextStyle.kr(14, .regular, 0))
            }
            .foregroundStyle(StepUpColors.secondaryLabel)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(buckets.enumerated()), id: \.offset) { pair in
                        let on = selectedWeek == pair.offset
                        Button { selectedWeek = on ? nil : pair.offset } label: {
                            Text(AnalyticsText.monthDay(pair.element.start) + " – " + AnalyticsText.monthDay(pair.element.end))
                                .stepUpText(StepUpTextStyle.kr(13, .semibold, -0.02))
                                .foregroundStyle(on ? StepUpColors.onPrimary : StepUpColors.label)
                                .padding(.horizontal, 12).frame(minHeight: 32)
                                .background(Capsule().fill(on ? StepUpColors.primary : StepUpColors.fill))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let index = selectedWeek, buckets.indices.contains(index) {
                let bucket = buckets[index]
                let avg = bucket.activeDays > 0 ? bucket.steps / Int64(bucket.activeDays) : 0
                let rate = StepStats.rate(bucket.steps, goal: Int64(goal) * 7)
                AnalyticsCallout(
                    title: AnalyticsText.monthDay(bucket.start) + " – " + AnalyticsText.monthDay(bucket.end),
                    rate: rate, reached: rate >= 100,
                    rows: [(L("stat_steps"), AnalyticsText.number(bucket.steps)),
                           (L("stat_distance"), String(format: "%.1f km", StepStats.km(bucket.steps))),
                           (L("analytics_daily_avg"), AnalyticsText.number(avg)),
                           (L("analytics_active_days"), L("analytics_days_count", bucket.activeDays))]
                )
                .accessibilityIdentifier("analytics-week-details")
            }
        }
    }

    private func quarterSummary(_ days: [DailyStepRow]) -> some View {
        let steps = days.reduce(Int64(0)) { $0 + Int64($1.steps) }
        let active = days.filter { $0.steps > 0 }.count
        let met = days.filter { $0.steps >= ($0.goal > 0 ? $0.goal : goal) }.count
        let best = days.max { $0.steps < $1.steps }
        let avg = active > 0 ? steps / Int64(active) : 0
        return AnalyticsCard {
            AnalyticsGrid(cells: [
                AnalyticsCell(icon: "figure.walk", label: L("stat_steps"), value: AnalyticsText.number(steps)),
                AnalyticsCell(icon: "mappin.and.ellipse", label: L("stat_distance"), value: String(format: "%.1f km", StepStats.km(steps))),
                AnalyticsCell(icon: "chart.line.uptrend.xyaxis", label: L("analytics_daily_avg"), value: AnalyticsText.number(avg)),
                AnalyticsCell(icon: "flame.fill", label: L("stat_calories"), value: AnalyticsText.number(Int64(StepStats.kcal(steps).rounded()))),
                AnalyticsCell(icon: "checkmark.circle.fill", label: L("analytics_goal_days"), value: L("analytics_days_of", met, active)),
                AnalyticsCell(icon: "trophy.fill", label: L("analytics_best_day"), value: AnalyticsText.number(Int64(best?.steps ?? 0))),
            ])
            if let best, best.steps > 0 {
                Rectangle().fill(StepUpColors.separator).frame(height: 0.5)
                HStack {
                    AnalyticsEyebrow(text: L("analytics_best_day"))
                    Spacer(minLength: 0)
                    Text(AnalyticsText.dayTitle(best.epochDay)).stepUpText(StepUpTextStyle.kr(14, .bold, 0)).foregroundStyle(StepUpColors.label)
                }
                .padding(.horizontal, 8)
            }
        }
    }

    private func monthly(_ days: [DailyStepRow]) -> some View {
        var byMonth: [Int64: Int64] = [:]
        for row in days { byMonth[AnalyticsText.monthStart(row.epochDay), default: 0] += Int64(row.steps) }
        let months = byMonth.keys.sorted(by: >)
        let maxSteps = max(byMonth.values.max() ?? 1, 1)
        return AnalyticsCard(spacing: 13) {
            if months.isEmpty {
                Text(L("analytics_no_data")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
            } else {
                ForEach(months, id: \.self) { month in
                    let steps = byMonth[month] ?? 0
                    VStack(spacing: 10) {
                        HStack(alignment: .bottom) {
                            Text(AnalyticsText.yearMonth(month)).stepUpText(StepUpTextStyle.kr(13, .bold, 0)).foregroundStyle(StepUpColors.label)
                            Spacer()
                            Text(TextJoin.shown([L("v12_run_steps", AnalyticsText.number(steps)), String(format: "%.0f km", StepStats.km(steps))]))
                                .stepUpText(StepUpTextStyle.kr(14, .regular, 0)).foregroundStyle(StepUpColors.tertiaryLabel)
                        }
                        RunMeter(fraction: Double(steps) / Double(maxSteps), height: 6)
                    }
                }
            }
        }
    }

    private var runStats: some View {
        let totalSec = runs.reduce(Int64(0)) { $0 + $1.durationSec }
        let totalKm = runs.reduce(0.0) { $0 + $1.distanceMeters } / 1000
        let longest = runs.map(\.durationSec).max() ?? 0
        var pacedSec: Int64 = 0
        var pacedMeters = 0.0
        for run in runs where run.localVerdict != .void && run.durationSec > 0 && run.distanceMeters > 0 {
            pacedSec += run.durationSec
            pacedMeters += run.distanceMeters
        }
        let pace = Int(RunPace.secPerKm(seconds: pacedSec, meters: pacedMeters) ?? 0)
        let speed = RunPace.kmh(seconds: pacedSec, meters: pacedMeters) ?? 0
        return AnalyticsCard {
            AnalyticsGrid(cells: [
                AnalyticsCell(icon: "figure.walk", label: L("analytics_run_count"), value: L("analytics_times", runs.count)),
                AnalyticsCell(icon: "chart.line.uptrend.xyaxis", label: L("analytics_total_time"), value: AnalyticsText.durationShort(totalSec)),
                AnalyticsCell(icon: "mappin.and.ellipse", label: L("analytics_avg_pace"),
                              value: pace > 0 ? String(format: "%d:%02d/km", pace / 60, pace % 60) : "—"),
                AnalyticsCell(icon: "trophy.fill", label: L("analytics_avg_speed"), value: speed > 0 ? String(format: "%.1f km/h", speed) : "—"),
                AnalyticsCell(icon: "checkmark.circle.fill", label: L("analytics_longest_run"), value: AnalyticsText.durationShort(longest)),
                AnalyticsCell(icon: "flame.fill", label: L("stat_distance"), value: String(format: "%.1f km", totalKm)),
            ])
        }
    }
}

// MARK: - 부품

struct AnalyticsCell: Identifiable {
    let icon: String
    let label: String
    let value: String
    var id: String { label + icon }
}

/// 두 칸씩 — 아이콘 · 값 · 이름(안드로이드 `StatCell`)
struct AnalyticsGrid: View {
    let cells: [AnalyticsCell]

    var body: some View {
        VStack(spacing: 16) {
            ForEach(Array(stride(from: 0, to: cells.count, by: 2)), id: \.self) { start in
                HStack(spacing: 0) {
                    cell(cells[start])
                    if start + 1 < cells.count { cell(cells[start + 1]) } else { Spacer().frame(maxWidth: .infinity) }
                }
            }
        }
    }

    private func cell(_ c: AnalyticsCell) -> some View {
        HStack(spacing: 10) {
            Image(systemName: c.icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(StepUpColors.accentText)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(StepUpColors.fill))
            VStack(alignment: .leading, spacing: 2) {
                Text(c.value).stepUpText(StepUpTextStyle.kr(17, .extraBold, -0.02)).foregroundStyle(StepUpColors.label)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(c.label).stepUpText(StepUpTextStyle.kr(12.5, .regular, -0.02)).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }
}

/// 카드(안드로이드 `GlowCard` — 카드 면 · 모서리 16 · 둘레 선, accent 면 파란 선)
struct AnalyticsCard<Content: View>: View {
    var accent = false
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(alignment: .leading, spacing: spacing) { content() }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(StepUpColors.card))
            .overlay(shape.stroke(accent ? StepUpColors.primary.opacity(0.45) : StepUpColors.rim, lineWidth: 1))
    }
}

struct AnalyticsEyebrow: View {
    let text: String

    var body: some View {
        Text(text).stepUpText(StepUpTextStyle.kr(13, .semibold, 0)).foregroundStyle(StepUpColors.secondaryLabel)
    }
}

struct AnalyticsSection: View {
    let title: String

    var body: some View {
        Text(title).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label).padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 막대 — 누르면 고름, 오늘(이번 주)은 진하게, 점선 목표선
struct AnalyticsBars: View {
    let values: [Int64]
    let max: Int64
    let floor: Double
    let gap: CGFloat
    let radius: CGFloat
    let emphasized: Int?
    let selected: Int?
    let goalLine: Double?
    let onTap: (Int) -> Void

    var body: some View {
        GeometryReader { proxy in
            let height: CGFloat = proxy.size.height
            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(Array(values.enumerated()), id: \.offset) { pair in
                        bar(pair.offset, pair.element, height: height)
                    }
                }
                if let goalLine {
                    let y: CGFloat = height * (1 - CGFloat(Swift.min(1, Swift.max(0, goalLine))))
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(StepUpColors.primary.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private func bar(_ index: Int, _ value: Int64, height: CGFloat) -> some View {
        let fraction: CGFloat = CGFloat(StepStats.barFraction(value, max: max, floor: floor))
        let alpha: Double = index == selected ? 1 : (index == emphasized ? 0.75 : 0.3)
        return Button { onTap(index) } label: {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: radius).fill(StepUpColors.primary.opacity(alpha))
                    .frame(height: height * fraction)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(index == selected ? .isSelected : [])
    }
}

/// 막대를 눌렀을 때 뜨는 작은 창
struct AnalyticsCallout: View {
    let title: String
    let rate: Int
    let reached: Bool
    let rows: [(String, String)]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        VStack(spacing: 10) {
            HStack {
                Text(title).stepUpText(StepUpTextStyle.kr(14, .bold, 0)).foregroundStyle(StepUpColors.label)
                Spacer()
                Text("\(rate)%").stepUpText(StepUpTextStyle.kr(14, .bold, 0))
                    .foregroundStyle(reached ? StepUpColors.accentText : StepUpColors.secondaryLabel)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                HStack {
                    Text(pair.element.0).stepUpText(StepUpTextStyle.kr(14, .regular, 0)).foregroundStyle(StepUpColors.tertiaryLabel)
                    Spacer()
                    Text(pair.element.1).stepUpText(StepUpTextStyle.kr(14, .bold, 0)).foregroundStyle(StepUpColors.label)
                }
            }
        }
        .padding(16)
        .background(shape.fill(StepUpColors.elevated))
        .overlay(shape.stroke(StepUpColors.primary.opacity(0.5), lineWidth: 1))
    }
}

/// 기록 지도로 들어가는 한 줄
struct HistoryMapEntry: View {
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 12) {
                Image(systemName: "map.fill").font(.system(size: 19)).foregroundStyle(StepUpColors.accentText)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("history_map_title")).stepUpText(StepUpTextStyle.kr(14, .bold, 0)).foregroundStyle(StepUpColors.label)
                    Text(L("history_map_entry_sub")).stepUpText(StepUpTextStyle.kr(14, .regular, 0)).foregroundStyle(StepUpColors.tertiaryLabel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("analytics-history-map")
    }
}

enum AnalyticsText {
    static func number(_ value: Int64) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return c
    }

    static func date(_ epochDay: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(epochDay) * 86_400) }

    /// 월요일 = 0
    static func weekdayFromMonday(_ epochDay: Int64) -> Int {
        (utc.component(.weekday, from: date(epochDay)) + 5) % 7
    }

    static func monthStart(_ epochDay: Int64) -> Int64 {
        epochDay - Int64(utc.component(.day, from: date(epochDay)) - 1)
    }

    private static func format(_ epochDay: Int64, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = pattern
        return f.string(from: date(epochDay))
    }

    /// 요일 한 글자(안드로이드 `TextStyle.NARROW`)
    static func narrowWeekday(_ epochDay: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.timeZone = TimeZone(secondsFromGMT: 0)
        let index = utc.component(.weekday, from: date(epochDay)) - 1
        return f.veryShortStandaloneWeekdaySymbols[index]
    }

    static func dayTitle(_ epochDay: Int64) -> String { format(epochDay, "M.d (E)") }
    static func monthDay(_ epochDay: Int64) -> String { format(epochDay, "M.d") }
    static func yearMonth(_ epochDay: Int64) -> String { format(epochDay, "yyyy.M") }

    static func sessionTime(_ ms: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "M.d HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }

    /// 초 → "2시간 14분" · "38분"
    static func durationShort(_ totalSec: Int64) -> String {
        let hours = totalSec / 3600
        let minutes = (totalSec % 3600) / 60
        if totalSec <= 0 { return "—" }
        return hours > 0 ? L("analytics_hours_minutes", Int(hours), Int(minutes)) : L("analytics_minutes", Int(minutes))
    }
}

// MARK: - 기록 지도

/// 기록 지도(안드로이드 `HistoryMapScreen`) — 이 폰에 남은 이 계정의 GPS 러닝을 한 지도에 겹친다(옅은 선이 겹칠수록 밝게)
struct RunHistoryMapView: View {
    @Environment(AppModel.self) private var model
    let onBack: () -> Void
    @State private var period = 1

    var body: some View {
        let routes = HistoryMapRules.routes(model.run.myRuns, since: HistoryMapRules.periodStart(period, now: Date()))
        RunHistoryMapContent(period: $period, routes: routes, onBack: onBack)
            .toolbar(.hidden, for: .navigationBar)
    }
}

enum HistoryMapRules {
    /// 0 이번 주(월요일) · 1 이번 달 · 2 전체
    static func periodStart(_ period: Int, now: Date) -> Int64 {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let start: Date
        switch period {
        case 0:
            let weekday = (calendar.component(.weekday, from: today) + 5) % 7
            start = calendar.date(byAdding: .day, value: -weekday, to: today) ?? today
        case 1:
            start = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        default:
            return 0
        }
        return Int64(start.timeIntervalSince1970 * 1000)
    }

    /// 기간 안의 경로(가장 최근 먼저) — 한 러닝당 최대 400점
    static func routes(_ runs: [SavedRun], since: Int64) -> [[GeoPoint]] {
        runs.sorted { $0.startedAt > $1.startedAt }
            .filter { $0.startedAt >= since && !$0.track.isEmpty }
            .map { RunTrack.decode($0.track).map(\.geo) }
            .filter { $0.count >= 2 }
            .map { r in
                guard r.count > 400 else { return r }
                let step = r.count / 400 + 1
                return r.enumerated().filter { $0.offset % step == 0 }.map(\.element)
            }
    }

    /// 처음 맞출 점 — 가장 최근 러닝 둘레 10km 안에서 달린 것만
    static func focus(_ routes: [[GeoPoint]]) -> [GeoPoint] {
        guard let home = routes.first(where: { !$0.isEmpty }).map(middle) else { return [] }
        return routes.filter { !$0.isEmpty && haversineMeters(home, middle($0)) <= 10_000 }.flatMap { $0 }
    }

    private static func middle(_ points: [GeoPoint]) -> GeoPoint {
        let lats = points.map(\.lat)
        let lngs = points.map(\.lng)
        return GeoPoint(lat: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2, lng: ((lngs.min() ?? 0) + (lngs.max() ?? 0)) / 2)
    }
}

struct RunHistoryMapContent: View {
    @Binding var period: Int
    let routes: [[GeoPoint]]
    let onBack: () -> Void

    var body: some View {
        let km = routes.reduce(0.0) { $0 + RunCourseGeo.trackDistanceKm($1) }
        VStack(spacing: 0) {
            RunCrumbBar(title: L("history_map_title"), onBack: onBack)
            StepUpTabs(items: [L("history_period_week"), L("history_period_month"), L("history_period_all")], selected: period,
                       onSelect: { period = $0 })
                .padding(.horizontal, StepUpMetrics.gutter).padding(.vertical, 12)
            HistoryOverlayMap(routes: routes, focus: HistoryMapRules.focus(routes))
                .overlay { MapAttribution() }
                .background(StepUpColors.mapBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, StepUpMetrics.gutter)
                .frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                if routes.isEmpty {
                    Text(L("history_map_empty")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.tertiaryLabel)
                } else {
                    Text(L("history_map_stats", routes.count, String(format: "%.2f", min(km, 999.99))))
                        .stepUpText(StepUpTextStyle.kr(16, .bold, -0.02)).foregroundStyle(StepUpColors.label)
                    Text(L("history_map_sub")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.tertiaryLabel)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card))
            .padding(.horizontal, StepUpMetrics.gutter).padding(.top, 12).padding(.bottom, 18)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("history-map")
    }
}

/// 경로 여럿을 옅게 겹친 지도(MapTiler 타일)
struct HistoryOverlayMap: UIViewRepresentable {
    let routes: [[GeoPoint]]
    let focus: [GeoPoint]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addOverlay(StepUpTileOverlay(), level: .aboveLabels)
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        guard c.last != routes else { return }
        c.last = routes
        map.isScrollEnabled = !focus.isEmpty
        map.isZoomEnabled = !focus.isEmpty
        map.removeOverlays(map.overlays.filter { $0 is MKPolyline })
        for route in routes {
            let coords = route.map(\.coordinate)
            let glow = Line(coordinates: coords, count: coords.count)
            glow.glow = true
            map.addOverlay(glow, level: .aboveLabels)
            map.addOverlay(Line(coordinates: coords, count: coords.count), level: .aboveLabels)
        }
        var rect = MKMapRect.null
        for point in focus {
            let p = MKMapPoint(point.coordinate)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
        }
        if !rect.isNull {
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30), animated: false)
        }
    }

    final class Line: MKPolyline { var glow = false }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var last: [[GeoPoint]]?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            if let line = overlay as? Line {
                let r = MKPolylineRenderer(polyline: line)
                let blue = UIColor(red: 0x2F / 255, green: 0x6B / 255, blue: 1, alpha: 1)
                r.strokeColor = blue.withAlphaComponent(line.glow ? 0.16 : 0.55)
                r.lineWidth = line.glow ? 9 : 2
                r.lineCap = .round
                r.lineJoin = .round
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
