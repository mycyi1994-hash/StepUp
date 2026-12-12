import Foundation

/// 베타 초대 코드를 만들 수 있는가(`access_status` 의 0113 칸) — 안드로이드 `AccessStatusRow` 의 코드 칸
struct BetaCodeStatus: Equatable, Sendable {
    var canIssue = false
    var dailyLimit = 0
    var issuedToday = 0
    var weeklyLimit: Int?
    var issuedWeek: Int?
    var leftToday: Int?
    var leftWeek: Int?
    /// 막혔을 때 다음 코드를 만들 수 있는 시각
    var nextAt: Date?

    var codesLeftToday: Int { max(0, leftToday ?? (dailyLimit - issuedToday)) }
    var codesLeftWeek: Int? { (leftWeek ?? weeklyLimit.map { $0 - (issuedWeek ?? 0) }).map { max(0, $0) } }
    /// 지금 만들 수 있는 수 — 두 한도 중 적은 쪽
    var codesLeft: Int { min(codesLeftToday, codesLeftWeek ?? Int.max) }

    static func parse(_ data: Data) -> BetaCodeStatus? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        func n(_ key: String) -> Int? { (o[key] as? NSNumber).map { $0.intValue } }
        return BetaCodeStatus(
            canIssue: (o["can_issue"] as? Bool) ?? false,
            dailyLimit: n("daily_limit") ?? 0,
            issuedToday: n("issued_today") ?? 0,
            weeklyLimit: n("weekly_limit"),
            issuedWeek: n("issued_week"),
            leftToday: n("left_today"),
            leftWeek: n("left_week"),
            nextAt: (o["next_at"] as? String).flatMap(AccountTime.parse)
        )
    }
}

/// 내가 만든 코드 한 줄(`my_access_codes`)
struct BetaCodeRow: Equatable, Sendable, Identifiable {
    /// OPEN · USED · EXPIRED · REVOKED(서버 `economy.access_code_status`)
    var code: String
    var status: String
    var createdAt: Date?
    var expiresAt: Date?

    var id: String { code }

    /// 줄 오른쪽 상태 글의 키 — 쓸 수 있으면 nil(기한을 보인다)
    var statusKey: String? {
        switch status {
        case "OPEN": return nil
        case "USED": return "pv3_bc_used"
        case "EXPIRED": return "pv3_bc_expired"
        default: return "pv3_bc_closed"
        }
    }

    static func parseList(_ data: Data) -> [BetaCodeRow]? {
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        return rows.compactMap { o in
            guard let code = o["code"] as? String, !code.isEmpty else { return nil }
            return BetaCodeRow(
                code: code,
                status: (o["status"] as? String) ?? "OPEN",
                createdAt: (o["created_at"] as? String).flatMap(AccountTime.parse),
                expiresAt: (o["expires_at"] as? String).flatMap(AccountTime.parse)
            )
        }
    }
}

/// 코드 만들기 거절의 갈래(0113 `access_code_issue_v2` 의 hint)
enum BetaCodeRefusal: String, Sendable {
    case notAllowed = "not_allowed"
    case dailyLimit = "daily_limit"
    case weeklyLimit = "weekly_limit"

    var textKey: String {
        switch self {
        case .notAllowed: return "beta_codes_not_allowed"
        case .dailyLimit: return "beta_codes_limit"
        case .weeklyLimit: return "beta_codes_week_limit"
        }
    }
}

/// 서버 시각 글자(Postgres timestamptz — "2026-12-02T10:11:12.123456+00:00" · "2026-12-02 10:11:12+00")
enum AccountTime {
    static func parse(_ text: String) -> Date? {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.count > 10, s[s.index(s.startIndex, offsetBy: 10)] == " " {
            s.replaceSubrange(s.index(s.startIndex, offsetBy: 10)...s.index(s.startIndex, offsetBy: 10), with: "T")
        }
        // "+00" → "+00:00"
        if let r = s.range(of: #"[+-]\d{2}$"#, options: .regularExpression) { s.replaceSubrange(r, with: s[r] + ":00") }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: s) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: s)
    }
}

/// 계정 삭제 결과 셋 — 지웠다 · 지우지 않았다 · 모름(응답을 잃었다 — 같은 요청을 반복하지 않는다). 안드로이드 `AccountDeletion`
enum AccountDeletion: Equatable, Sendable {
    case deleted, notDeleted, unknown

    static func of(_ answer: ServerAnswer<Data>) -> AccountDeletion {
        switch answer {
        case .ok: return .deleted
        case .rejected, .signInRequired: return .notDeleted
        case .retry(let reason):
            // 보내기 전에 멈춘 것(설정 없음 · 로그인 갱신 실패)은 처리되지 않았다
            return reason == "not_configured" || reason == "session_refresh" ? .notDeleted : .unknown
        }
    }
}

/// 프로필 이름 — 서버 `profile_name_set`(0084): 16자, 비면 서버가 '러너'
enum ProfileName {
    static let maxLength = 16

    static func clean(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }
}

/// Apple 로 처음 로그인할 때 받은 이름(Apple 은 첫 로그인에만 준다) → 서버 이름(`profile_name_set`).
/// 비었으면 보내지 않는다 — 서버 0138 이 메타데이터 full_name 이 없으면 '러너'로 둔다
enum AppleName {
    static func of(_ name: PersonNameComponents?, locale: Locale = .current) -> String? {
        guard let name else { return nil }
        let formatter = PersonNameComponentsFormatter()
        formatter.style = .default
        formatter.locale = locale
        let text = ProfileName.clean(formatter.string(from: name))
        return text.isEmpty ? nil : text
    }
}

/// 리뷰 요청 때(안드로이드 `domain/ReviewPrompt.kt` 와 같은 값). iOS 는 우리 팝업을 쓰지 않고 그때 시스템 요청만 부른다(가이드라인 5.6.1)
enum ReviewPrompt {
    static let intervalDays: Int64 = 30
    static let resultMinRuns = 3
    static let homeMinDays: Int64 = 7
    static let homeMinOpenDays = 3

