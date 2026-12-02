import SwiftUI

/// 리더보드(안드로이드 `LeaderboardScreen` — 2026-10-17 전달본) — 크루 순위 화면 머리의 "개인 순위"가 개인 판으로 연다.
/// 늘 딥 네이비(앱 테마와 상관없이), 트랙 세 줄 위를 푸른 빛이 돈다(모션 줄이기 · 시트가 열린 동안은 멈춤).
/// 판은 크루 · 개인(주간 포인트 순위는 서버에 없어 판을 두지 않는다). 값은 서버 weekly_crew_board · weekly_runner_board 그대로.
struct RunLeaderboardView: View {
    @Environment(AppModel.self) private var model
    var initial: LbBoard = .personal
    let onBack: () -> Void

    @State private var board: LbBoard?
    @State private var crew: CrewRankLoad = .loading
    @State private var runners: LbLoad<LbRunnerBoard> = .loading
    @State private var crewTop = CrewRankAPI.page
    @State private var runnerTop = LbRunnerAPI.page
    @State private var loadingMore = false
    @State private var sheet: LbSheet?
    @State private var list: LbRunnerList = .nearby
    @State private var sharing = false

    var body: some View {
        let current = board ?? initial
        LeaderboardContent(
            board: current, crew: crew, runners: runners, list: list, sheet: sheet, loadingMore: loadingMore,
            actions: LbActions(
                onBack: onBack,
                onBoard: { board = $0 },
                onList: { list = $0 },
                onRetry: { Task { await load(current) } },
                onMore: { Task { await more(current) } },
                onSheet: { sheet = $0 },
                onShare: { sharing = true }
            )
        )
        .toolbar(.hidden, for: .navigationBar)
        .task(id: current) { await load(current) }
        .sheet(isPresented: $sharing) {
            if case .ready(let b) = crew, let mine = b.mine, mine.rank != nil {
                LbRankShareSheet(mine: mine, onDismiss: { sharing = false })
            }
        }
    }

    private func load(_ b: LbBoard) async {
        let service = model.service
        switch b {
        case .crew: crew = await CrewRankAPI(service: service).crews(top: crewTop)
        case .personal: runners = await LbRunnerAPI(service: service).runners(top: runnerTop)
        }
    }

    private func more(_ b: LbBoard) async {
        guard !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        switch b {
        case .crew:
            let next = min(crewTop + CrewRankAPI.page, CrewRankAPI.maxTop)
            let answer = await CrewRankAPI(service: model.service).crews(top: next)
            if case .ready = answer { crewTop = next; crew = answer }
        case .personal:
            let next = min(runnerTop + LbRunnerAPI.page, CrewRankAPI.maxTop)
            let answer = await LbRunnerAPI(service: model.service).runners(top: next)
            if case .ready = answer { runnerTop = next; runners = answer }
        }
    }
}

enum LbBoard: Hashable { case crew, personal }
enum LbRunnerList: Hashable { case nearby, top }
enum LbSheet: Hashable { case rules, crewNearby, myRuns }

enum LbLoad<T: Equatable>: Equatable {
    case loading
    case ready(T)
    case failed(offline: Bool)
    case signedOut
    case unavailable
}

struct LbActions {
    var onBack: () -> Void = {}
    var onBoard: (LbBoard) -> Void = { _ in }
    var onList: (LbRunnerList) -> Void = { _ in }
    var onRetry: () -> Void = {}
    var onMore: () -> Void = {}
    var onSheet: (LbSheet?) -> Void = { _ in }
    var onShare: () -> Void = {}
}

/// 개인 순위 판(안드로이드 `RunnerBoard`)
struct LbRunnerBoard: Equatable {
    struct Entry: Equatable, Identifiable {
        var id: String
        var name: String
        var mark: String
        var rank: Int?
        var previousRank: Int?
        var km: Double
        var isMe: Bool
    }

    var weekStart: Date?
    var weekEnd: Date?
    var total: Int
    var me: Entry?
    var ahead: Entry?
    var nearby: [Entry]
    var top: [Entry]
    var myName: String?
    var myKm: Double
    var myRuns: Int
    var myRunList: [(Date, Double)]

    static func == (a: LbRunnerBoard, b: LbRunnerBoard) -> Bool {
        a.total == b.total && a.me == b.me && a.ahead == b.ahead && a.nearby == b.nearby && a.top == b.top
            && a.myName == b.myName && a.myKm == b.myKm && a.myRuns == b.myRuns && a.myRunList.count == b.myRunList.count
    }

