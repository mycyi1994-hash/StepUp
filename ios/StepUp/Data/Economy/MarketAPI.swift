import Foundation
import Observation
import Supabase

/// 신발 거래소(안드로이드 `MarketApi` · `MarketRepository` · `MarketViewModel` — 거래 멈춤 판).
/// 읽기는 뷰(`market_quotes_v2` · `market_asks_v2` · `market_bid_book_v2` · `market_trades`)를 바로, 쓰기는 거두기 둘(`market_cancel_listing` ·
/// `market_cancel_bid`)만 — 거래가 멈춘 동안(`MarketFeature.trading` false) 사고팔기 버튼은 막혀 있어 보내지 않는다.
enum MarketFeature {
    /// 안드로이드 `MarketFeature.TRADING` — 서버 0108 `market_trading_enabled` 와 함께 연다
    static let trading = false
}

/// 거래소의 장 하나(0107 — 도감 모델이 있으면 모델 번호 하나가 한 장)
struct MarketModelKey: Hashable, Sendable {
    let faction: String
    let rarity: String
    let variant: Int
    var modelId: Int?

    /// 뷰 거르기(안드로이드 `ModelKey.filter`)
    var filter: String {
        if let modelId { return "model_id=eq.\(modelId)" }
        return "faction=eq.\(faction)&rarity=eq.\(rarity)&variant=eq.\(variant)&model_id=is.null"
    }

    var tier: ShoeRarity { ShoeRarity.of(rarity) }

    /// 줄 값만으로 그림 · 이름이 정해지는가(안드로이드 `MarketShoeLook.pinsDesign`) — 모델 번호 없는 0066 뒤 레어 이상은 매물마다 다르다
    var pinsDesign: Bool {
        if modelId != nil || faction != "NONE" { return true }
        // 도감 모델이 없는 등급(일반)만 줄 값으로 그림이 정해진다
        return tier == .common
    }

    /// 장의 이름(안드로이드 `modelName(key)`)
    @MainActor var name: String {
        if modelId != nil || pinsDesign {
            return ShoesStore.modelName(modelId: modelId, faction: faction, rarity: tier, variant: variant)
        }
        return L("market_model_any", tier.title)
    }
}

struct MarketQuote: Identifiable, Equatable, Sendable {
    let key: MarketModelKey
    let supply: Int
    let listed: Int
    let ask: Double?
    let bid: Double?
    let lastPrice: Double?
    let trades24h: Int
    var id: MarketModelKey { key }

    init(key: MarketModelKey, supply: Int, listed: Int = 0, ask: Double? = nil, bid: Double? = nil, lastPrice: Double?, trades24h: Int = 0) {
        self.key = key
        self.supply = supply
        self.listed = listed
        self.ask = ask
        self.bid = bid
        self.lastPrice = lastPrice
        self.trades24h = trades24h
    }

    init?(_ o: JSONObject) {
        guard let faction = o.string("faction"), let rarity = o.string("rarity") else { return nil }
        key = MarketModelKey(faction: faction, rarity: rarity, variant: o.int("variant") ?? 0, modelId: o.int("model_id"))
        supply = o.int("supply") ?? 0
        listed = o.int("listed") ?? 0
        ask = o.double("ask")
        bid = o.double("bid")
        lastPrice = o.double("last_price")
        trades24h = o.int("trades_24h") ?? 0
    }
}

struct MarketAsk: Identifiable, Equatable, Sendable {
    let listingId: Int64
    let price: Double
    let level: Int
    let mintNumber: Int64
    let durability: Int
    var id: Int64 { listingId }

    init?(_ o: JSONObject) {
        guard let id = o.int64("listing_id"), let price = o.double("price") else { return nil }
        listingId = id
        self.price = price
        level = o.int("level") ?? 1
        mintNumber = o.int64("mint_number") ?? 0
        durability = o.int("durability") ?? 0
    }
}

struct MarketBid: Identifiable, Equatable, Sendable {
    let bidId: Int64
    let minLevel: Int
    let price: Double
    var id: Int64 { bidId }

    init?(_ o: JSONObject) {
        guard let id = o.int64("bid_id"), let price = o.double("price") else { return nil }
        bidId = id
        minLevel = o.int("min_level") ?? 1
        self.price = price
    }
}

struct MarketTrade: Identifiable, Equatable, Sendable {
    let id: Int64
    let level: Int
    let price: Double
    let tradedAt: String

    init?(_ o: JSONObject) {
        guard let id = o.int64("id"), let price = o.double("price") else { return nil }
        self.id = id
        level = o.int("level") ?? 1
        self.price = price
        tradedAt = o.string("traded_at") ?? ""
    }
}

