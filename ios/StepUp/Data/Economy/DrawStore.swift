import Foundation
import Observation

/// 결과를 모르는 뽑기 요청의 기억(안드로이드 `PrefsDrawMemory` — 보내기 전에 적고, 확인하면 지운다)
final class DrawMemory: @unchecked Sendable {
    private let defaults: UserDefaults
    static let key = "stepup_draw.pending"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func pending() -> PendingDraw? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(PendingDraw.self, from: $0) }
    }

    func keep(_ pending: PendingDraw) {
        if let data = try? JSONEncoder().encode(pending) { defaults.set(data, forKey: Self.key) }
    }

    func forget() {
        defaults.removeObject(forKey: Self.key)
    }

    // 계정마다 마지막으로 본 "러닝으로 받은 상급 기회" 수와 그 게임 날짜(한국) — 안드로이드 `seenRunChances` · `seeRunChances`
    static let seenRunKey = "stepup_draw.seen_run_chances:"
    static let seenRunDayKey = "stepup_draw.seen_run_chances_day:"

    func seenRunChances(account: String?, today: String) -> Int? {
        let key = Self.seenRunKey + (account ?? "")
        let count = defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key)
        return DrawStatus.seenOn(count: count, day: defaults.string(forKey: Self.seenRunDayKey + (account ?? "")), today: today)
    }

    func seeRunChances(account: String?, count: Int, today: String) {
        defaults.set(count, forKey: Self.seenRunKey + (account ?? ""))
        defaults.set(today, forKey: Self.seenRunDayKey + (account ?? ""))
    }
}

/// 뽑기 · 상자(안드로이드 `DrawViewModel` 의 서버 쪽 규칙 — 한 번 뽑기 · 10회는 한 번씩 차례로 · 결과를 잃으면 이어 확인).
/// 수 · 결과 신발은 모두 서버가 정한다.
@MainActor
@Observable
final class DrawStore {
    enum Phase: Equatable {
        case idle
        /// 뽑는 중 — 몇 번째 / 모두
        case drawing(DrawKind, done: Int, total: Int)
        /// 답을 잃어 서버 목록으로 확인하는 중
        case checking(DrawKind)
    }

    struct Outcome: Equatable {
        let kind: DrawKind
        let total: Int
        /// 받은 신발(서버 번호, 받은 차례)
        let shoeIds: [Int64]
        /// 중간에 멈춘 까닭(나머지 기회는 그대로)
        let stop: DrawStop?
        /// 마지막 한 번을 아직 확인하는 중
        let unsure: Bool
        /// 뽑은 뒤 서버가 준 그 종류의 남은 수(못 읽었으면 nil)
        let left: Int?
    }

    private(set) var status: DrawStatus?
    private(set) var statusFailed = false
    private(set) var odds: DrawOdds?
    private(set) var boxes: BoxStatus?
    private(set) var boxesFailed = false
    private(set) var phase: Phase = .idle
    /// 지금 뽑는 중에 받은 신발(서버 번호, 받은 차례) — 뽑는 중 화면이 받은 만큼 뒤집는다
    private(set) var batchGot: [Int64] = []
    /// 결과 화면
    var outcome: Outcome?
    /// 시작하지 못했다(기회를 쓰지 않았다)
    var notice: DrawStop?
    /// 러닝으로 새로 받은 상급 기회 — 짧게 알린다(보면 비운다)
    var runReward: Int?
    /// 확인하지 못한 요청이 남았다 — 새 뽑기를 막고 "결과 확인"
    private(set) var pending: PendingDraw?

    @ObservationIgnored let api: EconomyAPI
    @ObservationIgnored let shoes: ShoesStore
    @ObservationIgnored let memory: DrawMemory
    /// 답을 잃은 뒤 서버가 마칠 틈
    @ObservationIgnored var settleSeconds: Double = 2

    static let batch = 10

