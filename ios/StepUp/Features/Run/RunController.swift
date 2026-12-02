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

    /// 3 · 2 · 1 연출을 보일 러닝(시작 시각) — 기록은 이미 돌고 있다(FreeRunStartMotion.RECORD_AT = 0). 되살린 러닝은 없다
    var countdownFor: Int64? = nil

    /// 달리는 중 위치 문제(위치 꺼짐 · 대략 위치) — 러닝 화면의 띠
    enum LocationIssue: Equatable { case off, approximate }
    private(set) var locationIssue: LocationIssue? = nil

    /// 신발 묶음(출발 전 신발 바꾸기 · 능력치 5판 표시)
    @ObservationIgnored weak var shoes: ShoesStore? {
        didSet {
            home.isV5 = { [weak store = self.shoes] id in store?.v5?.shoes[id] != nil }
            home.applyRules()
        }
    }

    /// 러닝 홈의 서버 값(러너 레벨 · 오늘의 보상 · 신은 신발 · 에너지)
    let home: RunHomeModel
    /// 러닝 코스(고른 코스 · 녹화 · 게시판) — 코스 허브 · 코스 러닝이 함께 본다
    let courses: CourseStore
    /// 마지막으로 끝낸 러닝의 길(솎아낸 것) — 코스 만들기의 재료(안드로이드 `WalkSessionService.lastTrack`)
    private(set) var lastTrack: [GeoPoint] = []
    /// 출발 전에 고른 러닝 아이템(신발 · 아이템 묶음의 `ItemsStore`) — 붙이면 올리기 차례 ②가 켜진다
    @ObservationIgnored weak var items: ItemsStore? {
        didSet {
            uploader.bindItems = { [weak store = self.items] owner in
                guard let store else { return true }
                return await store.flush(currentOwner: owner)
            }
        }
    }

    @ObservationIgnored let store: RunStore
    @ObservationIgnored private let server: SupabaseRunServer
    @ObservationIgnored private let uploader: RunUploader
    @ObservationIgnored private let courseAPI: CourseAPI
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var backgroundSession: CLBackgroundActivitySession?
    @ObservationIgnored private var owner = ""
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var authorizationWaiter: CheckedContinuation<Void, Never>?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var lastCheckpointAt: Int64 = 0
    @ObservationIgnored let dailySteps: DailyStepsSync
    @ObservationIgnored private let liveActivity: RunLiveActivity
    /// 소리 · 진동을 한 번씩만 — 이번 러닝에서 이미 알린 것
    @ObservationIgnored private var cueState = CueState()

    private struct CueState {
        var overspeed = false
        var still = false
        var worn = false
        var shoeFloor = RunShoeLowAlert.none
    }

    static let checkpointEveryMs: Int64 = 5_000

    init(service: SupabaseService, store: RunStore? = nil) {
        let store = store ?? RunStore.standard()
        self.store = store
        let server = SupabaseRunServer(service: service)
        self.server = server
        uploader = RunUploader(store: store, server: server)
        let api = RunHomeAPI(service: service)
        home = RunHomeModel(api: api)
        let courseAPI = CourseAPI(service: service)
        self.courseAPI = courseAPI
        courses = CourseStore(api: courseAPI)
        dailySteps = DailyStepsSync(api: api)
        liveActivity = RunLiveActivity()
        super.init()
        // 걸음 상자 — 안드로이드 `DailyStepsWorker` 처럼 알림만(러닝 홈에 따로 줄을 두지 않는다)
        dailySteps.onNewBox = { need in RunLocalNotice.stepBox(need: need) }
        home.owner = { [weak self] in self?.server.currentOwner }
        // 잠금화면 현황의 일시정지 · 다시 달리기 버튼(App Intents — 앱 안에서 돈다)
        RunActivityActions.handle = { [weak self] pause in
            guard let self else { return }
            if pause { self.pause() } else { self.resume() }
        }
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
        // 앞 실행에서 남은 잠금화면 현황은 내린다(되살린 러닝은 다시 띄운다)
        RunLiveActivity.endStale()
        RunBackgroundTasks.register(self)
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
        var fresh = RunEngine(startedAt: startedAt)
        // 출발 때 신은 신발 — 홈이 읽어 둔 것이 있으면 바로(내구도 미리보기도), 없으면 뒤에서 묻는다(안드로이드 startSneakerId)
        if let shoe = home.shoe {
            fresh.startSneakerId = shoe.id
            // 분당 닳음은 서버 규칙 그대로(효율 포인트 배수까지 — 안드로이드 `ShoeRules.lifeSecOf`)
            fresh.shoeWear = shoe.wear
        }
        engine = fresh
        result = nil
        // 3 · 2 · 1 연출은 혼자 러닝만(모임 러닝은 함께 뛰기의 출발 연출)
        countdownFor = group == nil ? startedAt : nil
        cueState = CueState()
        if let start = fresh.shoeWear?.percentAt(0) { cueState.shoeFloor = RunShoeLowAlert.startFloor(startPercent: start) }
        beginSensors(stepsFrom: Date(timeIntervalSince1970: TimeInterval(startedAt) / 1000))
        writeCheckpoint(force: true)
        liveActivity.start(engine: fresh, now: startedAt)
        // 고른 러닝 아이템을 이 러닝 시작 시각에 묶는다(혼자 러닝의 출발 전 확인에서 고른 것만)
        if let items {
            Task { await items.startRun(startedAt: startedAt, owner: owner, fromCheck: group == nil) }
        }
        guard fresh.startSneakerId == 0 else { return true }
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
        liveActivity.update(engine: engine, now: Self.nowMs(), force: true)
    }

    func resume() {
        guard var engine, engine.paused else { return }
        engine.resume(now: Self.nowMs())
        self.engine = engine
        writeCheckpoint(force: true)
        liveActivity.update(engine: engine, now: Self.nowMs(), force: true)
    }

    /// 러닝 목표 거리(km — 안드로이드 `WalkSessionService.goalKm`, 기본 5, 러닝 정보 시트에서 0.5 단위로)
    var goalKm = 5.0

    /// 저장하지 않고 끝내기(안드로이드 `WalkSessionService.discard` — 혼자 러닝 · 멈춘 뒤 러닝 정보에서). 기록을 남기지 않는다
    func discard() {
        guard engine != nil, group == nil else { return }
        endSensors()
        liveActivity.end()
        countdownFor = nil
        store.clearCheckpoint()
        engine = nil
        result = nil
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
        countdownFor = nil
        cueState = CueState()
        if let wear = restored.shoeWear {
            cueState.shoeFloor = RunShoeLowAlert.startFloor(startPercent: wear.percentAt(restored.elapsedSec(now: Self.nowMs())))
            cueState.worn = restored.shoeWornOut(now: Self.nowMs())
        }
        beginSensors(stepsFrom: Date())
        writeCheckpoint(force: true)
        liveActivity.start(engine: restored, now: Self.nowMs())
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

    /// 결과 ⋯ › 삭제 — 지웠으면 결과를 닫는다
    func deleteRun(startedAt: Int64) -> RunStore.Deletion {
        let outcome = store.delete(startedAt: startedAt)
        if outcome != .uploading, result?.startedAt == startedAt { result = nil }
        return outcome
    }

    // MARK: - 올리기

    func uploadPending() async {
        guard !uploading else { return }
        uploading = true
        let pass = await uploader.uploadPending()
        await tagCrews()
        await submitCourses()
        uploading = false
        needsSignIn = pass.signInRequired
        if let shown = result { result = store.run(startedAt: shown.startedAt) ?? shown }
        // 서버가 러닝을 기록했다 — 보상 걸음 · 레벨 · 신발 내구도가 바뀌었다
        if pass.signed > 0 { await home.refresh() }
    }

    /// 기록된 크루 러닝의 크루 적기 — 받았거나 거절이면 다시 내지 않고, 끊기면 다음 차례에
    private func tagCrews() async {
        let owner = server.currentOwner
        for run in store.runs() where run.needsCrewTag && run.owner == owner {
            switch await server.tagCrew(run) {
            case .ok, .rejected:
                guard var saved = store.run(startedAt: run.startedAt) else { continue }
                saved.crewTagged = true
                store.upsert(saved)
            case .retry, .signInRequired:
                return
            }
        }
    }

    /// 코스를 완주한 러닝을 코스 기록으로 낸다(안드로이드 `ServerSessionRecorder.followUp`) — 서버가 경로로 코스를 따라갔는지 다시 본다.
    /// 받았거나 거절이면 다시 내지 않고, 끊기면 다음 차례에
    private func submitCourses() async {
        let owner = server.currentOwner
        for run in store.runs() where run.needsCourseSubmit && run.owner == owner {
            guard let track = run.courseTrack else { continue }
            switch await courseAPI.submitRun(courseTrack: track, startedAt: run.startedAt, owner: run.owner) {
            case .ok, .rejected:
                guard var saved = store.run(startedAt: run.startedAt) else { continue }
                saved.courseSubmitted = true
                store.upsert(saved)
            case .retry, .signInRequired:
                return
            }
        }
    }

    /// 러닝 홈을 열 때 · 앱으로 돌아올 때 — 서버 값 · 하루 걸음 · 쌓인 러닝
    func refreshHome() async {
        await uploadPending()
        await shoes?.refresh()
        await home.refresh()
        await dailySteps.sync(owner: server.currentOwner, goal: home.rewards?.goal)
    }

    /// 업로드 보조(BGProcessingTask) 한 차례
    func backgroundPass() async {
        guard engine == nil else { return }
        await uploadPending()
        await dailySteps.sync(owner: server.currentOwner, goal: home.rewards?.goal)
    }

    /// 확인 전 걸음(오늘 시작한 아직 답 없는 러닝 + 지금 달리는 러닝) — 홈 막대의 옅은 구간
    var pendingStepsToday: Int {
        let today = RunGameDay.of(Self.nowMs())
        let owner = server.currentOwner
        let waiting = store.runs()
            .filter { $0.owner == owner && $0.needsUpload && RunGameDay.of($0.startedAt) == today }
            .reduce(0) { $0 + max(0, $1.steps) }
        let live = engine.map { RunGameDay.of($0.startedAt) == today ? $0.steps : 0 } ?? 0
        return waiting + live
    }

    /// 이 계정의 러닝(최근 것 먼저) — 내 기록
    var myRuns: [SavedRun] {
        guard let owner = server.currentOwner else { return [] }
        return store.runs().filter { $0.owner == owner }.sorted { $0.startedAt > $1.startedAt }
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
        updateLocationIssue()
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
        locationIssue = nil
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
        guard var engine else { return }
        // 1km 구간 — 지날 때마다 소리 · 진동(안드로이드 RunSounds 의 1km)
        if engine.recordLaps(now: now) > 0 {
            self.engine = engine
            RunFeedback.play(.lap)
        }
        cue(engine)
        liveActivity.update(engine: engine, now: now)
        writeCheckpoint(force: false)
    }

    /// 경고 소리 · 진동 — 새로 시작된 때 한 번(화면을 보지 않고 달리는 사람도 알게)
    private func cue(_ engine: RunEngine) {
        let overspeed = engine.liveOverspeed(now: now) != nil
        if overspeed && !cueState.overspeed { RunFeedback.play(.warning) }
        cueState.overspeed = overspeed
        let still = engine.isStill(now: now)
        if still && !cueState.still { RunFeedback.play(.still) }
        cueState.still = still
        if engine.shoeWornOut(now: now) {
            if !cueState.worn { RunFeedback.play(.shoeWorn) }
            cueState.worn = true
        } else if let percent = engine.shoePercent(now: now),
                  let low = RunShoeLowAlert.crossed(floor: cueState.shoeFloor, nowPercent: percent) {
            cueState.shoeFloor = low
            RunFeedback.play(.shoeLow)
        }
    }

    private func onSteps(_ total: Int) {
        guard var engine else { return }
        engine.onPedometer(total: total, now: Self.nowMs())
        self.engine = engine
    }

    fileprivate func onLocations(_ fixes: [LocationFix]) {
        guard var engine else { return }
        // 위치가 다시 온다 — 꺼짐 띠를 거둔다(대략 위치는 권한 값으로 다시 본다)
        if locationIssue == .off, !fixes.isEmpty { updateLocationIssue() }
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

    /// 달리는 동안 위치 권한 · 정확도가 바뀌었다 — 띠로 알린다(러닝은 그대로, 시간 · 걸음은 계속)
    private func updateLocationIssue() {
        guard engine != nil else {
            locationIssue = nil
            return
        }
        switch manager.authorizationStatus {
        case .denied, .restricted: locationIssue = .off
        default: locationIssue = manager.accuracyAuthorization == .reducedAccuracy ? .approximate : nil
        }
    }

    fileprivate func locationFailed(_ error: Error) {
        if (error as? CLError)?.code == .denied { locationIssue = .off }
    }

    fileprivate func authorizationChanged() {
        updateLocationIssue()
        guard manager.authorizationStatus != .notDetermined, let waiter = authorizationWaiter else { return }
        authorizationWaiter = nil
        waiter.resume()
    }

    private func finish(_ engine: RunEngine, at time: Int64) {
        endSensors()
        liveActivity.end()
        countdownFor = nil
        var run = engine.finish(now: time, owner: owner)
        run.group = group
        group = nil
        // 올릴 때 신은 신발의 배수 · 속성(안드로이드는 정산 때 신은 신발을 읽는다) — 홈이 읽어 둔 것이 없으면 0 · ""
        if let shoe = home.shoe {
            run.boostBps = shoe.boostBps
            run.faction = shoe.serverFaction
        }
        // 고른 코스를 완주했으면(거리 = 결과 화면과 같은 기준 · 98%) 그 코스의 길을 적어 둔다 — 서버가 기록한 뒤 코스 기록으로 낸다.
        // 녹화 중이거나 모임 러닝이면 코스 러닝이 아니다
        if run.group == nil {
            let courseRun = !courses.recording && (courses.selected?.hasTrack ?? false)
            if courses.recording || courseRun { run.classicRun = true }
            if courseRun, let course = courses.finishedCourse(sessionKm: engine.liveKm) {
                run.courseName = course.name
                // 코스 기록 · 완주 수는 보상 받을 수 있는 러닝만(안드로이드 `verdict.isRewardable`)
                if run.localVerdict.isRewardable {
                    run.courseTrack = course.encode()
                    courses.countCompletion(course.id)
                }
            }
        }
        let geo = engine.track.map(\.geo)
        if geo.count >= 2 { lastTrack = RunCourseGeo.simplify(geo) }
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
        // 위치를 잠깐 못 잡았다 — 러닝은 계속(시간 · 걸음은 그대로 기록). 위치가 꺼졌으면 띠
        Task { @MainActor in self.locationFailed(error) }
    }
}
