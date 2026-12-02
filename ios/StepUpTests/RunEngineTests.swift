import XCTest
@testable import StepUp

/// 러닝 상태 기계 — 시간 · 일시정지 · 걸음 · 위치 거르기 · 과속 · 멈춤 · 끝내기
final class RunEngineTests: XCTestCase {
    private let t0: Int64 = 1_700_000_000_000
    /// 위도 1e-5 도 ≈ 1.11m
    private let degPerMeter = 1.0 / 111_195.0

    private func fix(_ metersNorth: Double, at seconds: Double, accuracy: Double? = 5) -> LocationFix {
        LocationFix(lat: 37.5 + metersNorth * degPerMeter, lng: 127.0, accuracyM: accuracy, at: t0 + Int64(seconds * 1000))
    }

    func testElapsedExcludesPause() {
        var engine = RunEngine(startedAt: t0)
        XCTAssertEqual(engine.elapsedSec(now: t0 + 10_000), 10)
        engine.pause(now: t0 + 10_000)
        XCTAssertEqual(engine.elapsedSec(now: t0 + 70_000), 10)
        engine.resume(now: t0 + 70_000)
        XCTAssertEqual(engine.elapsedSec(now: t0 + 75_500), 15)
        // 두 번 멈춰도 한 번
        engine.pause(now: t0 + 80_000)
        engine.pause(now: t0 + 90_000)
        XCTAssertEqual(engine.elapsedSec(now: t0 + 100_000), 20)
    }

    func testStepsDuringPauseAreNotCounted() {
        var engine = RunEngine(startedAt: t0)
        engine.onPedometer(total: 100, now: t0 + 60_000)
        engine.pause(now: t0 + 60_000)
        engine.onPedometer(total: 150, now: t0 + 70_000)
        engine.resume(now: t0 + 80_000)
        engine.onPedometer(total: 200, now: t0 + 90_000)
        XCTAssertEqual(engine.steps, 150)
        // 센서를 새로 켜면 누적이 0 부터
        engine.resetPedometer()
        engine.onPedometer(total: 10, now: t0 + 95_000)
        XCTAssertEqual(engine.steps, 160)
    }

    func testRunningAddsDistanceJitterDoesNot() {
        var engine = RunEngine(startedAt: t0)
        // 3m/s 로 60초 — 2.5초마다 위치
        var second = 0.0
        while second <= 60 {
            engine.onFix(fix(second * 3, at: second))
            second += 2.5
        }
        XCTAssertEqual(engine.gpsKm, 0.18, accuracy: 0.002)
        XCTAssertEqual(engine.flaggedSegments, 0)
        XCTAssertTrue(engine.gpsFix)
        let before = engine.gpsKm
        // 제자리 와이파이 떨림(오차 30m 안에서 ±20m) — 거리가 늘지 않는다
        for i in 0..<20 {
            engine.onFix(fix(180 + (i % 2 == 0 ? 20 : -20), at: 62.5 + Double(i) * 2.5, accuracy: 30))
        }
        XCTAssertEqual(engine.gpsKm, before, accuracy: 1e-9)
    }

    func testBlurryFixesOnlyMoveTheDot() {
        var engine = RunEngine(startedAt: t0)
        engine.onFix(fix(0, at: 0, accuracy: 400))
        XCTAssertTrue(engine.track.isEmpty)
        XCTAssertFalse(engine.gpsFix)
        XCTAssertNotNil(engine.here)
    }

    func testOutOfOrderFixIsDropped() {
        var engine = RunEngine(startedAt: t0)
        engine.onFix(fix(0, at: 10))
        engine.onFix(fix(30, at: 20))
        let km = engine.gpsKm
        engine.onFix(fix(60, at: 15))
        XCTAssertEqual(engine.gpsKm, km)
    }

    func testOverspeedStopsAfter30SecondsOfDriving() {
        var engine = RunEngine(startedAt: t0)
        engine.onFix(fix(0, at: 0))
        // 15m/s(54km/h) — 차
        var stop = false
        var second = 2.5
        while second <= 40 && !stop {
            stop = engine.onFix(fix(second * 15, at: second))
            if !stop { second += 2.5 }
        }
        XCTAssertTrue(stop)
        XCTAssertEqual(second, 32.5, accuracy: 0.01)
        XCTAssertEqual(engine.gpsKm, 0)
        XCTAssertNotNil(engine.liveOverspeed(now: t0 + 32_500))
    }

