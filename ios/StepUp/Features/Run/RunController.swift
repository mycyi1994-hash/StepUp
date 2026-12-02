import CoreLocation
import CoreMotion
import Foundation
import Network
import Observation

/// 혼자 러닝을 돌린다 — 위치(CoreLocation) · 걸음(CMPedometer) · 시계를 [RunEngine] 에 넣고, 5초마다 체크포인트,
/// 끝나면 폰에 저장하고 서버로 올린다(안드로이드 `WalkSessionService` 의 iOS 판).
///
/// - 위치: 앞에서 시작한 러닝을 뒤에서도 이어 받는다(`allowsBackgroundLocationUpdates` + `CLBackgroundActivitySession`).
///   "항상" 권한은 묻지 않는다(docs/ios/INVENTORY.md 6.1). 정확한 위치가 꺼져 있으면 시작하지 않는다.
/// - 기록은 "러닝 시작"을 누른 순간부터 — 위치를 기다리지 않는다.
@MainActor
@Observable
final class RunController: NSObject {
    enum Problem: Equatable {
        case locationDenied
        case approximateLocation
        case motionDenied
        case banned(minutes: Int)
        case notSignedIn
    }

    /// 달리는 중인 러닝 — 없으면 nil
    private(set) var engine: RunEngine? = nil
    /// 끝낸 러닝의 결과(서버가 답하면 그 값으로 바뀐다)
    private(set) var result: SavedRun? = nil
    /// 앱이 죽어 멈춘 러닝 — "이어 달리기 / 여기서 끝내기"
    private(set) var recovery: RunCheckpoint? = nil
    var problem: Problem? = nil
    /// 지금 시각(1초마다) — 화면이 시간 · 경고를 다시 그리게
    private(set) var now: Int64 = RunController.nowMs()
    private(set) var uploading = false
    private(set) var online = true
    /// 마지막 올리기에서 다시 로그인해야 한다고 들었다
    private(set) var needsSignIn = false

    var isRecording: Bool { engine != nil }
    /// 달리는 모임 러닝(크루 · 번개) — 혼자 러닝이면 nil
    private(set) var group: RunGroupTag? = nil

    @ObservationIgnored let store: RunStore
    @ObservationIgnored private let server: SupabaseRunServer
    @ObservationIgnored private let uploader: RunUploader
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var backgroundSession: CLBackgroundActivitySession?
    @ObservationIgnored private var owner = ""
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var authorizationWaiter: CheckedContinuation<Void, Never>?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var lastCheckpointAt: Int64 = 0

    static let checkpointEveryMs: Int64 = 5_000

