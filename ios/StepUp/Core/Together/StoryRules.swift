import Foundation

// 동네 이야기 규칙 — 안드로이드 `domain/Stories.kt` · `domain/StoryRuns.kt` 를 같은 값 · 같은 차례로 옮겼다.

/// 하루(한국 날짜) — yyyy-MM-dd 을 정수 일수로 다룬다
struct StoryDay: Comparable, Hashable, Codable, Sendable {
    /// 1970-01-01 부터의 날 수
    let index: Int

    static let zone = TimeZone(identifier: "Asia/Seoul") ?? .current

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    init(index: Int) { self.index = index }

    /// 이 시각(ms)의 한국 날짜
    init(millis: Int64) {
        let seconds = Double(millis) / 1000 + Double(StoryDay.zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(millis) / 1000)))
        index = Int((seconds / 86_400).rounded(.down))
    }

    /// "2026-12-02"
    init?(iso: String) {
        let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]; comps.hour = 12
        guard let date = StoryDay.calendar.date(from: comps) else { return nil }
        self.init(millis: Int64(date.timeIntervalSince1970 * 1000))
    }

    static func < (a: StoryDay, b: StoryDay) -> Bool { a.index < b.index }

    func plus(_ days: Int) -> StoryDay { StoryDay(index: index + days) }

    /// 그 날 00:00(한국)의 ms
    var startMillis: Int64 {
        let utc = Int64(index) * 86_400_000
        let offset = Int64(StoryDay.zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(utc) / 1000))) * 1000
        return utc - offset
    }

    /// 그 날 정오의 Date — 날짜 글을 만들 때
    var noon: Date { Date(timeIntervalSince1970: Double(startMillis) / 1000 + 43_200) }
}

/// 붙이는(붙인) 러닝 — 거리 · 시간 · 코스 그림은 서버 기록의 값
struct StoryRun: Equatable, Codable, Sendable {
    /// 서버 러닝 번호. 글에 이미 붙어 있던 것을 읽었으면 0
    let id: Int64
    let startedAt: Int64
    let endedAt: Int64
    let distanceMeters: Int
    let durationSec: Int
    let day: StoryDay
    var route: [GeoPoint] = []

    var hasRoute: Bool { route.count >= 2 }

    var paceSecPerKm: Double? {
        distanceMeters > 0 && durationSec > 0 ? Double(durationSec) * 1000 / Double(distanceMeters) : nil
    }
}

struct StoryRunOptions: Equatable, Sendable {
    let today: StoryDay
    let total: Int
    let voided: Int
    let lastEndedAt: Int64?
    let runs: [StoryRun]
}

struct StoryLocalRuns: Equatable, Sendable {
    var count = 0
    var pendingRecent = false
}

enum StoryRunRules {
    static let windowDays = 3

    static func today(_ now: Int64 = RunController.nowMs()) -> StoryDay { StoryDay(millis: now) }

    static func daysAgo(_ day: StoryDay, _ today: StoryDay) -> Int { today.index - day.index }

    static func attachable(_ day: StoryDay, _ today: StoryDay) -> Bool { (0...windowDays).contains(daysAgo(day, today)) }

    static func lastAttachDay(_ day: StoryDay) -> StoryDay { day.plus(windowDays) }

    static func windowStartMillis(_ today: StoryDay) -> Int64 { today.plus(-windowDays).startMillis }

    /// "위도,경도;…" — 읽을 수 없는 조각은 건너뛴다
    static func decodeRoute(_ raw: String?) -> [GeoPoint] {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return raw.split(separator: ";").compactMap { chunk in
            let parts = chunk.split(separator: ",")
            guard parts.count >= 2,
                  let lat = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let lng = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  (-90...90).contains(lat), (-180...180).contains(lng) else { return nil }
            return GeoPoint(lat: lat, lng: lng)
        }
    }
}

enum StoryRecords: Equatable, Sendable {
    case loading
    case failed
    case ready(StoryRunOptions, StoryLocalRuns)
}

struct StoryAttachment: Equatable, Codable, Sendable {
    var run: StoryRun
    var kept = false
}

enum StoryRunProblem: String, Codable, Sendable { case expired = "EXPIRED", invalid = "INVALID" }

enum StoryRecordCard: Equatable, Sendable {
    case attached(StoryAttachment, daysAgo: Int)
    case expired(StoryRun, daysAgo: Int)
    case invalid(StoryRun)
    case loading
    case fetchError
    case activeRun
    case pending
    case available([StoryRun])
    case old(lastDay: StoryDay, daysAgo: Int)
    case never
    case neutral
}

enum StoryPhraseSet: String, Sendable { case beginner = "BEGINNER", returning = "RETURNING", recent = "RECENT" }

enum StoryPhrase: String, CaseIterable, Sendable {
    case start = "START", whereRun = "WHERE", shoes = "SHOES", question = "QUESTION"
    case again = "AGAIN", lastRun = "LAST_RUN", recommend = "RECOMMEND"
    case finished = "FINISHED", easy = "EASY", course = "COURSE", curious = "CURIOUS"

    var usesRun: Bool { self == .finished || self == .easy || self == .course }

