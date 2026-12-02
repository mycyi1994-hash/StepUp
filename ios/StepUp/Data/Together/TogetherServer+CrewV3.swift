import Foundation
import Supabase

// 크루 보기 · 크루 홈(2026-12-01 리디자인) 이 읽는 서버 줄 — 안드로이드 `CrewApi` · `CrewHomeApi` 의 같은 함수 · 같은 인자.

/// 크루 한 장 — `crew_feed` 의 한 줄 전부(안드로이드 `CrewCardRow` → `CrewCard`)
struct CrewCardV3Row: Decodable, Equatable, Sendable {
    let id: String
    let name: String
    var tagline: String? = nil
    var area: String? = nil
    var lat: Double? = nil
    var lng: Double? = nil
    var joinPolicy: String? = nil
    var memberCount: Int? = nil
    var joined: Bool? = nil
    var requested: Bool? = nil
    var owned: Bool? = nil
    var leaderName: String? = nil
    var leaderNote: String? = nil
    var imageBg: Int? = nil
    var meetDays: Int? = nil
    var meetTime: Int? = nil
    var runDistance: String? = nil
    var moods: [String]? = nil
    var capacity: Int? = nil
    var recruiting: Bool? = nil
    var weeklyGoalKm: Int? = nil
    var level: Int? = nil
    var weekKm: Double? = nil
    var weekRunners: Int? = nil
    var myApplicationId: Int64? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, tagline, area, lat, lng, joined, requested, owned, moods, capacity, recruiting, level
        case joinPolicy = "join_policy"
        case memberCount = "member_count"
        case leaderName = "leader_name"
        case leaderNote = "leader_note"
        case imageBg = "image_bg"
        case meetDays = "meet_days"
        case meetTime = "meet_time"
        case runDistance = "run_distance"
        case weeklyGoalKm = "weekly_goal_km"
        case weekKm = "week_km"
        case weekRunners = "week_runners"
        case myApplicationId = "my_application_id"
    }

    var members: Int { memberCount ?? 0 }
    var bg: Int { CrewMakeRules.bg(imageBg, id: id) }
    var point: GeoPoint? { if let lat, let lng { return GeoPoint(lat: lat, lng: lng) }; return nil }
    var openJoin: Bool { joinPolicy == "OPEN" }
    var full: Bool { (capacity ?? 0) > 0 && members >= (capacity ?? 0) }
    var isRecruiting: Bool { recruiting ?? true }
}

/// 크루 보기 아래 큰 버튼(안드로이드 `CrewFooter` · `CrewRules.footer`)
enum CrewFooterV3: Equatable {
    case apply, joinNow, paused, full, pending, member, owner

    static func of(_ card: CrewCardV3Row) -> CrewFooterV3 {
        if card.owned == true { return .owner }
        if card.joined == true { return .member }
        if card.requested == true { return .pending }
        if !card.isRecruiting { return .paused }
        if card.full { return .full }
        return card.openJoin ? .joinNow : .apply
    }
}

/// 이번 주 목표 % — 반올림(안드로이드 `CrewGoalProgress.percent`)
func crewGoalPercent(goalKm: Int?, doneKm: Double) -> Int? {
    guard let goalKm, goalKm > 0 else { return nil }
    return Int((doneKm * 100 / Double(goalKm)).rounded(.toNearestOrAwayFromZero))
}

/// 크루 홈 요약 — `crew_home`(안드로이드 `CrewHomeRow`)
struct CrewHomeV3Row: Decodable, Equatable, Sendable {
    struct Week: Decodable, Equatable, Sendable {
        var km: Double? = nil
        var runners: Int? = nil
        var goalKm: Int? = nil
        enum CodingKeys: String, CodingKey {
            case km, runners
            case goalKm = "goal_km"
        }
    }

    struct Titled: Decodable, Equatable, Sendable {
        let id: Int64
        var title: String? = nil
    }

    var role: String? = nil
    var ownerId: String? = nil
    var memberCount: Int? = nil
    var unread: Int? = nil
    var meeting: Titled? = nil
    var week: Week? = nil
    var notice: Titled? = nil

    enum CodingKeys: String, CodingKey {
        case role, unread, meeting, week, notice
        case ownerId = "owner_id"
        case memberCount = "member_count"
    }

    var isOwner: Bool { role == "OWNER" }
}

/// 이번 주 크루원 한 줄 — `crew_week` 의 members
struct CrewWeekMemberV3Row: Decodable, Equatable, Sendable, Identifiable {
    let userId: String
    var name: String? = nil
    var km: Double? = nil

    enum CodingKeys: String, CodingKey {
        case name, km
        case userId = "user_id"
    }

    var id: String { userId }
}

struct CrewWeekV3Row: Decodable, Equatable, Sendable {
    var members: [CrewWeekMemberV3Row]? = nil
}

