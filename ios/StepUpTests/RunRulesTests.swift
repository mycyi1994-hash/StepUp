import XCTest
@testable import StepUp

/// 러닝 규칙이 안드로이드와 같은지 — 값은 안드로이드 같은 이름 검사(app/src/test/…)에서 옮겼다
final class TrackFixRuleTests: XCTestCase {
    func testFirstFixAndBlurryFixes() {
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 18, anchorDistanceM: nil, anchorAccuracyM: nil), .commit)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 900, anchorDistanceM: nil, anchorAccuracyM: nil), .mapOnly)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 51, anchorDistanceM: 400, anchorAccuracyM: 10), .mapOnly)
    }

    func testJitterHoldsButRunningCommits() {
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 20, anchorDistanceM: 25, anchorAccuracyM: 20), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 45, anchorAccuracyM: 30), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 61, anchorAccuracyM: 30), .commit)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 9, anchorAccuracyM: 5), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 10, anchorAccuracyM: 5), .commit)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 2, anchorDistanceM: 7.5, anchorAccuracyM: 2), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 2, anchorDistanceM: 8, anchorAccuracyM: 2), .commit)
    }

    func testRefine() {
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 28, anchorAccuracyM: 35), .refine)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 40, anchorAccuracyM: 35), .refine)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 41, anchorAccuracyM: 35), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 17.5, anchorDistanceM: 10, anchorAccuracyM: 35), .refine)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 20, anchorDistanceM: 10, anchorAccuracyM: 35), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: nil, anchorDistanceM: 10, anchorAccuracyM: 50), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: 5, anchorDistanceM: 70, anchorAccuracyM: 35), .commit)
    }

    func testUnknownAccuracyIs30m() {
        XCTAssertEqual(TrackFixRule.decide(accuracyM: nil, anchorDistanceM: 59, anchorAccuracyM: nil), .hold)
        XCTAssertEqual(TrackFixRule.decide(accuracyM: nil, anchorDistanceM: 60, anchorAccuracyM: nil), .commit)
    }

    func testKeepHereAndWarmFix() {
        XCTAssertTrue(TrackFixRule.keepHere(hasTrack: true, hereAgeMs: 2_500))
        XCTAssertTrue(TrackFixRule.keepHere(hasTrack: true, hereAgeMs: 29_999))
        XCTAssertFalse(TrackFixRule.keepHere(hasTrack: true, hereAgeMs: 30_000))
        XCTAssertFalse(TrackFixRule.keepHere(hasTrack: false, hereAgeMs: 1_000))
        XCTAssertFalse(TrackFixRule.keepHere(hasTrack: true, hereAgeMs: .max))
        XCTAssertFalse(TrackFixRule.keepHere(hasTrack: true, hereAgeMs: -5))
        XCTAssertTrue(TrackFixRule.warmFix(accuracyM: 6, ageMs: 1_200))
        XCTAssertTrue(TrackFixRule.warmFix(accuracyM: 50, ageMs: 10_000))
        XCTAssertTrue(TrackFixRule.warmFix(accuracyM: nil, ageMs: 0))
        XCTAssertFalse(TrackFixRule.warmFix(accuracyM: 6, ageMs: 10_001))
        XCTAssertFalse(TrackFixRule.warmFix(accuracyM: 51, ageMs: 1_000))
        XCTAssertFalse(TrackFixRule.warmFix(accuracyM: 6, ageMs: -1))
    }
}

final class FixClockTests: XCTestCase {
    func testMeasuredTimeWins() {
        // 화면이 꺼져 묶여 온 위치 — 20초 전에 잰 것은 20초 전 시각으로
        XCTAssertEqual(FixClock.wallTime(wallNow: 100_000, fixAt: 80_000), 80_000)
        XCTAssertEqual(FixClock.wallTime(wallNow: 100_000, fixAt: 100_000), 100_000)
    }

    func testUnknownFutureOrTooOldUsesReceipt() {
        XCTAssertEqual(FixClock.wallTime(wallNow: 100_000, fixAt: nil), 100_000)
        XCTAssertEqual(FixClock.wallTime(wallNow: 100_000, fixAt: 0), 100_000)
        XCTAssertEqual(FixClock.wallTime(wallNow: 100_000, fixAt: 100_001), 100_000)
        let now: Int64 = 10_000_000
        XCTAssertEqual(FixClock.wallTime(wallNow: now, fixAt: now - FixClock.maxAgeMs), now - FixClock.maxAgeMs)
        XCTAssertEqual(FixClock.wallTime(wallNow: now, fixAt: now - FixClock.maxAgeMs - 1), now)
    }
}

