import XCTest
@testable import StepUp

final class TogetherCrewTests: XCTestCase {
    // MARK: - 코스

    func testTrackTextMatchesServerPattern() {
        let course = RoomCourse.drawn(name: "  내가   그린 코스 ", points: [
            GeoPoint(lat: 37.5, lng: 127.0000004),
            GeoPoint(lat: -37.1234565, lng: 126.98),
        ])
        XCTAssertEqual(course.name, "내가 그린 코스")
        XCTAssertEqual(course.encodedTrack, "37.5,127;-37.123457,126.98")
        let pattern = #"^-?[0-9]+(\.[0-9]+)?,-?[0-9]+(\.[0-9]+)?(;-?[0-9]+(\.[0-9]+)?,-?[0-9]+(\.[0-9]+)?)+$"#
        XCTAssertNotNil(course.encodedTrack.range(of: pattern, options: .regularExpression))
        XCTAssertEqual(CourseRules.plain(0), "0")
        XCTAssertEqual(CourseRules.plain(-0.0000001), "0")
    }

    func testDrawnCourseLimits() {
        let a = GeoPoint(lat: 37.5, lng: 127.0)
        let b = GeoPoint(lat: 37.51, lng: 127.0)
        XCTAssertFalse(CourseRules.drawnUsable([a]))
        XCTAssertFalse(CourseRules.drawnUsable([a, a]))
        XCTAssertTrue(CourseRules.drawnUsable([a, b]))
        XCTAssertFalse(CourseRules.drawnUsable([a, GeoPoint(lat: 38.5, lng: 127.0)]))
        XCTAssertEqual(CourseRules.pathKm([a, b]), 1.11, accuracy: 0.01)
    }

    func testFitKeepsEndsAndLimit() {
        let points = (0..<5_000).map { GeoPoint(lat: 37 + Double($0) * 1e-5, lng: 127) }
        let fit = CourseRules.fit(points)
        XCTAssertEqual(fit.count, CourseRules.trackMaxPoints)
        XCTAssertEqual(fit.first, points.first)
        XCTAssertEqual(fit.last, points.last)
        XCTAssertEqual(CourseRules.decode("37.5,127;bad;91,0;37.6,127.1").count, 2)
    }

    // MARK: - 크루 만들기

    func testCrewNameAndColor() {
        XCTAssertFalse(CrewMakeRules.nameOk("   "))
        XCTAssertTrue(CrewMakeRules.nameOk("새벽 러너"))
        XCTAssertFalse(CrewMakeRules.nameOk(String(repeating: "가", count: 41)))
        XCTAssertEqual(CrewMakeRules.bg(5, id: "x"), 1)
        XCTAssertEqual(CrewMakeRules.bg(-1, id: "x"), 3)
        XCTAssertEqual(CrewMakeRules.bg(nil, id: "abc"), CrewMakeRules.bg(nil, id: "abc"))
        XCTAssertTrue((0..<4).contains(CrewMakeRules.bg(nil, id: "abc")))
    }

    // MARK: - 채팅

    private func message(_ id: Int64, seq: Int64, state: String = "VISIBLE", body: String = "hi") throws -> ChatMessageRow {
        let json = #"{"id": \#(id), "seq": \#(seq), "kind": "TEXT", "state": "\#(state)", "body": "\#(body)", "created_at": "2026-12-02T01:00:00+00:00"}"#
        return try JSONDecoder().decode(ChatMessageRow.self, from: Data(json.utf8))
    }

    func testChatMergeReplacesAndOrders() throws {
        let old = [try message(1, seq: 1), try message(2, seq: 2)]
        let merged = ChatRules.merge(old, [try message(2, seq: 2, state: "DELETED"), try message(3, seq: 3)], reset: false)
        XCTAssertEqual(merged.map(\.id), [1, 2, 3])
        XCTAssertEqual(ChatRules.stateKey(merged[1]), "chat_deleted")
        XCTAssertNil(ChatRules.stateKey(merged[0]))
        XCTAssertEqual(ChatRules.merge(old, [try message(9, seq: 9)], reset: true).map(\.id), [9])
    }

