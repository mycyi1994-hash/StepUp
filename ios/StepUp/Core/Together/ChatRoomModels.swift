import Foundation

/// 답장 원문 — `crew_chat_*` 의 reply(안드로이드 `ChatReplyRow`)
struct ChatReplyRow: Decodable, Equatable, Sendable {
    let id: Int64
    let seq: Int64?
    let authorId: String?
    let authorName: String?
    let authorDeleted: Bool?
    let kind: String?
    let state: String?
    let body: String?

    enum CodingKeys: String, CodingKey {
        case id, seq, kind, state, body
        case authorId = "author_id"
        case authorName = "author_name"
        case authorDeleted = "author_deleted"
    }
}

/// 크루 공지(안드로이드 `ChatNoticeRow`)
struct ChatNoticeRow: Decodable, Hashable, Identifiable, Sendable {
    let id: Int64
    let title: String?
    let body: String?
    let pinned: Bool?
    let authorId: String?
    let authorName: String?
    let authorDeleted: Bool?
    let createdAt: String?
    let updatedAt: String?
    var meeting: ChatNoticeMeetingRow? = nil

    enum CodingKeys: String, CodingKey {
        case id, title, body, pinned, meeting
        case authorId = "author_id"
        case authorName = "author_name"
        case authorDeleted = "author_deleted"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var createdMs: Int64 { createdAt.flatMap(ServerTime.ms) ?? 0 }
}

/// 공지에 이은 모임(0049)
struct ChatNoticeMeetingRow: Decodable, Hashable, Sendable {
    let id: Int64
    let title: String?
    let place: String?
    let meetAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, place
        case meetAt = "meet_at"
    }

    var meetMs: Int64? { meetAt.flatMap(ServerTime.ms) }
}

/// 크루원 한 명(공지 · 명함) — `crew_roster`
struct ChatPersonRow: Decodable, Equatable, Identifiable, Sendable {
    let userId: String
    let name: String?
    let role: String?
    let joinedAt: String?
    let weekKm: Double?

    enum CodingKeys: String, CodingKey {
        case name, role
        case userId = "user_id"
        case joinedAt = "joined_at"
        case weekKm = "week_km"
    }

    var id: String { userId }
}

struct ChatReadRow: Decodable, Equatable, Sendable {
    let userId: String
    let seq: Int64?
    let joinedAt: String?

    enum CodingKeys: String, CodingKey {
        case seq
        case userId = "user_id"
        case joinedAt = "joined_at"
    }
}

/// 방 정보 — `crew_chat_sync` 의 room(안드로이드 `ChatMetaRow`)
struct ChatMetaRow: Decodable, Equatable, Sendable {
    let crewId: String
    let name: String?
    let imageBg: Int?
    var hasImage: Bool? = nil
    var imageVer: Int? = nil
    let ownerId: String?
    let role: String?
    let memberCount: Int?
    let notify: Bool?
    let noticeCount: Int?
    let pinned: ChatNoticeRow?
    let reads: [ChatReadRow]?

    enum CodingKeys: String, CodingKey {
        case name, role, notify, pinned, reads
        case crewId = "crew_id"
        case imageBg = "image_bg"
        case hasImage = "has_image"
        case imageVer = "image_ver"
        case ownerId = "owner_id"
        case memberCount = "member_count"
        case noticeCount = "notice_count"
    }

    var isOwner: Bool { role == "OWNER" }
}

/// 대화 한 줄(안드로이드 `ChatItem`)
enum ChatItem: Identifiable, Equatable {
    case day(String, key: String)
    case line(ChatMessageRow)
    case bubble(ChatMessageRow, mine: Bool, header: Bool, time: Bool, owner: Bool, unread: Int?)

    var id: String {
        switch self {
        case .day(_, let key): return "day-\(key)"
        case .line(let message): return "line-\(message.id)"
        case .bubble(let message, _, _, _, _, _): return "m-\(message.id)"
        }
    }
}

/// 신고 사유 셋(안드로이드 `ChatReportReason`)
enum ChatReportReason: String, CaseIterable, Sendable {
    case abuse = "ABUSE", spam = "SPAM", content = "CONTENT"

    var labelKey: String {
        switch self {
        case .abuse: return "chat_report_abuse"
        case .spam: return "chat_report_spam"
        case .content: return "chat_report_content"
        }
    }
}

/// 채팅 방 규칙 — 안드로이드 `ChatRules.timeline` · `unread` · `sendable` · `oneLine` 과 같은 값
enum ChatRoomRules {
    /// 같은 사람이 이어 보내면 이름은 첫 줄에만(5분)
    static let groupMs: Int64 = 5 * 60_000
    static let bodyMax = 1_000
    static let historyPage = 50

    static func sendable(_ text: String) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !clean.isEmpty && clean.count <= bodyMax
    }

    static func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    static func initial(_ name: String?) -> String {
        (name ?? "").trimmingCharacters(in: .whitespaces).first.map { String($0) } ?? "?"
    }

    private static func dayKey(_ ms: Int64, _ calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// 내 메시지를 아직 읽지 않은 크루원 수 — 0 이면 nil
    static func unread(_ message: ChatMessageRow, meta: ChatMetaRow?, me: String) -> Int? {
        guard message.authorId?.lowercased() == me, !message.isEvent, let reads = meta?.reads else { return nil }
        let count = reads.filter { read in
            read.userId.lowercased() != me && (read.seq ?? 0) < message.seq
                && (read.joinedAt.flatMap(ServerTime.ms) ?? 0) <= message.createdMs
        }.count
        return count > 0 ? count : nil
    }

    /// 늘어놓을 줄 — 날짜 줄 · 알림 줄 · 말풍선(이름은 무리의 첫 줄, 시간은 같은 분의 마지막 줄)
    static func timeline(_ messages: [ChatMessageRow], meta: ChatMetaRow?, me: String, dayText: (Int64) -> String,
                         calendar: Calendar = .current) -> [ChatItem] {
        var items: [ChatItem] = []
        var lastDay: DateComponents?
        for (index, message) in messages.enumerated() {
            let day = dayKey(message.createdMs, calendar)
            if day != lastDay {
                items.append(.day(dayText(message.createdMs), key: "\(message.id)"))
                lastDay = day
            }
            if message.isEvent {
                items.append(.line(message))
                continue
            }
            let previous: ChatMessageRow? = index > 0 ? messages[index - 1] : nil
            let next: ChatMessageRow? = index + 1 < messages.count ? messages[index + 1] : nil
            var continues = false
            if let previous, !previous.isEvent, previous.authorId == message.authorId,
               dayKey(previous.createdMs, calendar) == day, message.createdMs - previous.createdMs <= groupMs {
                continues = true
            }
            var sameMinuteNext = false
            if let next, !next.isEvent, next.authorId == message.authorId, next.createdMs / 60_000 == message.createdMs / 60_000 {
                sameMinuteNext = true
            }
            let mine = message.authorId?.lowercased() == me
            let owner = message.authorId != nil && message.authorId?.lowercased() == meta?.ownerId?.lowercased()
            items.append(.bubble(message, mine: mine, header: !continues && (!mine || owner), time: !sameMinuteNext,
                                 owner: owner, unread: unread(message, meta: meta, me: me)))
        }
        return items
    }
}
