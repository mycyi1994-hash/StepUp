import Foundation

/// 끝낸 러닝 한 줄 — 안드로이드 `walk_sessions` 의 PRO 러닝 줄 중 올리기 · 결과에 쓰는 칸만.
struct SavedRun: Codable, Equatable, Identifiable, Sendable {
    enum Upload: String, Codable, Sendable {
        /// 아직 보내지 않았다
        case pending = "PENDING"
        /// 보냈지만 끊겼다 — 다시 보낸다
        case failed = "FAILED"
        /// 서버가 기록했다(적립액은 서버 값)
        case signed = "SIGNED"
        /// 서버가 받지 않았다 — 다시 보내지 않는다
        case rejected = "REJECTED"
    }

    /// 러닝을 기록한 계정(서버 사용자 id) — 이 계정으로 로그인했을 때만 올린다
    var owner: String
    var startedAt: Int64
    var endedAt: Int64
    /// 서버로 보낼 걸음 · 움직인 시간(폰이 무효로 본 러닝은 0)
    var steps: Int
    var durationSec: Int64
    /// 화면에 보일 달린 시간 · 센 걸음(무효여도)
    var elapsedSec: Int64
    var countedSteps: Int
    var distanceMeters: Double
    /// `RunTrack.encode` 문자열 — 판정에 쓰이므로 솎아내지 않은 원본
    var track: String
    var mockLocation: Bool
    var sneakerId: Int64
    var localVerdict: RunVerdict
    var overspeedStopped: Bool
    /// 1km 마다 지난 달린 시각(ms) — 예전 줄은 nil
    var laps: [Int64]? = nil
    /// 출발 신발의 내구도를 다 쓴 뒤에도 달렸다 — 예전 줄은 nil
    var shoeWornOut: Bool? = nil
    /// record_session 의 p_boost_bps · p_faction — 올릴 때 신은 신발(모르면 nil → 0 · "")
    var boostBps: Int? = nil
    var faction: String? = nil

    var upload: Upload = .pending
    var uploadAttempts = 0
    var uploadError = ""

    // 서버가 답한 값(signed) — 화면은 이것만 "받은 SUP"로 보인다
    var serverSessionId: Int64?
    var serverVerdict: String?
    var pointsAwarded: Double?
    var balance: Double?
    var verdictReason: String?
    var rewardLuck: Double?
    /// 크루 · 번개 러닝이면 그 모임(인원 · 크루) — 혼자 러닝이면 nil
    var group: RunGroupTag? = nil
    /// 크루 러닝의 크루를 서버에 적었다(`session_tag_crew` — 끊기면 다음 올리기 때 다시). 예전 줄 · 혼자 러닝은 nil
    var crewTagged: Bool? = nil
    /// 고른 코스를 완주한 러닝 — 그 코스의 길(`RunCourse.encode`). 서버가 기록한 뒤 `course_run_submit` 으로 낸다(혼자 러닝 · 예전 줄은 nil)
    var courseTrack: String? = nil
    /// 코스 기록을 냈다(받았거나 서버에 없는 코스) — 끊기면 다음 올리기 때 다시
    var courseSubmitted: Bool? = nil
    /// 완주한 코스 이름(결과의 큰 수 위 한 줄)
    var courseName: String? = nil
    /// 코스 러닝 · 코스 녹화 러닝이었다 — 결과를 예전 결과 화면으로(안드로이드 `freeRunResult` 가 false). 혼자 자유 러닝은 nil
    var classicRun: Bool? = nil

    var id: Int64 { startedAt }

    /// 서버가 기록한 코스 완주 러닝인데 아직 코스 기록을 내지 못했다
    var needsCourseSubmit: Bool {
        upload == .signed && !(courseTrack?.isEmpty ?? true) && courseSubmitted != true
    }

    /// 서버가 기록한 크루 러닝인데 아직 크루를 적지 못했다
    var needsCrewTag: Bool {
        upload == .signed && !(group?.crewId.isEmpty ?? true) && crewTagged != true
    }

    /// 서버로 올릴 줄인가 — 걸음이나 시간이 있는 아직 확인 안 된 러닝(안드로이드 `pendingUploads` 조건)
    var needsUpload: Bool {
        (upload == .pending || upload == .failed) && (steps > 0 || durationSec > 0)
    }
}

/// 과속으로 멈춘 러닝의 신고(안드로이드 `OverspeedStop`) — 러닝보다 먼저 서버로
struct OverspeedStop: Codable, Equatable, Sendable {
    var startedAt: Int64
    var stoppedAt: Int64
    var owner: String
    var sneakerId: Int64
}

