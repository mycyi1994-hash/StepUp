import Foundation

/// 경제 서버 호출(안드로이드 `EconomyApi` · `ForgeXpApi` · `StatV5Api` · `ShoePointsPreviewApi` · `ItemsApi`) — 같은 함수 · 같은 인자 이름.
/// 정본은 서버다. 폰은 받은 값을 비출 뿐 스스로 적립 · 차감하지 않는다.
@MainActor
final class EconomyAPI: ItemsServer {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    var currentOwner: String? { service.currentUserID }

    // MARK: - 읽기

    /// 첫 신발 · 무료 뽑기를 챙긴다(여러 번 불러도 한 번만)
    func bootstrap() async -> ServerAnswer<Void> {
        Self.map(await call("economy_bootstrap")) { _ in () }
    }

    /// 앱 출석(0078 `chain_check_in`) — 계정 · 한국 날짜에 한 번(서버도 하루 한 번만 받는다). 보상은 없다
    func checkIn() async -> ServerAnswer<Void> {
        Self.map(await call("chain_check_in")) { _ in () }
    }

    /// 이 앱의 판을 서버에 알린다(0116 `app_client_report`) — 운영자가 아이템을 줄 때 가방이 있는 판인지 본다
    func reportAppVersion(code: Int, name: String) async -> ServerAnswer<Void> {
        Self.map(await call("app_client_report", ["p_version_code": code, "p_version_name": name])) { _ in () }
    }

    func economy() async -> ServerAnswer<EconomyState> {
        Self.map(await call("my_economy")) { JSONObject(data: $0).flatMap { EconomyState($0) } }
    }

    func sneakers() async -> ServerAnswer<[ServerSneaker]> {
        Self.map(await call("my_sneakers")) { data in JSONObject.rows(data)?.compactMap { ServerSneaker($0) } }
    }

