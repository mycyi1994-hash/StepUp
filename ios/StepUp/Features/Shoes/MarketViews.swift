import SwiftUI

/// 신발 거래소 3판(안드로이드 `MarketBoardScreen` — 신발 탭 시안 18). 머리 "신발 거래소" + 거래에 쓸 SUP, 거래 멈춤 띠(방석 스댕이),
/// 등급 칩(전체 + 시세판에 있는 등급), 모델마다 마지막 거래 값. 모델을 누르면 그 장(`MarketModelView`). 올린 매물 · 입찰은 아래에서 거둔다.
struct MarketBoardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let openModel: (MarketModelKey) -> Void
    @State private var store: MarketStore?

    var body: some View {
        Group {
            if let store {
                MarketBoardContent(
                    board: store.board, message: store.message.map { L($0) },
                    listingName: { id in model.shoes.sneaker(id).map { model.shoes.name($0) } },
                    onBack: { dismiss() }, onOpenModel: openModel,
                    onCancelListing: { id in Task { await store.cancelListing(id) } },
                    onCancelBid: { id in Task { await store.cancelBid(id) } },
                    onRetry: { Task { await store.refresh() } }, onConsumeMessage: { store.message = nil }
                )
            } else {
                MarketBoardContent(board: MarketBoardState(), message: nil, listingName: { _ in nil }, onBack: { dismiss() },
                                   onOpenModel: { _ in }, onCancelListing: { _ in }, onCancelBid: { _ in }, onRetry: {}, onConsumeMessage: {})
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let made = store ?? MarketStore(api: MarketAPI(service: model.service), shoes: model.shoes)
            store = made
            await made.refresh()
        }
    }
}

/// 시세판의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct MarketBoardContent: View {
    let board: MarketBoardState
    let message: String?
    let listingName: (Int64) -> String?
    let onBack: () -> Void
    let onOpenModel: (MarketModelKey) -> Void
    let onCancelListing: (Int64) -> Void
    let onCancelBid: (Int64) -> Void
    let onRetry: () -> Void
    let onConsumeMessage: () -> Void
    @State private var tier: ShoeRarity?

    var body: some View {
        let tiers: [ShoeRarity] = Array(Set(board.quotes.map(\.key.tier))).sorted()
        let shown: [MarketQuote] = tier.map { t in board.quotes.filter { $0.key.tier == t } } ?? board.quotes
        VStack(spacing: 0) {
            MarketPageHeader(title: L("sv3c_market_title"), onBack: onBack) {
                if !board.loading && board.problem == nil { MarketSupPill(amount: board.tradable) }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if let message {
                        Button(action: onConsumeMessage) { MarketMessageBar(text: message) }.buttonStyle(.plain)
                    }
                    if !MarketFeature.trading {
                        MarketPausedBanner(reclaim: !board.listings.isEmpty || !board.bids.isEmpty)
                    }
                    content(tiers: tiers, shown: shown)
                }
                .padding(.top, 12)
                .padding(.bottom, 22)
            }
        }
        .padding(.horizontal, 16)
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("market-board")
    }

    @ViewBuilder private func content(tiers: [ShoeRarity], shown: [MarketQuote]) -> some View {
        if let problem = board.problem {
            MarketProblemNote(problem: problem, onRetry: onRetry).padding(.top, 16)
        } else if board.loading {
            Text(L("feed_loading")).ui(15).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 20)
        } else {
            if tiers.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        MarketGradeChip(text: L("sv3c_market_all"), selected: tier == nil) { tier = nil }
                        ForEach(tiers, id: \.self) { t in
                            MarketGradeChip(text: t.title, selected: tier == t) { tier = t }
                        }
                    }
                }
                .padding(.top, 16).padding(.bottom, 4)
            }
            if shown.isEmpty {
                Text(L("market_quotes_empty")).ui(15).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 20)
            }
            ForEach(shown) { quote in
                MarketQuoteRow(quote: quote) { onOpenModel(quote.key) }
                    .padding(.top, 12)
            }
            if !board.listings.isEmpty || !board.bids.isEmpty {
                Text(L("market_section_mine")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                    .padding(.top, 26).padding(.bottom, 2)
                ForEach(board.listings) { row in
                    MarketMineRow(key: row.key, name: listingName(row.id), price: row.price, action: L("market_cancel_listing")) {
                        onCancelListing(row.listingId)
                    }
                    .padding(.top, 10)
                }
                ForEach(board.bids) { row in
                    MarketMineRow(key: row.key, name: nil, price: row.price, action: L("market_cancel_bid")) { onCancelBid(row.id) }
                        .padding(.top, 10)
                }
            }
        }
    }
}

