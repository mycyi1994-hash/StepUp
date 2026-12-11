import Foundation

// 러닝 규칙 — 안드로이드 `domain/` 의 같은 이름 파일을 그대로 옮겼다. 값 · 차례를 바꾸면 두 앱을 함께 고친다.
// 시각은 모두 epoch 밀리초(Int64), 거리는 m · km(이름에 적었다).

/// 위치를 **잰** 시각(안드로이드 `FixClock.kt`) — 화면이 꺼져 위치가 묶여 오면 받은 시각으로는 점 사이가 0초가 된다.
/// iOS 는 `CLLocation.timestamp` 가 잰 시각이다. 모르거나 · 미래이거나 · 10분 넘게 지났으면 받은 시각을 쓴다.
enum FixClock {
    static let maxAgeMs: Int64 = 10 * 60_000

    static func wallTime(wallNow: Int64, fixAt: Int64?) -> Int64 {
        guard let fixAt, fixAt > 0 else { return wallNow }
        let age = wallNow - fixAt
        return (0...maxAgeMs).contains(age) ? fixAt : wallNow
    }
}

/// 위치를 경로 · 거리에 넣을지(안드로이드 `TrackFixRule.kt`). iOS 의 위치는 모두 섞인 위치(GPS · 와이파이 · 기지국)라
/// 안드로이드의 "위성 GPS 가 아닌 위치" 갈래를 늘 탄다.
enum TrackFixRule {
    static let maxAccuracyM = 50.0
    static let unknownAccuracyM = 30.0
    static let minStepM = 8.0
    static let refineRatio = 0.5
    static let keepHereMs: Int64 = 30_000
    static let warmMaxAgeMs: Int64 = 10_000

    enum Fix: Equatable {
        /// 오차가 너무 크다 — 지도의 지금 자리만
        case mapOnly
        /// 기준점에서 오차만큼도 안 움직였다 — 지도의 지금 자리만
        case hold
        /// 같은 자리를 더 정확히 알았다 — 기준점만 옮긴다
        case refine
        /// 경로 · 거리에 넣는다
        case commit
    }

    static func decide(accuracyM: Double?, anchorDistanceM: Double?, anchorAccuracyM: Double?) -> Fix {
        let accuracy = accuracyM ?? unknownAccuracyM
        if accuracy > maxAccuracyM { return .mapOnly }
        guard let anchorDistanceM else { return .commit }
        let threshold = max(minStepM, 2.0 * max(accuracy, anchorAccuracyM ?? accuracy))
        if anchorDistanceM >= threshold { return .commit }
        if let accuracyM, let anchorAccuracyM,
           accuracyM <= anchorAccuracyM * refineRatio, anchorDistanceM <= anchorAccuracyM + accuracyM {
            return .refine
        }
        return .hold
    }

    /// 흐린 위치가 왔을 때 지금 자리를 그대로 둘까 — 경로가 생긴 뒤, 좋은 위치를 받은 지 30초 안이면
    static func keepHere(hasTrack: Bool, hereAgeMs: Int64) -> Bool {
        hasTrack && hereAgeMs >= 0 && hereAgeMs < keepHereMs
    }

    /// 미리 잡아 둔 위치를 "잡힌 위치"로 볼까(표시에만)
    static func warmFix(accuracyM: Double?, ageMs: Int64) -> Bool {
        ageMs >= 0 && ageMs <= warmMaxAgeMs && (accuracyM ?? unknownAccuracyM) <= maxAccuracyM
    }
}

/// 걸음 거리(안드로이드 `RewardEconomy.STRIDE_METERS`)
enum RunStride {
    static let meters = 0.762

    static func distanceMeters(steps: Int) -> Double { Double(steps) * meters }
}

/// 러닝 하나의 거리(안드로이드 `RunDistance.kt` — 서버 record_session 과 같은 규칙)
enum RunDistance {
    static let gpsMinM = 100.0

    /// 달리는 동안 · 결과의 거리(km) — 경로 100m 부터 GPS, 그 전엔 걸음 거리
    static func liveKm(gpsKm: Double, steps: Int) -> Double {
        gpsKm * 1000 >= gpsMinM ? gpsKm : RunStride.distanceMeters(steps: steps) / 1000
    }

    /// 저장 · 기록 거리(m) — 경로 거리는 걸음 거리 × 3 + 100m 를 넘지 않는다
    static func creditedMeters(gpsKm: Double, steps: Int) -> Double {
        let stepMeters = RunStride.distanceMeters(steps: steps)
        let gpsMeters = gpsKm * 1000
        if gpsMeters < gpsMinM { return stepMeters }
        return min(gpsMeters, stepMeters * 3 + (steps > 0 ? 100.0 : 0.0))
    }
}

/// 러닝 판정(안드로이드 `RunIntegrity.kt`)
enum RunVerdict: String, Codable, Sendable {
    case clean = "CLEAN"
    case flagged = "FLAGGED"
    case void = "VOID"

    var isRewardable: Bool { self != .void }
}

enum RunIntegrity {
    static let maxSpeedKmh = 25.0
    static let minSegmentMeters = 5.0
    static let minSegmentSec: Int64 = 1
    static let maxCadenceSpm = 240.0
    static let cadenceGraceSec: Int64 = 60
    static let voidFlagRatio = 0.5
    static let minFlagsForVoid = 3

    static func speedKmh(meters: Double, seconds: Int64) -> Double {
        if seconds <= 0 || meters <= 0 { return 0 }
        return meters / Double(seconds) * 3.6
    }

    /// 짧은 이동 · 짧은 간격은 판정하지 않고 통과시킨다
    static func isPlausible(meters: Double, seconds: Int64) -> Bool {
        if meters < minSegmentMeters { return true }
        if seconds < minSegmentSec { return true }
        return speedKmh(meters: meters, seconds: seconds) <= maxSpeedKmh
    }

