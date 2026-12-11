import XCTest
@testable import StepUp

final class TogetherRulesTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func post(id: Int64, category: String = "FLASH", crew: String? = nil, meetAt: String?, capacity: Int = 0,
                      joinedCount: Int = 1, joined: Bool = false, mine: Bool = false) throws -> PostRow {
        var object: [String: Any] = [
            "id": id, "category": category, "title": "t\(id)", "created_at": "2026-12-02T00:00:00+00:00",
            "capacity": capacity, "joined_count": joinedCount, "joined": joined, "mine": mine,
        ]
        if let crew { object["crew_id"] = crew }
        if let meetAt { object["meet_at"] = meetAt }
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(PostRow.self, from: data)
    }

    // MARK: - 서버 시각

    func testServerTimeReadsPostgrestTimestamps() {
        // 2026-12-02T01:02:03Z = 1796173323 초
        XCTAssertEqual(ServerTime.ms("2026-12-02T01:02:03Z"), 1_796_173_323_000)
        XCTAssertEqual(ServerTime.ms("2026-12-02T01:02:03.456789+00:00"), 1_796_173_323_456)
        XCTAssertEqual(ServerTime.ms("2026-12-02T10:02:03.5+09:00"), 1_796_173_323_500)
        XCTAssertEqual(ServerTime.ms("2026-12-02T01:02:03"), 1_796_173_323_000)
        XCTAssertNil(ServerTime.ms("어제"))
        XCTAssertNil(ServerTime.ms(""))
    }

    // MARK: - 번개 목록(안드로이드 TogetherList.flashes)

    func testFlashesKeepUpcomingAndMyOpenLobbies() throws {
        let now = ServerTime.ms("2026-12-02T10:00:00Z")!
        let later = try post(id: 1, meetAt: "2026-12-02T11:00:00Z")
        let sooner = try post(id: 2, meetAt: "2026-12-02T10:30:00Z")
        let pastNotJoined = try post(id: 3, meetAt: "2026-12-02T09:50:00Z")
        let pastJoined = try post(id: 4, meetAt: "2026-12-02T09:50:00Z", joined: true)
        let tooOld = try post(id: 5, meetAt: "2026-12-02T08:30:00Z", mine: true)
        let full = try post(id: 6, meetAt: "2026-12-02T11:00:00Z", capacity: 2, joinedCount: 2)
        let fullJoined = try post(id: 7, meetAt: "2026-12-02T11:30:00Z", capacity: 2, joinedCount: 2, joined: true)
        let crewFlash = try post(id: 8, crew: "c1", meetAt: "2026-12-02T11:00:00Z")
        let free = try post(id: 9, category: "FREE", meetAt: nil)

        let list = TogetherRules.flashes([later, sooner, pastNotJoined, pastJoined, tooOld, full, fullJoined, crewFlash, free], now: now)
        XCTAssertEqual(list.map(\.id), [4, 2, 1, 7])
    }

    func testCommunityAndCrewPosts() throws {
        let a = try post(id: 1, category: "FREE", meetAt: nil)
        let b = try post(id: 2, category: "FREE", crew: "c1", meetAt: nil)
        let c = try post(id: 3, meetAt: nil)
        XCTAssertEqual(TogetherRules.communityPosts([a, b, c]).map(\.id), [1])
        XCTAssertEqual(TogetherRules.crewPosts([a, b, c], crewId: "c1").map(\.id), [2])
    }

    // MARK: - 출발

    private func state(status: String, startsAt: String?, serverNow: String) throws -> PartyStateRow {
        var object: [String: Any] = ["id": 9, "status": status, "server_now": serverNow, "members": []]
        if let startsAt { object["starts_at"] = startsAt }
        return try JSONDecoder().decode(PartyStateRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    func testLaunchFollowsServerClockNotPhoneClock() throws {
        // 폰 시계가 서버보다 10초 늦다
        let serverNow = "2026-12-02T10:00:00Z"
        let phone = ServerTime.ms(serverNow)! - 10_000
        let offset = TogetherRules.clockOffset(serverNow: serverNow, localNow: phone)
        XCTAssertEqual(offset, 10_000)
        let countdown = try state(status: "COUNTDOWN", startsAt: "2026-12-02T10:00:04Z", serverNow: serverNow)
        XCTAssertEqual(TogetherRules.untilStart(countdown, localNow: phone, offset: offset), 4_000)
        XCTAssertFalse(TogetherRules.shouldLaunch(countdown, localNow: phone, offset: offset))
        XCTAssertTrue(TogetherRules.shouldLaunch(countdown, localNow: phone + 4_000, offset: offset))
        let lobby = try state(status: "LOBBY", startsAt: nil, serverNow: serverNow)
        XCTAssertFalse(TogetherRules.shouldLaunch(lobby, localNow: phone + 60_000, offset: offset))
    }

    func testStartIsFreshForTwoMinutes() throws {
        let running = try state(status: "RUNNING", startsAt: "2026-12-02T10:00:00Z", serverNow: "2026-12-02T10:00:00Z")
        let start = ServerTime.ms("2026-12-02T10:00:00Z")!
        XCTAssertTrue(TogetherRules.isFresh(running, localNow: start + 120_000, offset: 0))
        XCTAssertFalse(TogetherRules.isFresh(running, localNow: start + 120_001, offset: 0))
    }

    // MARK: - 크루 러닝

    func testServerEndedWaitsForRewardUntil() throws {
        let live = try decode(CrewRunLiveRow.self, """
        {"crew_run": true, "state": "ENDED", "reward_until": "2026-12-02T10:01:00Z"}
        """)
        let until = ServerTime.ms("2026-12-02T10:01:00Z")!
        XCTAssertFalse(TogetherRules.serverEnded(live, localNow: until - 1))
        XCTAssertTrue(TogetherRules.serverEnded(live, localNow: until))
        let running = try decode(CrewRunLiveRow.self, #"{"crew_run": true, "state": "RUNNING"}"#)
        XCTAssertFalse(TogetherRules.serverEnded(running, localNow: until))
        XCTAssertEqual(TogetherRules.beatState(paused: true), "PAUSED")
        XCTAssertEqual(TogetherRules.beatState(paused: false), "RUNNING")
    }

    func testCrewResultShowsRewardOnlyWhenSettled() throws {
        let pending = try decode(CrewRunResultRow.self, #"{"settled": false, "reward": {"total": 12.5}}"#)
        XCTAssertFalse(TogetherRules.showsReward(pending))
        let settled = try decode(CrewRunResultRow.self, #"{"settled": true, "reward": {"total": 12.5}, "participants": 3}"#)
        XCTAssertTrue(TogetherRules.showsReward(settled))
    }

    func testRefusalKeys() {
        XCTAssertEqual(TogetherRules.refusalKey("room_full 23514"), "crew3_room_full")
        XCTAssertEqual(TogetherRules.refusalKey("room_started 이미 출발한 대기실입니다"), "crew3_room_gone")
        XCTAssertEqual(TogetherRules.refusalKey("crew_run_done_today"), "crew5_create_failed_done")
        XCTAssertEqual(TogetherRules.refusalKey("ready_timeout"), "tv3_kicked_body")
        XCTAssertEqual(TogetherRules.refusalKey("무엇이든"), "crew5_lobby_failed")
    }

    func testRoomsMineFirstThenNewest() throws {
        let rooms = try decode([PartyRoomRow].self, """
        [{"id": 1, "created_at": "2026-12-02T09:00:00Z"},
         {"id": 2, "created_at": "2026-12-02T10:00:00Z"},
         {"id": 3, "created_at": "2026-12-02T08:00:00Z", "mine": true}]
        """)
        XCTAssertEqual(TogetherRules.orderedRooms(rooms).map(\.id), [3, 2, 1])
    }

    // MARK: - 러닝에 적는 모임

    func testGroupRunSendsPartySizeAndCrewTag() {
        var run = SavedRun(owner: "u1", startedAt: 1_000, endedAt: 61_000, steps: 100, durationSec: 60, elapsedSec: 60,
                           countedSteps: 100, distanceMeters: 100, track: "", mockLocation: false, sneakerId: 0,
                           localVerdict: .clean, overspeedStopped: false)
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: false)["p_party_size"] as? Int, 1)
        run.group = RunGroupTag(kind: .crew, partyId: 5, crewId: "c1", flashPostId: 0, partySize: 4, title: "크루")
        XCTAssertEqual(SupabaseRunServer.recordBody(run, withSneaker: false)["p_party_size"] as? Int, 4)
        let tag = SupabaseRunServer.tagCrewBody(run, crewId: "c1")
        XCTAssertEqual(tag["p_crew"] as? String, "c1")
        XCTAssertEqual(tag["p_started_at"] as? String, "1970-01-01T00:00:01.000Z")
    }

    func testCheckpointWithoutGroupStillDecodes() throws {
        let engine = RunEngine(startedAt: 1_000)
        let old = RunCheckpoint(owner: "u1", savedAt: 2_000, engine: engine)
        var data = try JSONEncoder().encode(old)
        // 예전 저장본(group 칸 없음)도 읽힌다
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "group")
        data = try JSONSerialization.data(withJSONObject: object)
        let read = try JSONDecoder().decode(RunCheckpoint.self, from: data)
        XCTAssertNil(read.group)
    }
}
