import Foundation

/// 모임 러닝의 표시 — 출발할 때 러닝에 적어 두고(체크포인트 · 저장본) 서버로 보낼 때 쓴다(안드로이드 `WalkSessionState.group` · `partySize` · `partyCrewId`).
struct RunGroupTag: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case crew = "CREW"
        case flash = "FLASH"
    }

    var kind: Kind
    var partyId: Int64
    /// 크루 러닝의 크루 — 번개면 빈 글자(크루 순위가 이 값으로 센다 — `session_tag_crew`)
    var crewId: String
    /// 번개 글 번호 — 크루 러닝이면 0
    var flashPostId: Int64
    /// 함께 출발한 인원(나 포함) — `record_session` 의 p_party_size
    var partySize: Int
    /// 대기실 · 크루 이름(결과 화면용)
    var title: String
}

/// 서버 시각 글 → epoch ms. PostgREST 의 timestamptz(`2026-12-02T01:02:03.456789+00:00` · `…Z` · 소수 없음)를 읽는다
enum ServerTime {
    static func ms(_ text: String) -> Int64? {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard s.count >= 19 else { return nil }
        let chars = Array(s)
        func number(_ from: Int, _ length: Int) -> Int? {
            guard from + length <= chars.count else { return nil }
            return Int(String(chars[from..<(from + length)]))
        }
        guard let year = number(0, 4), chars[4] == "-", let month = number(5, 2), chars[7] == "-", let day = number(8, 2),
              chars[10] == "T" || chars[10] == " ",
              let hour = number(11, 2), chars[13] == ":", let minute = number(14, 2), chars[16] == ":", let second = number(17, 2)
        else { return nil }
        var index = 19
        var millis = 0
        if index < chars.count, chars[index] == "." {
            index += 1
            var digits = ""
            while index < chars.count, chars[index].isNumber {
                digits.append(chars[index])
                index += 1
            }
            let three = String((digits + "000").prefix(3))
            millis = Int(three) ?? 0
        }
        var offsetSec = 0
        if index < chars.count {
            let sign = chars[index]
            if sign == "Z" || sign == "z" {
                offsetSec = 0
            } else if sign == "+" || sign == "-" {
                let rest = String(chars[(index + 1)...]).replacingOccurrences(of: ":", with: "")
                guard rest.count >= 2, let h = Int(rest.prefix(2)) else { return nil }
                let m = rest.count >= 4 ? Int(rest.dropFirst(2).prefix(2)) ?? 0 : 0
                offsetSec = (h * 3600 + m * 60) * (sign == "-" ? -1 : 1)
            } else {
                return nil
            }
        }
        var calendar = Calendar(identifier: .gregorian)
        guard let utc = TimeZone(identifier: "UTC") else { return nil }
        calendar.timeZone = utc
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let date = calendar.date(from: parts) else { return nil }
        return Int64(date.timeIntervalSince1970) * 1000 + Int64(millis) - Int64(offsetSec) * 1000
    }
}

/// 함께 뛰기의 순수 규칙 — 안드로이드 `TogetherList` · `Post.lobbyOpen` · `PartyRunStartHost.startIsFresh` 와 같은 값
enum TogetherRules {
    /// 모이는 시각 뒤에도 참가자의 대기실을 열어 두는 시간(안드로이드 `Post.LOBBY_GRACE_MS`)
    static let lobbyGraceMs: Int64 = 60 * 60 * 1000
    /// 출발한 지 이만큼 안이면 이 폰도 러닝을 켠다(안드로이드 `startIsFresh` 2분)
    static let freshStartMs: Int64 = 2 * 60 * 1000
    /// 대기실 상태를 묻는 간격 — 대기실 2초 · 달리는 중 5초(공용 체력 알림 간격)
    static let lobbyPollMs: Int64 = 2_000
    static let runningPollMs: Int64 = 5_000

    static func isFull(_ post: PostRow) -> Bool { post.cap > 0 && post.joinedN >= post.cap }

    /// 번개 대기실에 아직 들어갈 수 있나 — 참가한(쓴) 사람은 모이는 시각 뒤 60분까지
    static func lobbyOpen(_ post: PostRow, now: Int64) -> Bool {
        post.isFlash && (post.isJoined || post.isMine) && (post.meetAtMs <= 0 || now < post.meetAtMs + lobbyGraceMs)
    }

    /// 앞으로 열릴 전체 번개 — 가까운 시각 먼저. 찬 번개는 내가 참가한 것만(안드로이드 `TogetherList.flashes`)
    static func flashes(_ posts: [PostRow], now: Int64) -> [PostRow] {
        posts
            .filter { post in
                post.isFlash && post.crew.isEmpty && (post.meetAtMs > now || lobbyOpen(post, now: now))
                    && (!isFull(post) || post.isJoined || post.isMine)
            }
            .sorted { a, b in a.meetAtMs != b.meetAtMs ? a.meetAtMs < b.meetAtMs : a.id < b.id }
    }

    /// 커뮤니티 칸 — 크루 밖의 번개 아닌 글, 새 글 먼저
    static func communityPosts(_ posts: [PostRow]) -> [PostRow] {
        posts.filter { !$0.isFlash && $0.crew.isEmpty }.sorted { $0.createdAtMs > $1.createdAtMs }
    }

