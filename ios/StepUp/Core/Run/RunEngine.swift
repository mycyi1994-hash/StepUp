import Foundation

/// 위치 하나 — 플랫폼(CoreLocation)에서 떼어 낸 값. [at] 은 잰 시각([FixClock])을 이미 거친 epoch ms
struct LocationFix: Equatable, Sendable {
    var lat: Double
    var lng: Double
    /// 수평 오차(m) — 모르면 nil(음수 오차는 부르는 쪽이 nil 로)
    var accuracyM: Double?
    var at: Int64
    /// 소프트웨어가 흉내 낸 위치(iOS 15+ `sourceInformation.isSimulatedBySoftware`) — 안드로이드의 가짜 위치
    var simulated: Bool = false
}

/// 혼자 러닝 하나의 상태 기계 — 안드로이드 `WalkSessionService`(상태 계산 부분 · `onFix`)를 옮겼다.
/// 플랫폼을 모른다: 위치 · 걸음 · 시각을 받아 상태만 바꾼다(단위 검사로 본다). 체크포인트로 통째로 저장한다(Codable).
///
/// - 기록은 만든 순간(= 출발을 누른 순간)부터 — 안드로이드 `FreeRunStartMotion.RECORD_AT = 0`.
/// - 달린 시간은 일시정지를 뺀 벽시계 시간.
/// - 걸음은 일시정지 동안 늘어난 것을 세지 않는다.
struct RunEngine: Codable, Equatable, Sendable {
    let startedAt: Int64
    /// 출발 때 신은 신발의 서버 번호 — 0 이면 모른다(서버가 올릴 때 신은 신발로)
    var startSneakerId: Int64 = 0

    private(set) var paused = false
    private(set) var activeMsBase: Int64 = 0
    /// 지금 달리는 구간이 시작된 때 — 일시정지 중이면 nil
    private(set) var segmentStart: Int64?

    private(set) var steps = 0
    private var pedometerLast = 0

    private(set) var track: [TrackPoint] = []
    private(set) var gpsKm = 0.0
    private(set) var validSegments = 0
    private(set) var flaggedSegments = 0
    private(set) var topSpeedKmh = 0.0
    private(set) var overspeed: RunOverspeed.Streak?
    private(set) var overspeedStopped = false
    private(set) var mockLocation = false

    // 속도 판정 기준점 — 경로와 따로 든다(튄 구간의 점은 경로에 넣지 않지만 기준점은 옮긴다)
    private var anchor: GeoPoint?
    private var anchorAt: Int64 = 0
    private var anchorAccuracy: Double?

    /// 지도의 내 점(받은 위치) — 거리 · 저장에는 쓰지 않는다
    private(set) var here: GeoPoint?
    private(set) var hereAt: Int64 = 0
    private(set) var hereAccurate = false
    private var goodHereAt: Int64 = 0
    private(set) var gpsFix = false

    /// 마지막으로 움직인 때(걸음이 늘거나 경로 점이 생긴 때 · 시작 · 다시 시작)
    private(set) var lastMoveAt: Int64

    // 아래는 나중에 더한 칸 — 모두 선택 값이라 예전 체크포인트도 그대로 읽힌다(없으면 nil)
    /// 출발 때 신발의 내구도(달리는 중 남은 % 미리보기) — 모르면 nil
    var shoeWear: RunShoeWear?
    /// 1km 마다 그 km 를 지난 달린 시각(ms)
    private(set) var laps: [Int64]?
    /// 마지막으로 위치를 받은 때 · 그때 걸음(위치 신호 약함)
    private(set) var lastFixAt: Int64?
    private(set) var stepsAtFix: Int?

    init(startedAt: Int64) {
        self.startedAt = startedAt
        segmentStart = startedAt
        lastMoveAt = startedAt
    }

    // MARK: - 시간

    func activeMs(now: Int64) -> Int64 {
        activeMsBase + (segmentStart.map { max(0, now - $0) } ?? 0)
    }

    func elapsedSec(now: Int64) -> Int64 { activeMs(now: now) / 1000 }

    mutating func pause(now: Int64) {
        guard !paused else { return }
        activeMsBase = activeMs(now: now)
        segmentStart = nil
        paused = true
    }

    mutating func resume(now: Int64) {
        guard paused else { return }
        segmentStart = now
        paused = false
        lastMoveAt = now
    }

    /// 앱이 죽었다 되살린 러닝 — 마지막 저장 때 멈춘 것으로 본다(그 사이는 일시정지, 안드로이드 체크포인트와 같다)
    mutating func freeze(at savedAt: Int64) {
        pause(now: savedAt)
    }