    static func parse(_ data: Data) -> LbRunnerBoard? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func entry(_ any: Any?) -> Entry? {
            guard let r = any as? [String: Any], let id = r["user_id"] as? String else { return nil }
            let name = r["name"] as? String ?? ""
            return Entry(id: id, name: name, mark: LbText.personMark(name, r["monogram"] as? String),
                         rank: (r["rank"] as? NSNumber)?.intValue, previousRank: (r["previous_rank"] as? NSNumber)?.intValue,
                         km: ((r["meters"] as? NSNumber)?.doubleValue ?? 0) / 1000, isMe: (r["is_me"] as? Bool) ?? false)
        }
        let runs: [(Date, Double)] = (o["my_run_list"] as? [[String: Any]] ?? []).compactMap { r in
            guard let at = (r["started_at"] as? String).flatMap(LbText.parseDate) else { return nil }
            return (at, ((r["meters"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        }
        return LbRunnerBoard(
            weekStart: (o["week_start"] as? String).flatMap(LbText.parseDay),
            weekEnd: (o["week_end"] as? String).flatMap(LbText.parseDay),
            total: (o["total"] as? NSNumber)?.intValue ?? 0,
            me: entry(o["me"]), ahead: entry(o["ahead"]),
            nearby: (o["nearby"] as? [Any] ?? []).compactMap(entry),
            top: (o["top"] as? [Any] ?? []).compactMap(entry),
            myName: (o["my_name"] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 },
            myKm: ((o["my_meters"] as? NSNumber)?.doubleValue ?? 0) / 1000,
            myRuns: (o["my_runs"] as? NSNumber)?.intValue ?? 0,
            myRunList: runs
        )
    }
}

struct LbRunnerAPI {
    static let page = 20
    let service: SupabaseService

    func runners(top: Int) async -> LbLoad<LbRunnerBoard> {
        let body = (try? JSONSerialization.data(withJSONObject: ["p_top": top])) ?? Data("{}".utf8)
        switch await service.rpcRaw("weekly_runner_board", body: body) {
        case .ok(let data): return LbRunnerBoard.parse(data).map { .ready($0) } ?? .failed(offline: false)
        case .retry: return .failed(offline: true)
        case .signInRequired: return .signedOut
        case .rejected(let reason): return SupabaseRunServer.missingFunction(reason) ? .unavailable : .failed(offline: false)
        }
    }
}

/// 리더보드 색(안드로이드 `Lb`) · 글
enum Lb {
    static let navy = Color(argb: 0xFF061B30)
    static let blue = Color(argb: 0xFF1450FF)
    static let ice = Color(argb: 0xFFB4C9E2)
    static let muted = Color(argb: 0xFF9DB0C8)
    static let line = Color(argb: 0xFF29435F)
    static let rowLine = Color(argb: 0x8C29435F)
    static let surface = Color(argb: 0xFF102B46)
    static let avatar = Color(argb: 0xFF23435F)
    static let avatarInk = Color(argb: 0xFFE4EFFF)
    static let crewAvatar = Color(argb: 0xFF174776)
    static let myBar = Color(argb: 0xFF173B63)
    static let rise = Color(argb: 0xFF78A7FF)
    static let underline = Color(argb: 0xFF6599FF)
}

enum LbText {
    static func km(_ value: Double) -> String { String(format: "%.1f", value) }

    /// 안드로이드 `LeaderboardMath.gapKm` — 0 보다 크면 올려서 한 자리
    static func gapKm(_ gap: Double) -> String { gap <= 0 ? "0.0" : String(format: "%.1f", (gap * 10 - 1e-9).rounded(.up) / 10) }

    static func rise(_ rank: Int?, _ previous: Int?) -> Int? {
        guard let rank, let previous, rank > 0, previous > 0 else { return nil }
        return previous - rank
    }

    /// 안드로이드 `personMark` — 한글 · 한자 · 가나면 첫 글자, 아니면 서버 머리글자(없으면 첫 글자 대문자) 둘까지
    static func personMark(_ name: String, _ server: String?) -> String {
        guard let first = name.trimmingCharacters(in: .whitespaces).unicodeScalars.first else { return String((server ?? "").prefix(2)) }
        let wide = (0xAC00...0xD7A3).contains(first.value) || (0x1100...0x11FF).contains(first.value) || (0x4E00...0x9FFF).contains(first.value)
            || (0x3040...0x30FF).contains(first.value)
        if wide { return String(first) }
        let fallback = server.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } ?? String(first).uppercased()
        return String(fallback.prefix(2))
    }

    static func parseDay(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }

    static func parseDate(_ s: String) -> Date? {
        let t = s.replacingOccurrences(of: " ", with: "T")
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: t) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: t) { return d }
        return f.date(from: t + ":00")
    }

    static func move(_ rise: Int) -> String {
        if rise > 0 { return L("lb_move_up", rise) }
        if rise < 0 { return L("lb_move_down", -rise) }
        return L("lb_move_same")
    }
}

extension Text {
    /// 안드로이드 `lbText` — Paperlogy · 자간 −0.01em
    func lb(_ size: CGFloat, _ color: Color = .white, _ weight: StepUpFont.Weight = .regular) -> some View {
        font(StepUpFont.sans(size, weight)).tracking(-0.01 * size).foregroundStyle(color)
    }

    /// 안드로이드 `lbNumber` — 숫자 서체
    func lbNum(_ size: CGFloat, _ color: Color = .white, italic: Bool = false) -> some View {
        font(italic ? StepUpFont.number(size).italic() : StepUpFont.number(size)).tracking(-0.02 * size).foregroundStyle(color)
    }
}

/// 리더보드 그림(상태 없음 — 캡처가 견본 값으로 그린다)
struct LeaderboardContent: View {
    let board: LbBoard
    let crew: CrewRankLoad
    let runners: LbLoad<LbRunnerBoard>
    var list: LbRunnerList = .nearby
    var sheet: LbSheet? = nil
    var loadingMore = false
    var actions = LbActions()
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let myCrew: CrewRankEntry? = { if case .ready(let b) = crew { return b.mine } else { return nil } }()
        GeometryReader { proxy in
            let compact = proxy.size.width < 380
            let gutter: CGFloat = compact ? 17 : 20
            ZStack(alignment: .top) {
                LbBackdrop(scene: board == .crew ? .crew : .personal, running: !reduced && sheet == nil)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Button(action: actions.onBack) {
                            Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 48, height: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel(L("cd_back"))
                        .accessibilityIdentifier("kit-back")
                        Spacer()
                        if myCrew?.rank != nil {
                            iconButton("square.and.arrow.up", L("share_sheet_title"), "lb-share", actions.onShare)
                        }
                        iconButton("info.circle", L("lb_rules_open"), "lb-info") { actions.onSheet(.rules) }
                            .padding(.trailing, 4)
                    }
                    .frame(minHeight: 52)
                    .padding(.horizontal, 4)
                    LbUnderlineTabs(labels: [L("lb_board_crew"), L("lb_board_personal")], selected: board == .crew ? 0 : 1,
                                    onSelect: { actions.onBoard($0 == 0 ? .crew : .personal) }, tagPrefix: "lb-board")
                        .padding(.horizontal, gutter)
                    switch board {
                    case .crew: LbCrewPage(state: crew, compact: compact, gutter: gutter, loadingMore: loadingMore, actions: actions, reduced: reduced)
                    case .personal: LbPersonalPage(state: runners, compact: compact, gutter: gutter, list: list, loadingMore: loadingMore, actions: actions)
                    }
                }
            }
        }
        .background(Lb.navy.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("leaderboard")
        .sheet(isPresented: Binding(get: { openSheet != nil }, set: { if !$0 { actions.onSheet(nil) } })) {
            if let open = openSheet { sheetBody(open) }
        }
    }

    /// 시트는 그 내용이 있을 때만
    private var openSheet: LbSheet? {
        guard let sheet else { return nil }
        switch sheet {
        case .rules: return sheet
        case .crewNearby: if case .ready = crew { return sheet } else { return nil }
        case .myRuns: if case .ready = runners { return sheet } else { return nil }
        }
    }

    private func iconButton(_ icon: String, _ label: String, _ tag: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Lb.ice).frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(tag)
    }

    @ViewBuilder private func sheetBody(_ open: LbSheet) -> some View {
        let title: String = {
            switch open {
            case .rules: return L("lb_rules_title")
            case .crewNearby: return L("lb_crew_nearby_title")
            case .myRuns: return L("lb_records_title")
            }
        }()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(title).lb(22, .white, .bold).accessibilityAddTraits(.isHeader)
                    Spacer()
                    iconButton("xmark", L("lb_close"), "lb-sheet-close") { actions.onSheet(nil) }
                }
                .padding(.bottom, 20)
                switch open {
                case .rules: LbRulesSheet(board: board)
                case .crewNearby: if case .ready(let b) = crew { LbCrewNearbySheet(board: b) }
                case .myRuns: if case .ready(let b) = runners { LbMyRunsSheet(board: b) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 35)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(25)
        .presentationBackground(Lb.surface)
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("lb-sheet-\(open)")
    }
}