    static func of(_ set: StoryPhraseSet) -> [StoryPhrase] {
        switch set {
        case .beginner: return [.start, .whereRun, .shoes, .question]
        case .returning: return [.again, .lastRun, .recommend, .question]
        case .recent: return [.finished, .easy, .course, .curious]
        }
    }

    var labelKey: String {
        switch self {
        case .start: return "story_phrase_start"
        case .whereRun: return "story_phrase_where"
        case .shoes: return "story_phrase_shoes"
        case .question: return "story_phrase_question"
        case .again: return "story_phrase_again"
        case .lastRun: return "story_phrase_last_run"
        case .recommend: return "story_phrase_recommend"
        case .finished: return "story_phrase_finished"
        case .easy: return "story_phrase_easy"
        case .course: return "story_phrase_course"
        case .curious: return "story_phrase_curious"
        }
    }
}

enum StoryPlaceSource: String, Sendable { case course = "COURSE", nearby = "NEARBY", recent = "RECENT", search = "SEARCH" }

struct StoryStarterResult: Equatable { let text: String; let autoText: String }

enum StoryComposeRules {
    static let maxPlaceSources = 3

    static func card(attachment: StoryAttachment?, problem: StoryRunProblem?, records: StoryRecords,
                     activeRun: Bool, deviceToday: StoryDay) -> StoryRecordCard {
        var ready: (StoryRunOptions, StoryLocalRuns)?
        if case .ready(let options, let local) = records { ready = (options, local) }
        let today = ready?.0.today ?? deviceToday
        if let attachment {
            let run = attachment.run
            let ago = StoryRunRules.daysAgo(run.day, today)
            if attachment.kept { return .attached(attachment, daysAgo: ago) }
            if problem == .expired || !StoryRunRules.attachable(run.day, today) { return .expired(run, daysAgo: ago) }
            if problem == .invalid { return .invalid(run) }
            if let ready {
                guard let fresh = ready.0.runs.first(where: { $0.id == run.id }) else { return .invalid(run) }
                return .attached(StoryAttachment(run: fresh, kept: attachment.kept), daysAgo: ago)
            }
            return .attached(attachment, daysAgo: ago)
        }
        if activeRun && (ready?.0.runs.isEmpty ?? true) { return .activeRun }
        switch records {
        case .loading: return .loading
        case .failed: return .fetchError
        case .ready(let options, let local):
            let last = options.lastEndedAt.map { StoryDay(millis: $0) }
            if !options.runs.isEmpty { return .available(options.runs) }
            if local.pendingRecent { return .pending }
            if let last, options.total > 0, StoryRunRules.daysAgo(last, options.today) > StoryRunRules.windowDays {
                return .old(lastDay: last, daysAgo: StoryRunRules.daysAgo(last, options.today))
            }
            if options.total == 0 && options.voided == 0 && local.count == 0 { return .never }
            return .neutral
        }
    }

    static func phraseSet(_ card: StoryRecordCard) -> StoryPhraseSet? {
        switch card {
        case .attached, .expired, .invalid, .available, .pending, .activeRun: return .recent
        case .old, .neutral: return .returning
        case .never, .fetchError: return .beginner
        case .loading: return nil
        }
    }

    static func postableRun(_ card: StoryRecordCard) -> StoryAttachment? {
        if case .attached(let attachment, _) = card { return attachment }
        return nil
    }

    static func placeSources(_ card: StoryRecordCard, hasRecent: Bool) -> [StoryPlaceSource] {
        var list: [StoryPlaceSource] = []
        if postableRun(card)?.run.hasRoute == true { list.append(.course) }
        list.append(.nearby)
        if hasRecent { list.append(.recent) }
        list.append(.search)
        return Array(list.prefix(maxPlaceSources))
    }

    static func canPost(_ card: StoryRecordCard, hasPlace: Bool, text: String, fallback: String) -> Bool {
        guard hasPlace else { return false }
        if case .expired = card { return false }
        if case .invalid = card { return false }
        if StoryText.canPost(text) { return true }
        return postableRun(card) != nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && StoryText.canPost(fallback)
    }

    static func insertStarter(body: String, autoText: String, starter: String) -> StoryStarterResult? {
        let clean = starter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let blank = body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if blank || (!autoText.isEmpty && body == autoText) { return StoryStarterResult(text: clean, autoText: clean) }
        let head = (clean.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? "")
            .trimmingCharacters(in: .whitespaces)
        if body.contains(clean) || (!head.isEmpty && body.contains(head)) { return nil }
        var trimmed = body
        while let last = trimmed.last, last.isWhitespace { trimmed.removeLast() }
        return StoryStarterResult(text: trimmed + "\n" + clean, autoText: "")
    }

    static func shortPlace(_ name: String) -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? clean
    }

    static func km(_ meters: Int) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), Double(meters) / 1000) }

    static func pace(_ secondsPerKm: Double?) -> String? {
        guard let value = secondsPerKm, value.isFinite, value > 0 else { return nil }
        let sec = Int(value.rounded())
        return String(format: "%d′%02d″/km", sec / 60, sec % 60)
    }
}