    func testChatSyncDecodes() throws {
        let json = #"{"room": {"crew_id": "c"}, "messages": [{"id": 4, "seq": 4, "kind": "SYSTEM", "event": "MEMBER_LEFT", "event_name": "민지"}], "reset": true, "last_rev": 12}"#
        let row = try JSONDecoder().decode(ChatSyncRow.self, from: Data(json.utf8))
        XCTAssertEqual(row.lastRev, 12)
        XCTAssertEqual(row.messages?.first?.isEvent, true)
        XCTAssertNotNil(ChatRules.eventLine(try XCTUnwrap(row.messages?.first)))
    }

    func testPhotoEncoderStaysUnderLimit() {
        let size = CGSize(width: 1600, height: 2000)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            for i in 0..<200 {
                UIColor(hue: CGFloat(i) / 200, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                context.fill(CGRect(x: CGFloat(i * 8), y: CGFloat(i * 10), width: 40, height: 40))
            }
        }
        let text = ChatPhotoEncoder.base64(image)
        XCTAssertNotNil(text)
        XCTAssertLessThanOrEqual(text?.count ?? .max, ChatRules.photoMaxBase64)
        XCTAssertTrue(text?.hasPrefix("/9j/") ?? false)
    }

    // MARK: - 혼자 남음 · 번개 제목 · 크루 적기

    func testAloneUntilOnlyBeforeRewardEnd() throws {
        let live = try JSONDecoder().decode(CrewRunLiveRow.self, from: Data(#"{"crew_run": true, "state": "ENDED", "reward_until": "2026-12-02T10:01:00Z"}"#.utf8))
        let until = try XCTUnwrap(ServerTime.ms("2026-12-02T10:01:00Z"))
        XCTAssertEqual(TogetherRules.aloneUntil(live, localNow: until - 60_000), until)
        XCTAssertNil(TogetherRules.aloneUntil(live, localNow: until))
    }

    func testFlashTitlesComeFromArray() {
        let titles = TogetherRules.flashTitles()
        XCTAssertEqual(titles.count, 10)
        XCTAssertFalse(titles.contains { $0.hasPrefix("flash_title_templates") })
    }

    func testCrewTagWaitsForSignedCrewRun() {
        var run = SavedRun(owner: "u1", startedAt: 1_000, endedAt: 61_000, steps: 100, durationSec: 60, elapsedSec: 60,
                           countedSteps: 100, distanceMeters: 100, track: "", mockLocation: false, sneakerId: 0,
                           localVerdict: .clean, overspeedStopped: false)
        run.group = RunGroupTag(kind: .crew, partyId: 5, crewId: "c1", flashPostId: 0, partySize: 3, title: "크루")
        XCTAssertFalse(run.needsCrewTag)
        run.upload = .signed
        XCTAssertTrue(run.needsCrewTag)
        run.crewTagged = true
        XCTAssertFalse(run.needsCrewTag)
        run.crewTagged = nil
        run.group?.crewId = ""
        XCTAssertFalse(run.needsCrewTag)
    }
}

final class TogetherDepartureTests: XCTestCase {
    private func state(_ status: String, _ ids: [String]) throws -> PartyStateRow {
        let members: [[String: Any]] = ids.map { ["user_id": $0, "name": "n\($0)", "is_me": $0 == "me"] }
        let object: [String: Any] = ["id": 1, "status": status, "server_now": "2026-12-02T10:00:00Z", "members": members]
        return try JSONDecoder().decode(PartyStateRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    func testDeparturesOnlyAfterStart() throws {
        let lobby = try state("LOBBY", ["me", "a", "b"])
        let running = try state("RUNNING", ["me", "a"])
        XCTAssertTrue(TogetherRules.departures(before: lobby, now: running).isEmpty)
        let countdown = try state("COUNTDOWN", ["me", "a", "b"])
        XCTAssertEqual(TogetherRules.departures(before: countdown, now: running).map(\.userId), ["b"])
        XCTAssertTrue(TogetherRules.departures(before: countdown, now: try state("RUNNING", ["a", "b"])).isEmpty)
    }
}
