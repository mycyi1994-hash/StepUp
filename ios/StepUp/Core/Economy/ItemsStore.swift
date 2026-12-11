import Foundation
import Observation

/// 아이템 서버(`items_me` · `item_use` · `run_items_use`) — 단위 검사는 흉내 낸 서버를 넘긴다
@MainActor
protocol ItemsServer: AnyObject {
    func bag() async -> ServerAnswer<Bag>
    /// 바로 쓰기 — 남은 개수
    func use(_ kind: ItemKind, request: String, sneakerId: Int64?) async -> ServerAnswer<Int>
    /// 러닝(시작 시각)에 묶기 — [owner] 계정으로 로그인했을 때만 보낸다
    func bind(startedAt: Int64, kinds: [String], owner: String) async -> ServerAnswer<Void>
}

/// 러닝에 묶을 아이템 한 줄(폰에 남긴다 — 안드로이드 `RunItemBinding`, 키 `pending_run_items`)
struct RunItemBinding: Codable, Equatable, Sendable {
    var startedAt: Int64
    var owner: String
    var kinds: [String]
}

/// 묶을 줄 저장 — 파일 하나(원자적 쓰기)
final class RunItemBindingFile: @unchecked Sendable {
    let url: URL
    private let lock = NSLock()

    init(url: URL) {
        self.url = url
    }

    static func standard() -> RunItemBindingFile {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return RunItemBindingFile(url: base.appendingPathComponent("items", isDirectory: true).appendingPathComponent("pending_run_items.json"))
    }

    func read() -> [RunItemBinding] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([RunItemBinding].self, from: data)) ?? []
    }

    func add(_ row: RunItemBinding) {
        update { rows in
            rows.removeAll { $0.startedAt == row.startedAt && $0.owner == row.owner }
            rows.append(row)
        }
    }

    func take(startedAt: Int64, owner: String) {
        update { rows in rows.removeAll { $0.startedAt == startedAt && $0.owner == owner } }
    }

    private func update(_ change: (inout [RunItemBinding]) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        var rows = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([RunItemBinding].self, from: $0) } ?? []
        change(&rows)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(rows).write(to: url, options: [.atomic])
        } catch {
            // 쓰지 못하면 다음에 다시(러닝 올리기를 막지 않는다)
        }
    }
}

/// 아이템 — 가방 · 바로 쓰기 · 출발 때 고른 아이템(안드로이드 `ItemsRepository`).
///
/// **러닝 쪽이 쓰는 공개 API**(docs/ios/PROGRESS.md "신발 · 아이템"):
/// 1. 출발 전 시트: `refresh()` → `bag` 으로 가진 것을 보이고 `toggle(_:)` 로 고른다(`picks`, 같은 묶음은 하나 · 이미 켜진 배수로 덮이는 것은 못 고름 — `isCovered`).
/// 2. 출발을 누른 순간 `arm()`. 출발을 그만두면 `clearPicks()`.
/// 3. 러닝이 실제로 켜지면(새 러닝 — 되살린 러닝이 아니다) `startRun(startedAt:owner:)` — 시작 시각(ms, `record_session` 의 p_started_at 과 같은 값) ·
///    기록 계정(서버 사용자 id)으로 적고 바로 묶어 본다. 고른 것은 비운다.
/// 4. 러닝 올리기에서 과속 신고 다음, `record_session` **전에** `flush(currentOwner:)` — false 면 그 차례에 러닝을 보내지 않는다
///    (서버는 이미 기록한 러닝에 아이템을 붙이지 않는다).
/// 개수는 서버가 정본이다 — 쓴 뒤 서버 값을 다시 읽는다.
@MainActor
@Observable
final class ItemsStore {
    /// 내 가방 — 아직 못 읽었으면 nil
    private(set) var bag: Bag?
    /// 마지막 읽기가 실패했다(가방이 없을 때만 화면이 "불러오지 못했어요")
    private(set) var loadFailed = false
    private(set) var signInRequired = false
    /// 다음 러닝에 쓸 아이템
    private(set) var picks: Set<ItemKind> = []

    @ObservationIgnored let server: ItemsServer
    @ObservationIgnored let file: RunItemBindingFile
    @ObservationIgnored private let now: () -> Int64
    /// 바로 쓰는 아이템을 썼다 — 신발 내구도 · 에너지가 바뀌었다
    @ObservationIgnored var onChanged: (() async -> Void)?
    @ObservationIgnored private var armedAt: Int64 = 0
    @ObservationIgnored private var flushing = false

