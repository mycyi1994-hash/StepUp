import SwiftUI

/// 내 기록(안드로이드 `RecordsScreen` · 2026-12-01 시안 records-01) — 주 · 월 · 전체 칸 → 파란 줄무늬 카드(거리 · 러닝 · 시간 · 평균 페이스, 스댕이) →
/// 주일 때 월 ~ 일 배번 칸(러닝한 날 파랑, 크루 러닝이 있던 날 보라, 없는 날 "-") → 러닝 목록(크루 머리글자 · 번개 · 혼자).
/// 처음엔 이번 주. 월을 한 번 더 누르면 기간 시트. 기록은 이 폰에 남은 이 계정의 러닝(합계는 무효를 뺀다).
struct RunRecordsView: View {
    @Environment(AppModel.self) private var model
    let onBack: () -> Void
    let onOpen: (Int64) -> Void
    let onStart: () -> Void
    let onStats: (Date) -> Void

    @State private var period: RecordPeriod = .week(RecordPeriod.monday(of: Date()))
    @State private var sheet = false
    @State private var feed: TogetherFeed?

    var body: some View {
        // 올리기가 끝나면(서버 답) 다시 그린다
        let _ = model.run.uploading
        let runs = model.run.myRuns
        let items = runs.map { RecordItem($0) }
        RecordsContent(
            period: period,
            all: items,
            today: Date(),
            crewOf: { id in feed?.crew(id).map { RecordCrew(name: $0.name, bg: $0.imageBg ?? 0) } },
            onBack: onBack,
            onPeriod: { period = $0 },
            onOpenPeriod: { sheet = true },
            onOpen: onOpen,
            onStart: onStart,
            onStats: {
                // 고른 달(전체 · 주면 이번 달)의 월간으로 시작
                if case .month(let m) = period { onStats(m) } else { onStats(RecordPeriod.monthStart(Date())) }
            }
        )
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $sheet) {
            RecordPeriodSheet(
                current: period,
                thisMonth: RecordPeriod.monthStart(Date()),
                firstMonth: RecordPeriod.monthStart(items.map(\.date).min() ?? Date()),
                onApply: { period = $0; sheet = false },
                onDismiss: { sheet = false }
            )
        }
        .task {
            if feed == nil { feed = TogetherFeed(server: model.together.server) }
            await feed?.refreshCrews()
        }
    }
}

/// 기간(안드로이드 `RecordPeriod`) — 주(월요일) · 달(1일) · 전체
enum RecordPeriod: Equatable, Hashable {
    case week(Date)
    case month(Date)
    case all

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = .current
        return c
    }

    static func monday(of date: Date) -> Date {
        let c = calendar
        let day = c.startOfDay(for: date)
        let weekday = c.component(.weekday, from: day) // 1 = 일
        let back = (weekday + 5) % 7
        return c.date(byAdding: .day, value: -back, to: day) ?? day
    }

    static func monthStart(_ date: Date) -> Date {
        let c = calendar
        return c.date(from: c.dateComponents([.year, .month], from: date)) ?? date
    }

    func contains(_ date: Date) -> Bool {
        let c = Self.calendar
        switch self {
        case .all: return true
        case .week(let monday):
            guard let end = c.date(byAdding: .day, value: 7, to: monday) else { return false }
            return date >= monday && date < end
        case .month(let first):
            guard let end = c.date(byAdding: .month, value: 1, to: first) else { return false }
            return date >= first && date < end
        }
    }
}

/// 크루 러닝 줄의 크루 — 이름 · 크루 색 번호(서버 image_bg)
struct RecordCrew: Equatable {
    var name: String
    var bg: Int
}

/// 기록 한 줄(안드로이드 `RunRecordRow` 의 화면 몫)
struct RecordItem: Equatable, Identifiable {
    enum Kind { case crew, flash, solo }

    var id: Int64
    var startedAt: Int64
    var seconds: Int64
    var meters: Double
    var crewId: String
    var partySize: Int
    /// 무효 러닝 — 합계 · 코칭에서 뺀다
    var void: Bool = false

    var date: Date { Date(timeIntervalSince1970: TimeInterval(startedAt) / 1000) }

    var kind: Kind {
        if !crewId.isEmpty { return .crew }
        return partySize > 1 ? .flash : .solo
    }

    init(id: Int64, startedAt: Int64, seconds: Int64, meters: Double, crewId: String = "", partySize: Int = 1, void: Bool = false) {
        self.id = id
        self.startedAt = startedAt
        self.seconds = seconds
        self.meters = meters
        self.crewId = crewId
        self.partySize = partySize
        self.void = void
    }