/// 본문 한 칸 ↔ 서버 제목 · 본문(안드로이드 `StoryText`)
enum StoryText {
    static let maxChars = 1_000
    static let titleMaxChars = 120
    static let commentMaxChars = 200

    /// 코드포인트 수
    static func length(_ text: String) -> Int { text.unicodeScalars.count }

    static func normalize(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func canPost(_ text: String) -> Bool {
        let clean = normalize(text)
        return !clean.isEmpty && length(clean) <= maxChars
    }

    /// 코드포인트 [count] 개까지
    static func clamp(_ text: String, _ count: Int) -> String {
        guard length(text) > count else { return text }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.prefix(count))
        return String(scalars)
    }

    static func split(_ text: String) -> (title: String, body: String) {
        let scalars = Array(text.unicodeScalars)
        let newline = scalars.firstIndex(of: "\n") ?? scalars.count
        let cut = newline <= titleMaxChars ? newline : titleMaxChars
        var title = String.UnicodeScalarView(); title.append(contentsOf: scalars[0..<cut])
        var body = String.UnicodeScalarView(); body.append(contentsOf: scalars[cut...])
        return (String(title), String(body))
    }

    static func join(_ title: String, _ body: String) -> String {
        if body.isEmpty { return title }
        if body.hasPrefix("\n") || length(title) >= titleMaxChars { return title + body }
        return title + "\n" + body
    }

    static func bodyForDisplay(_ body: String) -> String {
        var text = body.hasPrefix("\n") ? String(body.dropFirst()) : body
        while let last = text.last, last.isWhitespace { text.removeLast() }
        return text
    }
}

/// "300m" · "1.8km" — 1km 안은 10m 단위
func formatStoryDistance(_ meters: Double) -> String {
    guard meters.isFinite, meters >= 0 else { return "" }
    let rounded = max(10, Int((meters / 10).rounded()) * 10)
    return rounded < 1_000 ? "\(rounded)m" : String(format: "%.1fkm", locale: Locale(identifier: "en_US_POSIX"), meters / 1_000)
}

/// 신고 사유 넷 — 서버 사유와 명시적으로 짝짓는다
enum StoryReportReason: String, CaseIterable, Sendable {
    case spam = "SPAM", abuse = "ABUSE", privacy = "PRIVACY", other = "OTHER"

    var serverReason: String { self == .privacy ? "OTHER" : rawValue }
    var note: String { self == .privacy ? "PRIVACY" : "" }

    var labelKey: String {
        switch self {
        case .spam: return "story_report_spam"
        case .abuse: return "story_report_abuse"
        case .privacy: return "story_report_privacy"
        case .other: return "story_report_other"
        }
    }
}

/// 쓰다 만 글(계정마다 · 이 폰에만)
struct StoryDraft: Equatable, Codable, Sendable {
    var text: String
    var place: StoryPlace?
    var editingId: Int64
    var savedAt: Int64
    var run: StoryAttachment?
    var runChanged = false
    var clientKey = ""

    var preview: String {
        normalize(text).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
    }

    private func normalize(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// 목록에 잠깐 띄울 확인 — 게시 · 수정 · 삭제 · 숨김(되돌리기) · 임시저장
enum StoryNotice: Equatable, Sendable {
    case posted(Int64), edited(Int64), deleted(Int64), hidden(Int64), draftSaved(Int64)

    var postId: Int64 {
        switch self {
        case .posted(let id), .edited(let id), .deleted(let id), .hidden(let id), .draftSaved(let id): return id
        }
    }

    var textKey: String {
        switch self {
        case .posted: return "story_notice_posted"
        case .edited: return "story_notice_edited"
        case .deleted: return "story_notice_deleted"
        case .hidden: return "story_notice_hidden"
        case .draftSaved: return "story_notice_draft_saved"
        }
    }
}

extension PostRow {
    /// 글에 붙은 러닝(0046) — 없으면 nil. 이미 올라간 글의 것이라 번호는 0
    var storyRun: StoryRun? {
        guard let meters = runDistanceM, let secs = runDurationS else { return nil }
        let end = runEndedAt.flatMap(ServerTime.ms) ?? createdAtMs
        let start = runStartedAt.flatMap(ServerTime.ms) ?? end
        return StoryRun(id: 0, startedAt: start, endedAt: end, distanceMeters: meters, durationSec: secs,
                        day: StoryDay(millis: end), route: StoryRunRules.decodeRoute(runRoute))
    }
}

/// 평평한 댓글 → 부모 다음에 그 답글(안드로이드 `toThreads`, 고아 답글은 최상위로)
func storyCommentThreads(_ comments: [CommentRow]) -> [CommentRow] {
    let ids = Set(comments.map(\.id))
    let roots = comments.filter { ($0.parentId ?? 0) == 0 || !ids.contains($0.parentId ?? 0) }
    var out: [CommentRow] = []
    for root in roots {
        out.append(root)
        let replies = comments.filter { ($0.parentId ?? 0) == root.id }.sorted { (ServerTime.ms($0.createdAt) ?? 0) < (ServerTime.ms($1.createdAt) ?? 0) }
        out.append(contentsOf: replies)
    }
    return out
}
