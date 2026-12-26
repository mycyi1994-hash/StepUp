import XCTest
@testable import StepUp

/// 크루 · 번개 달리는 중 규칙 — 안드로이드 `RunV3.kt`(kmShort · trackLabel · placeRunners · clampOrCenter) · WalkScreen `runV3Prep` 과 같은 값
final class RunGroupLiveTests: XCTestCase {
    private func state(_ object: [String: Any]) throws -> PartyStateRow {
        try JSONDecoder().decode(PartyStateRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func member(_ id: String, me: Bool = false, km: Double? = nil, goal: Int? = nil, lat: Double? = nil) -> [String: Any] {
        var row: [String: Any] = ["user_id": id, "name": id, "is_me": me]
        if let km { row["km"] = km }
        if let goal { row["goal_km"] = goal }
        if let lat { row["lat"] = lat; row["lng"] = 127.0 }
        return row
    }

    func testKmText() {
        XCTAssertEqual(RunV3Text.kmShort(5), "5")
        XCTAssertEqual(RunV3Text.kmShort(3.2), "3.2")
        XCTAssertEqual(RunV3Text.kmShort(2.98), "3")
        XCTAssertEqual(RunV3Text.km(0.44, short: true), "0.4")
        XCTAssertEqual(RunV3Text.km(2.05), "2.05")
    }

    func testClampOrCenter() {
        XCTAssertEqual(RunV3TrackMetrics.clampOrCenter(5, 10, 20), 10)
        XCTAssertEqual(RunV3TrackMetrics.clampOrCenter(30, 10, 20), 20)
        // 범위가 뒤집히면 가운데
        XCTAssertEqual(RunV3TrackMetrics.clampOrCenter(30, 20, 10), 15)
    }

    func testPlacementUsesSecondRowWhenCrowded() {
        let runners: [(RunV3Runner, CGFloat)] = [
            (RunV3Runner(id: "a", name: "a", km: 1, goalKm: 5), 0.2),
            (RunV3Runner(id: "b", name: "b", km: 1, goalKm: 5), 0.21),
            (RunV3Runner(id: "c", name: "c", km: 2.5, goalKm: 5), 0.5),
        ]
        let placed = RunV3Placement.place(runners, labels: [:], meF: 0.9, meLabel: "나", width: { _ in 80 }, barW: 300)
        XCTAssertEqual(placed.count, 3)
        XCTAssertEqual(placed.first { $0.runner.id == "a" }?.row, 0)
        XCTAssertEqual(placed.first { $0.runner.id == "b" }?.row, 1)
        // 두 줄이 다 차면 위 줄에서 내 얼굴 옆으로 민다: 270 − (33 + 40 + 6) = 191 → 150 에서 +41
        let c = placed.first { $0.runner.id == "c" }
        XCTAssertEqual(c?.row, 1)
        XCTAssertEqual(c?.dx ?? 0, 41, accuracy: 1e-9)
    }

    func testFlashTrackUsesOwnGoals() throws {
        let tag = RunGroupTag(kind: .flash, partyId: 9, crewId: "", flashPostId: 1, partySize: 2, title: "번개")
        let row = try state(["id": 9, "status": "RUNNING", "server_now": "2026-12-02T00:00:00Z",
                             "members": [member("me", me: true, km: 2, goal: 5), member("o", km: 0.4, goal: 3)]])
        let ui = RunV3GroupPrep.ui(group: tag, linked: true, state: row, myKm: 2.05, runGoalKm: 7, pool: nil)
        XCTAssertEqual(ui.mode, .flash)
        XCTAssertNil(ui.pool)
        guard case let .goals(runners, ownGoals, shared) = ui.track else { return XCTFail("goals") }
        XCTAssertTrue(ownGoals)
        XCTAssertNil(shared)
        XCTAssertEqual(runners.first { $0.me }?.goalKm, 5)
        XCTAssertEqual(runners.first { !$0.me }?.goalKm, 3)
        XCTAssertEqual(ui.lockGoal, RunV3LockGoal(km: 2.05, goal: 5))
        XCTAssertEqual(RunV3GroupPrep.arrivalGoal(mode: .flash, state: row), 5)
    }

    func testCrewMeetPacksWithCourse() throws {
        let tag = RunGroupTag(kind: .crew, partyId: 8, crewId: "c", flashPostId: 0, partySize: 4, title: "퇴근런 크루")
        let row = try state(["id": 8, "status": "RUNNING", "server_now": "2026-12-02T00:00:00Z", "run_mode": "TOGETHER", "course_km": 3.2,
                             "members": [member("me", me: true, km: 2), member("o", km: 2, lat: 37.5)]])
        let pool = try JSONDecoder().decode(CrewPoolRow.self, from: Data(#"{"total":1240,"remaining":612.4}"#.utf8))
        let ui = RunV3GroupPrep.ui(group: tag, linked: true, state: row, myKm: 2.05, runGoalKm: 5, pool: pool)
        XCTAssertEqual(ui.mode, .crewMeet)
        guard case let .pack(count, _, course, others) = ui.track else { return XCTFail("pack") }
        XCTAssertEqual(count, 4) // 출발 인원이 더 크면 그 수
        XCTAssertEqual(course, 3.2)
        XCTAssertEqual(others.count, 1)
        XCTAssertEqual(ui.pool ?? 0, 612.4 / 1240, accuracy: 1e-9)
        XCTAssertFalse(ui.poolEmpty)
        XCTAssertEqual(RunV3GroupPrep.peers(linked: true, state: row).count, 1)
        XCTAssertEqual(RunV3GroupPrep.peers(linked: false, state: row).count, 0)
    }

    func testCrewRemoteWhenUnlinkedHidesModeAndPeople() throws {
        let tag = RunGroupTag(kind: .crew, partyId: 8, crewId: "c", flashPostId: 0, partySize: 3, title: "퇴근런 크루")
        let ui = RunV3GroupPrep.ui(group: tag, linked: false, state: nil, myKm: 1, runGoalKm: 5, pool: nil)
        XCTAssertEqual(ui.mode, .crewRemote)
        XCTAssertFalse(ui.crewModeKnown)
        guard case let .goals(runners, ownGoals, shared) = ui.track else { return XCTFail("goals") }
        XCTAssertEqual(runners.count, 1)
        XCTAssertFalse(ownGoals)
        XCTAssertEqual(shared, 5)
    }

    func testPoolEmpty() throws {
        let empty = try JSONDecoder().decode(CrewPoolRow.self, from: Data(#"{"total":1240,"remaining":0}"#.utf8))
        XCTAssertTrue(RunV3GroupPrep.poolEmpty(empty))
        XCTAssertEqual(RunV3GroupPrep.poolFraction(empty), 0)
        XCTAssertFalse(RunV3GroupPrep.poolEmpty(nil))
        XCTAssertNil(RunV3GroupPrep.poolFraction(nil))
    }

    /// 색종이 자리 — 자바 `java.util.Random(7).nextFloat()` 와 같은 수
    func testSeededMatchesJavaRandom() {
        var rnd = RunV3Seeded(seed: 7)
        XCTAssertEqual(rnd.next(), 0.7306990, accuracy: 1e-6)
        XCTAssertEqual(rnd.next(), 0.6385376, accuracy: 1e-6)
    }
}
