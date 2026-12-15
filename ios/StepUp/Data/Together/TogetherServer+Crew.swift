import Foundation
import Supabase

// 함께 뛰기 2차 서버 부름 — 코스 · 신발(대기실), 크루 만들기 · 관리, 크루 채팅. 안드로이드 `PartyApi` · `CrewRunApi` · `CrewApi` · `CrewChatApi` 와 같은 인자.
extension TogetherServer {
    // MARK: - 대기실 코스 · 신발

    /// 진행자 — 코스를 바꾼다(0072 · 0073). 모두 nil 이면 코스를 뺀다. 새 코스 판이 돌아온다(진행자를 뺀 모두의 준비가 풀린다)
    func partySetCourse(_ partyId: Int64, course: RoomCourse?) async throws -> Int {
        try await call { client in
            try await client.rpc("party_set_course", params: [
                "p_party": AnyJSON.integer(Int(partyId)),
                "p_course_name": course.map { AnyJSON.string($0.name) } ?? .null,
                "p_course_km": course.map { AnyJSON.double($0.km) } ?? .null,
                "p_course_track": course.map { AnyJSON.string($0.encodedTrack) } ?? .null,
            ]).execute().value
        }
    }

    /// 크루 러닝에 신을 신발 — nil 이면 신은 신발로
    func partyPickShoe(_ partyId: Int64, sneakerId: Int64?) async throws {
        try await callVoid("party_pick_shoe", [
            "p_party": .integer(Int(partyId)),
            "p_sneaker": sneakerId.map { .integer(Int($0)) } ?? .null,
        ])
    }

    /// 공유 코스 — 하트 많은 순(`course_feed`)
    func sharedCourses(limit: Int = 100) async throws -> [CourseRow] {
        try await call { client in
            try await client.from("course_feed").select().eq("shared", value: true)
                .order("likes", ascending: false).order("created_at", ascending: false)
                .limit(limit).execute().value
        }
    }

    // MARK: - 크루 만들기 · 관리

    /// 크루 만들기(0047 — 같은 요청 번호면 같은 크루). 입력은 색 · 이름 · 소개만, 나머지는 안드로이드 새 만들기와 같은 기본값
    func crewCreate(name: String, tagline: String, imageBg: Int, clientKey: String) async throws -> String {
        try await call { client in
            try await client.rpc("crew_create_card", params: [
                "p_name": AnyJSON.string(name),
                "p_tagline": .string(tagline),
                "p_leader_note": .string(""),
                "p_image_bg": .integer(imageBg),
                "p_image": .null,
                "p_area": .string(""),
                "p_lat": .null,
                "p_lng": .null,
                "p_meet_days": .integer(0),
                "p_meet_time": .null,
                "p_distance": .null,
                "p_moods": .array([]),
                "p_capacity": .integer(CrewMakeRules.defaultCapacity),
                "p_recruiting": .bool(true),
                "p_goal_km": .null,
                "p_client_key": .string(clientKey),
            ]).execute().value
        }
    }

    /// 가입 방식 — OPEN(바로) · APPROVAL(승인 뒤)
    func crewSetJoinPolicy(_ crewId: String, open: Bool) async throws {
        try await callVoid("crew_set_join_policy", ["p_crew": .string(crewId), "p_policy": .string(open ? "OPEN" : "APPROVAL")])
    }

    func crewRequests(_ crewId: String) async throws -> [CrewRequestRow] {
        try await call { client in try await client.rpc("crew_requests", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    func crewDecide(_ crewId: String, userId: String, approve: Bool) async throws {
        try await callVoid("crew_decide", ["p_crew": .string(crewId), "p_user": .string(userId), "p_approve": .bool(approve)])
    }

    func crewRemoveMember(_ crewId: String, userId: String) async throws {
        try await callVoid("crew_member_remove", ["p_crew": .string(crewId), "p_user": .string(userId)])
    }

    func crewTransferOwner(_ crewId: String, userId: String) async throws {
        try await callVoid("crew_transfer_owner", ["p_crew": .string(crewId), "p_user": .string(userId)])
    }

    // MARK: - 크루 채팅

    /// 내 크루 대화 목록(채팅 탭)
    func chatRooms() async throws -> [ChatRoomRow] {
        try await call { client in try await client.rpc("crew_chat_rooms").execute().value }
    }

    /// 방을 따라온다 — [sinceRev] 뒤에 바뀐 메시지. nil 이면 최근 50개(reset)
    func chatSync(_ crewId: String, sinceRev: Int64?) async throws -> ChatSyncRow {
        try await call { client in
            try await client.rpc("crew_chat_sync", params: [
                "p_crew": AnyJSON.string(crewId),
                "p_since_rev": sinceRev.map { AnyJSON.integer(Int($0)) } ?? .null,
            ]).execute().value
        }
    }

    /// 보내기 — 같은 [clientId] 로 다시 보내면 서버는 처음 저장한 메시지를 돌려준다
    func chatSend(_ crewId: String, clientId: String, body: String, image: String?) async throws -> ChatMessageRow {
        try await call { client in
            try await client.rpc("crew_chat_send", params: [
                "p_crew": AnyJSON.string(crewId),
                "p_client_id": .string(clientId),
                "p_body": .string(body),
                "p_reply_to": .null,
                "p_image": image.map { AnyJSON.string($0) } ?? .null,
            ]).execute().value
        }
    }

    func chatRead(_ crewId: String, seq: Int64) async throws {
        try await callVoid("crew_chat_read", ["p_crew": .string(crewId), "p_seq": .integer(Int(seq))])
    }

    /// 사진 원본(base64) — 지웠거나 숨긴 메시지면 nil
    func chatImage(_ messageId: Int64) async throws -> String? {
        try await call { client in
            try await client.rpc("crew_chat_image", params: ["p_message": AnyJSON.integer(Int(messageId))]).execute().value
        }
    }
}
