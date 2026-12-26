import Foundation

// 함께 뛰기 2차 — 대기실 코스, 크루 만들기 · 관리, 크루 채팅의 줄과 규칙(안드로이드 `CrewRoom.kt` · `CrewCards.kt` · `CrewChatApi.kt` 와 같은 값)

/// 대기실에 둘 코스 사본 — 이름 60자 · 100km · 경로 2,400점 · 60,000자 안(서버 `party_course_check`)
struct RoomCourse: Equatable, Sendable {
    var name: String
    var km: Double
    var points: [GeoPoint]

    /// "위도,경도;위도,경도" — 소수 6자리, 끝의 0 은 뗀다(안드로이드 `encodeTrack`)
    var encodedTrack: String {
        points.map { "\(CourseRules.plain($0.lat)),\(CourseRules.plain($0.lng))" }.joined(separator: ";")
    }

    /// 공유 코스의 사본
    static func of(_ row: CourseRow) -> RoomCourse? {
        let points = CourseRules.decode(row.track)
        guard points.count >= 2 else { return nil }
        return RoomCourse(name: CourseRules.courseName(row.name), km: min(CourseRules.kmMax, max(0, row.distanceKm)),
                          points: CourseRules.fit(points))
    }

    /// 지도에 찍은 코스
    static func drawn(name: String, points: [GeoPoint]) -> RoomCourse {
        RoomCourse(name: CourseRules.courseName(name), km: min(CourseRules.kmMax, CourseRules.pathKm(points)),
                   points: CourseRules.fit(points))
    }
}

enum CourseRules {
    static let nameMax = 60
    static let kmMax = 100.0
    static let trackMaxPoints = 2_400
    /// 지도에 찍을 수 있는 점(안드로이드 `DRAW_MAX_POINTS`)
    static let drawMaxPoints = 300

    static func courseName(_ raw: String) -> String {
        let one = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(one.prefix(nameMax))
    }

    static func pathKm(_ points: [GeoPoint]) -> Double {
        zip(points, points.dropFirst()).reduce(0) { $0 + haversineMeters($1.0, $1.1) } / 1000
    }

    /// 찍은 코스를 쓸 수 있나 — 점 둘 이상 · 길이가 있고 100km 안
    static func drawnUsable(_ points: [GeoPoint]) -> Bool {
        let km = pathKm(points)
        return (2...drawMaxPoints).contains(points.count) && km > 0 && km <= kmMax
    }

    /// 처음 · 끝은 두고 사이를 고르게 골라 서버 한도 안으로
    static func fit(_ points: [GeoPoint]) -> [GeoPoint] {
        guard points.count > trackMaxPoints else { return points }
        let last = points.count - 1
        return (0..<trackMaxPoints).map { i in points[i * last / (trackMaxPoints - 1)] }
    }

    static func decode(_ track: String) -> [GeoPoint] {
        track.split(separator: ";").compactMap { pair in
            let parts = pair.split(separator: ",")
            guard parts.count == 2, let lat = Double(parts[0]), let lng = Double(parts[1]),
                  (-90...90).contains(lat), (-180...180).contains(lng) else { return nil }
            return GeoPoint(lat: lat, lng: lng)
        }
    }

    /// 소수 6자리(반올림) · 끝의 0 을 뗀 글
    static func plain(_ value: Double) -> String {
        let rounded = (value * 1_000_000).rounded() / 1_000_000
        var text = String(format: "%.6f", rounded)
        while text.contains("."), text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }
}

/// 공유 코스 한 줄 — `course_feed`
struct CourseRow: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let name: String
    let author: String?
    let area: String?
    let distanceKm: Double
    let track: String
    let runCount: Int?
    let mine: Bool?

    enum CodingKeys: String, CodingKey {
        case id, name, author, area, track, mine
        case distanceKm = "distance_km"
        case runCount = "run_count"
    }
}

/// 크루 만들기 규칙(안드로이드 `CrewRules` · `CrewMakeV3`)
enum CrewMakeRules {
    static let nameMax = 40
    static let taglineMax = 120
    /// 새 만들기의 정원(안드로이드 `DEFAULT_CAPACITY`)
    static let defaultCapacity = 50
    /// 크루 색 넷(안드로이드 `CrewV3.EmblemColors` — 보라 · 초록 · 주황 · 파랑) — 서버에는 번호(image_bg)만
    static let colors: [UInt32] = [0x7B5CFF, 0x16B08A, 0xFF9F43, 0x2458E9]

    static func nameOk(_ name: String) -> Bool {
        (1...nameMax).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count)
    }

    /// 사진 없는 크루의 바탕 번호 — 서버 값이 없으면 크루 id 로 고른다(늘 같은 색)
    static func bg(_ imageBg: Int?, id: String) -> Int {
        if let imageBg { return ((imageBg % colors.count) + colors.count) % colors.count }
        // 안드로이드 `CrewRules.bgFor` — Math.floorMod(id.hashCode(), 4)
        let h = javaHash(id)
        return Int(((h % 4) + 4) % 4)
    }
}

/// 가입 신청 한 줄 — `crew_requests`
struct CrewRequestRow: Decodable, Equatable, Identifiable, Sendable {
    let userId: String
    let name: String?
    let requestedAt: String?