// MARK: - 공통 부품(안드로이드 LeaderboardParts.kt)

struct LbUnderlineTabs: View {
    let labels: [String]
    let selected: Int
    let onSelect: (Int) -> Void
    var tagPrefix = "lb-tab"

    var body: some View {
        HStack(spacing: 18) {
            ForEach(labels.indices, id: \.self) { i in
                let on = i == selected
                Button {
                    if !on { FeedbackCue.select.play() }
                    onSelect(i)
                } label: {
                    VStack(spacing: 0) {
                        Text(labels[i]).lb(13, on ? .white : Lb.muted, .semibold).lineLimit(1)
                            .padding(.horizontal, 1).padding(.vertical, 10)
                        Rectangle().fill(on ? Lb.underline : Color.clear).frame(minWidth: 24).frame(height: 2)
                    }
                    .fixedSize()
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("\(tagPrefix)-\(i)")
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
    }
}

private struct LbAvatar: View {
    let mark: String
    var size: CGFloat = 36
    var crew = false
    var face: Color? = nil

    var body: some View {
        let text = Text(String(mark.prefix(2)))
        Group {
            if crew {
                text.font(StepUpFont.sans(size * 0.4, .extraBold).italic())
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size * 0.3).fill(face ?? Lb.crewAvatar))
            } else {
                text.font(StepUpFont.sans(size * 0.4, .bold))
                    .frame(width: size, height: size)
                    .background(Circle().fill(face ?? Lb.avatar))
            }
        }
        .foregroundStyle(Lb.avatarInk)
        .lineLimit(1)
    }
}

/// 순위 한 줄(안드로이드 `LbRow`) — 순위 · 머리글자 · 이름(아래 작은 글) · 값. 내 줄은 파란 면
private struct LbRow: View {
    let rank: Int?
    let mark: String
    let name: String
    let km: Double
    let isMe: Bool
    var crew = false
    var minHeight: CGFloat = 58
    var rankWidth: CGFloat = 22
    var rankSize: CGFloat = 18
    var rankColor: Color = Lb.ice
    var avatarSize: CGFloat = 36
    var sub: String? = nil
    var stackedUnit = false
    var divider = true
    var ladder = false
    var sheet = false

    var body: some View {
        let inset: CGFloat = ladder ? 8 : (sheet && isMe ? 9 : (isMe ? 8 : 0))
        HStack(spacing: 10) {
            Text(rank.map(String.init) ?? "—").lbNum(rankSize, isMe ? .white : rankColor)
                .lineLimit(1).frame(minWidth: rankWidth)
            LbAvatar(mark: mark, size: avatarSize, crew: crew, face: isMe ? Color(argb: 0x29FFFFFF) : nil)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).lb(14, .white, .semibold).lineLimit(1)
                if let sub { Text(sub).lb(11, isMe ? Color(argb: 0xFFE1EBFF) : Lb.muted).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LbValueView(km: km, size: ladder ? 21 : 20, stacked: stackedUnit, unitColor: isMe ? Color(argb: 0xFFE1EBFF) : Lb.muted)
        }
        .padding(.horizontal, inset)
        .frame(minHeight: minHeight)
        .background {
            if isMe {
                RoundedRectangle(cornerRadius: 12).fill(Lb.blue)
            } else if divider {
                VStack { Spacer(); Rectangle().fill(Lb.rowLine).frame(height: 1) }
            }
        }
        .padding(.horizontal, ladder ? -8 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(isMe ? "lb-row-me" : "lb-row-\(rank.map(String.init) ?? "x")")
    }
}

private struct LbValueView: View {
    let km: Double
    var size: CGFloat = 20
    var stacked = false
    var color: Color = .white
    var unitColor: Color = Lb.muted

    var body: some View {
        if stacked {
            VStack(alignment: .trailing, spacing: 4) {
                Text(LbText.km(km)).lbNum(size, color).lineLimit(1)
                Text(L("lb_unit_km")).lb(11, unitColor).lineLimit(1)
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(LbText.km(km)).lbNum(size, color).lineLimit(1)
                Text(L("lb_unit_km")).lb(11, unitColor).lineLimit(1)
            }
        }
    }
}

private struct LbHeading: View {
    let title: String
    let subtitle: String?
    let weekStart: Date?
    let weekEnd: Date?
    let criterion: String
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(StepUpFont.sans(compact ? 28 : 30, .bold)).tracking(-0.037 * (compact ? 28 : 30)).foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("lb-title")
            if let subtitle { Text(subtitle).lb(12, Lb.muted).padding(.top, 7) }
            HStack(spacing: 8) {
                Text(period).lb(12, Lb.ice, .semibold).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("lb-period")
                Text(criterion).lb(12, Lb.muted).lineLimit(1).accessibilityIdentifier("lb-criterion")
            }
            .frame(minHeight: 23)
            .padding(.top, 16)
        }
        .padding(.top, 6)
    }