    static func cadenceSpm(steps: Int, elapsedSec: Int64) -> Double {
        if elapsedSec <= 0 || steps <= 0 { return 0 }
        return Double(steps) * 60.0 / Double(elapsedSec)
    }

    static func cadenceImplausible(steps: Int, elapsedSec: Int64) -> Bool {
        if elapsedSec < cadenceGraceSec { return false }
        return cadenceSpm(steps: steps, elapsedSec: elapsedSec) > maxCadenceSpm
    }

    static func verdict(validSegments: Int, flaggedSegments: Int, steps: Int, elapsedSec: Int64) -> RunVerdict {
        if cadenceImplausible(steps: steps, elapsedSec: elapsedSec) { return .void }
        if flaggedSegments <= 0 { return .clean }
        let total = validSegments + flaggedSegments
        let ratio = total > 0 ? Double(flaggedSegments) / Double(total) : 0
        if flaggedSegments >= minFlagsForVoid && ratio >= voidFlagRatio { return .void }
        return .flagged
    }

    static func updateTopSpeed(_ current: Double, meters: Double, seconds: Int64) -> Double {
        if !isPlausible(meters: meters, seconds: seconds) { return current }
        if meters < minSegmentMeters || seconds < minSegmentSec { return current }
        return max(current, speedKmh(meters: meters, seconds: seconds))
    }
}

/// 러닝 중 과속(안드로이드 `RunOverspeed.kt`) — 경고 · 30초 이어지면 멈춤 · 10분 금지
enum RunOverspeed {
    static let stopMs: Int64 = 30_000
    static let gapMs: Int64 = 10_000
    static let banMs: Int64 = 10 * 60_000
    static let maxAccuracyM = 20.0
    static let stopMinTravelM = 150.0

    struct Streak: Codable, Equatable, Sendable {
        var since: Int64
        var lastAt: Int64
        var from: GeoPoint?
        var to: GeoPoint?

        init(since: Int64, lastAt: Int64, from: GeoPoint? = nil, to: GeoPoint? = nil) {
            self.since = since
            self.lastAt = lastAt
            self.from = from
            self.to = to
        }

        /// 처음 자리에서 150m 멀어졌나 — 자리를 모르면 그렇다고 본다
        var travelled: Bool {
            guard let from, let to else { return true }
            return haversineMeters(from, to) >= RunOverspeed.stopMinTravelM
        }
    }

    static func counts(accuracyM: Double?, anchorAccuracyM: Double?) -> Bool {
        guard let accuracyM, let anchorAccuracyM else { return false }
        return accuracyM <= maxAccuracyM && anchorAccuracyM <= maxAccuracyM
    }

    static func onFlagged(_ streak: Streak?, at: Int64, from: GeoPoint? = nil, to: GeoPoint? = nil) -> Streak {
        guard let streak, at - streak.lastAt <= gapMs, at >= streak.lastAt else {
            return Streak(since: at, lastAt: at, from: from, to: to)
        }
        var next = streak
        next.lastAt = at
        next.to = to ?? streak.to
        if next.lastAt - next.since >= stopMs && !next.travelled {
            return Streak(since: at, lastAt: at, from: from, to: to)
        }
        return next
    }

    static func live(_ streak: Streak?, now: Int64) -> Streak? {
        guard let streak, now - streak.lastAt <= gapMs, now >= streak.since else { return nil }
        return streak
    }

    static func shouldStop(_ streak: Streak?) -> Bool {
        guard let streak else { return false }
        return streak.lastAt - streak.since >= stopMs && streak.travelled
    }

    static func secondsLeft(_ streak: Streak, now: Int64) -> Int {
        let left = stopMs - max(0, now - streak.since)
        return Int((max(0, left) + 999) / 1000)
    }

    static func banLeftMs(banUntil: Int64, now: Int64) -> Int64 { max(0, banUntil - now) }

    static func banLeftMinutes(banUntil: Int64, now: Int64) -> Int {
        Int((banLeftMs(banUntil: banUntil, now: now) + 59_999) / 60_000)
    }
}

/// 러닝 중 오래 서 있음(안드로이드 `RunStill.kt`) — 알리기만, 저절로 멈추지 않는다
enum RunStill {
    static let stillMs: Int64 = 30_000

    static func isStill(recording: Bool, sinceMoveMs: Int64) -> Bool {
        recording && sinceMoveMs >= stillMs
    }
}

/// 페이스 · 평균 속도(안드로이드 `RunPace.kt`) — 50m 부터
enum RunPace {
    static let minMeters = 50.0

    static func secPerKm(seconds: Int64, meters: Double) -> Double? {
        guard seconds > 0, meters.isFinite, meters >= minMeters else { return nil }
        return Double(seconds) / (meters / 1000)
    }

    static func kmh(seconds: Int64, meters: Double) -> Double? {
        guard seconds > 0, meters.isFinite, meters >= minMeters else { return nil }
        return (meters / 1000) / (Double(seconds) / 3600)
    }

    /// 화면 글 — 5'30" 모양(안드로이드 러닝 화면과 같다). 없으면 "—"
    static func text(secPerKm: Double?) -> String {
        guard let secPerKm, secPerKm.isFinite, secPerKm < 100 * 60 else { return "—" }
        let total = Int(secPerKm.rounded())
        return String(format: "%ld'%02ld\"", total / 60, total % 60)
    }
}

/// 시간 글 — 1:02:03 · 12:34
enum RunClockText {
    static func text(seconds: Int64) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, sec) : String(format: "%02lld:%02lld", m, sec)
    }
}
