import XCTest
@testable import StepUp

/// 안드로이드 `RunCourseTest` · `DemoCoursesTest` 와 같은 값
final class RunCourseTests: XCTestCase {
    private func course(id: Int64 = 1, km: Double = 5, mine: Bool = false, points: [GeoPoint] = []) -> RunCourse {
        RunCourse(id: id, name: "c", area: "a", distanceKm: km, elevationM: 0, points: points, author: "", mine: mine,
                  shared: true, likes: 0, liked: false, runCount: 0, createdAt: 0)
    }

    func testEncodeDecodeRoundTrip() {
        let points = [GeoPoint(lat: 37.5444, lng: 127.0374), GeoPoint(lat: 37.5, lng: 127.0)]
        let raw = RunCourse.encode(points)
        XCTAssertEqual(raw, "37.5444,127.0374;37.5,127.0")
        XCTAssertEqual(RunCourse.decode(raw), points)
        // 깨진 조각은 건너뛴다
        XCTAssertEqual(RunCourse.decode("1,2;x,3;4,5,6;7,8"), [GeoPoint(lat: 1, lng: 2), GeoPoint(lat: 7, lng: 8)])
    }

    func testRewards() {
        XCTAssertEqual(CourseRewards.forDistance(3.5), 3.5)
        XCTAssertEqual(CourseRewards.forDistance(50), 42)
        XCTAssertEqual(CourseRewards.forDistance(-1), 0)
        // 서버 보상 — 게시판의 남이 만든 코스만, km 를 버린 값
        XCTAssertEqual(course(id: RunCourse.serverIdBase + 3, km: 5.9).serverReward, 5)
        XCTAssertEqual(course(id: RunCourse.serverIdBase + 3, km: 45).serverReward, 42)
        XCTAssertEqual(course(id: RunCourse.serverIdBase + 3, km: 5.9, mine: true).serverReward, 0)
        XCTAssertEqual(course(id: 7, km: 5.9).serverReward, 0)
    }

    func testFinishAndOffCourse() {
        XCTAssertTrue(RunCourseRules.finished(sessionKm: 4.9, courseKm: 5))
        XCTAssertFalse(RunCourseRules.finished(sessionKm: 4.89, courseKm: 5))
        let path = [GeoPoint(lat: 37.5, lng: 127.0), GeoPoint(lat: 37.5, lng: 127.01)]
        // 선 위 50m 북쪽은 이탈 아님, 70m 는 이탈
        let near = GeoPoint(lat: 37.5 + 50 / 111_195.0, lng: 127.005)
        let far = GeoPoint(lat: 37.5 + 70 / 111_195.0, lng: 127.005)
        XCTAssertEqual(RunCourseGeo.distanceToPathMeters(near, path), 50, accuracy: 0.5)
        XCTAssertFalse(RunCourseRules.offCourse(here: near, accurate: true, course: path))
        XCTAssertTrue(RunCourseRules.offCourse(here: far, accurate: true, course: path))
        // 흐린 위치로는 보지 않는다
        XCTAssertFalse(RunCourseRules.offCourse(here: far, accurate: false, course: path))
        XCTAssertEqual(RunCourseGeo.distanceToPathMeters(near, []), .infinity)
        XCTAssertEqual(RunCourseRules.offCourseMs, 15_000)
    }

    func testTrackSimplifyCoarse() {
        let a = GeoPoint(lat: 37.5, lng: 127.0)
        let b = GeoPoint(lat: 37.5 + 5 / 111_195.0, lng: 127.0)
        let c = GeoPoint(lat: 37.5 + 30 / 111_195.0, lng: 127.0)
        XCTAssertEqual(RunCourseGeo.trackDistanceKm([a, c]), 0.03, accuracy: 0.0005)
        XCTAssertEqual(RunCourseGeo.simplify([a, b, c]), [a, c])
        XCTAssertEqual(RunCourseGeo.simplify([a, b]).count, 2)
        let coarse = RunCourseGeo.coarse(GeoPoint(lat: 37.545, lng: 127.0349))
        XCTAssertEqual(coarse.lat, 37.55, accuracy: 1e-9)
        XCTAssertEqual(coarse.lng, 127.03, accuracy: 1e-9)
        XCTAssertTrue(course(points: [a, c]).startsNear(c))
        XCTAssertFalse(course(points: [GeoPoint(lat: 37.6, lng: 127.0), c]).startsNear(a))
        let normalized = RunCourseGeo.normalizedTrack([a, c])
        XCTAssertEqual(normalized.count, 2)
        XCTAssertEqual(normalized[0].1, 1, accuracy: 1e-9)
        XCTAssertEqual(normalized[1].1, 0, accuracy: 1e-9)
    }