    // MARK: - 걸음

    /// 걸음 센서의 누적 값(이번 센서 구간 시작부터). 일시정지 동안 늘어난 몫은 세지 않는다
    mutating func onPedometer(total: Int, now: Int64) {
        if total < pedometerLast {
            pedometerLast = total
            return
        }
        let delta = total - pedometerLast
        guard delta > 0 else { return }
        pedometerLast = total
        if !paused {
            steps += delta
            lastMoveAt = max(lastMoveAt, now)
        }
    }

    /// 걸음 센서를 새로 켰다(되살린 러닝) — 새 누적은 0 부터
    mutating func resetPedometer() {
        pedometerLast = 0
    }

    // MARK: - 위치

    /// 위치 하나를 넣는다. 과속이 30초 이어져 러닝을 멈춰야 하면 true
    @discardableResult
    mutating func onFix(_ fix: LocationFix) -> Bool {
        if fix.simulated {
            // 흉내 낸 좌표 — 경로에도 거리에도 넣지 않고 이번 러닝을 표시만 한다
            if !paused { mockLocation = true }
            return false
        }
        let p = GeoPoint(lat: fix.lat, lng: fix.lng)
        let now = fix.at
        lastFixAt = max(lastFixAt ?? 0, now)
        stepsAtFix = steps
        // 기준점보다 먼저 잰 위치는 거꾸로 간 구간이 되니 버린다
        if anchorAt != 0 && now < anchorAt { return false }
        let accuracy = fix.accuracyM
        let decision = TrackFixRule.decide(
            accuracyM: accuracy,
            anchorDistanceM: anchor.map { haversineMeters($0, p) },
            anchorAccuracyM: anchorAccuracy
        )
        let good = decision != .mapOnly
        if decision != .commit {
            if decision == .refine {
                anchor = p
                anchorAt = now
                anchorAccuracy = accuracy
            }
            if !good && TrackFixRule.keepHere(hasTrack: !track.isEmpty, hereAgeMs: now - goodHereAt) { return false }
            if good { goodHereAt = now }
            setHere(p, at: now, accurate: good)
            if paused { return false }
            // 출발점이 흐린 위치였으면 더 정확한 자리로 — 점이 하나뿐일 때만(거리는 그대로 0)
            if decision == .refine && track.count == 1 {
                track[0].lat = p.lat
                track[0].lng = p.lng
            }
            gpsFix = gpsFix || good
            return false
        }

        let prev = anchor
        let prevAt = anchorAt
        let prevAccuracy = anchorAccuracy
        anchor = p
        anchorAt = now
        anchorAccuracy = accuracy

        let meters = prev.map { haversineMeters($0, p) } ?? 0
        // 어테스터 · 서버와 같이 반올림(버리면 2.5초가 2초가 되어 25% 엄격해진다)
        let seconds: Int64 = prevAt == 0 ? 0 : (now - prevAt + 500) / 1000
        let plausible = prev == nil || RunIntegrity.isPlausible(meters: meters, seconds: seconds)
        let hopCounts = !plausible && RunOverspeed.counts(accuracyM: accuracy, anchorAccuracyM: prevAccuracy)
        if plausible { goodHereAt = now }

        if paused {
            // 멈춘 동안은 내 점만 — 멈춘 동안 움직인 거리는 다시 달려도 세지 않는다(기준점은 위에서 옮겼다)
            if plausible { setHere(p, at: now, accurate: true) }
            return false
        }
        if !plausible {
            // 사람이 낼 수 없는 속도 — 거리도 경로도 남기지 않는다. 내 점도 그 튄 자리로 옮기지 않는다
            gpsFix = true
            if hopCounts {
                flaggedSegments += 1
                overspeed = RunOverspeed.onFlagged(overspeed, at: now, from: prev, to: p)
            }
            return RunOverspeed.shouldStop(overspeed)
        }

        let moved = track.last.map { haversineMeters($0.geo, p) >= TrackFixRule.minStepM } ?? true
        let counted = prev != nil && meters >= RunIntegrity.minSegmentMeters && seconds >= RunIntegrity.minSegmentSec
        // 점의 시각이 거꾸로 가지 않게
        let at = max(now, startedAt, track.last?.at ?? 0)
        if moved {
            track.append(TrackPoint(lat: p.lat, lng: p.lng, at: at))
            lastMoveAt = max(lastMoveAt, at)
        }
        gpsFix = true
        setHere(p, at: now, accurate: true)
        if counted {
            gpsKm += meters / 1000
            validSegments += 1
            // 사람 속도로 움직였다 — 과속 경고를 거둔다
            overspeed = nil
        }
        topSpeedKmh = RunIntegrity.updateTopSpeed(topSpeedKmh, meters: meters, seconds: seconds)
        return false
    }

