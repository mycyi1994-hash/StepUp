import Foundation

/// 서버 답을 셋으로(안드로이드 `ServerResult`) — Ok · 다시 시도(끊김 · 5xx · 401 · 429 · 426 · 403 문) · 거절(그 밖 4xx) · 다시 로그인
enum ServerAnswer<Value> {
    case ok(Value)
    case retry(String)
    case rejected(String)
    case signInRequired
}

/// record_session 의 답 한 줄(안드로이드 `SessionRecorded`)
struct SessionRecorded: Decodable, Equatable, Sendable {
    let sessionId: Int64
    /// CLEAN · FLAGGED · VOID
    let verdict: String
    let pointsAwarded: Double
    let balance: Double
    let verdictReason: String?
    let rewardLuck: Double?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case verdict
        case pointsAwarded = "points_awarded"
        case balance
        case verdictReason = "verdict_reason"
        case rewardLuck = "reward_luck"
    }
}

/// 러닝 올리기가 부르는 서버 — 단위 검사는 흉내 낸 서버를 넘긴다
@MainActor
protocol RunServer: AnyObject {
    /// 지금 로그인한 계정(서버 사용자 id, 소문자) — 없으면 nil
    var currentOwner: String? { get }
    func recordSession(_ run: SavedRun) async -> ServerAnswer<SessionRecorded>
    func reportOverspeedStop(_ stop: OverspeedStop) async -> ServerAnswer<Void>
}

/// 한 차례 올리기의 결말
struct UploadPass: Equatable {
    var signed = 0
    var rejected = 0
    var failed = 0
    var signInRequired = false
    /// 과속 신고가 끊겨 러닝을 보내지 않았다
    var heldByOverspeed = false
    /// 러닝 아이템을 묶지 못해 러닝을 보내지 않았다
    var heldByItems = false
}

/// 쌓인 러닝을 서버로 올린다(안드로이드 `SessionUploadWorker` → `OverspeedReporter.flush` → `ClaimRepository.uploadPending`).
///
/// 차례(docs/ios/INVENTORY.md 4.6): ① 과속 멈춤 신고 ② (러닝 아이템 묶기 — iOS 에는 아이템이 아직 없다) ③ `record_session`.
/// ①이 끊기면 러닝을 보내지 않는다(서버가 금지 시간을 알아야 그 사이 러닝을 무효로 둔다).
/// 적립액은 서버가 정한다 — 앱은 금액을 보내지 않고, 서버가 답한 금액만 적는다.
@MainActor
final class RunUploader {
    let store: RunStore
    let server: RunServer
    private(set) var running = false
    /// ② 러닝 아이템 묶기(`ItemsStore.flush`) — 끊겨 남은 것이 있으면 false(그 차례에 러닝을 보내지 않는다). 없으면 건너뛴다
    var bindItems: ((String) async -> Bool)?

    init(store: RunStore, server: RunServer) {
        self.store = store
        self.server = server
    }

    static let limit = 10
    static let futureEndReason = "종료 시각이 미래"
    static let overspeedFunction = "report_overspeed_stop"

    /// 한 차례 — 이미 도는 중이면 아무것도 하지 않는다
    @discardableResult
    func uploadPending() async -> UploadPass {
        guard !running else { return UploadPass() }
        running = true
        defer { running = false }
        guard let owner = server.currentOwner else { return UploadPass(signInRequired: true) }

        var pass = UploadPass()
        // ① 과속 멈춤 신고 — 이 계정 것만(다른 계정 것은 남겨 두고 막지 않는다)
        var stops = store.overspeedStops()
        var overspeedClear = true
        for stop in stops where stop.owner == owner {
            switch await server.reportOverspeedStop(stop) {
            case .ok:
                stops.removeAll { $0 == stop }
            case .rejected(let reason):
                // 다시 보내도 같다 — 지운다. 서버에 함수가 아직 없으면 남겨 둔다(러닝은 막지 않는다)
                if !reason.contains(Self.overspeedFunction) { stops.removeAll { $0 == stop } }
            case .retry:
                overspeedClear = false
            case .signInRequired:
                store.setOverspeedStops(stops)
                pass.signInRequired = true
                return pass
            }
        }
        store.setOverspeedStops(stops)
        guard overspeedClear else {
            pass.heldByOverspeed = true
            return pass
        }

        // ② 러닝 아이템 — 서버는 이미 기록한 러닝에 아이템을 붙이지 않으므로 먼저 묶는다
        if let bindItems, !(await bindItems(owner)) {
            pass.heldByItems = true
            return pass
        }

        // ③ 러닝 — 오래된 것부터
        let pending = store.runs().filter { $0.owner == owner && $0.needsUpload }.prefix(Self.limit)
        var retriesInRow = 0
        for original in pending {
            var run = original
            run.uploadAttempts += 1
            switch await server.recordSession(run) {
            case .ok(let recorded):
                run.upload = .signed
                run.uploadError = ""
                run.serverSessionId = recorded.sessionId
                run.serverVerdict = recorded.verdict
                run.pointsAwarded = recorded.pointsAwarded
                run.balance = recorded.balance
                run.verdictReason = recorded.verdictReason ?? ""
                run.rewardLuck = recorded.rewardLuck
                store.upsert(run)
                pass.signed += 1
                retriesInRow = 0
            case .rejected(let reason):
                if reason.contains(Self.futureEndReason) {
                    // 폰 시계가 앞서 있다 — 시간이 지나면 받아진다
                    run.upload = .failed
                    run.uploadError = reason
                    store.upsert(run)
                    pass.failed += 1
                } else {
                    run.upload = .rejected
                    run.uploadError = reason
                    store.upsert(run)
                    pass.rejected += 1
                }
                retriesInRow = 0
            case .retry(let reason):
                // 강제 업데이트면 시도 횟수를 올리지 않고 멈춘다
                if reason == ServerGate.updateReason {
                    pass.failed += 1
                    return pass
                }
                run.upload = .failed
                run.uploadError = reason
                store.upsert(run)
                pass.failed += 1
                // 연달아 두 번 끊기면 서버나 연결이 멈춘 것이다
                retriesInRow += 1
                if retriesInRow >= 2 { return pass }
            case .signInRequired:
                pass.signInRequired = true
                return pass
            }
        }
        return pass
    }
}