    /// "10.12–10.18" — 서버가 준 주의 첫날 · 마지막 날(끝은 다음 주 첫날이라 하루 뺀다)
    private var period: String {
        guard let start = weekStart, let end = weekEnd else { return L("lb_period_pending") }
        let c = Calendar(identifier: .gregorian)
        let last = c.date(byAdding: .day, value: -1, to: end) ?? end
        let a = c.dateComponents([.month, .day], from: start), b = c.dateComponents([.month, .day], from: last)
        return L("lb_period", "\(a.month ?? 0).\(a.day ?? 0)–\(b.month ?? 0).\(b.day ?? 0)")
    }
}

private struct LbStateBox: View {
    let title: String
    let message: String?
    var action: String? = nil
    var onAction: (() -> Void)? = nil
    var tag = "lb-state"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).lb(15, .white, .semibold)
            if let message { Text(message).lb(13, Lb.ice).lineSpacing(13 * 0.4).padding(.top, 6) }
            if let action, let onAction {
                Button(action: onAction) {
                    Text(action).lb(14, .white, .semibold).padding(.horizontal, 16).frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Lb.blue))
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .accessibilityIdentifier("\(tag)-action")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 20)
        .background(RoundedRectangle(cornerRadius: 16).fill(Lb.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Lb.line, lineWidth: 1))
        .padding(.top, 18)
        .accessibilityIdentifier(tag)
    }
}

/// 불러오는 중 · 실패 · 로그인 · 준비 중 — 지어낸 숫자 대신 이 칸
@ViewBuilder private func lbLoadState(loading: Bool, offline: Bool?, signedOut: Bool, unavailable: Bool, onRetry: @escaping () -> Void) -> some View {
    if loading {
        ProgressView().tint(Lb.underline).frame(maxWidth: .infinity).padding(.vertical, 48).accessibilityIdentifier("lb-loading")
    } else if let offline {
        LbStateBox(title: L("lb_failed_title"), message: offline ? L("lb_failed_offline") : nil, action: L("lb_retry"), onAction: onRetry, tag: "lb-failed")
    } else if signedOut {
        LbStateBox(title: L("lb_signed_out_title"), message: L("lb_signed_out_body"), tag: "lb-signed-out")
    } else if unavailable {
        LbStateBox(title: L("lb_unavailable_title"), message: L("lb_unavailable_body"), tag: "lb-unavailable")
    }
}

private struct LbMoreButton: View {
    let loading: Bool
    let onMore: () -> Void
    let tag: String

    var body: some View {
        Button(action: onMore) {
            Group {
                if loading { ProgressView().tint(Lb.underline) } else { Text(L("lb_more")).lb(13, Lb.ice, .semibold) }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Lb.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .padding(.top, 10)
        .accessibilityIdentifier(tag)
    }
}

/// 아래 고정 내 줄의 면(안드로이드 `LbFooterSurface`)
private struct LbFooterSurface<Content: View>: View {
    let onClick: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button { onClick?() } label: {
            content()
                .padding(.horizontal, 13).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 73, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Lb.myBar))
        }
        .buttonStyle(.plain)
        .disabled(onClick == nil)
    }
}

// MARK: - 크루 판

private struct LbCrewPage: View {
    let state: CrewRankLoad
    let compact: Bool
    let gutter: CGFloat
    let loadingMore: Bool
    let actions: LbActions
    let reduced: Bool

    var body: some View {
        let ready: CrewRankBoard? = { if case .ready(let b) = state { return b } else { return nil } }()
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    LbHeading(title: L("lb_title_crew"), subtitle: L("lb_sub_crew"), weekStart: ready?.weekStart, weekEnd: ready?.weekEnd,
                              criterion: L("lb_criterion_crew"), compact: compact)
                    loadState
                    if let ready {
                        if ready.top.isEmpty {
                            LbStateBox(title: L("lb_crew_empty_title"), message: L("lb_crew_empty_body"), tag: "lb-crew-empty")
                        } else {
                            LbCrewWinner(entry: ready.top[0], compact: compact, reduced: reduced)
                            if ready.top.count > 1 {
                                LbRunnersUp(second: ready.top.count > 1 ? ready.top[1] : nil, third: ready.top.count > 2 ? ready.top[2] : nil, compact: compact)
                            }
                            let rest = Array(ready.top.dropFirst(3))
                            if !rest.isEmpty {
                                HStack {
                                    Text(L("lb_crew_list_head")).lb(13, .white, .semibold).lineLimit(1)
                                    Spacer()
                                    Text(L("lb_crew_list_criterion")).lb(11, Lb.muted).lineLimit(1)
                                }
                                .padding(.top, 18).padding(.bottom, 5)
                                ForEach(rest) { e in
                                    LbRow(rank: e.rank, mark: e.mark, name: e.name, km: e.km, isMe: e.isMe, crew: true, minHeight: 58,
                                          sub: L("lb_crew_runners", e.participants ?? 0), stackedUnit: true)
                                }
                            }
                            if ready.total > ready.top.count && ready.top.count < CrewRankAPI.maxTop {
                                LbMoreButton(loading: loadingMore, onMore: actions.onMore, tag: "lb-crew-more")
                            }
                        }
                    }
                }
                .padding(.horizontal, gutter)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            if let ready { footer(ready).padding(.horizontal, gutter).padding(.top, 8).padding(.bottom, 16) }
        }
        .accessibilityIdentifier("lb-crew")
    }

    @ViewBuilder private var loadState: some View {
        switch state {
        case .loading: lbLoadState(loading: true, offline: nil, signedOut: false, unavailable: false, onRetry: actions.onRetry)
        case .failed(let offline): lbLoadState(loading: false, offline: offline, signedOut: false, unavailable: false, onRetry: actions.onRetry)
        case .signedOut: lbLoadState(loading: false, offline: nil, signedOut: true, unavailable: false, onRetry: actions.onRetry)
        case .unavailable: lbLoadState(loading: false, offline: nil, signedOut: false, unavailable: true, onRetry: actions.onRetry)
        case .ready: EmptyView()
        }
    }

    @ViewBuilder private func footer(_ board: CrewRankBoard) -> some View {
        if let mine = board.mine {
            let ranked = mine.rank != nil && !board.nearby.isEmpty
            let rise = LbText.rise(mine.rank, mine.previousRank)
            let sub: String = mine.rank == nil ? L("lb_crew_mine_unranked") : (rise.map { L("lb_crew_mine_move", LbText.move($0)) } ?? L("lb_crew_mine"))
            LbFooterSurface(onClick: ranked ? { actions.onSheet(.crewNearby) } : nil) {
                HStack(spacing: 10) {
                    Text(mine.rank.map(String.init) ?? "—").lbNum(22).frame(minWidth: 30).accessibilityIdentifier("lb-crew-footer-rank")
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mine.name).lb(13, .white, .semibold).lineLimit(1)
                        Text(sub).lb(11, Lb.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if mine.rank != nil { LbValueView(km: mine.km, size: 23, stacked: true) }
                    if ranked { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Lb.ice) }
                }
            }
            .accessibilityIdentifier("lb-crew-footer")
        } else {
            LbFooterSurface(onClick: nil) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("lb_crew_none_title")).lb(13, .white, .semibold)
                    Text(L("lb_crew_none_body")).lb(11, Lb.muted)
                }
            }
            .accessibilityIdentifier("lb-crew-footer")
        }
    }
}