/// 달리는 중 저장(안드로이드 `RunCheckpointStore`) — 앱이 죽으면 "이어 달리기 / 끝내기"를 묻는다
struct RunCheckpoint: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version = RunCheckpoint.currentVersion
    var owner: String
    var savedAt: Int64
    var engine: RunEngine
    /// 달리던 모임(크루 · 번개) — 혼자 러닝 · 예전 저장본이면 nil
    var group: RunGroupTag? = nil
}

/// 폰에 남기는 러닝 파일들 — 파일마다 통째로 원자적 쓰기(쓰다 죽어도 앞 판이 남는다).
/// 앱 데이터 폴더(Application Support/runs) 아래. 단위 검사는 임시 폴더를 넘긴다.
struct RunStore: Sendable {
    let directory: URL

    static let runLimit = 500

    init(directory: URL) {
        self.directory = directory
    }

    static func standard() -> RunStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return RunStore(directory: base.appendingPathComponent("runs", isDirectory: true))
    }

    private var runsURL: URL { directory.appendingPathComponent("runs.json") }
    private var checkpointURL: URL { directory.appendingPathComponent("checkpoint.json") }
    private var overspeedURL: URL { directory.appendingPathComponent("overspeed.json") }
    private var banURL: URL { directory.appendingPathComponent("ban.json") }

    // MARK: - 러닝

    func runs() -> [SavedRun] {
        read([SavedRun].self, from: runsURL) ?? []
    }

    func run(startedAt: Int64) -> SavedRun? {
        runs().first { $0.startedAt == startedAt }
    }

    /// 같은 시작 시각이면 바꾼다(같은 러닝을 두 번 적지 않는다). 오래된 것부터 차례로 둔다
    func upsert(_ run: SavedRun) {
        var all = runs().filter { $0.startedAt != run.startedAt }
        all.append(run)
        all.sort { $0.startedAt < $1.startedAt }
        // 너무 많으면 확인 끝난 오래된 줄부터 덜어 낸다(올릴 줄은 지우지 않는다)
        while all.count > Self.runLimit, let index = all.firstIndex(where: { !$0.needsUpload }) {
            all.remove(at: index)
        }
        write(all, to: runsURL)
    }

    enum Deletion: Equatable, Sendable {
        case deleted
        case missing
        /// 서버로 올려 보상을 확인받는 중 — 지우면 확인이 끝나지 않는다(안드로이드 `RecordDeletion.Uploading`)
        case uploading
    }

    /// 이 폰의 기록 한 줄 지우기(안드로이드 `RunRecordsRepository.delete`)
    func delete(startedAt: Int64) -> Deletion {
        var all = runs()
        guard let index = all.firstIndex(where: { $0.startedAt == startedAt }) else { return .missing }
        if all[index].needsUpload { return .uploading }
        all.remove(at: index)
        write(all, to: runsURL)
        return .deleted
    }

    // MARK: - 체크포인트

    func checkpoint() -> RunCheckpoint? {
        guard FileManager.default.fileExists(atPath: checkpointURL.path) else { return nil }
        if let found = read(RunCheckpoint.self, from: checkpointURL), found.version == RunCheckpoint.currentVersion {
            return found
        }
        // 읽다 깨졌다 — "러닝 없음"으로 보지 않고 옆으로 옮겨 둔다(안드로이드와 같다)
        let broken = directory.appendingPathComponent("checkpoint-broken-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: checkpointURL, to: broken)
        return nil
    }

    func saveCheckpoint(_ checkpoint: RunCheckpoint) {
        write(checkpoint, to: checkpointURL)
    }

    func clearCheckpoint() {
        try? FileManager.default.removeItem(at: checkpointURL)
    }

    // MARK: - 과속 신고 · 금지 시간

    func overspeedStops() -> [OverspeedStop] {
        read([OverspeedStop].self, from: overspeedURL) ?? []
    }

    func setOverspeedStops(_ stops: [OverspeedStop]) {
        write(stops, to: overspeedURL)
    }

    func addOverspeedStop(_ stop: OverspeedStop) {
        var all = overspeedStops().filter { $0.startedAt != stop.startedAt || $0.owner != stop.owner }
        all.append(stop)
        setOverspeedStops(all)
    }

    /// 러닝 금지가 끝나는 때(epoch ms) — 없으면 0
    func banUntil() -> Int64 {
        read(Int64.self, from: banURL) ?? 0
    }

    /// 늦추기만 한다(앞당기지 않는다)
    func raiseBan(until: Int64) {
        if until > banUntil() { write(until, to: banURL) }
    }

    // MARK: - 파일

    private func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(value)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // 저장 실패는 다음 차례에 다시 쓴다(러닝 중 체크포인트는 5초마다)
        }
    }
}