    /// 출발을 누른 뒤 이 안에 시작한 러닝에만(권한 안내 · 연출을 넉넉히 지나는 시간)
    static let pickFreshMs: Int64 = 10 * 60 * 1000
    /// 폰 시계로 이 안에 시작한 러닝만 "시작 시각이 올바르지 않습니다"를 시계 탓으로 보고 다시 보낸다
    static let recentRunMs: Int64 = 24 * 60 * 60 * 1000
    static let startTimeReason = "러닝 시작 시각이 올바르지"

    init(server: ItemsServer, file: RunItemBindingFile, now: @escaping () -> Int64 = EconomyTime.nowMillis) {
        self.server = server
        self.file = file
        self.now = now
    }

    @discardableResult
    func refresh() async -> ServerAnswer<Bag> {
        let answer = await server.bag()
        switch answer {
        case .ok(let bag):
            self.bag = bag
            loadFailed = false
            signInRequired = false
            picks = RunItemPicks.keepUseful(picks, bag: bag, now: now())
        case .signInRequired:
            signInRequired = true
        case .retry, .rejected:
            loadFailed = true
        }
        return answer
    }

    func toggle(_ kind: ItemKind) {
        FeedbackCue.itemSet.play()
        picks = RunItemPicks.keepUseful(RunItemPicks.toggle(picks, kind), bag: bag, now: now())
    }

    /// 이미 켜진 배수(이벤트 · 부스터)로 덮여 고를 까닭이 없다
    func isCovered(_ kind: ItemKind) -> Bool {
        RunItemPicks.covered(kind, bag: bag, now: now())
    }

    /// 출발을 눌렀다 — 고른 아이템을 이 출발에 싣는다
    func arm() {
        armedAt = now()
    }

    /// 고른 것을 비운다 — 시트를 새로 열 때 · 닫을 때 · 출발을 그만둘 때
    func clearPicks() {
        picks = []
        armedAt = 0
    }

    /// 로그아웃 · 계정 바뀜 — 앞 계정의 가방 · 고른 것을 지운다(적어 둔 러닝 아이템은 계정마다 따로라 그대로)
    func clear() {
        clearPicks()
        bag = nil
        loadFailed = false
        signInRequired = false
    }

    /// 바로 쓰는 아이템. [request] 는 누른 한 번마다 하나 — 다시 보내도 서버가 한 번만 쓴다
    func use(_ kind: ItemKind, request: String, sneakerId: Int64?) async -> ServerAnswer<Int> {
        let answer = await server.use(kind, request: request, sneakerId: sneakerId)
        if case .ok(let left) = answer {
            bag = bag?.with(kind, qty: left)
            await onChanged?()
            await refresh()
        }
        return answer
    }

    /// 러닝이 켜졌다 — 고른 아이템을 이 러닝에 적고 바로 묶어 본다. [fromCheck] 가 false 면(출발 전 시트 없이 켜진 러닝) 쓰지 않는다
    func startRun(startedAt: Int64, owner: String, fromCheck: Bool = true) async {
        let kinds = picks
        let armed = armedAt
        clearPicks()
        guard !kinds.isEmpty, fromCheck, armed != 0, startedAt - armed <= Self.pickFreshMs else { return }
        file.add(RunItemBinding(startedAt: startedAt, owner: owner, kinds: kinds.map(\.rawValue).sorted()))
        // 화면에서 바로 빠진 것처럼(서버가 받으면 다시 읽어 맞춘다)
        if var shown = bag {
            for kind in kinds { shown = shown.with(kind, qty: shown.qty(kind) - 1) }
            bag = shown
        }
        _ = await flush(currentOwner: owner)
    }

    /// 적어 둔 러닝 아이템을 서버에 묶는다. 끊겨 다시 해 볼 것이 남았으면 false — 러닝을 올리지 않고 다음에 다시
    func flush(currentOwner: String) async -> Bool {
        if flushing { return false }
        flushing = true
        defer { flushing = false }
        var clear = true
        var bound = false
        var refused = false
        for row in file.read() where row.owner == currentOwner {
            switch await server.bind(startedAt: row.startedAt, kinds: row.kinds, owner: row.owner) {
            case .ok:
                file.take(startedAt: row.startedAt, owner: row.owner)
                bound = true
            case .rejected(let reason):
                if isMissingServerFunction(reason) {
                    // 서버에 함수가 아직 없다 — 지우지 않고 다음에(러닝 올리기는 막지 않는다)
                } else if reason.contains(Self.startTimeReason) && row.startedAt > now() - Self.recentRunMs {
                    clear = false
                } else {
                    file.take(startedAt: row.startedAt, owner: row.owner)
                    refused = true
                }
            case .retry:
                clear = false
            case .signInRequired:
                break
            }
        }
        if bound || refused { await refresh() }
        return clear
    }
}