extension TogetherServer {
    /// 크루 한 장(`crew_feed?id=eq.`)
    func crewCard(_ crewId: String) async throws -> CrewCardV3Row? {
        let rows: [CrewCardV3Row] = try await call { client in
            try await client.from("crew_feed").select().eq("id", value: crewId).limit(1).execute().value
        }
        return rows.first
    }

    func crewHome(_ crewId: String) async throws -> CrewHomeV3Row {
        try await call { client in try await client.rpc("crew_home", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    /// 이번 주(p_week null)
    func crewWeek(_ crewId: String) async throws -> CrewWeekV3Row {
        try await call { client in
            try await client.rpc("crew_week", params: ["p_crew": AnyJSON.string(crewId), "p_week": AnyJSON.null]).execute().value
        }
    }

    /// 가입 신청 — 한마디와 요청 번호(안드로이드 `CrewApi.apply` — 고른 문구는 없다)
    func crewApply(_ crewId: String, message: String, clientKey: String) async throws {
        try await callVoid("crew_apply", [
            "p_crew": .string(crewId), "p_phrases": .array([]), "p_message": .string(message), "p_client_key": .string(clientKey),
        ])
    }

    /// 보낸 신청 취소
    func crewApplicationCancel(_ applicationId: Int64) async throws {
        try await callVoid("crew_application_cancel", ["p_application": .integer(Int(applicationId))])
    }
}

extension TogetherServer {
    /// 진행자 — 출발 전 한 사람을 내보낸다(안드로이드 `PartyApi.kick`)
    func partyKick(_ partyId: Int64, userId: String) async throws {
        try await callVoid("party_kick", ["p_party": .integer(Int(partyId)), "p_user": .string(userId)])
    }
}

/// 함께 달린 보너스 규칙(0120 `shoe_rules_v4` 의 together — 안드로이드 `TogetherRule`)
struct TogetherRuleV3: Decodable, Equatable, Sendable {
    var rule: String? = nil
    var topupHours: Int? = nil

    enum CodingKeys: String, CodingKey {
        case rule
        case topupHours = "topup_hours"
    }

    var active: Bool { (rule ?? "").trimmingCharacters(in: .whitespaces).uppercased() == "ACTIVE" }

    /// 출발 뒤 더하는 시간 안인가(안드로이드 `topupOpen`)
    func topupOpen(startedAt: Int64, now: Int64) -> Bool {
        active && startedAt > 0 && now - startedAt < Int64(max(0, topupHours ?? 24)) * 3_600_000
    }
}

private struct ShoeRulesTogetherRow: Decodable {
    var together: TogetherRuleV3?
}

extension TogetherServer {
    /// 서버에 together 묶음이 없으면(0120 전) nil
    func togetherRule() async -> TogetherRuleV3? {
        let row: ShoeRulesTogetherRow? = try? await call { client in try await client.rpc("shoe_rules_v4").execute().value }
        return row?.together
    }
}

extension TogetherServer {
    /// 만나서 방 열기(0074 `party_create_v2`) — 만나는 곳 좌표 · 코스까지(안드로이드 `PartyApi.createV2`). 연 사람이 진행자로 들어가 있다
    func partyCreateMeet(crewId: String, name: String, course: RoomCourse?, meetPlace: String, meetPoint: GeoPoint?, planAt: Int64,
                         capacity: Int, request: String) async throws -> Int64 {
        let params: [String: AnyJSON] = [
            "p_crew": .string(crewId),
            "p_name": .string(name),
            "p_course_name": course.map { .string($0.name) } ?? .null,
            "p_course_km": course.map { .double($0.km) } ?? .null,
            "p_course_track": course.map { .string($0.encodedTrack) } ?? .null,
            "p_request": .string(request),
            "p_mode": .string("TOGETHER"),
            "p_meet_place": .string(meetPlace),
            "p_meet_lat": meetPoint.map { .double($0.lat) } ?? .null,
            "p_meet_lng": meetPoint.map { .double($0.lng) } ?? .null,
            "p_plan_at": .string(SupabaseRunServer.iso(planAt)),
            "p_capacity": .integer(capacity),
        ]
        return try await call { client in try await client.rpc("party_create_v2", params: params).execute().value }
    }
}

extension TogetherServer {
    /// 크루장 — 모집 켜기 · 쉬기(안드로이드 `crew_set_recruiting`)
    func crewSetRecruiting(_ crewId: String, open: Bool) async throws {
        try await callVoid("crew_set_recruiting", ["p_crew": .string(crewId), "p_open": .bool(open)])
    }

    /// 크루장 — 주간 목표(km)
    func crewSetGoal(_ crewId: String, km: Int) async throws {
        try await callVoid("crew_set_goal", ["p_crew": .string(crewId), "p_goal_km": .integer(km)])
    }

    /// 크루장 — 해산
    func crewDissolve(_ crewId: String) async throws {
        try await callVoid("crew_dissolve", ["p_crew": .string(crewId)])
    }
}