/// 판의 머리(안드로이드 `SecondaryHeader` — 높이 64, 곧은 화살표 48 · 제목 20 ExtraBold · 오른쪽)
struct MarketPageHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            Text(title).ui(20, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            trailing()
        }
        .frame(minHeight: 64)
    }
}

/// 거래에 쓸 수 있는 SUP — 파란 원 S · 숫자 · SUP(안드로이드 `SupBalancePill`)
private struct MarketSupPill: View {
    let amount: Double

    var body: some View {
        HStack(spacing: 8) {
            Text("S").font(StepUpFont.number(14)).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(Circle().fill(StepUpColors.primary))
            NumText(text: EconomyFormat.supDown(amount) + " SUP", numSize: 17, color: StepUpColors.label, unitSize: 17 * 0.9)
        }
        .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 6)
        .background(Capsule().fill(StepUpColors.fill))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("market-balance")
    }
}

/// 거래 멈춤 띠 — 옅은 노란 면 · 방석 위 스댕이 · "지금은 거래를 쉬고 있어요"(안드로이드 `PausedBanner`)
private struct MarketPausedBanner: View {
    @Environment(\.colorScheme) private var scheme
    let reclaim: Bool

    var body: some View {
        let dark = scheme == .dark
        let bg = ShoePalette.rgb(dark ? 0x2A2214 : 0xFFF6E3)
        let line = ShoePalette.rgb(dark ? 0x6B5524 : 0xF2CC7A)
        let sub = ShoePalette.rgb(dark ? 0xE5C27A : 0x9A6B12)
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.white)
                MarketPupCrop().frame(width: 74, height: 74).clipShape(Circle())
            }
            .frame(width: 78, height: 78)
            .overlay(Circle().stroke(line, lineWidth: 2))
            VStack(alignment: .leading, spacing: 4) {
                Text(L("market_trading_paused_short")).ui(18, .bold, tracking: -0.03).foregroundStyle(StepUpColors.label)
                if reclaim {
                    Text(L("sv3c_market_reclaim")).ui(14, .semibold).foregroundStyle(sub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 24).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(line, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("market-paused")
    }
}

/// 방석 스댕이 — 넓은 그림에서 가로 0.66 쪽(안드로이드 `BiasAlignment(0.66, 0)` · Crop)
private struct MarketPupCrop: View {
    var body: some View {
        GeometryReader { proxy in
            if let image = BundleImage.named("pup_soon_cushion") {
                let side = proxy.size.height
                let width = side * image.size.width / max(1, image.size.height)
                let free = width - proxy.size.width
                Image(uiImage: image).resizable().frame(width: width, height: side)
                    .offset(x: -free * (1 + 0.66) / 2)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// 등급 칩 — 고르면 짙은 알약(흰 글), 아니면 흰 알약 · 옅은 선(안드로이드 `GradeChip`)
private struct MarketGradeChip: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text).ui(16, .bold).foregroundStyle(selected ? StepUpColors.segmentOn : StepUpColors.secondaryLabel)
                .padding(.horizontal, 20).frame(minHeight: 44)
                .background(Capsule().fill(selected ? StepUpColors.segmentThumb : StepUpColors.card))
                .overlay(Capsule().stroke(selected ? StepUpColors.segmentThumb : StepUpColors.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 장의 신발 그림 — 모델이 정해진 장은 신발 탭과 같은 그림, 매물마다 다를 수 있으면 등급 색 면만(다른 신발 그림을 대신 넣지 않는다)
struct MarketShoeThumb: View {
    let key: MarketModelKey

    var body: some View {
        if key.pinsDesign {
            // 안드로이드 SneakerFrame — 그림 둘레를 자르지 않고 칸 안에
            ShoeImage(modelId: key.modelId, faction: key.faction, rarity: key.tier, variant: key.variant, trim: false)
        } else {
            RoundedRectangle(cornerRadius: 14).fill(key.tier.tierColor.opacity(0.16))
                .overlay(TierChip(rarity: key.tier, small: true))
        }
    }
}

/// 모델 한 줄 — 그림 · 이름 · 등급, 오른쪽 마지막 거래 값(없으면 "아직 거래 없음")(안드로이드 `QuoteRowV3`)
private struct MarketQuoteRow: View {
    let quote: MarketQuote
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                MarketShoeThumb(key: quote.key).frame(width: 94, height: 68)
                    .frame(width: 100, height: 76)
                    .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fillSecondary))
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 8) {
                    Text(quote.key.name).ui(18, .bold, tracking: -0.03, line: 1.3).foregroundStyle(StepUpColors.label)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    TierChip(rarity: quote.key.tier)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                price
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(RoundedRectangle(cornerRadius: 26).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(StepUpColors.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("market-quote-\(quote.key.modelId ?? quote.key.variant)")
    }

    @ViewBuilder private var price: some View {
        if let last = quote.lastPrice {
            VStack(alignment: .trailing, spacing: 2) {
                NumText(text: EconomyFormat.supDown(last) + " SUP", numSize: 21, color: StepUpColors.label, unitSize: 21 * 0.7)
                Text(L("sv3c_market_last")).ui(13, .semibold).foregroundStyle(StepUpColors.tertiaryLabel)
            }
        } else {
            Text(L("sv3c_market_no_trade")).ui(14, .semibold).foregroundStyle(StepUpColors.tertiaryLabel)
        }
    }
}

/// 내가 올린 매물 · 걸어 둔 입찰 — 그림 · 이름 · 값, 오른쪽 거두기(안드로이드 `MineRow`)
private struct MarketMineRow: View {
    let key: MarketModelKey
    let name: String?
    let price: Double?
    let action: String
    let onAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            MarketShoeThumb(key: key).frame(width: 84, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(name ?? key.name).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).lineLimit(1)
                if let price {
                    NumText(text: EconomyFormat.supDown(price) + " SUP", numSize: 17, color: StepUpColors.secondaryLabel, unitSize: 17 * 0.75)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onAction) {
                Text(action).ui(14, .bold).foregroundStyle(StepUpColors.accentText)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Capsule().fill(StepUpColors.fill))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 84)
        .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.separator, lineWidth: 1))
    }
}

/// 위에 잠깐 뜨는 말(안드로이드 `MarketMessageBar`)
private struct MarketMessageBar: View {
    let text: String

    var body: some View {
        Text(text).ui(12, line: 1.5).foregroundStyle(StepUpColors.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(StepUpColors.primary.opacity(0.12)))
    }
}

/// 못 가져왔을 때 — 무엇을 해야 하는지까지(안드로이드 `MarketProblemNote`)
private struct MarketProblemNote: View {
    let problem: MarketProblem
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L(problem.textKey)).ui(14, line: 1.3).foregroundStyle(StepUpColors.secondaryLabel)
            if problem != .signIn {
                SecondaryButton(title: L("crew_retry"), action: onRetry)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.live.opacity(0.10)))
    }
}