    init(api: EconomyAPI, shoes: ShoesStore, memory: DrawMemory = DrawMemory()) {
        self.api = api
        self.shoes = shoes
        self.memory = memory
        pending = memory.pending()
    }

    var busy: Bool { phase != .idle }

    func refresh() async {
        switch await api.drawStatus() {
        case .ok(let value):
            status = value
            statusFailed = false
            noticeRunChances(value)
        default:
            if status == nil { statusFailed = true }
        }
        if odds == nil, case .ok(let value) = await api.drawOdds() { odds = value }
        await refreshBoxes()
        restorePending()
    }

    private func noticeRunChances(_ status: DrawStatus) {
        let account = api.currentOwner
        let today = RunGameDay.of(EconomyTime.nowMillis())
        let added = DrawStatus.runChancesAdded(seen: memory.seenRunChances(account: account, today: today), now: status)
        if added > 0 { runReward = added }
        memory.seeRunChances(account: account, count: status.runToday, today: today)
    }

    func refreshBoxes() async {
        switch await api.boxStatus() {
        case .ok(let value):
            boxes = value
            boxesFailed = false
        default:
            if boxes == nil { boxesFailed = true }
        }
    }

    func clear() {
        status = nil
        boxes = nil
        outcome = nil
        notice = nil
        runReward = nil
        pending = nil
        memory.forget()
    }

    /// 이 종류로 [count] 번(남은 수까지) — 한 번씩 차례로. 묶어 보내는 서버 함수는 없다
    func draw(_ kind: DrawKind, count: Int = 1) async {
        guard phase == .idle, pending == nil, let status, status.canDraw(kind) else { return }
        let total = max(1, min(count, status.shownLeft(kind)))
        outcome = nil
        notice = nil
        phase = .drawing(kind, done: 0, total: total)
        batchGot = []
        FeedbackCue.drawShuffle.play()
        defer { SoundPlayer.shared.stop(.drawShuffle) }
        var got: [Int64] = []
        var base: Int64?
        var stop: DrawStop?
        var lost = false
        var left = status.left(kind)
        for index in 0..<total {
            switch await sendOnce(kind, leftBefore: left, knownBase: base) {
            case .got(let id):
                memory.forget()
                got.append(id)
                await shoes.refresh()
                batchGot = got
                base = id
                left -= 1
                phase = .drawing(kind, done: index + 1, total: total)
            case .stop(let why):
                stop = why
            case .lost:
                lost = true
            }
            if stop != nil || lost { break }
        }
        if lost {
            if got.isEmpty {
                await check()
                return
            }
            // 받은 것은 보이고 마지막 한 번은 메인의 "결과 확인"으로
            pending = memory.pending()
        }
        if got.isEmpty {
            phase = .idle
            notice = stop ?? .network
            await refresh()
            return
        }
        await refresh()
        // 받은 신발을 결과 화면이 그리도록 서버 목록을 다시 읽는다
        await shoes.refresh()
        phase = .idle
        outcome = Outcome(kind: kind, total: total, shoeIds: got, stop: lost ? nil : stop, unsure: lost,
                          left: self.status?.shownLeft(kind))
    }

    /// "결과 확인" — 새로 뽑지 않고 남은 요청의 결과만
    func checkPending() async {
        guard phase == .idle, memory.pending() != nil else {
            pending = nil
            return
        }
        await check()
    }

    // MARK: - 상자 사기

    enum BuyAnswer: Equatable {
        case bought(BoxStatus.Kind)
        case refused(String)
        case retry
        case signIn
    }

    /// 상자 하나 사기 — [request] 가 같으면 서버가 한 번만 산다(응답을 잃고 다시 눌러도)
    func buy(_ kind: BoxStatus.Kind, request: String) async -> BuyAnswer {
        let answer = await api.boxBuy(kind, request: request)
        switch answer {
        case .ok:
            FeedbackCue.success.play()
            await refresh()
            await shoes.refreshEconomy()
            return .bought(kind)
        case .rejected(let reason):
            await refreshBoxes()
            return .refused(Self.boxRefusalKey(reason))
        case .retry:
            return .retry
        case .signInRequired:
            return .signIn
        }
    }

