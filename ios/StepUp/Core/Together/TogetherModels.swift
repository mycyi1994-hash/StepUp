import Foundation

// 함께 뛰기 서버 줄 — 안드로이드 `PartyApi` · `CommunityApi` · `CrewApi` · `CrewRunApi` 의 같은 이름 칸.
// 서버가 예전 판이면 빠지는 칸이 있어 대부분 Optional 로 받고, 기본값은 아래 계산 칸에서 정한다(안드로이드 기본값과 같다).

/// 게시글 한 줄 — `post_feed`(보는 사람 기준)
struct PostRow: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let category: String
    let crewId: String?
    let authorId: String?
    let author: String?
    let title: String
    let body: String?
    let place: String?
    let lat: Double?
    let lng: Double?
    let distanceKm: Double?
    let meetAt: String?
    let capacity: Int?
    let createdAt: String
    let likes: Int?
    let commentCount: Int?
    let joinedCount: Int?
    let liked: Bool?
    let joined: Bool?
    let mine: Bool?
    /// TOGETHER 같이 뛰기 · REMOTE 원격(0076)
    let runMode: String?
    /// 동네 이야기 — 장소 주소 · 붙인 러닝(0046)
    let placeAddress: String?
    let runDistanceM: Int?
    let runDurationS: Int?
    let runRoute: String?
    let runStartedAt: String?
    let runEndedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, category, title, body, place, lat, lng, capacity, likes, liked, joined, mine
        case crewId = "crew_id"
        case authorId = "author_id"
        case author
        case distanceKm = "distance_km"
        case meetAt = "meet_at"
        case createdAt = "created_at"
        case commentCount = "comment_count"
        case joinedCount = "joined_count"
        case runMode = "run_mode"
        case placeAddress = "place_address"
        case runDistanceM = "run_distance_m"
        case runDurationS = "run_duration_s"
        case runRoute = "run_route"
        case runStartedAt = "run_started_at"
        case runEndedAt = "run_ended_at"
    }

    var isFlash: Bool { category == "FLASH" }
    var authorName: String { author ?? "" }
    var bodyText: String { body ?? "" }
    var likeCount: Int { likes ?? 0 }
    var comments: Int { commentCount ?? 0 }
    var joinedN: Int { joinedCount ?? 0 }
    var cap: Int { capacity ?? 0 }
    var isJoined: Bool { joined ?? false }
    var isMine: Bool { mine ?? false }
    var isLiked: Bool { liked ?? false }
    var isRemote: Bool { runMode == "REMOTE" }
    var crew: String { crewId ?? "" }
    /// 모이는 시각(epoch ms) — 없으면 0
    var meetAtMs: Int64 { meetAt.flatMap(ServerTime.ms) ?? 0 }
    var createdAtMs: Int64 { ServerTime.ms(createdAt) ?? 0 }
}

/// 댓글 한 줄 — `comment_feed`. 최상위는 parent_id 0
struct CommentRow: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let postId: Int64
    let parentId: Int64?
    let author: String?
    let body: String
    let createdAt: String
    let mine: Bool?

    enum CodingKeys: String, CodingKey {
        case id, author, body, mine
        case postId = "post_id"
        case parentId = "parent_id"
        case createdAt = "created_at"
    }
}

/// 크루 목록 한 줄 — `crew_feed`
struct CrewRow: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let tagline: String?
    let area: String?
    let joinPolicy: String?
    let memberCount: Int?
    let joined: Bool?
    let requested: Bool?
    let owned: Bool?
    let recruiting: Bool?
    let level: Int?
    let weekKm: Double?
    let imageBg: Int?
    let pendingCount: Int?
    /// 크루의 자리 · 정원(크루 탭의 근처 칩 · 모집 중)
    var lat: Double? = nil
    var lng: Double? = nil
    var capacity: Int? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, tagline, area, joined, requested, owned, recruiting, level, lat, lng, capacity
        case joinPolicy = "join_policy"
        case memberCount = "member_count"
        case weekKm = "week_km"
        case imageBg = "image_bg"
        case pendingCount = "pending_count"
    }

    var isOwner: Bool { owned ?? false }
    var bg: Int { CrewMakeRules.bg(imageBg, id: id) }

    var isJoined: Bool { joined ?? false }
    var isRequested: Bool { requested ?? false }
    var members: Int { memberCount ?? 0 }
    var point: GeoPoint? { if let lat, let lng { return GeoPoint(lat: lat, lng: lng) }; return nil }
    var isFull: Bool { (capacity ?? 0) > 0 && members >= (capacity ?? 0) }
}