    init(_ run: SavedRun) {
        self.init(id: run.startedAt, startedAt: run.startedAt, seconds: run.elapsedSec, meters: run.distanceMeters,
                  crewId: run.group?.crewId ?? "", partySize: run.group?.partySize ?? 1,
                  void: run.localVerdict == .void || run.serverVerdict == "VOID")
    }
}

/// 기간 합계(안드로이드 `RecordTotals`)
struct RecordTotals: Equatable {
    var runs: Int
    var meters: Double
    var seconds: Int64
    var pacedMeters: Double
    var pacedSeconds: Int64
    var measured: Int

    static func of(_ rows: [RecordItem]) -> RecordTotals {
        let counted = rows.filter { !$0.void }
        let paced = counted.filter { $0.meters >= RunPace.minMeters && $0.seconds > 0 }
        return RecordTotals(
            runs: counted.count,
            meters: counted.reduce(0) { $0 + max(0, $1.meters) },
            seconds: counted.reduce(0) { $0 + max(0, $1.seconds) },
            pacedMeters: paced.reduce(0) { $0 + $1.meters },
            pacedSeconds: paced.reduce(0) { $0 + $1.seconds },
            measured: counted.filter { $0.meters > 0 }.count
        )
    }
}

enum RecordText {
    /// 안드로이드 `km` — 한 자리
    static func km(_ meters: Double) -> String { grouped(meters / 1000, digits: 1) }
    /// 안드로이드 `km2` — 두 자리
    static func km2(_ meters: Double) -> String { grouped(meters / 1000, digits: 2) }

    static func grouped(_ value: Double, digits: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        f.locale = Locale(identifier: "en_US_POSIX")
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.\(digits)f", value)
    }

    /// 안드로이드 `clockText` — 22:24 · 1:05:12
    static func clock(_ seconds: Int64) -> String {
        let s = max(0, seconds)
        return s >= 3600 ? String(format: "%ld:%02ld:%02ld", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%ld:%02ld", s / 60, s % 60)
    }

    /// 안드로이드 `paceValue` — 8'20"
    static func pace(_ seconds: Int64, _ meters: Double) -> String? {
        guard let per = RunPace.secPerKm(seconds: seconds, meters: meters), per.isFinite, per > 0 else { return nil }
        let total = Int64(per.rounded())
        return String(format: "%ld'%02ld\"", total / 60, total % 60)
    }

    static func format(_ date: Date, key: String) -> String { format(date, pattern: L(key)) }

    static func format(_ date: Date, pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.timeZone = RecordPeriod.calendar.timeZone
        f.dateFormat = pattern
        return f.string(from: date)
    }
}

private let recBlue = Color(argb: 0xFF2458E9)
private let recBlueDeep = Color(argb: 0xFF1A44C4)

/// 내 기록 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct RecordsContent: View {
    let period: RecordPeriod
    let all: [RecordItem]
    let today: Date
    var crewOf: (String) -> RecordCrew? = { _ in nil }
    var onBack: () -> Void = {}
    var onPeriod: (RecordPeriod) -> Void = { _ in }
    var onOpenPeriod: () -> Void = {}
    var onOpen: (Int64) -> Void = { _ in }
    var onStart: () -> Void = {}
    var onStats: (() -> Void)? = nil