/// 내가 올린 매물(market_my_sneakers 의 LISTED 줄)
struct MarketMyListing: Identifiable, Equatable, Sendable {
    let id: Int64
    let key: MarketModelKey
    let listingId: Int64
    let price: Double?

    init(id: Int64, key: MarketModelKey, listingId: Int64, price: Double?) {
        self.id = id
        self.key = key
        self.listingId = listingId
        self.price = price
    }

    init?(_ o: JSONObject) {
        guard let id = o.int64("id"), o.string("status") == "LISTED", let listing = o.int64("listing_id") else { return nil }
        self.id = id
        key = MarketModelKey(faction: o.string("faction") ?? "NONE", rarity: o.string("rarity") ?? "COMMON", variant: o.int("variant") ?? 0)
        listingId = listing
        price = o.double("listing_price")
    }
}

/// 걸어 둔 입찰(market_my_bids_v2)
struct MarketMyBid: Identifiable, Equatable, Sendable {
    let id: Int64
    let key: MarketModelKey
    let price: Double

    init(id: Int64, key: MarketModelKey, price: Double) {
        self.id = id
        self.key = key
        self.price = price
    }

    init?(_ o: JSONObject) {
        guard let id = o.int64("id"), let price = o.double("price") else { return nil }
        self.id = id
        key = MarketModelKey(faction: o.string("faction") ?? "NONE", rarity: o.string("rarity") ?? "COMMON",
                             variant: o.int("variant") ?? 0, modelId: o.int("model_id"))
        self.price = price
    }
}

/// 못 가져왔을 때(안드로이드 `MarketProblem`)
enum MarketProblem: Equatable, Sendable {
    case offline, signIn, rejected

    init<T>(_ answer: ServerAnswer<T>) {
        switch answer {
        case .signInRequired: self = .signIn
        case .rejected: self = .rejected
        default: self = .offline
        }
    }

    var textKey: String {
        switch self {
        case .offline: "market_problem_offline"
        case .signIn: "market_problem_sign_in"
        case .rejected: "market_problem_rejected"
        }
    }
}

/// 거두기 거절 문장 → 앱 글 키(안드로이드 `MarketRefusal` — 서버 문장의 고정된 앞부분)
enum MarketRefusalText {
    private static let phrases: [(String, String)] = [
        ("이미 끝난 매물", "market_err_listing_closed"),
        ("내 매물이 아닙", "market_err_not_my_listing"),
        ("이미 끝난 입찰", "market_err_bid_closed"),
        ("내 입찰이 아닙", "market_err_not_my_bid"),
        ("거래소를 쉬고", "market_trading_paused_short"),
        ("로그인이 필요", "market_msg_sign_in"),
    ]

    static func key(_ reason: String) -> String {
        phrases.first { reason.contains($0.0) }?.1 ?? "market_err_other"
    }
}

@MainActor
final class MarketAPI {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    func quotes() async -> ServerAnswer<[MarketQuote]> {
        rows(await service.restGet("market_quotes_v2?select=*&order=volume_24h.desc,supply.desc,rarity.asc"), MarketQuote.init)
    }

    func asks(_ key: MarketModelKey) async -> ServerAnswer<[MarketAsk]> {
        rows(await service.restGet("market_asks_v2?select=*&\(key.filter)&order=price.asc"), MarketAsk.init)
    }

    func bids(_ key: MarketModelKey) async -> ServerAnswer<[MarketBid]> {
        rows(await service.restGet("market_bid_book_v2?select=*&\(key.filter)&order=price.desc"), MarketBid.init)
    }

    func history(_ key: MarketModelKey) async -> ServerAnswer<[MarketTrade]> {
        rows(await service.restGet(
            "market_trades?select=id,faction,rarity,variant,level,price,kind,traded_at,model_id&\(key.filter)&order=traded_at.desc&limit=30"
        ), MarketTrade.init)
    }

    func myListings() async -> ServerAnswer<[MarketMyListing]> {
        rows(await service.rpcRaw("market_my_sneakers", body: Data("{}".utf8)), MarketMyListing.init)
    }

    func myBids() async -> ServerAnswer<[MarketMyBid]> {
        rows(await service.rpcRaw("market_my_bids_v2", body: Data("{}".utf8)), MarketMyBid.init)
    }

    func cancelListing(_ id: Int64) async -> ServerAnswer<Data> {
        await service.rpcRaw("market_cancel_listing", body: SupabaseRunServer.json(["p_listing_id": id]))
    }

    func cancelBid(_ id: Int64) async -> ServerAnswer<Data> {
        await service.rpcRaw("market_cancel_bid", body: SupabaseRunServer.json(["p_bid_id": id]))
    }

