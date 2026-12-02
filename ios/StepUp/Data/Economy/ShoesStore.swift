import Foundation
import Observation

/// 신발 탭의 서버 값 — 잔고 · 신발 · 경험치 % · 5판 · 수리 규칙(안드로이드 `EconomySync` 가 폰 DB 에 비추던 값을 화면이 바로 읽는다).
/// 앱은 이 값을 바꾸지 않는다 — 쓰고 나면 서버에서 다시 읽는다.
@MainActor
@Observable
final class ShoesStore {
    private(set) var economy: EconomyState?
    private(set) var sneakers: [ServerSneaker] = []
    /// 신발 → 다음 레벨까지 %(서버 0118)
    private(set) var xpPct: [Int64: Double] = [:]
    /// 신발마다 획득일(ms — 서버 0110, 신발 기록)
    private(set) var acquiredAt: [Int64: Int64] = [:]
    /// 신발마다 통(경험치 병 미리보기 — 서버 값)
    private(set) var xpTank: [Int64: ShoeXpTank] = [:]
    private(set) var v5: StatV5Snapshot?
    private(set) var repairRule: RepairRule?
    /// 한 번이라도 신발 목록을 받았다
    private(set) var loaded = false
    private(set) var loading = false
    private(set) var loadFailed = false
    private(set) var signInRequired = false
    /// 내가 붙인 이름(이 폰에만)
    private(set) var nicknames: [Int64: String] = [:]

    @ObservationIgnored let api: EconomyAPI
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var bootstrapped = false

    static let nicknameKey = "shoe_nicknames"

    init(api: EconomyAPI, defaults: UserDefaults = .standard) {
        self.api = api
        self.defaults = defaults
        nicknames = ShoeNickname.decode(defaults.string(forKey: Self.nicknameKey))
    }

    var equipped: ServerSneaker? {
        sneakers.first { $0.equipped } ?? economy?.equippedId.flatMap { id in sneakers.first { $0.id == id } }
    }

    func sneaker(_ id: Int64) -> ServerSneaker? { sneakers.first { $0.id == id } }

    /// 목록 · 잔고를 다시 읽는다. 처음 한 번은 첫 신발 · 무료 뽑기를 챙긴다(economy_bootstrap)
    func refresh() async {
        if loading { return }
        loading = true
        defer { loading = false }
        if !bootstrapped, case .ok = await api.bootstrap() { bootstrapped = true }
        switch await api.sneakers() {
        case .ok(let rows):
            sneakers = rows
            loaded = true
            loadFailed = false
            signInRequired = false
        case .signInRequired:
            signInRequired = true
        case .retry, .rejected:
            loadFailed = true
        }
        if case .ok(let state) = await api.economy() { economy = state }
        if case .ok(let rows) = await api.shoeXpRows() {
            xpPct = rows.pct
            xpTank = rows.tank
        }
        if case .ok(let snapshot) = await api.statV5() { v5 = snapshot }
        if case .ok(let dates) = await api.sneakerDates() { acquiredAt = dates }
        if case .ok(let rule) = await api.repairRule() { repairRule = rule }
    }

    /// 잔고만(상자를 사거나 수리한 뒤)
    func refreshEconomy() async {
        if case .ok(let state) = await api.economy() { economy = state }
    }

    /// 로그아웃 · 계정 바뀜 — 앞 계정의 사본을 지운다(이름은 신발 번호마다라 그대로)
    func clear() {
        economy = nil
        sneakers = []
        xpPct = [:]
        xpTank = [:]
        acquiredAt = [:]
        v5 = nil
        repairRule = nil
        loaded = false
        loadFailed = false
        signInRequired = false
        bootstrapped = false
    }

    /// 신기 — 서버가 확인한 뒤 목록을 다시 읽는다
    func equip(_ id: Int64) async -> ServerAnswer<Void> {
        let answer = await api.equip(id)
        if case .ok = answer { await refresh() }
        return answer
    }

    // MARK: - 이름

    /// 화면에 쓰는 이름 — 내가 붙인 이름, 없으면 모델 이름
    func name(_ shoe: ServerSneaker) -> String {
        nicknames[shoe.id] ?? Self.modelName(shoe)
    }

    static func modelName(_ shoe: ServerSneaker) -> String {
        modelName(modelId: shoe.modelId, faction: shoe.faction, rarity: shoe.rarity, variant: shoe.variant)
    }

    static func modelName(modelId: Int?, faction: String, rarity: ShoeRarity, variant: Int) -> String {
        if let key = ShoeArt.nameKey(modelId: modelId, faction: faction, rarity: rarity, variant: variant) { return L(key) }
        return L("sdv_unknown_model", modelId ?? 0)
    }

    /// 이름 바꾸기(이 폰에만). 비우면 원래 이름
    func rename(_ id: Int64, to name: String?) {
        if let clean = ShoeNickname.clean(name) {
            nicknames[id] = clean
        } else {
            nicknames.removeValue(forKey: id)
        }
        defaults.set(ShoeNickname.encode(nicknames), forKey: Self.nicknameKey)
    }
}