/// 1위 — 전체 너비 블루 면 · 왕관 · 크루 그림 · 이름 · 기록 · 뒤의 큰 기울인 1 · 지나가는 빛 띠
private struct LbCrewWinner: View {
    let entry: CrewRankEntry
    let compact: Bool
    let reduced: Bool

    /// 안드로이드 `LeaderboardMotion.sheen` — 10초에 한 번, 0.2 → 0.65 → 0.2
    static func sheenAlpha(_ p: Double) -> Double {
        if p < 0.1 { return 0.2 * (p / 0.1) }
        if p < 0.5 { return 0.2 + 0.45 * ((p - 0.1) / 0.4) }
        if p < 0.9 { return 0.65 - 0.45 * ((p - 0.5) / 0.4) }
        return 0.2 * (1 - (p - 0.9) / 0.1)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        ZStack(alignment: .topLeading) {
            shape.fill(Lb.blue)
            if !reduced {
                TimelineView(.animation) { context in
                    let ms = Int64(context.date.timeIntervalSinceReferenceDate * 1000)
                    let p: Double = Double(((ms + 3_000) % 10_000 + 10_000) % 10_000) / 10_000
                    let alpha: Double = LbCrewWinner.sheenAlpha(p)
                    LinearGradient(colors: [.clear, Color(argb: 0x44C1D7FF), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 90, height: 420)
                        .rotationEffect(.degrees(-22))
                        .offset(x: -160 + 640 * p, y: -100)
                        .opacity(alpha)
                }
                .allowsHitTesting(false)
            }
            Text("1").font(StepUpFont.number(188).italic()).foregroundStyle(Color(argb: 0x38FFFFFF)).fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: -10, y: 15)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "crown").font(.system(size: 15)).foregroundStyle(.white)
                    Text(L("lb_crew_first")).lb(12, .white, .semibold).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    LbMove(rise: LbText.rise(entry.rank, entry.previousRank), color: .white, newWhenUnknown: entry.previousRank == nil)
                }
                HStack(spacing: 13) {
                    LbAvatar(mark: entry.mark, size: 52, crew: true, face: Color(argb: 0x23FFFFFF))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.name).font(StepUpFont.sans(compact ? 21 : 23, .bold)).tracking(-0.035 * 23).foregroundStyle(.white)
                            .lineLimit(1).accessibilityIdentifier("lb-crew-winner-name")
                        Text(L("lb_crew_winner_sub", entry.participants ?? 0)).lb(12).lineLimit(1)
                    }
                }
                .padding(.top, 16)
                HStack(alignment: .lastTextBaseline, spacing: 5) {
                    Text(LbText.km(entry.km)).lbNum(44).lineLimit(1).accessibilityIdentifier("lb-crew-winner-value")
                    Text(L("lb_unit_km")).lb(14, .white, .semibold)
                    Text(L("lb_crew_score_caption")).lb(11).lineLimit(1).padding(.leading, 7)
                }
                .padding(.top, 13)
            }
            .padding(.horizontal, compact ? 16 : 20).padding(.vertical, 18)
        }
        .frame(minHeight: 190)
        .clipShape(shape)
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lb-crew-winner")
    }
}

private struct LbMove: View {
    let rise: Int?
    var color: Color = Lb.rise
    var newWhenUnknown = false

    var body: some View {
        if let text {
            HStack(spacing: 3) {
                if let rise, rise != 0 {
                    Image(systemName: rise > 0 ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(color)
                }
                Text(text).lb(11, color, .semibold).lineLimit(1)
            }
        }
    }

    private var text: String? {
        guard let rise else { return newWhenUnknown ? L("lb_move_new") : nil }
        return LbText.move(rise)
    }
}

/// 2 · 3위 — 같은 크기로 나란히
private struct LbRunnersUp: View {
    let second: CrewRankEntry?
    let third: CrewRankEntry?
    let compact: Bool

    var body: some View {
        HStack(spacing: 10) {
            cell(second, index: 0)
            cell(third, index: 1)
        }
        .padding(.top, 12)
    }