    var body: some View {
        let rows = all.filter { period.contains($0.date) }.sorted { $0.startedAt > $1.startedAt }
        // 첫 기록 전은 제목만 — 기간으로 갈 것이 없다
        let firstEmpty = all.isEmpty || (rows.isEmpty && period == .all)
        let thisMonth = RecordPeriod.monthStart(today)
        VStack(spacing: 0) {
            RunCrumbBar(title: L("hv3_records"), onBack: onBack) {
                if !firstEmpty, let onStats {
                    // 안드로이드 `HeaderLink` — "통계 ›"(누르는 곳 48 이상)
                    Button(action: onStats) {
                        HStack(spacing: 0) {
                            Text(L("rec_stats")).runText(16, .semibold).foregroundStyle(RunTone.label)
                            Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(RunTone.label)
                                .frame(width: 22, height: 22)
                        }
                        .padding(.leading, 8).padding(.trailing, 2)
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("records-stats")
                }
            }
            if !firstEmpty {
                tabs(thisMonth: thisMonth)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 2)
            }
            if firstEmpty {
                RecordsEmptyState(
                    title: L("run_rec_empty_title"), message: L("run_rec_empty_body"), icon: "figure.run",
                    action: L("run_rec_start"), actionIcon: "play.fill", onAction: onStart,
                    back: L("run_rec_back"), onBack: onBack
                )
                .accessibilityIdentifier("records-empty")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        RecordsSummary(period: period, totals: .of(rows), thisMonth: thisMonth)
                        if case .week(let monday) = period {
                            RecordsWeekBibs(monday: monday, rows: rows)
                        }
                        if rows.isEmpty {
                            RecordsEmptyState(
                                title: L("run_rec_period_empty_title"), message: L("run_rec_period_empty_body"), icon: "mappin.and.ellipse",
                                action: L("rec_show_all"), actionIcon: nil, onAction: { onPeriod(.all) }, back: nil, onBack: {}
                            )
                            .accessibilityIdentifier("records-period-empty")
                        }
                        ForEach(rows) { row in
                            RecordRowView(row: row, crew: row.kind == .crew ? crewOf(row.crewId) : nil, today: today) { onOpen(row.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("records-list")
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("records-screen")
    }

    private func tabs(thisMonth: Date) -> some View {
        let monthLabel: String = {
            if case .month(let m) = period, m != thisMonth { return RecordText.format(m, key: "rec_month_pattern") }
            return L("hv3_rec_month")
        }()
        let isWeek: Bool = { if case .week = period { return true } else { return false } }()
        let isMonth: Bool = { if case .month = period { return true } else { return false } }()
        let entries: [(String, Bool, () -> Void, String)] = [
            (L("hv3_rec_week"), isWeek, { onPeriod(.week(RecordPeriod.monday(of: today))) }, "records-tab-week"),
            (monthLabel, isMonth, { if isMonth { onOpenPeriod() } else { onPeriod(.month(thisMonth)) } }, "records-period"),
            (L("hv3_rec_all"), period == .all, { onPeriod(.all) }, "records-tab-all"),
        ]
        return HStack(spacing: 0) {
            ForEach(entries.indices, id: \.self) { i in
                let (label, on, click, tag) = entries[i]
                Button(action: click) {
                    Text(label).runText(16, on ? .extraBold : .semibold).foregroundStyle(on ? StepUpColors.label : StepUpColors.secondaryLabel)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(RoundedRectangle(cornerRadius: 14).fill(on ? StepUpColors.card : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier(tag)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fill))
    }
}

/// 파란 줄무늬 카드(안드로이드 `Summary`) — 러닝은 있는데 거리를 모르면 0km 로 단정하지 않는다
private struct RecordsSummary: View {
    let period: RecordPeriod
    let totals: RecordTotals
    let thisMonth: Date

    var body: some View {
        let unknown = totals.runs > 0 && totals.measured == 0
        let none = totals.runs == 0
        let shape = RoundedRectangle(cornerRadius: 26)
        ZStack(alignment: .topTrailing) {
            Canvas { ctx, size in
                let step: CGFloat = 34, w: CGFloat = 14
                var x = -size.height
                while x < size.width + size.height {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height * 0.6, y: 0))
                    ctx.stroke(p, with: .color(.white.opacity(0.07)), lineWidth: w)
                    x += step
                }
            }
            RunPupFace(size: 100, ring: .white)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).runText(16, .semibold).foregroundStyle(.white.opacity(0.86))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(unknown || none ? "—" : RecordText.km2(totals.meters)).runNumber(64).foregroundStyle(.white)
                        .lineLimit(1).fixedSize()
                        .accessibilityIdentifier("records-distance")
                    Text("km").runText(24, .bold).foregroundStyle(.white)
                }
                .padding(.top, 2)
                Spacer().frame(height: 10)
                HStack(alignment: .top, spacing: 22) {
                    stat(L("hv3_rec_runs"), L("hv3_rec_runs_n", totals.runs), "records-runs")
                    stat(L("hv3_rec_time"), none ? "—" : RecordText.clock(totals.seconds), "records-time")
                    stat(L("hv3_rec_pace"), RecordText.pace(totals.pacedSeconds, totals.pacedMeters) ?? "—", "records-pace")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 22)
        .background(shape.fill(recBlue))
        .clipShape(shape)
        .padding(.bottom, 8)
        .background(shape.fill(recBlueDeep).padding(.top, 8))
        .accessibilityIdentifier("records-summary")
    }

    private var title: String {
        switch period {
        case .week: return L("hv3_rec_this_week")
        case .all: return L("hv3_rec_all_time")
        case .month(let m): return m == thisMonth ? L("hv3_rec_this_month") : RecordText.format(m, key: "rec_month_pattern")
        }
    }

    private func stat(_ label: String, _ value: String, _ tag: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).runText(14, .semibold).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
            Text(value).runNumber(26).foregroundStyle(.white).lineLimit(1).frame(minHeight: 30)
                .accessibilityIdentifier(tag)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 월 ~ 일 배번 칸(안드로이드 `WeekBibs`) — 그날 달린 거리(km 한 자리), 아직 오지 않은 날도 흰 칸
private struct RecordsWeekBibs: View {
    let monday: Date
    let rows: [RecordItem]

    var body: some View {
        let c = RecordPeriod.calendar
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { offset in
                let day = c.date(byAdding: .day, value: offset, to: monday) ?? monday
                let runs = rows.filter { c.isDate($0.date, inSameDayAs: day) }
                let meters = runs.reduce(0) { $0 + max(0, $1.meters) }
                let crew = runs.contains { $0.kind == .crew }
                let empty = runs.isEmpty
                let face: Color = empty ? StepUpColors.card : (crew ? CrewV3.violet : recBlue)
                let edge: Color = empty ? StepUpColors.separator : (crew ? CrewV3.violetDeep : recBlueDeep)
                let dayName = RecordText.format(day, pattern: "EEE")
                let value = empty ? "-" : RecordText.km(meters)
                let shape = RoundedRectangle(cornerRadius: 14)
                ZStack(alignment: .top) {
                    shape.fill(edge).padding(.top, 5)
                    ZStack {
                        shape.fill(face)
                        if empty { shape.stroke(StepUpColors.separator, lineWidth: 1) }
                        HStack {
                            Circle().frame(width: 5, height: 5)
                            Spacer()
                            Circle().frame(width: 5, height: 5)
                        }
                        .foregroundStyle(empty ? StepUpColors.separator : .white.opacity(0.55))
                        .padding(.horizontal, 7)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 6)
                        VStack(spacing: 4) {
                            Text(dayName).runText(13, .semibold).foregroundStyle(empty ? StepUpColors.secondaryLabel : .white.opacity(0.85)).lineLimit(1)
                            Text(value).runNumber(19).foregroundStyle(empty ? StepUpColors.label : .white).lineLimit(1)
                        }
                    }
                    .frame(height: 79)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("hv3_rec_day_cd", dayName, value))
                .accessibilityIdentifier("records-bib-\(offset)")
            }
        }
        .accessibilityIdentifier("records-week-bibs")
    }
}

/// 기록 한 줄(안드로이드 `RecordRow`) — 종류 머리글자 · 이름 · 날짜와 시각 · 거리 · 시간. 카드 전체가 누르는 곳
private struct RecordRowView: View {
    let row: RecordItem
    let crew: RecordCrew?
    let today: Date
    let onClick: () -> Void

    var body: some View {
        let c = RecordPeriod.calendar
        let sameYear = c.component(.year, from: row.date) == c.component(.year, from: today)
        let dateText = RecordText.format(row.date, key: sameYear ? "run_rec_row_date" : "run_rec_row_date_year")
        let clock = RecordText.format(row.date, pattern: "HH:mm")
        let title: String = {
            switch row.kind {
            case .crew: return crew?.name ?? L("hv3_rec_crew")
            case .flash: return L("hv3_rec_flash")
            case .solo: return L("hv3_rec_solo")
            }
        }()
        let shape = RoundedRectangle(cornerRadius: 22)
        Button(action: onClick) {
            HStack(spacing: 0) {
                switch row.kind {
                case .crew:
                    CrewEmblem(monogram: String((crew?.name ?? title).prefix(1)), color: crew.map { CrewV3.emblem($0.bg) } ?? CrewV3.violet, size: 54)
                case .flash:
                    Image(systemName: "bolt.fill").font(.system(size: 24)).foregroundStyle(.white)
                        .frame(width: 54, height: 54).background(RoundedRectangle(cornerRadius: 15).fill(recBlue))
                case .solo:
                    Image(systemName: "figure.run").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 54, height: 54).background(RoundedRectangle(cornerRadius: 15).fill(Color(argb: 0xFF5B6478)))
                }
                Spacer().frame(width: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).runText(17, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text("\(dateText) \(clock)").runText(14, .medium).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(row.meters > 0 ? "\(RecordText.km2(row.meters))km" : RecordText.clock(row.seconds))
                        .runNumber(24).foregroundStyle(StepUpColors.label).lineLimit(1).frame(minHeight: 28)
                    if row.meters > 0 {
                        Text(RecordText.clock(row.seconds)).runText(13, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(minHeight: 92)
            .background(shape.fill(StepUpColors.card))
            .clipShape(shape)
            .stepUpRim(shape, .surface)
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("record-row-\(row.id)")
    }
}

/// 빈 기록(안드로이드 `RecordsState`) — 그림 · 제목 · 한 줄 · 주 버튼 · 돌아가기
private struct RecordsEmptyState: View {
    let title: String
    let message: String
    let icon: String
    let action: String
    let actionIcon: String?
    let onAction: () -> Void
    let back: String?
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            Image(systemName: icon).font(.system(size: 44, weight: .semibold)).foregroundStyle(RunTone.label)
                .frame(width: 96, height: 96).background(Circle().fill(StepUpColors.fill))
            Spacer().frame(height: 22)
            Text(title).runText(22, .extraBold, height: 1.3).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(message).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
            Spacer(minLength: 24)
            PrimaryButton(title: action, arrow: actionIcon == nil, systemImage: actionIcon, action: onAction)
            if let back {
                Spacer().frame(height: 10)
                SecondaryButton(title: back, action: onBack)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

/// 기간 선택(안드로이드 `PeriodSheet`) — 전체 또는 한 달(이번 달부터 첫 기록의 달까지). "적용하기"를 눌러야 바뀐다
struct RecordPeriodSheet: View {
    let current: RecordPeriod
    let thisMonth: Date
    let firstMonth: Date
    let onApply: (RecordPeriod) -> Void
    let onDismiss: () -> Void

    @State private var pending: RecordPeriod?

    var body: some View {
        let chosen = pending ?? current
        let c = RecordPeriod.calendar
        let months: [Date] = {
            var list: [Date] = []
            var m = thisMonth
            while m >= RecordPeriod.monthStart(min(firstMonth, thisMonth)) {
                list.append(m)
                guard let prev = c.date(byAdding: .month, value: -1, to: m) else { break }
                m = prev
            }
            if case .month(let cur) = current, cur <= thisMonth, !list.contains(cur) { list.append(cur) }
            return list.sorted(by: >)
        }()
        RunSheetPanel(onClose: nil) {
            Text(L("rec_period_pick")).runText(25, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 14)
            ScrollView {
                VStack(spacing: 8) {
                    choice(L("rec_period_all"), chosen == .all, "period-all") { pending = .all }
                    ForEach(months, id: \.self) { m in
                        choice(RecordText.format(m, key: "rec_month_pattern"), chosen == .month(m), "period-month") { pending = .month(m) }
                    }
                }
            }
            .frame(maxHeight: 336)
            Spacer().frame(height: 18)
            PrimaryButton(title: L("run_rec_apply"), arrow: false) { onApply(chosen) }
                .accessibilityIdentifier("period-apply")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("common_cancel"), action: onDismiss)
                .accessibilityIdentifier("period-cancel")
        }
        .fitSheet()
    }

    private func choice(_ label: String, _ selected: Bool, _ tag: String, _ onSelect: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button(action: onSelect) {
            HStack(spacing: 14) {
                ZStack {
                    if selected {
                        Circle().fill(.white)
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(argb: 0xFF0754FF))
                    } else {
                        Circle().stroke(RunTone.label.opacity(0.8), lineWidth: 2)
                    }
                }
                .frame(width: 24, height: 24)
                Text(label).runText(17, .bold).foregroundStyle(selected ? .white : RunTone.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(shape.fill(selected
                ? AnyShapeStyle(LinearGradient(colors: [Color(argb: 0xFF0754FF), Color(argb: 0xFF1F66FF)], startPoint: .leading, endPoint: .trailing))
                : AnyShapeStyle(RunTone.panel)))
            .overlay(shape.stroke(selected ? Color(argb: 0xFF4D8BFF) : RunTone.panelEdge, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(tag)
    }
}

/// 머리 줄(안드로이드 `RunTopBar(crumb)`) — 곧은 화살표 · 20 ExtraBold 제목 · 오른쪽 행동
struct RunCrumbBar<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("kit-back")
            Text(title).ktext(20, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("run-crumb")
            trailing().padding(.trailing, 4)
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 4)
    }
}

extension RunCrumbBar where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack, trailing: { EmptyView() })
    }
}
