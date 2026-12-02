import Foundation
import Supabase

/// 크루 채팅 방의 나머지 부름 — 안드로이드 `CrewChatApi` 의 같은 이름 · 같은 인자
extension TogetherServer {
    /// 답장으로 보내기 — 같은 [clientId] 면 서버가 처음 저장한 메시지를 돌려준다
    func chatSend(_ crewId: String, clientId: String, body: String, replyTo: Int64?, image: String?) async throws -> ChatMessageRow {
        try await call { client in
            try await client.rpc("crew_chat_send", params: [
                "p_crew": AnyJSON.string(crewId),
                "p_client_id": .string(clientId),
                "p_body": .string(body),
                "p_reply_to": replyTo.map { AnyJSON.integer(Int($0)) } ?? .null,
                "p_image": image.map { AnyJSON.string($0) } ?? .null,
            ]).execute().value
        }
    }

    /// 이전 대화 — [beforeSeq] 앞의 메시지(오래된 순)
    func chatHistory(_ crewId: String, beforeSeq: Int64, limit: Int) async throws -> [ChatMessageRow] {
        try await call { client in
            try await client.rpc("crew_chat_history", params: [
                "p_crew": AnyJSON.string(crewId), "p_before_seq": .integer(Int(beforeSeq)), "p_limit": .integer(limit),
            ]).execute().value
        }
    }

    func chatDelete(_ messageId: Int64) async throws -> ChatMessageRow {
        try await call { client in
            try await client.rpc("crew_chat_delete", params: ["p_message": AnyJSON.integer(Int(messageId))]).execute().value
        }
    }

    func chatHide(_ messageId: Int64) async throws -> ChatMessageRow {
        try await call { client in
            try await client.rpc("crew_chat_hide", params: ["p_message": AnyJSON.integer(Int(messageId))]).execute().value
        }
    }

    func chatReport(_ messageId: Int64, reason: String) async throws {
        try await callVoid("crew_chat_report", ["p_message": .integer(Int(messageId)), "p_reason": .string(reason)])
    }

    func chatSearch(_ crewId: String, query: String) async throws -> [ChatMessageRow] {
        try await call { client in
            try await client.rpc("crew_chat_search", params: ["p_crew": AnyJSON.string(crewId), "p_query": .string(query)]).execute().value
        }
    }

    func chatNotifySet(_ crewId: String, on: Bool) async throws -> Bool {
        try await call { client in
            try await client.rpc("crew_chat_notify_set", params: ["p_crew": AnyJSON.string(crewId), "p_on": .bool(on)]).execute().value
        }
    }

    func chatNotices(_ crewId: String) async throws -> [ChatNoticeRow] {
        try await call { client in
            try await client.rpc("crew_chat_notices", params: ["p_crew": AnyJSON.string(crewId)]).execute().value
        }
    }
}

/// 크루장 공지 · 크루원 명함 · 크루 사진(안드로이드 `CrewChatApi.noticeSave` · `noticeDelete` · `CrewHomeApi.meetingsUpcoming` · `CrewApi` 사진)
extension TogetherServer {
    /// 공지 등록 · 수정 — 같은 요청 번호면 한 번만. 모임은 [meetingChange] 일 때만 바꾼다
    func chatNoticeSave(_ crewId: String, noticeId: Int64?, title: String, body: String, pinned: Bool, clientKey: String?,
                        meetingId: Int64?, meetingChange: Bool) async throws -> ChatNoticeRow {
        var params: [String: AnyJSON] = [
            "p_crew": .string(crewId),
            "p_notice": noticeId.map { AnyJSON.integer(Int($0)) } ?? .null,
            "p_title": .string(title),
            "p_body": .string(body),
            "p_pinned": .bool(pinned),
            "p_client_key": clientKey.map { AnyJSON.string($0) } ?? .null,
        ]
        if meetingChange || meetingId != nil {
            params["p_meeting"] = meetingId.map { AnyJSON.integer(Int($0)) } ?? .null
            params["p_meeting_change"] = .bool(meetingChange)
        }
        let sent = params
        return try await call { client in try await client.rpc("crew_chat_notice_save", params: sent).execute().value }
    }

    func chatNoticeDelete(_ noticeId: Int64) async throws {
        try await callVoid("crew_chat_notice_delete", ["p_notice": .integer(Int(noticeId))])
    }

    /// 공지에 이을 앞으로의 모임
    func crewMeetingsUpcoming(_ crewId: String) async throws -> [ChatNoticeMeetingRow] {
        try await call { client in
            try await client.rpc("crew_meetings_upcoming", params: ["p_crew": AnyJSON.string(crewId)]).execute().value
        }
    }

    /// 크루원(가입한 날 포함)
    func chatPeople(_ crewId: String) async throws -> [ChatPersonRow] {
        try await call { client in try await client.rpc("crew_roster", params: ["p_crew": AnyJSON.string(crewId)]).execute().value }
    }

    /// 크루 대표 사진(base64) — 없으면 nil
    func crewPhoto(_ crewId: String) async throws -> String? {
        struct Row: Decodable { let data: String? }
        let rows: [Row] = try await call { client in
            try await client.from("crew_images").select("data").eq("crew_id", value: crewId).limit(1).execute().value
        }
        return rows.first?.data ?? nil
    }
}