    private func rows<T>(_ answer: ServerAnswer<Data>, _ parse: (JSONObject) -> T?) -> ServerAnswer<[T]> {
        EconomyAPI.map(answer) { data in JSONObject.rows(data)?.compactMap(parse) }
    }
}

extension SupabaseService {
    /// 뷰 하나를 읽는다(GET /rest/v1/…) — 머리글 · 갈래는 `rpcRaw` 와 같다
    func restGet(_ pathAndQuery: String) async -> ServerAnswer<Data> {
        guard let client, let base = config.supabaseURL,
              let url = URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/rest/v1/" + pathAndQuery) else {
            return .retry("not_configured")
        }
        let session: Session
        do {
            session = try await client.auth.session
        } catch {
            return client.auth.currentSession == nil ? .signInRequired : .retry("session_refresh")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(config.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        for (key, value) in AppVersion.headers(storeNumber: config.storeNumber) {
            request.setValue(value, forHTTPHeaderField: key)
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return .ok(data) }
            return Self.answer(status: status, body: data, gate: ServerGate.classify(status: status, body: data))
        } catch {
            return .retry(error.localizedDescription)
        }
    }
}

/// 시세판 화면의 상태(안드로이드 `MarketBoard`)
struct MarketBoardState: Equatable {
    var loading = true
    var problem: MarketProblem?
    var quotes: [MarketQuote] = []
    var listings: [MarketMyListing] = []
    var bids: [MarketMyBid] = []
    /// 거래에 쓸 수 있는 SUP — 서버 잔고
    var tradable: Double = 0
}

/// 모델 한 장의 상태(안드로이드 `MarketModelState`)
struct MarketModelState: Equatable {
    var loading = true
    var problem: MarketProblem?
    var quote: MarketQuote?
    var asks: [MarketAsk] = []
    var bids: [MarketBid] = []
    var history: [MarketTrade] = []
}

@MainActor
@Observable
final class MarketStore {
    @ObservationIgnored let api: MarketAPI
    @ObservationIgnored let shoes: ShoesStore
    var board = MarketBoardState()
    var model = MarketModelState()
    /// 한 번 보여 주고 사라지는 말(글 키)
    var message: String?
    @ObservationIgnored private var acting = false

    init(api: MarketAPI, shoes: ShoesStore) {
        self.api = api
        self.shoes = shoes
    }

    func refresh() async {
        board.loading = true
        board.problem = nil
        // 사는 사람 · 파는 사람의 장부를 먼저 맞춘다(안드로이드 repo.sync — 신발 · 잔고)
        await shoes.refresh()
        let quotes = await api.quotes()
        guard case .ok(let rows) = quotes else { return fail(MarketProblem(quotes)) }
        let listings = await api.myListings()
        guard case .ok(let mine) = listings else { return fail(MarketProblem(listings)) }
        let bids = await api.myBids()
        guard case .ok(let myBids) = bids else { return fail(MarketProblem(bids)) }
        guard let balance = shoes.economy?.balance else { return fail(shoes.signInRequired ? .signIn : .offline) }
        board = MarketBoardState(loading: false, problem: nil, quotes: rows, listings: mine, bids: myBids, tradable: balance)
    }

    private func fail(_ problem: MarketProblem) {
        board.loading = false
        board.problem = problem
    }

    func open(_ key: MarketModelKey) async {
        model = MarketModelState()
        let asks = await api.asks(key)
        guard case .ok(let askRows) = asks else { return modelFail(MarketProblem(asks)) }
        let bids = await api.bids(key)
        guard case .ok(let bidRows) = bids else { return modelFail(MarketProblem(bids)) }
        let history = await api.history(key)
        guard case .ok(let trades) = history else { return modelFail(MarketProblem(history)) }
        var quote: MarketQuote?
        if case .ok(let rows) = await api.quotes() { quote = rows.first { $0.key == key } }
        model = MarketModelState(loading: false, problem: nil, quote: quote, asks: askRows, bids: bidRows, history: trades)
    }

    private func modelFail(_ problem: MarketProblem) {
        model.loading = false
        model.problem = problem
    }

    func cancelListing(_ id: Int64) async { await act { await self.api.cancelListing(id) } }

    func cancelBid(_ id: Int64) async { await act { await self.api.cancelBid(id) } }

    private func act(_ send: () async -> ServerAnswer<Data>) async {
        guard !acting else { return }
        acting = true
        defer { acting = false }
        switch await send() {
        case .ok: message = nil
        case .rejected(let reason): message = MarketRefusalText.key(reason)
        case .retry: message = "market_msg_offline"
        case .signInRequired: message = "market_msg_sign_in"
        }
        await refresh()
    }
}