    func testSlowingDownClearsTheWarning() {
        var engine = RunEngine(startedAt: t0)
        engine.onFix(fix(0, at: 0))
        engine.onFix(fix(40, at: 2.5)) // 57km/h
        XCTAssertNotNil(engine.overspeed)
        engine.onFix(fix(52, at: 5)) // 사람 속도(12m · 3초)
        XCTAssertNil(engine.overspeed)
    }

    func testStill() {
        var engine = RunEngine(startedAt: t0)
        XCTAssertFalse(engine.isStill(now: t0 + 29_999))
        XCTAssertTrue(engine.isStill(now: t0 + 30_000))
        engine.onPedometer(total: 5, now: t0 + 30_000)
        XCTAssertFalse(engine.isStill(now: t0 + 40_000))
        engine.pause(now: t0 + 40_000)
        XCTAssertFalse(engine.isStill(now: t0 + 200_000))
    }

    func testSimulatedLocationMarksMockAndVoids() {
        var engine = RunEngine(startedAt: t0)
        var simulated = fix(0, at: 1)
        simulated.simulated = true
        engine.onFix(simulated)
        engine.onPedometer(total: 500, now: t0 + 300_000)
        let run = engine.finish(now: t0 + 300_000, owner: "u1")
        XCTAssertTrue(run.mockLocation)
        XCTAssertEqual(run.localVerdict, .void)
        // 가짜 위치 러닝은 실제 걸음 · 시간으로 올린다(서버도 무효로 센다)
        XCTAssertEqual(run.steps, 500)
        XCTAssertEqual(run.durationSec, 300)
        XCTAssertEqual(run.distanceMeters, 0)
        XCTAssertTrue(run.needsUpload)
    }

    func testCadenceVoidIsNotUploaded() {
        var engine = RunEngine(startedAt: t0)
        engine.onPedometer(total: 1_000, now: t0 + 120_000) // 분당 500
        let run = engine.finish(now: t0 + 120_000, owner: "u1")
        XCTAssertEqual(run.localVerdict, .void)
        XCTAssertEqual(run.steps, 0)
        XCTAssertEqual(run.durationSec, 0)
        XCTAssertEqual(run.countedSteps, 1_000)
        XCTAssertFalse(run.needsUpload)
    }

    func testFinishCarriesShoeTrackAndDistance() {
        var engine = RunEngine(startedAt: t0)
        engine.startSneakerId = 77
        var second = 0.0
        while second <= 100 {
            engine.onFix(fix(second * 3, at: second))
            second += 2.5
        }
        engine.onPedometer(total: 400, now: t0 + 100_000)
        let run = engine.finish(now: t0 + 100_000, owner: "u1")
        XCTAssertEqual(run.sneakerId, 77)
        XCTAssertEqual(run.localVerdict, .clean)
        XCTAssertEqual(run.steps, 400)
        XCTAssertEqual(run.durationSec, 100)
        XCTAssertEqual(run.distanceMeters, 300, accuracy: 3)
        XCTAssertEqual(run.endedAt, t0 + 100_000)
        XCTAssertFalse(run.track.isEmpty)
        XCTAssertEqual(RunTrack.decode(run.track).first?.at, t0)
    }

    func testCheckpointRoundTrip() throws {
        var engine = RunEngine(startedAt: t0)
        engine.onFix(fix(0, at: 0))
        engine.onFix(fix(30, at: 10))
        engine.onPedometer(total: 40, now: t0 + 10_000)
        let checkpoint = RunCheckpoint(owner: "u1", savedAt: t0 + 12_000, engine: engine)
        let data = try JSONEncoder().encode(checkpoint)
        var back = try JSONDecoder().decode(RunCheckpoint.self, from: data)
        XCTAssertEqual(back, checkpoint)
        // 되살리면 마지막 저장 때 멈춘 것으로
        back.engine.freeze(at: back.savedAt)
        XCTAssertTrue(back.engine.paused)
        XCTAssertEqual(back.engine.elapsedSec(now: t0 + 999_000), 12)
    }
}
