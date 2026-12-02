import Foundation

/// 코스 한 줄 — `course_feed`(안드로이드 `CourseRow`). 좋아요 수와 "내가 눌렀는지"가 함께 온다
struct CourseRowDTO: Decodable, Equatable, Sendable {
    let id: Int64
    let author: String
    let name: String
    let area: String
    let distanceKm: Double
    let elevationM: Int
    /// `RunCourse.encode` 모양 — "위도,경도;위도,경도"
    let track: String
    let runCount: Int
    let createdAt: String
    let likes: Int
    let liked: Bool
    let mine: Bool

    enum CodingKeys: String, CodingKey {
        case id, author, name, area, track, likes, liked, mine
        case distanceKm = "distance_km"
        case elevationM = "elevation_m"
        case runCount = "run_count"
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        name = try c.decode(String.self, forKey: .name)
        area = try c.decodeIfPresent(String.self, forKey: .area) ?? ""
        distanceKm = try c.decodeIfPresent(Double.self, forKey: .distanceKm) ?? 0
        elevationM = try c.decodeIfPresent(Int.self, forKey: .elevationM) ?? 0
        track = try c.decodeIfPresent(String.self, forKey: .track) ?? ""
        runCount = try c.decodeIfPresent(Int.self, forKey: .runCount) ?? 0
        createdAt = try c.decode(String.self, forKey: .createdAt)
        likes = try c.decodeIfPresent(Int.self, forKey: .likes) ?? 0
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        mine = try c.decodeIfPresent(Bool.self, forKey: .mine) ?? false
    }

    /// 서버 줄 → 코스. 번호는 [RunCourse.serverIdBase] 를 더해 폰의 코스와 가른다
    var course: RunCourse {
        RunCourse(id: RunCourse.serverIdBase + id, name: name, area: area, distanceKm: distanceKm, elevationM: elevationM,
                  points: RunCourse.decode(track), author: author, mine: mine, shared: true, likes: likes, liked: liked,
                  runCount: runCount, createdAt: CourseAPI.millis(createdAt))
    }
}

/// 코스 기록을 낸 결과 — `course_run_submit`
struct CourseRunResultDTO: Decodable, Equatable, Sendable {
    let courseId: Int64
    let durationSec: Int
    let rank: Int
    let runners: Int

    enum CodingKeys: String, CodingKey {
        case rank, runners
        case courseId = "course_id"
        case durationSec = "duration_sec"
    }
}

/// 코스 순위 한 줄 — `course_leaderboard`. 사람마다 가장 빠른 기록 하나
struct CourseRankRowDTO: Decodable, Equatable, Sendable {
    let rank: Int
    let displayName: String
    let durationSec: Int
    let runs: Int
    let isMe: Bool

    enum CodingKeys: String, CodingKey {
        case rank, runs
        case displayName = "display_name"
        case durationSec = "duration_sec"
        case isMe = "is_me"
    }

    init(rank: Int, displayName: String, durationSec: Int, runs: Int = 1, isMe: Bool = false) {
        self.rank = rank
        self.displayName = displayName
        self.durationSec = durationSec
        self.runs = runs
        self.isMe = isMe
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = try c.decode(Int.self, forKey: .rank)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        durationSec = try c.decode(Int.self, forKey: .durationSec)
        runs = try c.decodeIfPresent(Int.self, forKey: .runs) ?? 1
        isMe = try c.decodeIfPresent(Bool.self, forKey: .isMe) ?? false
    }
}

/// 코스 게시판 서버 부름(안드로이드 `CourseApi` — `0012_course_party.sql`). 같은 함수 · 같은 인자.
/// 코스는 폰에 먼저 있다. 서버에는 "공유"한 코스만 올라가고 게시판은 그걸 읽는다
@MainActor
final class CourseAPI {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    var currentUserID: String? { service.currentUserID }

