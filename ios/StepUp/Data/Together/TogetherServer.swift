import Foundation
import Supabase

/// 함께 뛰기 서버 부름 — 안드로이드 `PartyApi` · `CommunityApi` · `CrewApi` · `CrewRunApi` 의 같은 함수 · 같은 인자.
/// 모두 [SupabaseService.send] 를 지나 강제 업데이트 · 접속 코드 문을 앱 상태로 올린다.
@MainActor
final class TogetherServer {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    /// 거절 · 끊김 — 화면은 [TogetherRules.refusalKey] 로 글을 고른다
    struct Failure: Error, Equatable {
        /// 서버가 거절했다(4xx — 다시 보내도 같다)
        let rejected: Bool
        let message: String
    }

    var currentUserID: String? { service.currentUserID }

    // MARK: - 읽기(뷰)

    func posts(limit: Int = 200) async throws -> [PostRow] {
        try await call { client in
            try await client.from("post_feed").select().order("created_at", ascending: false).limit(limit).execute().value
        }
    }

    func comments(postId: Int64) async throws -> [CommentRow] {
        try await call { client in
            try await client.from("comment_feed").select().eq("post_id", value: Int(postId))
                .order("created_at", ascending: true).execute().value
        }
    }

    func crews() async throws -> [CrewRow] {
        try await call { client in
            try await client.from("crew_feed").select()
                .order("joined", ascending: false)
                .order("requested", ascending: false)
                .order("member_count", ascending: false)
                .order("created_at", ascending: false)
                .limit(200).execute().value
        }
    }

    // MARK: - 크루