    private mutating func setHere(_ p: GeoPoint, at: Int64, accurate: Bool) {
        here = p
        hereAt = at
        hereAccurate = accurate
    }

    /// 과속으로 멈췄다고 적는다(멈춘 러닝의 결과 글)
    mutating func markOverspeedStopped() {
        overspeedStopped = true
    }

    // MARK: - 1km 구간

    /// 새로 지난 km 를 적는다 — 이번에 새로 지난 km 수
    @discardableResult
    mutating func recordLaps(now: Int64) -> Int {
        let done = laps ?? []
        let fresh = RunLaps.crossed(count: done.count, km: liveKm)
        guard fresh > 0 else { return 0 }
        let at = activeMs(now: now)
        laps = done + Array(repeating: at, count: fresh)
        return fresh
    }

    var lapCount: Int { laps?.count ?? 0 }

    /// 마지막으로 지난 km 구간의 초 — 아직 없으면 nil
    var lastSplitSec: Int64? { RunLaps.splits(laps ?? []).last }

    // MARK: - 신발 · 위치 신호

    /// 달리는 중 신발 남은 % — 출발 신발을 모르면 nil
    func shoePercent(now: Int64) -> Int? {
        guard let shoeWear else { return nil }
        return shoeWornOut(now: now) ? 0 : shoeWear.percentAt(elapsedSec(now: now))
    }

    /// 출발 때 남은 내구도를 다 썼다(1 = 12초)
    func shoeWornOut(now: Int64) -> Bool {
        shoeWear.map { $0.wornOut(activeSec: elapsedSec(now: now)) } ?? false
    }

    /// 위치 신호 약함 — 위치를 한 번은 잡았고, 30초 넘게 새 위치가 없는데 걸음은 40 넘게 늘었다
    func gpsLost(now: Int64) -> Bool {
        guard !paused, gpsFix, let at = lastFixAt, at > 0 else { return false }
        return RunGpsSignal.isLost(sinceFixMs: now - at, stepsSinceFix: steps - (stepsAtFix ?? steps))
    }

    // MARK: - 화면 값

    var liveKm: Double { RunDistance.liveKm(gpsKm: gpsKm, steps: steps) }

    func paceSecPerKm(now: Int64) -> Double? {
        RunPace.secPerKm(seconds: elapsedSec(now: now), meters: liveKm * 1000)
    }

    func isStill(now: Int64) -> Bool {
        RunStill.isStill(recording: !paused, sinceMoveMs: now - lastMoveAt)
    }

    /// 지금 이어지는 과속(경고 띠) — 없으면 nil
    func liveOverspeed(now: Int64) -> RunOverspeed.Streak? {
        paused ? nil : RunOverspeed.live(overspeed, now: now)
    }

    // MARK: - 끝내기

    /// 끝낸 러닝 — 안드로이드 저장(`WalkSessionService` 의 settle 직전)과 같은 값
    func finish(now: Int64, owner: String) -> SavedRun {
        let elapsed = elapsedSec(now: now)
        let verdict: RunVerdict = mockLocation
            ? .void
            : RunIntegrity.verdict(validSegments: validSegments, flaggedSegments: flaggedSegments, steps: steps, elapsedSec: elapsed)
        let credited = verdict.isRewardable ? steps : 0
        // 가짜 위치로 무효가 된 러닝은 실제 걸음 · 시간으로 올린다(서버도 무효로 두고 "무효가 잦으면 보류"에 센다).
        // 속도 · 케이던스로 폰이 무효로 본 러닝은 0 으로(튄 점을 뺐으므로 서버가 같은 판정을 다시 할 수 없다)
        let uploads = verdict.isRewardable || mockLocation
        return SavedRun(
            owner: owner,
            startedAt: startedAt,
            // 폰 시계를 뒤로 돌렸어도 끝난 시각이 시작보다 앞서지 않게
            endedAt: max(now, startedAt + elapsed * 1000),
            steps: uploads ? steps : 0,
            durationSec: uploads ? elapsed : 0,
            elapsedSec: elapsed,
            countedSteps: steps,
            distanceMeters: RunDistance.creditedMeters(gpsKm: gpsKm, steps: credited),
            track: RunTrack.encode(track),
            mockLocation: mockLocation,
            sneakerId: startSneakerId,
            localVerdict: verdict,
            overspeedStopped: overspeedStopped,
            laps: laps,
            shoeWornOut: shoeWornOut(now: now) ? true : nil
        )
    }
}