    @ViewBuilder private func cell(_ entry: CrewRankEntry?, index: Int) -> some View {
        if let entry {
            HStack(spacing: compact ? 8 : 10) {
                Text(entry.rank.map(String.init) ?? "—").lbNum(37, index == 0 ? Color(argb: 0xFFC9E0FF) : Color(argb: 0xFF99B6D3), italic: true)
                    .frame(minWidth: 25)
                VStack(alignment: .leading, spacing: 7) {
                    Text(entry.name).lb(12, .white, .semibold).lineLimit(1)
                    LbValueView(km: entry.km, size: compact ? 22 : 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, compact ? 10 : 12).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 87)
            .background(RoundedRectangle(cornerRadius: 16).fill(index == 0 ? Color(argb: 0xFF153752) : Color(argb: 0xFF102C46)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("lb-crew-podium-\(entry.rank ?? 0)")
        } else {
            Color.clear.frame(maxWidth: .infinity)
        }
    }
}

private struct LbCrewNearbySheet: View {
    let board: CrewRankBoard

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("lb_crew_nearby_note")).lb(12, Lb.muted).padding(.top, 4).padding(.bottom, 14)
            ForEach(board.nearby) { e in
                let runners = L("lb_crew_runners", e.participants ?? 0)
                LbRow(rank: e.rank, mark: e.mark, name: e.name, km: e.km, isMe: e.isMe, crew: true, minHeight: 61,
                      sub: e.isMe ? TextJoin.shown([L("lb_crew_mine"), runners]) : runners, stackedUnit: true, sheet: true)
            }
        }
    }
}

// MARK: - 개인 판

private struct LbPersonalPage: View {
    let state: LbLoad<LbRunnerBoard>
    let compact: Bool
    let gutter: CGFloat
    let list: LbRunnerList
    let loadingMore: Bool
    let actions: LbActions