    /// 가입 — 자유 가입이면 JOINED, 승인제면 REQUESTED
    func crewJoin(_ crewId: String) async throws -> String {
        try await call { client in try await client.rpc("crew_join", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func crewLeave(_ crewId: String) async throws {
        try await callVoid("crew_leave", ["p_crew": .string(crewId)])
    }

    func crewRoster(_ crewId: String) async throws -> [CrewMemberRow] {
        try await call { client in try await client.rpc("crew_roster", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func crewRunToday(_ crewId: String) async throws -> CrewRunTodayRow {
        try await call { client in try await client.rpc("crew_run_today", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func partyRooms(_ crewId: String) async throws -> PartyRoomsRow {
        try await call { client in try await client.rpc("party_rooms", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    /// 크루 대기실을 연다(0074 · 0132) — 랜선 방은 서버가 출발 시각에 저절로 출발시킨다(p_auto)
    func partyCreateV2(crewId: String, name: String, remote: Bool, meetPlace: String?, planAt: Int64, capacity: Int, request: String) async throws -> Int64 {
        var params: [String: AnyJSON] = [
            "p_crew": .string(crewId),
            "p_name": .string(name),
            "p_course_name": .null,
            "p_course_km": .null,
            "p_course_track": .null,
            "p_request": .string(request),
            "p_mode": .string(remote ? "REMOTE" : "TOGETHER"),
            "p_meet_place": meetPlace.map { .string($0) } ?? .null,
            "p_meet_lat": .null,
            "p_meet_lng": .null,
            "p_plan_at": .string(SupabaseRunServer.iso(planAt)),
            "p_capacity": .integer(capacity),
        ]
        if remote { params["p_auto"] = .bool(true) }
        return try await call { client in try await client.rpc("party_create_v2", params: params).execute().value }
    }

    func partyJoin(_ partyId: Int64) async throws -> Int64 {
        try await call { client in try await client.rpc("party_join", params: ["p_party": AnyJSON.integer(Int(partyId))]).execute().value }
    }

    // MARK: - 번개

    /// 번개 대기실 — 그 번개에 참가한 사람만. 방 번호가 돌아온다
    func partyOpenFlash(postId: Int64) async throws -> Int64 {
        try await call { client in
            try await client.rpc("party_open", params: ["p_crew": AnyJSON.null, "p_post": .integer(Int(postId))]).execute().value
        }
    }

    /// 번개러닝을 입력 없이 연다(0132) — 같은 요청 번호면 같은 방
    func flashOpenQuick(request: String, title: String?) async throws -> FlashQuickRow {
        try await call { client in
            try await client.rpc("flash_open_quick", params: [
                "p_request": AnyJSON.string(request),
                "p_title": title.map { AnyJSON.string($0) } ?? .null,
            ]).execute().value
        }
    }

    /// 번개 참가 — 참가 뒤 인원
    func joinFlash(_ postId: Int64) async throws -> Int {
        try await call { client in try await client.rpc("join_flash", params: ["p_post_id": AnyJSON.integer(Int(postId))]).execute().value }
    }

    /// 번개 참여 취소 — 취소 뒤 인원. 이미 빠졌으면 그대로(다시 보내도 된다)
    func leaveFlash(_ postId: Int64) async throws -> Int {
        try await call { client in try await client.rpc("leave_flash", params: ["p_post_id": AnyJSON.integer(Int(postId))]).execute().value }
    }

    // MARK: - 대기실

    func partyState(_ partyId: Int64) async throws -> PartyStateRow {
        try await call { client in try await client.rpc("party_state", params: ["p_party": AnyJSON.integer(Int(partyId))]).execute().value }
    }

    func partyReady(_ partyId: Int64, ready: Bool) async throws {
        try await callVoid("party_ready", ["p_party": .integer(Int(partyId)), "p_ready": .bool(ready)])
    }

    func partyGoal(_ partyId: Int64, km: Int) async throws {
        try await callVoid("party_goal_set", ["p_party": .integer(Int(partyId)), "p_km": .integer(km)])
    }

    func partyLeave(_ partyId: Int64) async throws {
        try await callVoid("party_leave", ["p_party": .integer(Int(partyId))])
    }

    func partyFinish(_ partyId: Int64) async throws {
        try await callVoid("party_finish", ["p_party": .integer(Int(partyId))])
    }

    /// 진행자 출발 — 내가 본 코스 판으로(0072)
    func partyStartRev(_ partyId: Int64, courseRev: Int) async throws {
        try await callVoid("party_start_rev", ["p_party": .integer(Int(partyId)), "p_course_rev": .integer(courseRev)])
    }

    func partyPing(_ partyId: Int64, lat: Double?, lng: Double?) async throws {
        try await callVoid("party_ping", [
            "p_party": .integer(Int(partyId)),
            "p_lat": lat.map { .double($0) } ?? .null,
            "p_lng": lng.map { .double($0) } ?? .null,
        ])
    }

    /// 달리는 동안 내 위치 · 거리를 같이 뛰는 사람에게 보일지(0037)
    func partyShare(_ partyId: Int64, share: Bool) async throws {
        try await callVoid("party_share", ["p_party": .integer(Int(partyId)), "p_share": .bool(share)])
    }

    /// 화면용 거리 보고 — 적립 계산에는 쓰이지 않는다(0037)
    func partyLive(_ partyId: Int64, km: Double) async throws {
        try await callVoid("party_live", ["p_party": .integer(Int(partyId)), "p_km": .double(min(300, max(0, km)))])
    }

    /// 출발을 놓쳤다 — 달리지 않은 오늘 크루 러닝을 푼다(0109)
    func crewRunRelease(_ partyId: Int64) async throws -> Bool {
        try await call { client in try await client.rpc("crew_run_release", params: ["p_party": AnyJSON.integer(Int(partyId))]).execute().value }
    }

    // MARK: - 크루 러닝

    func crewRunBeat(_ partyId: Int64, state: String) async throws -> CrewRunLiveRow {
        try await call { client in
            try await client.rpc("crew_run_beat", params: ["p_party": AnyJSON.integer(Int(partyId)), "p_state": .string(state)]).execute().value
        }
    }

    /// 크루 러닝이 아니었으면 nil
    func crewRunResult(startedAt: Int64) async throws -> CrewRunResultRow? {
        try await call { client in
            try await client.rpc("crew_run_result", params: ["p_started_at": AnyJSON.string(SupabaseRunServer.iso(startedAt))]).execute().value
        }
    }

    // MARK: - 글 · 댓글

    /// 글쓰기(0062 요청 번호 — 응답을 잃고 다시 올려도 같은 글)
    func postCreate(category: String, crewId: String, title: String, body: String, place: String, distanceKm: Double,
                    meetAt: Int64?, capacity: Int, remote: Bool, clientKey: String) async throws -> Int64 {
        var params: [String: AnyJSON] = [
            "p_category": .string(category),
            "p_crew": crewId.isEmpty ? .null : .string(crewId),
            "p_title": .string(title),
            "p_body": .string(body),
            "p_place": .string(place),
            "p_distance_km": .double(distanceKm),
            "p_meet_at": meetAt.map { .string(SupabaseRunServer.iso($0)) } ?? .null,
            "p_capacity": .integer(capacity),
            "p_lat": .null,
            "p_lng": .null,
            "p_client_key": .string(clientKey),
        ]
        if remote { params["p_run_mode"] = .string("REMOTE") }
        return try await call { client in try await client.rpc("post_create", params: params).execute().value }
    }

    /// 좋아요를 바라는 상태로(0062 — 다시 보내도 같다). 그 뒤의 상태
    func postSetLike(_ postId: Int64, liked: Bool) async throws -> Bool {
        try await call { client in
            try await client.rpc("post_set_like", params: ["p_post": AnyJSON.integer(Int(postId)), "p_liked": .bool(liked)]).execute().value
        }
    }

    func commentCreate(postId: Int64, parentId: Int64, body: String, clientKey: String) async throws -> Int64 {
        try await call { client in
            try await client.rpc("comment_create", params: [
                "p_post": AnyJSON.integer(Int(postId)),
                "p_parent": .integer(Int(parentId)),
                "p_body": .string(body),
                "p_client_key": .string(clientKey),
            ]).execute().value
        }
    }

    func postDelete(_ postId: Int64) async throws {
        try await callVoid("post_delete", ["p_post": .integer(Int(postId))])
    }

    /// 신고 — POST · COMMENT · CREW · USER / SPAM · ABUSE · SEXUAL · DANGER · FRAUD · OTHER
    func report(type: String, target: String, reason: String) async throws {
        try await callVoid("content_report", ["p_type": .string(type), "p_target": .string(target), "p_reason": .string(reason), "p_note": .string("")])
    }

    func block(userId: String) async throws {
        try await callVoid("user_block", ["p_user": .string(userId)])
    }

    // MARK: - 공통

    func call<T>(_ work: (SupabaseClient) async throws -> T) async throws -> T {
        do {
            return try await service.send(work)
        } catch let error as PostgrestError {
            let message = [error.message, error.detail].compactMap { $0 }.joined(separator: " ")
            // 22023 · 23514 · 42501 · 28000 은 거절(다시 보내도 같다), 나머지는 다시 시도할 수 있는 끊김으로
            let code = error.code ?? ""
            let rejected = code.hasPrefix("22") || code.hasPrefix("23") || code.hasPrefix("42") || code.hasPrefix("28") || code.hasPrefix("PGRST")
            throw Failure(rejected: rejected, message: message + " " + code)
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure(rejected: false, message: String(describing: error))
        }
    }

    func callVoid(_ name: String, _ params: [String: AnyJSON]) async throws {
        try await call { client in _ = try await client.rpc(name, params: params).execute() }
    }
}