    /// 한 크루의 게시판 — 새 글 먼저
    static func crewPosts(_ posts: [PostRow], crewId: String) -> [PostRow] {
        posts.filter { $0.crew == crewId }.sorted { $0.createdAtMs > $1.createdAtMs }
    }

    /// 대기실 목록 — 내 방 먼저, 그다음 최근에 연 방
    static func orderedRooms(_ rooms: [PartyRoomRow]) -> [PartyRoomRow] {
        rooms.sorted { a, b in
            if a.isMine != b.isMine { return a.isMine }
            let ta = a.createdAt.flatMap(ServerTime.ms) ?? 0
            let tb = b.createdAt.flatMap(ServerTime.ms) ?? 0
            return ta != tb ? ta > tb : a.id > b.id
        }
    }

    /// 서버 시각 − 폰 시각(ms) — 폰 시계가 틀려도 출발을 맞춘다
    static func clockOffset(serverNow: String, localNow: Int64) -> Int64 {
        guard let server = ServerTime.ms(serverNow) else { return 0 }
        return server - localNow
    }

    /// 출발 시각까지 남은 ms(서버 기준) — 출발 시각이 없으면 nil
    static func untilStart(_ state: PartyStateRow, localNow: Int64, offset: Int64) -> Int64? {
        guard let starts = state.startsAt.flatMap(ServerTime.ms) else { return nil }
        return starts - (localNow + offset)
    }

    /// 이 폰이 러닝을 켤 때인가 — 출발했고(카운트다운 · 달리는 중) 출발 시각이 지났다
    static func shouldLaunch(_ state: PartyStateRow, localNow: Int64, offset: Int64) -> Bool {
        guard state.status == "COUNTDOWN" || state.status == "RUNNING" else { return false }
        guard let left = untilStart(state, localNow: localNow, offset: offset) else { return state.status == "RUNNING" }
        return left <= 0
    }

    /// 출발한 지 2분 안인가 — 넘었으면 놓친 출발로 정리한다
    static func isFresh(_ state: PartyStateRow, localNow: Int64, offset: Int64) -> Bool {
        guard let left = untilStart(state, localNow: localNow, offset: offset) else { return true }
        return -left <= freshStartMs
    }

    /// 달리는 동안 알릴 내 상태(`crew_run_beat` 의 p_state)
    static func beatState(paused: Bool) -> String { paused ? "PAUSED" : "RUNNING" }

    /// 서버가 끝낸 크루 러닝을 이 폰도 멈출 때인가 — 끝난 상태이고 적립 끝 시각이 지났다(없으면 바로)
    static func serverEnded(_ live: CrewRunLiveRow, localNow: Int64) -> Bool {
        guard live.crewRun == true, live.state == "ENDED" else { return false }
        guard let until = live.rewardUntil.flatMap(ServerTime.ms) else { return true }
        return localNow >= until
    }

    /// 서버가 내 크루 러닝을 곧 끝낸다 — 끝난 상태이고 적립 끝 시각이 아직 앞이면 그 시각(폰 시각), 아니면 nil
    static func aloneUntil(_ live: CrewRunLiveRow, localNow: Int64) -> Int64? {
        guard live.crewRun == true, live.state == "ENDED", let until = live.rewardUntil.flatMap(ServerTime.ms), until > localNow else { return nil }
        return until
    }

    /// 번개 기본 제목(안드로이드 `flash_title_templates` — 문자열 배열은 `이름.번호` 키로 옮겨 온다)
    static func flashTitles() -> [String] {
        var titles: [String] = []
        for index in 0..<50 {
            let key = "flash_title_templates.\(index)"
            let text = L(key)
            if text == key || text.isEmpty { break }
            titles.append(text)
        }
        return titles
    }

    /// 크루 러닝 결과의 금액을 보여도 되나 — 서버가 확정한 뒤에만(확정 전 숫자 없음)
    static func showsReward(_ result: CrewRunResultRow) -> Bool {
        (result.settled ?? false) && result.reward?.total != nil
    }

    /// 출발한 뒤 명단에서 빠진 사람(나 빼고) — 두 상태 모두 카운트다운 · 달리는 중일 때만
    static func departures(before: PartyStateRow, now: PartyStateRow) -> [PartyMemberRow] {
        let started: Set<String> = ["COUNTDOWN", "RUNNING"]
        guard started.contains(before.status), started.contains(now.status) else { return [] }
        let stayed = Set(now.people.map(\.userId))
        return before.people.filter { !$0.me && !stayed.contains($0.userId) }
    }

    /// 서버 거절 글 → 앱 글 키(안드로이드 화면이 보이는 글)
    static func refusalKey(_ message: String) -> String {
        if message.contains("room_full") || message.contains("정원") { return "crew3_room_full" }
        if message.contains("room_started") || message.contains("room_closed") || message.contains("flash_lobby_closed") {
            return "crew3_room_gone"
        }
        if message.contains("crew_run_done_today") { return "crew5_create_failed_done" }
        if message.contains("room_options_invalid") { return "d26_create_invalid" }
        if message.contains("ready_timeout") { return "tv3_kicked_body" }
        if message.contains("course_changed") { return "tlf_course_changed" }
        return "crew5_lobby_failed"
    }
}