/// 크루원 한 줄 — `crew_roster`
struct CrewMemberRow: Decodable, Equatable, Identifiable, Sendable {
    let userId: String
    let name: String?
    let role: String?
    let weekKm: Double?

    enum CodingKeys: String, CodingKey {
        case name, role
        case userId = "user_id"
        case weekKm = "week_km"
    }

    var id: String { userId }
}

/// 대기실 한 명 — `party_state` 의 members
struct PartyMemberRow: Decodable, Equatable, Identifiable, Sendable {
    let userId: String
    let name: String?
    let ready: Bool?
    let isMe: Bool?
    let isHost: Bool?
    let goalKm: Int?
    let readyBy: String?
    /// 내 자리(서버는 남의 자리를 보내지 않는다 — 0132)
    var lat: Double? = nil
    var lng: Double? = nil
    /// 달린 거리(번개 결과의 함께 달린 사람 · 달리는 중 위치 공유를 켠 사람 — 0037 화면용)
    var km: Double? = nil
    /// 달리는 동안 위치 · 거리를 보이기로 했다(0037 `share`)
    var share: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case name, ready, lat, lng, km, share
        case userId = "user_id"
        case isMe = "is_me"
        case isHost = "is_host"
        case goalKm = "goal_km"
        case readyBy = "ready_by"
    }

    var id: String { userId }
    var me: Bool { isMe ?? false }
    var host: Bool { isHost ?? false }
    var isReady: Bool { ready ?? false }
}

/// 대기실의 지금 — `party_state`(0132)
struct PartyStateRow: Decodable, Equatable, Sendable {
    let id: Int64
    /// LOBBY · COUNTDOWN · RUNNING · FINISHED
    let status: String
    let hostId: String?
    let crewId: String?
    let flashPostId: Int64?
    let startsAt: String?
    let serverNow: String
    let members: [PartyMemberRow]?
    let name: String?
    let courseName: String?
    let courseKm: Double?
    let courseRev: Int?
    let runMode: String?
    let meetPlace: String?
    let planAt: String?
    let capacity: Int?
    let autoStart: Bool?
    let needTwo: Bool?
    /// 이 물음으로 방금 빠졌다 — ready_timeout · room_started · room_closed
    let gone: String?
    /// 방을 연 때(번개 3분 · 남은 시간 막대)
    var createdAt: String? = nil
    /// 만나는 곳 좌표(만나서 방)
    var meetLat: Double? = nil
    var meetLng: Double? = nil

    enum CodingKeys: String, CodingKey {
        case id, status, members, name, capacity, gone
        case createdAt = "created_at"
        case meetLat = "meet_lat"
        case meetLng = "meet_lng"
        case hostId = "host_id"
        case crewId = "crew_id"
        case flashPostId = "flash_post_id"
        case startsAt = "starts_at"
        case serverNow = "server_now"
        case courseName = "course_name"
        case courseKm = "course_km"
        case courseRev = "course_rev"
        case runMode = "run_mode"
        case meetPlace = "meet_place"
        case planAt = "plan_at"
        case autoStart = "auto_start"
        case needTwo = "need_two"
    }

    var people: [PartyMemberRow] { members ?? [] }
    var me: PartyMemberRow? { people.first(where: \.me) }
    var iAmHost: Bool { me?.host ?? false }
    var readyCount: Int { people.filter(\.isReady).count }
    var isAuto: Bool { autoStart ?? false }
    var isRemote: Bool { runMode == "REMOTE" }
}

/// 크루의 열린 대기실 하나 — `party_rooms` 의 rooms
struct PartyRoomRow: Decodable, Equatable, Identifiable, Sendable {
    let id: Int64
    let name: String?
    let status: String?
    let hostName: String?
    let createdAt: String?
    let membersCount: Int?
    let readyCount: Int?
    let capacity: Int?
    let courseName: String?
    let courseKm: Double?
    let mine: Bool?
    let kicked: Bool?
    let runMode: String?
    let meetPlace: String?
    let planAt: String?
    /// 들어온 사람 이름 앞 넷 · 만나는 곳 좌표 · 코스 경로(0074 `party_room_json` · 0072)
    var memberNames: [String]? = nil
    var meetLat: Double? = nil
    var meetLng: Double? = nil
    var courseTrack: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, status, capacity, mine, kicked
        case memberNames = "member_names"
        case meetLat = "meet_lat"
        case meetLng = "meet_lng"
        case courseTrack = "course_track"
        case hostName = "host_name"
        case createdAt = "created_at"
        case membersCount = "members_count"
        case readyCount = "ready_count"
        case courseName = "course_name"
        case courseKm = "course_km"
        case runMode = "run_mode"
        case meetPlace = "meet_place"
        case planAt = "plan_at"
    }

    var isMine: Bool { mine ?? false }
    var isRemote: Bool { runMode == "REMOTE" }
    var count: Int { membersCount ?? 0 }
    var cap: Int { capacity ?? 20 }
    var isFull: Bool { count >= cap }
}