    func testDemoCoursesStayInsideParks() {
        XCTAssertEqual(DemoCourses.parks.count, 5)
        for park in DemoCourses.parks {
            let track = park.track()
            XCTAssertGreaterThan(track.count, 20, park.name)
            XCTAssertEqual(track.first, track.last, park.name)
            for point in track { XCTAssertTrue(park.contains(point), park.name) }
            XCTAssertGreaterThan(RunCourseGeo.trackDistanceKm(track), 0.5, park.name)
        }
    }

    func testBoardSort() {
        var a = course(id: 1, km: 3)
        a.likes = 2
        var b = course(id: 2, km: 1)
        b.likes = 5
        let c = course(id: 3, km: 2)
        XCTAssertEqual(CourseHubRules.sorted([a, b, c], sort: 0, here: nil).map(\.id), [2, 1, 3])
        XCTAssertEqual(CourseHubRules.sorted([a, b, c], sort: 2, here: nil).map(\.id), [2, 3, 1])
        // 내 자리를 모르면 가까운 순도 좋아요 순
        XCTAssertEqual(CourseHubRules.sorted([a, b, c], sort: 1, here: nil).map(\.id), [2, 1, 3])
        XCTAssertEqual(CourseHubRules.duration(65), "1:05")
        XCTAssertEqual(CourseHubRules.duration(3725), "1:02:05")
    }

    func testSubmitBodyAndPendingFlag() {
        let body = CourseAPI.submitBody(courseTrack: "1.0,2.0;3.0,4.0", startedAt: 0)
        XCTAssertEqual(body["p_course_track"] as? String, "1.0,2.0;3.0,4.0")
        XCTAssertEqual(body["p_started_at"] as? String, "1970-01-01T00:00:00.000Z")
        var run = SavedRun(owner: "u", startedAt: 1, endedAt: 2, steps: 1, durationSec: 1, elapsedSec: 1, countedSteps: 1,
                           distanceMeters: 0, track: "", mockLocation: false, sneakerId: 0, localVerdict: .clean, overspeedStopped: false)
        run.courseTrack = "1.0,2.0;3.0,4.0"
        XCTAssertFalse(run.needsCourseSubmit)
        run.upload = .signed
        XCTAssertTrue(run.needsCourseSubmit)
        run.courseSubmitted = true
        XCTAssertFalse(run.needsCourseSubmit)
    }

    @MainActor
    func testStoreSeedsSelectsAndRecords() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("courses-\(UUID().uuidString)")
        let defaults = UserDefaults(suiteName: "courses-\(UUID().uuidString)") ?? .standard
        let store = CourseStore(api: nil, directory: dir, defaults: defaults)
        XCTAssertEqual(store.courses.count, 5)
        XCTAssertTrue(store.courses.allSatisfy { $0.author == DemoCourses.author && $0.shared && !$0.mine })
        let first = store.courses[0]
        store.toggleSelect(first.id)
        XCTAssertEqual(store.selected?.id, first.id)
        XCTAssertNotNil(store.finishedCourse(sessionKm: first.distanceKm))
        XCTAssertNil(store.finishedCourse(sessionKm: first.distanceKm * 0.9))
        store.toggleSelect(first.id)
        XCTAssertNil(store.selected)
        store.toggleSelect(first.id)
        store.beginRecording()
        XCTAssertTrue(store.recording)
        XCTAssertNil(store.selected)
        let track = (0..<40).map { GeoPoint(lat: 37.5 + Double($0) * 20 / 111_195.0, lng: 127.0) }
        let id = await store.saveRecorded(name: "내 코스", area: "", track: track, shared: false)
        XCTAssertNotNil(id)
        XCTAssertFalse(store.recording)
        XCTAssertTrue(store.courses.contains { $0.mine && $0.name == "내 코스" })
        // 같은 파일로 다시 열면 다시 심지 않는다
        let again = CourseStore(api: nil, directory: dir, defaults: defaults)
        XCTAssertEqual(again.courses.count, 6)
    }
}
