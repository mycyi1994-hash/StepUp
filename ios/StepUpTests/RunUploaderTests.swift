import XCTest
@testable import StepUp

@MainActor
private final class FakeRunServer: RunServer {
    var currentOwner: String? = "u1"
    var recordAnswers: [ServerAnswer<SessionRecorded>] = []
    var overspeedAnswers: [ServerAnswer<Void>] = []
    var calls: [String] = []

    func recordSession(_ run: SavedRun) async -> ServerAnswer<SessionRecorded> {
        calls.append("record:\(run.startedAt)")
        return recordAnswers.isEmpty ? .retry("offline") : recordAnswers.removeFirst()
    }

    func reportOverspeedStop(_ stop: OverspeedStop) async -> ServerAnswer<Void> {
        calls.append("overspeed:\(stop.startedAt)")
        return overspeedAnswers.isEmpty ? .retry("offline") : overspeedAnswers.removeFirst()
    }
}

/// 러닝 올리기 차례 · 갈래 — 안드로이드 `ClaimRepository` · `OverspeedReporter` 와 같은 규칙
final class RunUploaderTests: XCTestCase {
    private var store: RunStore!

    override func setUp() {
        super.setUp()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("runs-\(UUID().uuidString)", isDirectory: true)
        store = RunStore(directory: dir)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: store.directory)
        super.tearDown()
    }

    private func run(_ startedAt: Int64, owner: String = "u1", steps: Int = 1_000) -> SavedRun {
        SavedRun(owner: owner, startedAt: startedAt, endedAt: startedAt + 600_000, steps: steps, durationSec: steps > 0 ? 600 : 0,
                 elapsedSec: 600, countedSteps: steps, distanceMeters: 700, track: "", mockLocation: false, sneakerId: 0,
                 localVerdict: .clean, overspeedStopped: false)
    }

    private let recorded = SessionRecorded(sessionId: 9, verdict: "CLEAN", pointsAwarded: 12.5, balance: 100,
                                           verdictReason: "", rewardLuck: 1.1)

    @MainActor func testSignedRunKeepsServerAmount() async {
        let server = FakeRunServer()
        server.recordAnswers = [.ok(recorded)]
        store.upsert(run(1))
        let pass = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(pass.signed, 1)
        let saved = store.run(startedAt: 1)
        XCTAssertEqual(saved?.upload, .signed)
        XCTAssertEqual(saved?.pointsAwarded, 12.5)
        XCTAssertEqual(saved?.serverSessionId, 9)
        XCTAssertFalse(saved?.needsUpload ?? true)
    }

    @MainActor func testOverspeedReportGoesFirstAndHoldsRunsWhenOffline() async {
        let server = FakeRunServer()
        store.upsert(run(1))
        store.addOverspeedStop(OverspeedStop(startedAt: 1, stoppedAt: 2, owner: "u1", sneakerId: 7))
        let pass = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertTrue(pass.heldByOverspeed)
        XCTAssertEqual(server.calls, ["overspeed:1"])
        XCTAssertEqual(store.overspeedStops().count, 1)

        server.overspeedAnswers = [.ok(())]
        server.recordAnswers = [.ok(recorded)]
        let second = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(second.signed, 1)
        XCTAssertEqual(server.calls, ["overspeed:1", "overspeed:1", "record:1"])
        XCTAssertTrue(store.overspeedStops().isEmpty)
    }

    @MainActor func testOverspeedRejectionIsDroppedUnlessFunctionMissing() async {
        let server = FakeRunServer()
        store.addOverspeedStop(OverspeedStop(startedAt: 1, stoppedAt: 2, owner: "u1", sneakerId: 0))
        store.addOverspeedStop(OverspeedStop(startedAt: 3, stoppedAt: 4, owner: "u1", sneakerId: 0))
        store.addOverspeedStop(OverspeedStop(startedAt: 5, stoppedAt: 6, owner: "other", sneakerId: 0))
        server.overspeedAnswers = [.rejected("너무 오래된 러닝"), .rejected("Could not find the function public.report_overspeed_stop")]
        await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(store.overspeedStops().map(\.startedAt), [3, 5])
    }

    @MainActor func testRejectedAndFutureEnd() async {
        let server = FakeRunServer()
        server.recordAnswers = [.rejected("너무 오래된 러닝입니다"), .rejected("종료 시각이 미래입니다")]
        store.upsert(run(1))
        store.upsert(run(2))
        let pass = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(pass.rejected, 1)
        XCTAssertEqual(pass.failed, 1)
        XCTAssertEqual(store.run(startedAt: 1)?.upload, .rejected)
        XCTAssertEqual(store.run(startedAt: 2)?.upload, .failed)
        XCTAssertTrue(store.run(startedAt: 2)?.needsUpload ?? false)
    }

    @MainActor func testTwoRetriesInARowStop() async {
        let server = FakeRunServer()
        for i in 1...4 { store.upsert(run(Int64(i))) }
        let pass = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(pass.failed, 2)
        XCTAssertEqual(server.calls, ["record:1", "record:2"])
    }

    @MainActor func testOnlyOwnersRunsAndOnlyRunsWithStepsOrTime() async {
        let server = FakeRunServer()
        server.recordAnswers = [.ok(recorded)]
        store.upsert(run(1, owner: "someone"))
        store.upsert(run(2, steps: 0))
        store.upsert(run(3))
        await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(server.calls, ["record:3"])
    }

    @MainActor func testUpdateRequiredStopsWithoutCountingAttempt() async {
        let server = FakeRunServer()
        server.recordAnswers = [.retry(ServerGate.updateReason)]
        store.upsert(run(1))
        await RunUploader(store: store, server: server).uploadPending()
        XCTAssertEqual(store.run(startedAt: 1)?.upload, .pending)
        XCTAssertEqual(store.run(startedAt: 1)?.uploadAttempts, 0)
    }

    @MainActor func testSignedOutDoesNothing() async {
        let server = FakeRunServer()
        server.currentOwner = nil
        store.upsert(run(1))
        let pass = await RunUploader(store: store, server: server).uploadPending()
        XCTAssertTrue(pass.signInRequired)
        XCTAssertTrue(server.calls.isEmpty)
    }

    func testRecordBodyMatchesAndroid() throws {
        var saved = run(1_700_000_000_123)
        saved.sneakerId = 42
        saved.track = "37.5,127.0,1700000000123"
        let body = SupabaseRunServer.recordBody(saved, withSneaker: true)
        XCTAssertEqual(body["p_started_at"] as? String, "2023-11-14T22:13:20.123Z")
        XCTAssertEqual(body["p_steps"] as? Int, 1_000)
        XCTAssertEqual(body["p_duration_sec"] as? Int64, 600)
        XCTAssertEqual(body["p_track"] as? String, "37.5,127.0,1700000000123")
        XCTAssertEqual(body["p_party_size"] as? Int, 1)
        XCTAssertEqual(body["p_mock_location"] as? Bool, false)
        XCTAssertEqual(body["p_sneaker"] as? Int64, 42)
        XCTAssertNil(SupabaseRunServer.recordBody(saved, withSneaker: false)["p_sneaker"])
        XCTAssertEqual(SupabaseRunServer.iso(0), "1970-01-01T00:00:00.000Z")
        XCTAssertTrue(SupabaseRunServer.missingFunction("Could not find the function public.record_session (PGRST202)"))
    }

    func testAnswerClassification() {
        func body(_ message: String) -> Data { Data("{\"message\":\"\(message)\",\"code\":\"22023\"}".utf8) }
        guard case .rejected = SupabaseService.answer(status: 400, body: body("x"), gate: nil) else { return XCTFail() }
        guard case .retry = SupabaseService.answer(status: 500, body: body("x"), gate: nil) else { return XCTFail() }
        guard case .retry = SupabaseService.answer(status: 401, body: body("x"), gate: nil) else { return XCTFail() }
        guard case .retry = SupabaseService.answer(status: 429, body: body("x"), gate: nil) else { return XCTFail() }
        guard case .retry(let reason) = SupabaseService.answer(status: 426, body: Data(), gate: .updateRequired) else { return XCTFail() }
        XCTAssertEqual(reason, ServerGate.updateReason)
    }

    func testRewardStatusNeverClaimsBeforeServer() {
        var saved = run(1)
        XCTAssertEqual(RunRewardStatus.of(saved, uploading: true, online: true, needsSignIn: false), .checking)
        XCTAssertEqual(RunRewardStatus.of(saved, uploading: false, online: false, needsSignIn: false), .waiting)
        saved.upload = .signed
        saved.pointsAwarded = 3
        XCTAssertEqual(RunRewardStatus.of(saved, uploading: false, online: true, needsSignIn: false), .confirmed(points: 3, reasons: []))
        var voided = run(2, steps: 0)
        voided.localVerdict = .void
        XCTAssertEqual(RunRewardStatus.of(voided, uploading: false, online: true, needsSignIn: false), .voided(mock: false))
        XCTAssertEqual(SupText.earned(12.44999), "12.4")
        XCTAssertEqual(SupText.earned(0.99999999), "1.0")
        XCTAssertEqual(SupText.earned(1234.56), "1,234.5")
    }
}