    nonisolated static func boxRefusalKey(_ reason: String) -> String {
        if reason.contains("모자") || reason.contains("부족") { return "boxes_refused_not_enough" }
        if reason.contains("팔지 않") { return "boxes_block_selling" }
        if reason.contains("한 주에") { return "boxes_block_limit_week" }
        if reason.contains("오늘은") { return "boxes_block_limit_day" }
        return "boxes_refused_other"
    }

    // MARK: - 보내기 · 확인

    private enum Once {
        case got(Int64)
        case stop(DrawStop)
        case lost
    }

    private func sendOnce(_ kind: DrawKind, leftBefore: Int, knownBase: Int64?) async -> Once {
        // 1) 기준 — 보내기 직전 서버의 내 신발 번호. 읽지 못하면 보내지 않는다
        let base: Int64
        if let knownBase {
            base = knownBase
        } else {
            switch await api.sneakers() {
            case .ok(let rows): base = rows.map(\.id).max() ?? 0
            case .signInRequired: return .stop(.signIn)
            default: return .stop(.network)
            }
        }
        // 2) 보내기 전에 적는다 — 앱이 죽어도 다시 열면 이 요청부터 확인한다
        let marker = PendingDraw(kind: kind, newestBefore: base, leftBefore: leftBefore,
                                 startedAt: EconomyTime.nowMillis(), account: api.currentOwner)
        memory.keep(marker)
        let answer = kind == .free ? await api.drawFree() : await api.drawPremium()
        switch answer {
        case .ok(let id):
            memory.keep(PendingDraw(kind: kind, newestBefore: base, leftBefore: leftBefore, startedAt: marker.startedAt,
                                    account: marker.account, shoeId: id))
            return .got(id)
        case .rejected(let reason):
            memory.forget()
            return .stop(DrawStop.of(rejection: reason))
        case .signInRequired:
            memory.forget()
            return .stop(.signIn)
        case .retry:
            return .lost
        }
    }

    /// 적어 둔 요청을 서버 목록으로 가른다
    private func check() async {
        guard let marker = memory.pending() else {
            pending = nil
            phase = .idle
            return
        }
        phase = .checking(marker.kind)
        FeedbackCue.drawShuffle.play()
        defer { SoundPlayer.shared.stop(.drawShuffle) }
        let wait = settleSeconds - Double(EconomyTime.nowMillis() - marker.startedAt) / 1000
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        var verdict = DrawCheck.unknown
        if case .ok(let rows) = await api.sneakers() {
            var fresh: DrawStatus?
            if case .ok(let value) = await api.drawStatus() {
                fresh = value
                status = value
            }
            verdict = DrawRules.judge(marker, shoes: rows, status: fresh)
        }
        phase = .idle
        switch verdict {
        case .found(let id):
            memory.forget()
            pending = nil
            await shoes.refresh()
            outcome = Outcome(kind: marker.kind, total: 1, shoeIds: [id], stop: nil, unsure: false, left: status?.shownLeft(marker.kind))
        case .notStarted:
            memory.forget()
            pending = nil
            notice = .network
        case .gone:
            memory.forget()
            pending = nil
        case .unknown:
            pending = marker
        }
    }

    /// 앞 실행이 남긴 요청 — 같은 계정 · 하루 안의 것만 이어서 확인한다
    private func restorePending() {
        guard let marker = memory.pending() else {
            pending = nil
            return
        }
        let stale = EconomyTime.nowMillis() - marker.startedAt > DrawRules.maxPendingAgeMs
        if stale || (marker.account != nil && marker.account != api.currentOwner) {
            memory.forget()
            pending = nil
            return
        }
        pending = marker
    }
}