/// 크루의 열린 대기실 목록 — `party_rooms`
struct PartyRoomsRow: Decodable, Equatable, Sendable {
    let serverNow: String?
    let capacity: Int?
    let doneToday: Bool?
    let rooms: [PartyRoomRow]?

    enum CodingKeys: String, CodingKey {
        case capacity, rooms
        case serverNow = "server_now"
        case doneToday = "done_today"
    }
}

/// 번개러닝을 바로 연 결과 — `flash_open_quick`(0132)
struct FlashQuickRow: Decodable, Equatable, Sendable {
    let postId: Int64
    let partyId: Int64

    enum CodingKeys: String, CodingKey {
        case postId = "post_id"
        case partyId = "party_id"
    }
}

/// 크루 공용 체력 — `crew_run_today` · `crew_run_beat` 의 pool
struct CrewPoolRow: Decodable, Equatable, Sendable {
    let day: String?
    let total: Double?
    let remaining: Double?
    let contributors: Int?
    let exhausted: Bool?
}

/// 오늘 크루 러닝 내 몫 — `crew_run_today` 의 mine
struct CrewRunMineRow: Decodable, Equatable, Sendable {
    let usedToday: Bool?
    let crewName: String?
    let crewId: String?

    enum CodingKeys: String, CodingKey {
        case usedToday = "used_today"
        case crewName = "crew_name"
        case crewId = "crew_id"
    }
}

/// 오늘 크루 러닝 — `crew_run_today`
struct CrewRunTodayRow: Decodable, Equatable, Sendable {
    let day: String?
    let pool: CrewPoolRow?
    let mine: CrewRunMineRow?
    let crewLevel: Int?

    enum CodingKeys: String, CodingKey {
        case day, pool, mine
        case crewLevel = "crew_level"
    }
}

/// 달리는 동안 상태 알림의 답 — `crew_run_beat`
struct CrewRunLiveRow: Decodable, Equatable, Sendable {
    let crewRun: Bool?
    let state: String?
    let terminalReason: String?
    let pool: CrewPoolRow?
    let participants: Int?
    let earningState: String?
    let endedAt: String?
    let rewardUntil: String?

    enum CodingKeys: String, CodingKey {
        case state, pool, participants
        case crewRun = "crew_run"
        case terminalReason = "terminal_reason"
        case earningState = "earning_state"
        case endedAt = "ended_at"
        case rewardUntil = "reward_until"
    }
}

/// 크루 러닝 보상 — `crew_run_result` 의 reward
struct CrewRewardRow: Decodable, Equatable, Sendable {
    let base: Double?
    let headcountPct: Double?
    let levelPct: Double?
    let total: Double?
    /// 인원 · 레벨 몫(SUP — 결과의 이름 | 값 줄)
    var headcount: Double? = nil
    var level: Double? = nil

    enum CodingKeys: String, CodingKey {
        case base, total, headcount, level
        case headcountPct = "headcount_pct"
        case levelPct = "level_pct"
    }
}

/// 크루 러닝 결과 — `crew_run_result`(크루 러닝이 아니면 null)
struct CrewRunResultRow: Decodable, Equatable, Sendable {
    let settled: Bool?
    let crewName: String?
    let verdict: String?
    let participants: Int?
    let reward: CrewRewardRow?
    /// 함께 달린 인원(CONFIRMED 면 셈) · 까닭(공용 체력 다 씀) · 크루 레벨
    var bonus: CrewRunBonusRow? = nil
    var reason: String? = nil
    var xp: CrewRunXpRow? = nil

    enum CodingKeys: String, CodingKey {
        case settled, verdict, participants, reward, bonus, reason, xp
        case crewName = "crew_name"
    }
}

/// `crew_run_result` 의 bonus
struct CrewRunBonusRow: Decodable, Equatable, Sendable {
    var status: String? = nil
    var count: Int? = nil
}

/// `crew_run_result` 의 xp
struct CrewRunXpRow: Decodable, Equatable, Sendable {
    var levelBefore: Int? = nil
    var levelAfter: Int? = nil

    enum CodingKeys: String, CodingKey {
        case levelBefore = "level_before"
        case levelAfter = "level_after"
    }
}
