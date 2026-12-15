import Foundation
import Supabase

/// `story_runs` 의 한 줄(0046)
struct StoryRunRow: Decodable, Sendable {
    let id: Int64
    let startedAt: String
    let endedAt: String
    let distanceM: Int?
    let durationS: Int?
    let day: String
    let route: String?

    enum CodingKeys: String, CodingKey {
        case id, day, route
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case distanceM = "distance_m"
        case durationS = "duration_s"
    }
}

struct StoryRunsRow: Decodable, Sendable {
    let today: String
    let total: Int?
    let voided: Int?
    let lastEndedAt: String?
    let runs: [StoryRunRow]?

    enum CodingKeys: String, CodingKey {
        case today, total, voided, runs
        case lastEndedAt = "last_ended_at"
    }

    /// 서버 줄 → 규칙의 값(안드로이드 `StoryRunsRow.toDomain`)
    var options: StoryRunOptions {
        let today = StoryDay(iso: today) ?? StoryRunRules.today()
        let list: [StoryRun] = (runs ?? []).compactMap { row in
            guard let end = ServerTime.ms(row.endedAt) else { return nil }
            let start = ServerTime.ms(row.startedAt) ?? end
            return StoryRun(id: row.id, startedAt: start, endedAt: end, distanceMeters: row.distanceM ?? 0,
                            durationSec: row.durationS ?? 0, day: StoryDay(iso: row.day) ?? StoryDay(millis: end),
                            route: StoryRunRules.decodeRoute(row.route))
        }
        return StoryRunOptions(today: today, total: total ?? 0, voided: voided ?? 0,
                               lastEndedAt: lastEndedAt.flatMap(ServerTime.ms), runs: list)
    }
}

/// 동네 이야기 서버 부름 — 안드로이드 `CommunityApi.createStory` · `updateStory` · `storyRuns` · `deleteComment` · `report(note)`
extension TogetherServer {
    private func storyParams(title: String, body: String, place: StoryPlace) -> [String: AnyJSON] {
        [
            "p_title": .string(title), "p_body": .string(body), "p_place": .string(place.name),
            "p_place_address": .string(place.address), "p_lat": .double(place.lat), "p_lng": .double(place.lng),
        ]
    }

    /// 쓰기 — 요청 키가 같으면 서버가 같은 글 번호를 돌려준다
    func storyCreate(title: String, body: String, place: StoryPlace, runId: Int64?, clientKey: String?) async throws -> Int64 {
        var params = storyParams(title: title, body: body, place: place)
        if let runId { params["p_run"] = .integer(Int(runId)) }
        if let clientKey, !clientKey.isEmpty { params["p_client_key"] = .string(clientKey) }
        let sent = params
        return try await call { client in try await client.rpc("story_create", params: sent).execute().value }
    }

    /// 고치기 — [runChange] 가 false 면 붙어 있던 러닝을 그대로 둔다
    func storyUpdate(postId: Int64, title: String, body: String, place: StoryPlace, runChange: Bool, runId: Int64?) async throws {
        var params = storyParams(title: title, body: body, place: place)
        params["p_post"] = .integer(Int(postId))
        if runChange {
            params["p_run"] = runId.map { AnyJSON.integer(Int($0)) } ?? .null
            params["p_run_change"] = .bool(true)
        }
        try await callVoid("story_update", params)
    }

    func storyRuns() async throws -> StoryRunsRow {
        try await call { client in try await client.rpc("story_runs").execute().value }
    }

    func commentDelete(_ commentId: Int64) async throws {
        try await callVoid("comment_delete", ["p_comment": .integer(Int(commentId))])
    }

    /// 신고(사유 · 메모) — 동네 이야기의 "개인정보 노출"은 OTHER + PRIVACY
    func report(type: String, target: String, reason: String, note: String) async throws {
        try await callVoid("content_report", ["p_type": .string(type), "p_target": .string(target), "p_reason": .string(reason), "p_note": .string(note)])
    }

    /// 글 하나 — 목록에 없으면 서버에서
    func post(_ postId: Int64) async throws -> PostRow? {
        let rows: [PostRow] = try await call { client in
            try await client.from("post_feed").select().eq("id", value: Int(postId)).limit(1).execute().value
        }
        return rows.first
    }
}