    var body: some View {
        let ready: LbRunnerBoard? = { if case .ready(let b) = state { return b } else { return nil } }()
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    LbHeading(title: L("lb_title_personal"), subtitle: nil, weekStart: ready?.weekStart, weekEnd: ready?.weekEnd,
                              criterion: L("lb_criterion_personal"), compact: compact)
                    loadState
                    if let ready { content(ready) }
                }
                .padding(.horizontal, gutter)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            if let ready { footer(ready).padding(.horizontal, gutter).padding(.top, 8).padding(.bottom, 16) }
        }
        .accessibilityIdentifier("lb-personal")
    }

    @ViewBuilder private var loadState: some View {
        switch state {
        case .loading: lbLoadState(loading: true, offline: nil, signedOut: false, unavailable: false, onRetry: actions.onRetry)
        case .failed(let offline): lbLoadState(loading: false, offline: offline, signedOut: false, unavailable: false, onRetry: actions.onRetry)
        case .signedOut: lbLoadState(loading: false, offline: nil, signedOut: true, unavailable: false, onRetry: actions.onRetry)
        case .unavailable: lbLoadState(loading: false, offline: nil, signedOut: false, unavailable: true, onRetry: actions.onRetry)
        case .ready: EmptyView()
        }
    }

    @ViewBuilder private func content(_ board: LbRunnerBoard) -> some View {
        if let me = board.me {
            hero(board, me)
            next(board, me)
        } else {
            LbStateBox(title: L("lb_personal_unranked_title"), message: L("lb_personal_unranked_body"), tag: "lb-personal-unranked")
        }
        if board.top.isEmpty {
            LbStateBox(title: L("lb_personal_empty_title"), message: L("lb_personal_empty_body"), tag: "lb-personal-empty")
        } else {
            // 순위가 없으면 내 주변이 없다 — 상위 러너만
            let shown: LbRunnerList = board.me == nil ? .top : list
            if board.me != nil {
                LbUnderlineTabs(labels: [L("lb_list_nearby"), L("lb_list_top")], selected: shown == .nearby ? 0 : 1,
                                onSelect: { actions.onList($0 == 0 ? .nearby : .top) }, tagPrefix: "lb-runner-list")
                    .padding(.top, 12).padding(.bottom, 4)
            } else {
                HStack {
                    Text(L("lb_list_top")).lb(13, .white, .semibold)
                    Spacer()
                    Text(L("lb_criterion_personal")).lb(11, Lb.muted)
                }
                .padding(.top, 18).padding(.bottom, 5)
            }
            ForEach(shown == .nearby ? board.nearby : board.top) { e in
                LbRow(rank: e.rank, mark: e.mark, name: e.name, km: e.km, isMe: e.isMe, minHeight: 46, rankWidth: 34, rankSize: 16,
                      rankColor: Color(argb: 0xFFA9BFD8), avatarSize: 30, divider: false, ladder: true)
            }
            if shown == .top && board.total > board.top.count && board.top.count < CrewRankAPI.maxTop {
                LbMoreButton(loading: loadingMore, onMore: actions.onMore, tag: "lb-personal-more")
            }
        }
    }

    /// 큰 내 순위 + 지난주 대비
    @ViewBuilder private func hero(_ board: LbRunnerBoard, _ me: LbRunnerBoard.Entry) -> some View {
        if let rank = me.rank {
            let label = board.myName.map { L("lb_personal_label", $0) } ?? L("lb_personal_label_anon")
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(label).lb(12, Lb.muted).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("\(rank)").font(StepUpFont.number(compact ? 104 : 112).italic()).tracking(-0.054 * 112).foregroundStyle(.white)
                            .lineLimit(1).fixedSize().accessibilityIdentifier("lb-personal-rank")
                        let suffix = L("lb_rank_suffix")
                        if !suffix.isEmpty { Text(suffix).lb(17, .white, .semibold) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                riseBlock(LbText.rise(me.rank, me.previousRank), isNew: me.previousRank == nil)
            }
            .frame(minHeight: 152, alignment: .bottom)
            .padding(.top, 22).padding(.bottom, 10)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("lb-personal-hero")
        }
    }

    private func riseBlock(_ rise: Int?, isNew: Bool) -> some View {
        let accent = Color(argb: 0xFF8BB3FF)
        let text: String? = {
            guard let rise else { return isNew ? L("lb_rise_new") : nil }
            if rise > 0 { return L("lb_rise_up", rise) }
            if rise < 0 { return L("lb_rise_down", -rise) }
            return L("lb_rise_same")
        }()
        return VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 0) {
                if let rise {
                    if rise > 0 {
                        Image(systemName: "arrow.up.right").font(.system(size: 18, weight: .bold)).foregroundStyle(accent)
                        Text("\(rise)").lbNum(compact ? 30 : 34, accent)
                    } else if rise < 0 {
                        Image(systemName: "arrow.down.right").font(.system(size: 18, weight: .bold)).foregroundStyle(Lb.muted)
                        Text("\(-rise)").lbNum(compact ? 30 : 34, Lb.muted)
                    } else {
                        Image(systemName: "minus").font(.system(size: 18, weight: .bold)).foregroundStyle(Lb.muted)
                    }
                } else if isNew {
                    Text(L("lb_rise_new_mark")).lbNum(compact ? 22 : 24, accent)
                }
            }
            if let text { Text(text).lb(11, Lb.muted).multilineTextAlignment(.trailing) }
        }
        .padding(.bottom, 9)
        .accessibilityIdentifier("lb-personal-rise")
    }

    /// 바로 앞 러너 — 1위면 선두, 0 이면 동점
    private func next(_ board: LbRunnerBoard, _ me: LbRunnerBoard.Entry) -> some View {
        let soft = Color(argb: 0xFFDCE8FF)
        return HStack(spacing: 14) {
            if let ahead = board.ahead {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("lb_next_title", ahead.name)).lb(13, .white, .semibold).lineLimit(1)
                    Text(L("lb_next_sub", ahead.rank ?? 0, LbText.km(ahead.km))).lb(11, soft).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                let gap = max(0, ahead.km - me.km)
                VStack(alignment: .trailing, spacing: 3) {
                    if gap <= 0 {
                        Text(L("lb_next_tie")).lbNum(28).accessibilityIdentifier("lb-personal-gap")
                        Text(L("lb_next_tie_caption")).lb(11, soft)
                    } else {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(LbText.gapKm(gap)).lbNum(35).lineLimit(1).accessibilityIdentifier("lb-personal-gap")
                            Text(L("lb_unit_km")).lb(12, .white, .medium)
                        }
                        Text(L("lb_next_gap_caption")).lb(11, soft)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("lb_next_leader_title")).lb(13, .white, .semibold)
                    Text(L("lb_next_leader_sub", board.total)).lb(11, soft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(minHeight: 66)
        .background(RoundedRectangle(cornerRadius: 14).fill(Lb.blue))
        .padding(.top, 9)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lb-personal-next")
    }

    /// 아래 — 내 이번 주 누적 거리 · 러닝 횟수. 누르면 이번 주 기록
    private func footer(_ board: LbRunnerBoard) -> some View {
        let name = board.myName ?? L("lb_me_fallback")
        return VStack(spacing: 0) {
            Rectangle().fill(Lb.line).frame(height: 1)
            Button { actions.onSheet(.myRuns) } label: {
                HStack(spacing: 10) {
                    LbAvatar(mark: LbText.personMark(name, nil), size: 36, face: Color(argb: 0xFF1C4779))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).lb(14, .white, .semibold).lineLimit(1)
                        Text(L("lb_personal_runs", board.myRuns)).lb(11, Lb.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(LbText.km(board.myKm)).lbNum(32).lineLimit(1).accessibilityIdentifier("lb-personal-footer-km")
                        Text(L("lb_unit_km")).lb(11, Lb.muted)
                    }
                }
                .frame(minHeight: 60)
                .padding(.top, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lb-personal-footer")
        }
    }
}

private struct LbMyRunsSheet: View {
    let board: LbRunnerBoard

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("lb_records_note", board.myRuns, LbText.km(board.myKm))).lb(12, Lb.muted).padding(.top, 4).padding(.bottom, 14)
            if board.myRunList.isEmpty {
                Text(L("lb_records_empty")).lb(13, Lb.ice).padding(.vertical, 12)
            } else {
                ForEach(Array(board.myRunList.enumerated()), id: \.offset) { i, run in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(RecordText.format(run.0, key: "lb_run_date_pattern")).lb(14, .white, .semibold)
                            Text(RecordText.format(run.0, pattern: "EEEE")).lb(11, Lb.muted)
                        }
                        Spacer()
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(LbText.km(run.1)).lbNum(22)
                            Text(L("lb_unit_km")).lb(11, Lb.muted)
                        }
                    }
                    .frame(minHeight: 61)
                    .overlay(alignment: .bottom) {
                        if i < board.myRunList.count - 1 { Rectangle().fill(Color(argb: 0xFF34516B)).frame(height: 1) }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("lb-run-\(i)")
                }
            }
        }
    }
}

private struct LbRulesSheet: View {
    let board: LbBoard

    var body: some View {
        let rules: [(String, String)] = board == .crew
            ? [("lb_rules_crew_title", "lb_rules_crew_body"), ("lb_rules_week_title", "lb_rules_week_body")]
            : [("lb_rules_personal_title", "lb_rules_personal_body"), ("lb_rules_week_title", "lb_rules_week_body"),
               ("lb_rules_tie_title", "lb_rules_tie_body")]
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rules.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 6) {
                    Text(L(rules[i].0)).lb(15, Color(argb: 0xFFD4E5FF), .semibold)
                    Text(L(rules[i].1)).lb(13, Lb.ice).lineSpacing(13 * 0.65 - 13 * 0.2)
                }
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) {
                    if i < rules.count - 1 { Rectangle().fill(Color(argb: 0xFF34516B)).frame(height: 1) }
                }
                .accessibilityIdentifier("lb-rule-\(i)")
            }
        }
    }
}

/// 순위 공유(13차 S-418) — 이번 주 크루 순위 카드 하나(공유 시트는 `StepUpShareSheet`)
struct LbRankShareSheet: View {
    let mine: CrewRankEntry
    let onDismiss: () -> Void