final class RunDistanceTests: XCTestCase {
    func testStepsUntil100mThenGps() {
        XCTAssertEqual(RunDistance.liveKm(gpsKm: 0.099, steps: 1000), 0.762, accuracy: 1e-9)
        XCTAssertEqual(RunDistance.liveKm(gpsKm: 0.1, steps: 1000), 0.1, accuracy: 1e-9)
        XCTAssertEqual(RunDistance.liveKm(gpsKm: 5, steps: 0), 5, accuracy: 1e-9)
    }

    func testCreditedIsCappedBySteps() {
        // 걸음 1,000 = 762m → 경로는 762 × 3 + 100 까지
        XCTAssertEqual(RunDistance.creditedMeters(gpsKm: 1.5, steps: 1000), 1500, accuracy: 1e-9)
        XCTAssertEqual(RunDistance.creditedMeters(gpsKm: 5, steps: 1000), 2386, accuracy: 1e-9)
        // 걸음 없이 탄 거리는 치지 않는다
        XCTAssertEqual(RunDistance.creditedMeters(gpsKm: 5, steps: 0), 0, accuracy: 1e-9)
        // 경로 100m 전엔 걸음 거리
        XCTAssertEqual(RunDistance.creditedMeters(gpsKm: 0.05, steps: 100), 76.2, accuracy: 1e-9)
    }
}

final class RunIntegrityTests: XCTestCase {
    func testPlausible() {
        XCTAssertTrue(RunIntegrity.isPlausible(meters: 4, seconds: 0))
        XCTAssertTrue(RunIntegrity.isPlausible(meters: 100, seconds: 0))
        XCTAssertTrue(RunIntegrity.isPlausible(meters: 17, seconds: 3)) // 20.4km/h
        XCTAssertFalse(RunIntegrity.isPlausible(meters: 25, seconds: 3)) // 30km/h
    }

    func testVerdict() {
        XCTAssertEqual(RunIntegrity.verdict(validSegments: 10, flaggedSegments: 0, steps: 1000, elapsedSec: 600), .clean)
        XCTAssertEqual(RunIntegrity.verdict(validSegments: 10, flaggedSegments: 2, steps: 1000, elapsedSec: 600), .flagged)
        XCTAssertEqual(RunIntegrity.verdict(validSegments: 3, flaggedSegments: 3, steps: 1000, elapsedSec: 600), .void)
        // 분당 240 걸음 넘음 — 폰을 흔든 것
        XCTAssertEqual(RunIntegrity.verdict(validSegments: 0, flaggedSegments: 0, steps: 300, elapsedSec: 60), .void)
        XCTAssertEqual(RunIntegrity.verdict(validSegments: 0, flaggedSegments: 0, steps: 300, elapsedSec: 59), .clean)
    }
}

final class RunOverspeedTests: XCTestCase {
    private func flagged(start: Int64, every: Int64, count: Int) -> RunOverspeed.Streak? {
        var streak: RunOverspeed.Streak?
        for i in 0..<count { streak = RunOverspeed.onFlagged(streak, at: start + Int64(i) * every) }
        return streak
    }

    func testStopsAfter30Seconds() {
        XCTAssertFalse(RunOverspeed.shouldStop(flagged(start: 1_000, every: 2_500, count: 12)))
        XCTAssertTrue(RunOverspeed.shouldStop(flagged(start: 1_000, every: 2_500, count: 13)))
        XCTAssertEqual(flagged(start: 1_000, every: 2_500, count: 13)?.since, 1_000)
    }

    func testGapRestarts() {
        let twoGlitches = RunOverspeed.onFlagged(RunOverspeed.onFlagged(nil, at: 0), at: 30_000)
        XCTAssertEqual(twoGlitches, RunOverspeed.Streak(since: 30_000, lastAt: 30_000))
        XCTAssertFalse(RunOverspeed.shouldStop(twoGlitches))
        let within = RunOverspeed.onFlagged(RunOverspeed.onFlagged(nil, at: 0), at: 10_000)
        XCTAssertEqual(within, RunOverspeed.Streak(since: 0, lastAt: 10_000))
        XCTAssertEqual(RunOverspeed.onFlagged(RunOverspeed.Streak(since: 0, lastAt: 8_000), at: 5_000),
                       RunOverspeed.Streak(since: 5_000, lastAt: 5_000))
    }

    func testBouncingBetweenTwoSpotsDoesNotStop() {
        let a = GeoPoint(lat: 37.5, lng: 127.0)
        let b = GeoPoint(lat: 37.5005, lng: 127.0) // 약 55m
        var streak: RunOverspeed.Streak?
        for i in 0...12 {
            let even = i % 2 == 0
            streak = RunOverspeed.onFlagged(streak, at: Int64(i) * 2_500, from: even ? a : b, to: even ? b : a)
        }
        XCTAssertFalse(RunOverspeed.shouldStop(streak))
    }