// MARK: - 모델 한 장

/// 모델 하나의 장부(안드로이드 `MarketModelScreen`) — 이름 · 신발, 시세 세 값 · 입찰 / 판매 등록(거래 멈춤이면 막고 까닭 한 줄),
/// 매물 · 구매 입찰 · 체결 내역. 거래가 멈춘 동안 사고팔기 버튼은 모두 막혀 보내지 않는다.
struct MarketModelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let key: MarketModelKey
    @State private var store: MarketStore?

    var body: some View {
        MarketModelContent(key: key, state: store?.model ?? MarketModelState(), onBack: { dismiss() },
                           onRetry: { Task { await store?.open(key) } })
            .toolbar(.hidden, for: .navigationBar)
            .task {
                let made = store ?? MarketStore(api: MarketAPI(service: model.service), shoes: model.shoes)
                store = made
                await made.open(key)
            }
    }
}

struct MarketModelContent: View {
    let key: MarketModelKey
    let state: MarketModelState
    let onBack: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MarketPageHeader(title: key.name, onBack: onBack) { Spacer().frame(width: 48) }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    head
                    if state.loading {
                        ProgressView(L("feed_loading")).frame(maxWidth: .infinity).padding(.vertical, 24)
                    } else if let problem = state.problem {
                        MarketProblemNote(problem: problem, onRetry: onRetry)
                    } else {
                        quoteCard
                        section(L("market_asks_title"))
                        if state.asks.isEmpty { emptyCard(L("market_asks_empty")) }
                        ForEach(state.asks) { ask in askCard(ask) }
                        section(L("market_bids_title"))
                        if state.bids.isEmpty { emptyCard(L("market_bids_empty")) }
                        ForEach(state.bids) { bid in bidCard(bid) }
                        section(L("market_history_title"))
                        if state.history.isEmpty { emptyCard(L("market_history_empty")) }
                        ForEach(state.history) { trade in tradeRow(trade) }
                    }
                }
                .padding(.top, 12).padding(.bottom, 22)
            }
        }
        .padding(.horizontal, 16)
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("market-model")
    }

    private var head: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Text(key.name).ui(29, .semibold, tracking: -0.025, line: 1.24).foregroundStyle(StepUpColors.label)
                    .multilineTextAlignment(.center).lineLimit(2)
                TierChip(rarity: key.tier)
            }
            .frame(maxWidth: .infinity)
            MarketShoeThumb(key: key).frame(height: 170).padding(.horizontal, 30)
            if !key.pinsDesign {
                Text(L("market_model_mixed")).ui(14, line: 1.43).foregroundStyle(StepUpColors.secondaryLabel)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }

    private func sup(_ value: Double?) -> String {
        value.flatMap { Int(exactly: $0.rounded(.down)) }.map { EconomyFormat.whole($0) } ?? "—"
    }

    private var quoteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                stat(L("market_ask"), sup(state.quote?.ask))
                stat(L("market_bid"), sup(state.quote?.bid))
                stat(L("market_last"), sup(state.quote?.lastPrice))
            }
            Text(L("market_quote_note", state.quote?.supply ?? 0, state.quote?.trades24h ?? 0))
                .ui(14, line: 1.43).foregroundStyle(StepUpColors.secondaryLabel)
            HStack(spacing: 9) {
                PrimaryButton(title: L("market_place_bid"), state: MarketFeature.trading ? .idle : .disabled, arrow: false) {}
                SecondaryButton(title: L("market_place_ask"), enabled: MarketFeature.trading) {}
            }
            if !MarketFeature.trading {
                Text(L("market_trading_paused")).ui(14, line: 1.43).foregroundStyle(StepUpColors.secondaryLabel)
                    .accessibilityIdentifier("market-paused-note")
            }
        }
        .padding(16)
        .v3Card(20)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).ui(13, .medium).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(StepUpFont.number(20)).foregroundStyle(StepUpColors.label).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func section(_ title: String) -> some View {
        Text(title).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label).padding(.top, 8)
    }

    private func emptyCard(_ text: String) -> some View {
        Text(text).ui(15, line: 1.47).foregroundStyle(StepUpColors.secondaryLabel)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .v3Card(20)
    }

    private func askCard(_ ask: MarketAsk) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("price_sup", sup(ask.price))).ui(22, .bold).foregroundStyle(StepUpColors.label)
            Text(TextJoin.shown([L("market_level", ask.level), "#\(ask.mintNumber)", L("market_durability", ask.durability)]))
                .ui(14).foregroundStyle(StepUpColors.secondaryLabel)
            PrimaryButton(title: L("market_buy_now"), state: MarketFeature.trading ? .idle : .disabled, arrow: false) {}
        }
        .padding(18)
        .v3Card(20)
    }

    private func bidCard(_ bid: MarketBid) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("price_sup", sup(bid.price))).ui(22, .bold).foregroundStyle(StepUpColors.label)
            Text(L("market_min_level", bid.minLevel)).ui(14).foregroundStyle(StepUpColors.secondaryLabel)
            SecondaryButton(title: L("market_sell_now"), enabled: MarketFeature.trading) {}
        }
        .padding(18)
        .v3Card(20)
    }

    private func tradeRow(_ trade: MarketTrade) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(L("market_level", trade.level)).ui(14).foregroundStyle(StepUpColors.secondaryLabel)
                Spacer()
                Text(String(trade.tradedAt.prefix(10))).ui(14).foregroundStyle(StepUpColors.secondaryLabel)
            }
            Text(L("price_sup", sup(trade.price))).ui(17, .bold).foregroundStyle(StepUpColors.accentText)
            Rectangle().fill(StepUpColors.separator).frame(height: 1)
        }
        .padding(.horizontal, 4).padding(.vertical, 12)
    }
}