    var body: some View {
        let rank = mine.rank ?? 0
        let title = L("v13_rank_share_title")
        let change: String? = mine.previousRank.map { prev in
            if prev > rank { return L("v13_rank_up", prev - rank) }
            if prev < rank { return L("v13_rank_down", rank - prev) }
            return L("v13_rank_same")
        }
        var stats = [ShareCards.Stat(label: L("share_card_distance"), value: String(format: "%.1f km", mine.km))]
        if let members = mine.participants {
            stats.append(ShareCards.Stat(label: L("v13_rank_members"), value: L("v13_rank_members_value", members)))
        }
        let rankText = L("v13_rank_value", rank)
        let name = mine.name
        let cards = stats
        return StepUpShareSheet(
            options: [ShareCardOption(key: "rank", label: title) {
                ShareCards.ranking(title: title, rank: rankText, change: change, name: name, stats: cards)
            }],
            text: L("v13_rank_share_text", mine.name, rank),
            onDismiss: onDismiss
        )
    }
}

/// 배경(안드로이드 `LeaderboardBackdrop`) — 네이비 위 고정된 트랙 세 줄을 따라 푸른 빛이 돈다(18초에 한 바퀴, 줄마다 위상이 다르다),
/// 부드러운 빛은 16초 왕복. 세로로 위 1% 투명 → 13 ~ 51% 보임 → 73% 투명. 모션 줄이기면 빛이 돌지 않는다.
struct LbBackdrop: View {
    enum Scene {
        case crew, personal

        var values: (intensity: Double, trackTop: CGFloat, trackRight: CGFloat, rotation: Double, glowTop: CGFloat, glowRight: CGFloat) {
            switch self {
            case .crew: return (0.8, 105, -270, -29, 35, -195)
            case .personal: return (0.9, 145, -200, -36, 90, -175)
            }
        }
    }

    let scene: Scene
    let running: Bool

    var body: some View {
        TimelineView(.animation(paused: !running)) { context in
            let ms = running ? Int64(context.date.timeIntervalSinceReferenceDate * 1000) : 0
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Lb.navy))
                let s = scene.values
                var layer = ctx
                layer.opacity = s.intensity
                // 부드러운 빛
                let glow = glowValues(ms)
                let glowSize: CGFloat = 430
                let gx = size.width - (glowSize + s.glowRight) + glow.dx, gy = s.glowTop + glow.dy
                let center = CGPoint(x: gx + glowSize / 2, y: gy + glowSize / 2)
                let radius = glowSize / 2 * 1.4142135
                layer.drawLayer { g in
                    g.opacity = glow.alpha
                    g.fill(Path(ellipseIn: CGRect(x: center.x - radius * 0.71, y: center.y - radius * 0.71, width: radius * 1.42, height: radius * 1.42)),
                           with: .radialGradient(Gradient(stops: [.init(color: Color(argb: 0x661450FF), location: 0),
                                                                  .init(color: Color(argb: 0x221450FF), location: 0.43),
                                                                  .init(color: .clear, location: 0.71)]),
                                                 center: center, startRadius: 0, endRadius: radius))
                }
                // 트랙 세 줄
                let fieldW: CGFloat = 560, fieldH: CGFloat = 336
                let left = size.width - (fieldW + s.trackRight), top = s.trackTop
                let mid = CGPoint(x: left + fieldW / 2, y: top + fieldH / 2)
                layer.drawLayer { g in
                    g.translateBy(x: mid.x, y: mid.y)
                    g.rotate(by: .degrees(s.rotation))
                    g.translateBy(x: -mid.x, y: -mid.y)
                    for lane in 0..<3 {
                        let inset = 20 * CGFloat(lane)
                        let r = 168 - 20 * CGFloat(lane)
                        let path = Path(roundedRect: CGRect(x: left + inset, y: top + inset, width: fieldW - inset * 2, height: fieldH - inset * 2),
                                        cornerRadius: r)
                        g.stroke(path, with: .color(Color(argb: 0x443F79E5).opacity(0.9)), lineWidth: 2)
                        if running {
                            let phase: [Int64] = [-1_000, -7_000, -13_000]
                            let t = ((ms - phase[lane]) % 18_000 + 18_000) % 18_000
                            let degrees = 180 + 360 * Double(t) / 18_000
                            let gradient = Gradient(stops: [
                                .init(color: .clear, location: 0), .init(color: .clear, location: 235 / 360),
                                .init(color: Color(argb: 0x1A1450FF), location: 260 / 360), .init(color: Color(argb: 0x881450FF), location: 320 / 360),
                                .init(color: Color(argb: 0xFF75A9FF), location: 354 / 360), .init(color: Color(argb: 0xFFDAE9FF), location: 359 / 360),
                                .init(color: .clear, location: 1),
                            ])
                            g.stroke(path, with: .conicGradient(gradient, center: mid, angle: .degrees(degrees - 90)), lineWidth: 2)
                        }
                    }
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.01),
                                         .init(color: .black, location: 0.13), .init(color: .black, location: 0.51),
                                         .init(color: .clear, location: 0.73), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .background(Lb.navy)
        }
        .accessibilityHidden(true)
        .accessibilityIdentifier("lb-backdrop")
    }

    /// 부드러운 빛 — 16초 왕복, 투명도 .58 → 1 · 이동 (0, 0) → (−12, 10)
    private func glowValues(_ ms: Int64) -> (alpha: Double, dx: CGFloat, dy: CGFloat) {
        guard running else { return (0.7, 0, 0) }
        let cycle = ((ms + 5_000) % 32_000 + 32_000) % 32_000
        let forward = cycle < 16_000 ? Double(cycle) / 16_000 : 1 - Double(cycle - 16_000) / 16_000
        // cubic-bezier(0.77, 0, 0.175, 1) 근사
        let p = forward < 0.5 ? 4 * forward * forward * forward : 1 - pow(-2 * forward + 2, 3) / 2
        return (0.58 + 0.42 * p, -12 * p, 10 * p)
    }
}