    func testLiveAndSecondsLeft() {
        let streak = RunOverspeed.Streak(since: 0, lastAt: 0)
        XCTAssertEqual(RunOverspeed.live(streak, now: 10_000), streak)
        XCTAssertNil(RunOverspeed.live(streak, now: 10_001))
        XCTAssertNil(RunOverspeed.live(nil, now: 0))
        XCTAssertEqual(RunOverspeed.secondsLeft(streak, now: 0), 30)
        XCTAssertEqual(RunOverspeed.secondsLeft(streak, now: 1), 30)
        XCTAssertEqual(RunOverspeed.secondsLeft(streak, now: 29_500), 1)
        XCTAssertEqual(RunOverspeed.secondsLeft(streak, now: 31_000), 0)
    }

    func testBan() {
        XCTAssertEqual(RunOverspeed.banMs, 10 * 60_000)
        let until: Int64 = 1_000 + RunOverspeed.banMs
        XCTAssertEqual(RunOverspeed.banLeftMinutes(banUntil: until, now: 1_000), 10)
        XCTAssertEqual(RunOverspeed.banLeftMinutes(banUntil: until, now: until - 1), 1)
        XCTAssertEqual(RunOverspeed.banLeftMinutes(banUntil: until, now: until), 0)
        XCTAssertEqual(RunOverspeed.banLeftMinutes(banUntil: 0, now: 1_000), 0)
    }

    func testCountsOnlySharpFixes() {
        XCTAssertTrue(RunOverspeed.counts(accuracyM: 5, anchorAccuracyM: 20))
        XCTAssertFalse(RunOverspeed.counts(accuracyM: 21, anchorAccuracyM: 5))
        XCTAssertFalse(RunOverspeed.counts(accuracyM: nil, anchorAccuracyM: 5))
    }
}

final class RunStillAndPaceTests: XCTestCase {
    func testStill() {
        XCTAssertFalse(RunStill.isStill(recording: true, sinceMoveMs: 29_999))
        XCTAssertTrue(RunStill.isStill(recording: true, sinceMoveMs: 30_000))
        XCTAssertFalse(RunStill.isStill(recording: false, sinceMoveMs: 60_000))
    }

    func testPace() {
        XCTAssertNil(RunPace.secPerKm(seconds: 60, meters: 49))
        XCTAssertNil(RunPace.secPerKm(seconds: 0, meters: 1000))
        XCTAssertEqual(RunPace.secPerKm(seconds: 330, meters: 1000) ?? 0, 330, accuracy: 1e-9)
        XCTAssertEqual(RunPace.kmh(seconds: 3600, meters: 10_000) ?? 0, 10, accuracy: 1e-9)
        XCTAssertEqual(RunPace.text(secPerKm: 330), "5'30\"")
        XCTAssertEqual(RunPace.text(secPerKm: nil), "—")
        XCTAssertEqual(RunClockText.text(seconds: 75), "01:15")
        XCTAssertEqual(RunClockText.text(seconds: 3_723), "1:02:03")
    }
}

final class RunTrackTests: XCTestCase {
    func testRoundTripAndSixDecimals() {
        let points = [
            TrackPoint(lat: 37.526_313_4, lng: 126.930_145_6, at: 1_700_000_000_000),
            TrackPoint(lat: 37.5, lng: 127.0, at: 1_700_000_002_500),
        ]
        let encoded = RunTrack.encode(points)
        XCTAssertEqual(encoded, "37.526313,126.930146,1700000000000;37.5,127.0,1700000002500")
        let decoded = RunTrack.decode(encoded)
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[1].at, 1_700_000_002_500)
        XCTAssertEqual(RunTrack.encode([]), "")
        XCTAssertEqual(RunTrack.decode("   "), [])
        // 깨진 조각은 건너뛴다
        XCTAssertEqual(RunTrack.decode("37.5,127.0,1;x,y,z;37.7,127.0,2").count, 2)
    }
}

final class RunVerdictReasonTests: XCTestCase {
    func testKnownReasonsOnly() {
        XCTAssertEqual(RunVerdictReason.kinds("가짜 위치가 감지되었습니다 · 모르는 글 · 에너지를 다 썼습니다"), [.mock, .energy])
        XCTAssertEqual(RunVerdictReason.kinds("에너지를 다 썼습니다 · 에너지를 다 썼습니다"), [.energy])
        XCTAssertEqual(RunVerdictReason.Kind.dailyMax.stringKey, "run_reason_daily_max")
        XCTAssertNil(RunVerdictReason.signedNote(points: 3.2, verdictReason: ""))
        XCTAssertEqual(RunVerdictReason.signedNote(points: 0, verdictReason: ""), .init(zero: true, kinds: []))
        XCTAssertEqual(RunVerdictReason.rejectedNote(uploadError: "너무 오래된 러닝입니다").kinds, [.tooOld])
    }
}