    private static func rested(_ lastShownDay: Int64?, _ today: Int64) -> Bool {
        guard let lastShownDay else { return true }
        return today - lastShownDay >= intervalDays
    }

    static func afterRun(lastShownDay: Int64?, today: Int64, runs: Int, confirmed: Bool) -> Bool {
        confirmed && runs >= resultMinRuns && rested(lastShownDay, today)
    }

    static func onHome(lastShownDay: Int64?, today: Int64, firstOpenDay: Int64?, openDays: Int, running: Bool) -> Bool {
        guard !running, let firstOpenDay else { return false }
        return today - firstOpenDay >= homeMinDays && openDays >= homeMinOpenDays && rested(lastShownDay, today)
    }
}

/// 화면 테마(안드로이드 `ThemeMode` — 기본은 기기 설정 따르기)
enum ThemeMode: String, CaseIterable, Sendable {
    case system = "SYSTEM", light = "LIGHT", dark = "DARK"

    static func of(_ raw: String?) -> ThemeMode { raw.flatMap(ThemeMode.init(rawValue:)) ?? .system }

    var titleKey: String {
        switch self {
        case .system: return "set_theme_system"
        case .light: return "set_theme_light"
        case .dark: return "set_theme_dark"
        }
    }

    var descKey: String { titleKey + "_desc" }
}

/// 내 정보 카드의 누적 — 이 폰에 남은 이 계정의 러닝(무효는 뺀다 — 안드로이드 내 기록 합계와 같다)
struct ProfileRunTotals: Equatable, Sendable {
    var meters: Double
    var runs: Int
    var weekMeters: Double

    static func of(_ all: [SavedRun], owner: String?, now: Date = Date(), calendar: Calendar = .current) -> ProfileRunTotals {
        let mine = all.filter { run in
            run.owner == (owner ?? "") && run.localVerdict != .void && run.serverVerdict != "VOID"
        }
        var monday = calendar
        monday.firstWeekday = 2
        let weekStart = monday.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let weekMs = Int64(weekStart.timeIntervalSince1970 * 1000)
        return ProfileRunTotals(
            meters: mine.reduce(0) { $0 + $1.distanceMeters },
            runs: mine.count,
            weekMeters: mine.filter { $0.startedAt >= weekMs }.reduce(0) { $0 + $1.distanceMeters }
        )
    }
}

/// 업데이트 내역 한 줄 — 글 키 · 새 기능인가
struct PatchNote: Sendable {
    let key: String
    let isNew: Bool

    init(_ key: String, _ isNew: Bool) {
        self.key = key
        self.isNew = isNew
    }
}

/// 업데이트 내역(안드로이드 `domain/PatchNotes.kt` — 앱 안 목록, 테스트 판 전용 줄은 뺐다). 판을 올릴 때 맨 위에 더한다
struct PatchRelease: Sendable {
    let version: String
    let date: String
    let notes: [PatchNote]

    static let all: [PatchRelease] = [
        // 1.23.1 — 안드로이드 키 그대로(글은 iOS 판 — ios/tools/strings_ios.json, 안드로이드 12-09 테스터 피드백 · 함께 달리는 사람)
        PatchRelease(version: "1.23.1", date: "2026.12.10", notes: [PatchNote("pn_1231_icon", true)]),
        PatchRelease(version: "1.23.0", date: "2026.12.01", notes: [
            PatchNote("pn_123_together", true), PatchNote("pn_123_crew", false), PatchNote("pn_123_shoe", false), PatchNote("pn_123_me", false), PatchNote("pn_123_codes", false),
        ]),
        PatchRelease(version: "1.22.0", date: "2026.11.26", notes: [
            PatchNote("pn_122_run", false), PatchNote("pn_122_shoe", false), PatchNote("pn_122_repair", false), PatchNote("pn_122_lock", false), PatchNote("pn_122_steps", false),
            PatchNote("pn_122_stepbox", true), PatchNote("pn_122_gps", false), PatchNote("pn_122_design", false), PatchNote("pn_122_battery", false),
            PatchNote("pn_122_draw10", true), PatchNote("pn_122_share", true), PatchNote("pn_122_items", false),
        ]),
        PatchRelease(version: "1.21.0", date: "2026.11.19", notes: [
            PatchNote("pn_121_forge", false), PatchNote("pn_121_daily", false), PatchNote("pn_121_runner", true), PatchNote("pn_121_info", false),
        ]),
        PatchRelease(version: "1.20.1", date: "2026.11.18", notes: [PatchNote("pn_1201_crew", false), PatchNote("pn_1201_alone", false)]),
        PatchRelease(version: "1.20.0", date: "2026.11.18", notes: [PatchNote("pn_120_stats", false), PatchNote("pn_120_luck", false), PatchNote("pn_120_box", true)]),
        PatchRelease(version: "1.19.0", date: "2026.11.18", notes: [PatchNote("pn_119_items", true), PatchNote("pn_119_codes", false)]),
        PatchRelease(version: "1.18.0", date: "2026.11.04", notes: [PatchNote("pn_118_reason", false), PatchNote("pn_118_crew", false), PatchNote("pn_118_flash", false)]),
    ]
}