    /// 신발마다 다음 레벨까지 %(0118 `my_shoe_xp`) — 서버에 없으면 빈 표
    func shoeXp() async -> ServerAnswer<[Int64: Double]> {
        switch await shoeXpRows() {
        case .ok(let rows): return .ok(rows.pct)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    /// `my_shoe_xp` 한 번 — 신발마다 % 와 통(지금 경험치 · 다음 레벨까지 필요한 양, 안드로이드 `ShoeXp`). 서버에 없으면 빈 표
    func shoeXpRows() async -> ServerAnswer<ShoeXpRows> {
        let answer = await call("my_shoe_xp")
        if case .rejected(let reason) = answer, isMissingServerFunction(reason) { return .ok(ShoeXpRows()) }
        return Self.map(answer) { data in JSONObject.rows(data).map { ShoeXpRows($0) } }
    }

    /// 내 신발의 획득일(0110 `my_sneaker_dates`) — 신발 번호 → 서버가 만든 때 · 거래소에서 산 때(ms). 서버에 없으면 빈 표
    func sneakerDates() async -> ServerAnswer<[Int64: Int64]> {
        let answer = await call("my_sneaker_dates")
        if case .rejected(let reason) = answer, isMissingServerFunction(reason) { return .ok([:]) }
        return Self.map(answer) { data in
            JSONObject.rows(data).map { rows in
                var map: [Int64: Int64] = [:]
                for row in rows { if let id = row.int64("id"), let at = row.millis("acquired_at") { map[id] = at } }
                return map
            }
        }
    }

    /// 5판(0130) — 서버에 없으면 nil
    func statV5() async -> ServerAnswer<StatV5Snapshot?> {
        let answer = await call("my_sneakers_v5")
        if case .rejected(let reason) = answer, isMissingServerFunction(reason) { return .ok(nil) }
        return Self.map(answer) { data in .some(JSONObject(data: data).flatMap { StatV5Snapshot($0) }) }
    }

    /// 무료 수리 규칙(0116 `shoe_rules_v4`)
    func repairRule() async -> ServerAnswer<RepairRule> {
        Self.map(await call("shoe_rules_v4")) { JSONObject(data: $0).map { RepairRule($0) } }
    }

    /// 포인트 미리보기(0119) — 없으면(내 신발 아님 · 함수 없음) nil
    func pointsPreview(_ id: Int64) async -> ServerAnswer<PointsPreview?> {
        let answer = await call("sneaker_points_preview", ["p_id": id])
        if case .rejected = answer { return .ok(nil) }
        return Self.map(answer) { data in .some(JSONObject(data: data).flatMap { PointsPreview($0) }) }
    }

    /// 뽑기 현황 — 2판(0112)이 없으면 예전 draw_status
    func drawStatus() async -> ServerAnswer<DrawStatus> {
        let v2 = await call("draw_status_v2")
        if case .rejected(let reason) = v2, isMissingServerFunction(reason) {
            return Self.map(await call("draw_status")) { JSONObject(data: $0).map { DrawStatus($0) } }
        }
        return Self.map(v2) { JSONObject(data: $0).map { DrawStatus($0) } }
    }

    func drawOdds() async -> ServerAnswer<DrawOdds> {
        Self.map(await call("draw_odds")) { JSONObject(data: $0).flatMap { DrawOdds($0) } }
    }

    func boxStatus() async -> ServerAnswer<BoxStatus> {
        Self.map(await call("box_status")) { JSONObject(data: $0).flatMap { BoxStatus($0) } }
    }

    // MARK: - 쓰기

    func equip(_ id: Int64) async -> ServerAnswer<Void> {
        Self.map(await call("sneaker_equip", ["p_id": id])) { _ in () }
    }

    /// 수리(0116) — [expected] 는 화면이 보인 값(다르면 서버가 고치지 않고 새 값을 준다). 무료가 남았으면 한 켤레 가득 · 0 SUP
    func repair(_ id: Int64, points: Int, request: String, expected: Double) async -> ServerAnswer<RepairResult> {
        Self.map(await call("sneaker_repair_v2", ["p_id": id, "p_points": points, "p_request": request, "p_expected": expected])) {
            JSONObject(data: $0).flatMap { RepairResult($0) }
        }
    }

    /// 포인트 나누기(0130 `sneaker_points_set_v5`) — 나눈 뒤의 합계. 남은 포인트를 돌려준다
    func setPoints(_ id: Int64, _ draft: PointsDraft, request: String) async -> ServerAnswer<Int> {
        Self.map(await call("sneaker_points_set_v5", [
            "p_id": id, "p_efficiency": draft.efficiency, "p_comfort": draft.comfort,
            "p_durability": draft.durability, "p_luck": draft.luck, "p_request": request,
        ])) { Self.scalarInt($0) }
    }

    func drawFree() async -> ServerAnswer<Int64> {
        Self.map(await call("draw_free")) { Self.scalarInt64($0) }
    }

    /// 상급 뽑기 — 스토어 판은 선물(GIFT)이 있을 때만 부른다
    func drawPremium() async -> ServerAnswer<Int64> {
        Self.map(await call("premium_draw")) { Self.scalarInt64($0) }
    }

    /// 상자 사기(0116) — 남은 잔고
    func boxBuy(_ kind: BoxStatus.Kind, request: String) async -> ServerAnswer<Double> {
        Self.map(await call("box_buy", ["p_kind": kind.rawValue, "p_request": request])) { data in
            JSONObject(data: data)?.double("balance")
        }
    }

    /// 행운 확률 표(0131 `luck_odds`) — 서버에 없으면 nil
    func luckOdds(_ id: Int64) async -> ServerAnswer<LuckOdds?> {
        let answer = await call("luck_odds", ["p_sneaker": id])
        if case .rejected(let reason) = answer, isMissingServerFunction(reason) { return .ok(nil) }
        return Self.map(answer) { data in .some(LuckOdds(data: data)) }
    }

    /// 경험치 병을 이 신발에 모두 붓는다(0131 `xp_bottle_pour`)
    func pourBottle(_ id: Int64) async -> ServerAnswer<BottlePour> {
        Self.map(await call("xp_bottle_pour", ["p_sneaker": id])) { JSONObject(data: $0).flatMap { BottlePour($0) } }
    }

    // MARK: - 경험치 강화(0118)

    func forgeMaterials(_ target: Int64) async -> ServerAnswer<ForgeXp.Answer<ForgeXp.Materials>> {
        Self.map(await call("forge_xp_materials", ["p_target": target])) { JSONObject(data: $0).flatMap(ForgeXp.materials) }
    }

    func forgeQuote(_ target: Int64, materials: [Int64]) async -> ServerAnswer<ForgeXp.Answer<ForgeXp.Quote>> {
        Self.map(await call("forge_xp_quote", ["p_target": target, "p_materials": materials])) { JSONObject(data: $0).flatMap(ForgeXp.quote) }
    }

    /// 넣기 한 번 — 같은 [key] 면 서버가 처음 결과를 그대로(두 번 태우지 않는다)
    func forgeAdd(key: String, target: Int64, materials: [Int64], quote: String) async -> ServerAnswer<ForgeXp.Answer<ForgeXp.Result>> {
        Self.map(await call("forge_xp_add", ["p_key": key, "p_target": target, "p_materials": materials, "p_quote": quote])) {
            JSONObject(data: $0).flatMap(ForgeXp.result)
        }
    }

    /// 같은 요청 번호의 결과 — 서버에 기록이 없으면 nil
    func forgeResult(key: String) async -> ServerAnswer<ForgeXp.Answer<ForgeXp.Result>?> {
        Self.map(await call("forge_xp_result", ["p_key": key])) { data in
            .some(JSONObject(data: data).flatMap(ForgeXp.result))
        }
    }

    // MARK: - 아이템(ItemsServer)

    func bag() async -> ServerAnswer<Bag> {
        Self.map(await call("items_me")) { JSONObject(data: $0).flatMap { Bag($0) } }
    }

    func use(_ kind: ItemKind, request: String, sneakerId: Int64?) async -> ServerAnswer<Int> {
        var body: [String: Any] = ["p_kind": kind.rawValue, "p_request": request]
        if let sneakerId, sneakerId > 0 { body["p_sneaker"] = sneakerId }
        return Self.map(await call("item_use", body)) { JSONObject(data: $0)?.int("left") }
    }

    func bind(startedAt: Int64, kinds: [String], owner: String) async -> ServerAnswer<Void> {
        Self.map(await call("run_items_use", ["p_run_started_at": SupabaseRunServer.iso(startedAt), "p_kinds": kinds], expectedUser: owner)) { _ in () }
    }

    // MARK: - 공통

    private func call(_ name: String, _ body: [String: Any] = [:], expectedUser: String? = nil) async -> ServerAnswer<Data> {
        await service.rpcRaw(name, body: SupabaseRunServer.json(body), expectedUser: expectedUser)
    }

    /// 받은 본문을 읽는다 — 읽지 못하면 다시 시도(뭔가 잘못 왔다)
    nonisolated static func map<T>(_ answer: ServerAnswer<Data>, _ parse: (Data) -> T?) -> ServerAnswer<T> {
        switch answer {
        case .ok(let data):
            guard let value = parse(data) else { return .retry("unreadable_answer") }
            return .ok(value)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    nonisolated static func scalarInt64(_ data: Data) -> Int64? {
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Int64(text) { return value }
        return Double(text).flatMap { Int64(exactly: $0.rounded()) }
    }

    nonisolated static func scalarInt(_ data: Data) -> Int? {
        scalarInt64(data).map { Int($0) }
    }

    /// 요청 번호(uuid) — 응답을 잃고 다시 보내도 서버가 한 번만 한다
    nonisolated static func requestId() -> String {
        UUID().uuidString.lowercased()
    }
}

extension ServerAnswer {
    var isOk: Bool {
        if case .ok = self { return true }
        return false
    }
}

/// `my_shoe_xp` 의 줄들 — 다음 레벨까지 % · 통(xp / need, 내림 — 안드로이드 `ShoeXpApi`)
struct ShoeXpRows: Equatable, Sendable {
    var pct: [Int64: Double] = [:]
    var tank: [Int64: ShoeXpTank] = [:]

    init() {}

    init(_ rows: [JSONObject]) {
        for row in rows {
            guard let id = row.int64("id") else { continue }
            if let value = row.double("pct") { pct[id] = value }
            if let xp = row.double("xp"), let need = row.double("need"), need >= 1 {
                tank[id] = ShoeXpTank(xp: max(0, Int64(xp.rounded(.down))), need: Int64(need.rounded(.down)))
            }
        }
    }
}

struct ShoeXpTank: Equatable, Sendable {
    let xp: Int64
    let need: Int64
}