    enum CodingKeys: String, CodingKey {
        case name
        case userId = "user_id"
        case requestedAt = "requested_at"
    }

    var id: String { userId }
}

/// 채팅 메시지 한 줄 — `crew_chat_*`
struct ChatMessageRow: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let seq: Int64
    let rev: Int64?
    let authorId: String?
    let authorName: String?
    let authorDeleted: Bool?
    /// TEXT · IMAGE · SYSTEM(드나듦 · 공지 알림)
    let kind: String?
    /// VISIBLE · DELETED · HIDDEN
    let state: String?
    let body: String?
    let hasImage: Bool?
    let event: String?
    let eventName: String?
    let clientId: String?
    let createdAt: String?
    /// 답장 원문(채팅 방 — `ChatReplyRow`) · 지울 수 있는 내 메시지인가(서버가 정한다)
    var reply: ChatReplyRow? = nil
    var canDelete: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case id, seq, rev, kind, state, body, event, reply
        case canDelete = "can_delete"
        case authorId = "author_id"
        case authorName = "author_name"
        case authorDeleted = "author_deleted"
        case hasImage = "has_image"
        case eventName = "event_name"
        case clientId = "client_id"
        case createdAt = "created_at"
    }

    var visible: Bool { (state ?? "VISIBLE") == "VISIBLE" }
    var isEvent: Bool { kind == "SYSTEM" }
    var isImage: Bool { kind == "IMAGE" && (hasImage ?? false) }
    var createdMs: Int64 { createdAt.flatMap(ServerTime.ms) ?? 0 }
}

/// 방을 따라온 결과 — `crew_chat_sync`
struct ChatSyncRow: Decodable, Equatable, Sendable {
    let messages: [ChatMessageRow]?
    let reset: Bool?
    let lastRev: Int64?
    /// 방 정보(이름 · 크루장 · 인원 · 알림 · 고정 공지 · 읽음)
    var room: ChatMetaRow? = nil

    enum CodingKeys: String, CodingKey {
        case messages, reset, room
        case lastRev = "last_rev"
    }
}

/// 채팅 줄 합치기 · 글 — 순수 규칙
enum ChatRules {
    /// 사진 한도(안드로이드 `PHOTO_MAX_BASE64` · 서버 `crew_image_ok` 200,000 안)
    static let photoMaxBase64 = 180_000
    static let pollMs: Int64 = 4_000

    /// 새로 받은 줄을 합친다 — 같은 id 는 새 것으로, seq 차례. reset 이면 받은 것만
    static func merge(_ old: [ChatMessageRow], _ incoming: [ChatMessageRow], reset: Bool) -> [ChatMessageRow] {
        var byId: [Int64: ChatMessageRow] = reset ? [:] : Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        for row in incoming { byId[row.id] = row }
        return byId.values.sorted { $0.seq < $1.seq }
    }

    /// 지운 · 숨긴 메시지의 글 키, 보이는 메시지면 nil
    static func stateKey(_ row: ChatMessageRow) -> String? {
        switch row.state ?? "VISIBLE" {
        case "DELETED": return "chat_deleted"
        case "HIDDEN": return "chat_hidden"
        default: return nil
        }
    }

    /// 드나듦 · 공지 한 줄 — 모르는 일이면 nil(그리지 않는다)
    static func eventLine(_ row: ChatMessageRow) -> String? {
        let who = row.eventName ?? row.authorName ?? ""
        switch row.event {
        case "MEMBER_LEFT": return L("chat_line_left", who)
        case "NOTICE_CREATED": return L("chat_line_notice", who)
        default: return nil
        }
    }

    /// 목록 미리보기 한 줄(안드로이드 `ChatRules.preview` + `chatPreviewText`) — 지웠거나 숨긴 메시지는 그 상태로
    static func preview(_ row: ChatMessageRow?) -> String {
        guard let row else { return L("chat_list_empty_line") }
        func name(_ text: String?) -> String { (text ?? "").isEmpty ? L("chat_unknown_name") : text! }
        if row.isEvent {
            switch row.event {
            case "NOTICE_CREATED": return L("chat_line_notice", name(row.eventName))
            case "MEMBER_LEFT": return L("chat_line_left", name(row.eventName))
            default: return L("chat_list_empty_line")
            }
        }
        if row.state == "DELETED" { return L("chat_deleted") }
        if row.state == "HIDDEN" { return L("chat_hidden") }
        let body = (row.body ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if row.kind == "IMAGE" && body.isEmpty { return L("chat_preview_photo", name(row.authorName)) }
        return L("chat_preview_text", name(row.authorName), body)
    }

    /// 오늘이면 "19:12", 올해면 "9월 28일", 그 전이면 "2025. 9. 28."(안드로이드 `chatListTime`)
    static func listTime(_ ms: Int64, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        if calendar.isDate(date, inSameDayAs: now) {
            formatter.setLocalizedDateFormatFromTemplate("HH:mm")
        } else if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
        } else {
            formatter.setLocalizedDateFormatFromTemplate("yMd")
        }
        return formatter.string(from: date)
    }

    /// 보낸 사람 이름 — 계정을 지운 사람은 "탈퇴한 사용자"
    static func author(_ row: ChatMessageRow) -> String {
        if row.authorDeleted == true { return L("chat_author_deleted") }
        return row.authorName ?? ""
    }
}