    /// 게시판 — 하트 많은 순(`course_feed?shared=eq.true&order=likes.desc,created_at.desc&limit=200`)
    func board(limit: Int = 200) async -> ServerAnswer<[CourseRowDTO]> {
        switch await get("course_feed?select=*&shared=eq.true&order=likes.desc,created_at.desc&limit=\(limit)") {
        case .ok(let data):
            guard let rows = try? JSONDecoder().decode([CourseRowDTO].self, from: data) else { return .rejected("bad_answer") }
            return .ok(rows)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    /// 뷰 읽기 하나 — `rpcRaw` 와 같은 머리글 · 같은 갈래(다시 보낼지 · 거절 · 다시 로그인)
    private func get(_ pathAndQuery: String) async -> ServerAnswer<Data> {
        guard let client = service.client, let base = service.config.supabaseURL,
              let url = URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/rest/v1/" + pathAndQuery)
        else { return .retry("not_configured") }
        guard let session = try? await client.auth.session else {
            return client.auth.currentSession == nil ? .signInRequired : .retry("session_refresh")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(service.config.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        for (key, value) in AppVersion.headers(storeNumber: service.config.storeNumber) {
            request.setValue(value, forHTTPHeaderField: key)
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return .ok(data) }
            return SupabaseService.answer(status: status, body: data, gate: ServerGate.classify(status: status, body: data))
        } catch {
            return .retry(error.localizedDescription)
        }
    }

    /// 코스 올리기 — 이미 올린 길이면 이름만 고쳐 다시 공개한다. 서버 번호가 돌아온다
    func share(name: String, area: String, distanceKm: Double, elevationM: Int, track: String) async -> ServerAnswer<Int64> {
        let body: [String: Any] = ["p_name": name, "p_area": area, "p_distance_km": distanceKm, "p_elevation_m": elevationM, "p_track": track]
        return Self.map(await service.rpcRaw("course_share", body: SupabaseRunServer.json(body))) { data in
            Int64(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// 올린 코스 내리기 — 폰에는 그대로 남는다
    func unshare(track: String) async -> ServerAnswer<Void> {
        Self.map(await service.rpcRaw("course_unshare", body: SupabaseRunServer.json(["p_track": track]))) { _ in () }
    }

    /// 하트를 누르거나 거둔다 — 누른 뒤의 상태가 돌아온다
    func toggleLike(courseId: Int64) async -> ServerAnswer<Bool> {
        Self.map(await service.rpcRaw("course_toggle_like", body: SupabaseRunServer.json(["p_course": courseId]))) { data in
            switch String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) {
            case "true": return true
            case "false": return false
            default: return nil
            }
        }
    }

    /// 방금 올린 러닝을 코스 기록으로 낸다 — 코스는 길로 찾는다. 서버에 없는 코스면 nil
    func submitRun(courseTrack: String, startedAt: Int64, owner: String) async -> ServerAnswer<CourseRunResultDTO?> {
        let body = Self.submitBody(courseTrack: courseTrack, startedAt: startedAt)
        let answer = await service.rpcRaw("course_run_submit", body: SupabaseRunServer.json(body), expectedUser: owner)
        switch answer {
        case .ok(let data):
            guard let rows = try? JSONDecoder().decode([CourseRunResultDTO].self, from: data) else { return .rejected("bad_answer") }
            return .ok(rows.first)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    nonisolated static func submitBody(courseTrack: String, startedAt: Int64) -> [String: Any] {
        ["p_course_track": courseTrack, "p_started_at": SupabaseRunServer.iso(startedAt)]
    }

    /// 코스 순위 — 상위 [limit] 명과 나
    func leaderboard(courseTrack: String, limit: Int = 20) async -> ServerAnswer<[CourseRankRowDTO]> {
        let body: [String: Any] = ["p_course_track": courseTrack, "p_limit": limit]
        return Self.map(await service.rpcRaw("course_leaderboard", body: SupabaseRunServer.json(body))) { data in
            try? JSONDecoder().decode([CourseRankRowDTO].self, from: data)
        }
    }

    nonisolated private static func map<T>(_ answer: ServerAnswer<Data>, _ parse: (Data) -> T?) -> ServerAnswer<T> {
        switch answer {
        case .ok(let data):
            guard let value = parse(data) else { return .rejected("bad_answer") }
            return .ok(value)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    /// ISO 시각 → epoch ms(못 읽으면 0)
    nonisolated static func millis(_ iso: String) -> Int64 {
        let full = ISO8601DateFormatter()
        full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        guard let date = full.date(from: iso) ?? plain.date(from: iso) else { return 0 }
        return Int64(date.timeIntervalSince1970 * 1000)
    }
}