    init(service: SupabaseService, store: RunStore? = nil) {
        let store = store ?? RunStore.standard()
        self.store = store
        let server = SupabaseRunServer(service: service)
        self.server = server
        uploader = RunUploader(store: store, server: server)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        recovery = store.checkpoint()
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor [weak self] in self?.networkChanged(satisfied) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "stepup.run.path"))
    }

    nonisolated static func nowMs() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }

    // MARK: - 시작

    /// "러닝 시작" — 권한을 확인하고 바로 기록한다. [group] 은 크루 · 번개 출발(함께 뛰기 탭이 부른다). 켜졌으면 true
    @discardableResult
    func start(group: RunGroupTag? = nil) async -> Bool {
        guard engine == nil else { return false }
        problem = nil
        let current = Self.nowMs()
        let ban = store.banUntil()
        if RunOverspeed.banLeftMs(banUntil: ban, now: current) > 0 {
            problem = .banned(minutes: RunOverspeed.banLeftMinutes(banUntil: ban, now: current))
            return false
        }
        guard let owner = server.currentOwner else {
            problem = .notSignedIn
            return false
        }
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiter = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default:
            problem = .locationDenied
            return false
        }
        if manager.accuracyAuthorization == .reducedAccuracy {
            problem = .approximateLocation
            return false
        }
        switch CMPedometer.authorizationStatus() {
        case .denied, .restricted:
            problem = .motionDenied
            return false
        default: break
        }
        // 다른 러닝을 묻는 중이었다면 그 러닝을 먼저 끝낸다(두 러닝이 겹치지 않게)
        if recovery != nil { finishRecovered() }
        self.owner = owner
        self.group = group
        let startedAt = Self.nowMs()
        engine = RunEngine(startedAt: startedAt)
        result = nil
        beginSensors(stepsFrom: Date(timeIntervalSince1970: TimeInterval(startedAt) / 1000))
        writeCheckpoint(force: true)
        // 출발 때 신은 신발 — 기다리지 않고 뒤에서 묻는다(안드로이드 startSneakerId)
        Task { [weak self] in
            guard let self else { return }
            let id = await server.equippedSneakerId()
            guard id > 0, var engine = self.engine, engine.startedAt == startedAt, engine.startSneakerId == 0 else { return }
            engine.startSneakerId = id
            self.engine = engine
            writeCheckpoint(force: true)
        }
        return true
    }

    func pause() {
        guard var engine, !engine.paused else { return }
        engine.pause(now: Self.nowMs())
        self.engine = engine
        writeCheckpoint(force: true)
    }

    func resume() {
        guard var engine, engine.paused else { return }
        engine.resume(now: Self.nowMs())
        self.engine = engine
        writeCheckpoint(force: true)
    }

    /// 정지(1초 길게) — 저장하고 결과로
    func stop() {
        guard let engine else { return }
        finish(engine, at: Self.nowMs())
    }

    // MARK: - 되살리기

    func resumeRecovered() {
        guard engine == nil, let checkpoint = recovery else { return }
        recovery = nil
        owner = checkpoint.owner
        group = checkpoint.group
        var restored = checkpoint.engine
        restored.freeze(at: checkpoint.savedAt)
        restored.resetPedometer()
        restored.resume(now: Self.nowMs())
        engine = restored
        result = nil
        beginSensors(stepsFrom: Date())
        writeCheckpoint(force: true)
    }

    func finishRecovered() {
        guard let checkpoint = recovery else { return }
        recovery = nil
        var restored = checkpoint.engine
        restored.freeze(at: checkpoint.savedAt)
        // 이미 저장된 러닝이면(저장 뒤 체크포인트를 지우기 전에 죽었다) 다시 적지 않는다
        if store.run(startedAt: restored.startedAt) == nil {
            var saved = restored.finish(now: checkpoint.savedAt, owner: checkpoint.owner)
            saved.group = checkpoint.group
            store.upsert(saved)
        }
        store.clearCheckpoint()
        Task { await uploadPending() }
    }

    func dismissResult() {
        result = nil
    }

    // MARK: - 올리기

    func uploadPending() async {
        guard !uploading else { return }
        uploading = true
        let pass = await uploader.uploadPending()
        uploading = false
        needsSignIn = pass.signInRequired
        if let shown = result { result = store.run(startedAt: shown.startedAt) ?? shown }
    }

    var pendingUploadCount: Int {
        guard let owner = server.currentOwner else { return 0 }
        return store.runs().filter { $0.owner == owner && $0.needsUpload }.count
    }

    private func networkChanged(_ satisfied: Bool) {
        let cameBack = satisfied && !online
        online = satisfied
        if cameBack { Task { await uploadPending() } }
    }

    // MARK: - 센서

    private func beginSensors(stepsFrom: Date) {
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        backgroundSession = CLBackgroundActivitySession()
        manager.startUpdatingLocation()
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: stepsFrom) { [weak self] data, _ in
                guard let total = data?.numberOfSteps.intValue else { return }
                Task { @MainActor [weak self] in self?.onSteps(total) }
            }
        }
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.tick()
            }
        }
    }

    private func endSensors() {
        ticker?.cancel()
        ticker = nil
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
        pedometer.stopUpdates()
    }

    private func tick() {
        now = Self.nowMs()
        writeCheckpoint(force: false)
    }

    private func onSteps(_ total: Int) {
        guard var engine else { return }
        engine.onPedometer(total: total, now: Self.nowMs())
        self.engine = engine
    }

    fileprivate func onLocations(_ fixes: [LocationFix]) {
        guard var engine else { return }
        for fix in fixes {
            if engine.onFix(fix) {
                // 과속이 30초 이어졌다 — 금지 시간 · 신고를 먼저 적고 멈춘다(앱이 죽어도 남게)
                engine.markOverspeedStopped()
                store.raiseBan(until: fix.at + RunOverspeed.banMs)
                store.addOverspeedStop(OverspeedStop(startedAt: engine.startedAt, stoppedAt: fix.at, owner: owner, sneakerId: engine.startSneakerId))
                self.engine = engine
                finish(engine, at: Self.nowMs())
                return
            }
        }
        self.engine = engine
    }

    fileprivate func authorizationChanged() {
        guard manager.authorizationStatus != .notDetermined, let waiter = authorizationWaiter else { return }
        authorizationWaiter = nil
        waiter.resume()
    }

    private func finish(_ engine: RunEngine, at time: Int64) {
        endSensors()
        var run = engine.finish(now: time, owner: owner)
        run.group = group
        group = nil
        // 러닝을 먼저 저장하고 체크포인트를 지운다 — 사이에 죽어도 되살리기가 같은 러닝을 다시 적지 않는다
        store.upsert(run)
        store.clearCheckpoint()
        self.engine = nil
        result = run
        Task { await uploadPending() }
    }

    private func writeCheckpoint(force: Bool) {
        guard let engine else { return }
        let current = Self.nowMs()
        guard force || current - lastCheckpointAt >= Self.checkpointEveryMs else { return }
        lastCheckpointAt = current
        store.saveCheckpoint(RunCheckpoint(owner: owner, savedAt: current, engine: engine, group: group))
    }
}

extension RunController: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let received = RunController.nowMs()
        let fixes = locations.map { location in
            LocationFix(
                lat: location.coordinate.latitude,
                lng: location.coordinate.longitude,
                accuracyM: location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil,
                // 받은 시각이 아니라 잰 시각(FixClock)
                at: FixClock.wallTime(wallNow: received, fixAt: Int64((location.timestamp.timeIntervalSince1970 * 1000).rounded())),
                simulated: location.sourceInformation?.isSimulatedBySoftware ?? false
            )
        }
        // 관리자를 메인 스레드에서 만들었으므로 소식도 메인 스레드로 온다 — 차례를 지키려고 바로 넣는다
        if Thread.isMainThread {
            MainActor.assumeIsolated { self.onLocations(fixes) }
        } else {
            Task { @MainActor in self.onLocations(fixes) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 위치를 잠깐 못 잡았다 — 러닝은 계속(시간 · 걸음은 그대로 기록)
    }
}
