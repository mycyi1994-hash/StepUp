import SwiftUI

/// 뽑기 메인(안드로이드 `DrawHome` — 스토어 판). 큰 파란 무대(둥근 30, 안 18): 무료 / 상급 탭(늘 — `DrawPanels`) · 상자 · 이름 · 남은 수 ·
/// "N회 뽑기"(반투명) + "1회 뽑기"(흰). 무대 아래 "SUP로 상자 사기" 카드 · 흰 카드(상자 받는 곳 · 기회 받는 방법).
/// 뽑은 뒤는 꽉 찬 화면(확인 중 → 상자 열기 → 결과 · 여러 번이면 뽑는 중 → 결과).
struct DrawView: View {
    @Environment(AppModel.self) private var model
    let openShoe: (Int64) -> Void

    @State private var tab: DrawKind = .free
    @State private var sheet: Sheet?
    @State private var shop: DrawShopRequest?
    /// 상자 받는 곳 · 무료 / 상급 기회 시트에서 고른 다음 행동 — 시트가 닫힌 뒤에
    @State private var afterSheet: (() -> Void)?
    @State private var flowOpen = false
    @State private var historyOpen = false

    enum Sheet: String, Identifiable {
        case odds, boxes, freeInfo, connect
        var id: String { rawValue }
    }

    private var draws: DrawStore { model.draws }

    /// 다른 탭에서 연 상급 칸 링크(`drawPremium`) — 상급 칸을 고르고 수를 다시 읽는다
    private func takePremiumLink() {
        guard LinkRouter.shared.pending == .drawPremium else { return }
        tab = .premium
        LinkRouter.shared.consume()
        Task { await draws.refresh() }
    }

    /// 시트를 닫고 닫힌 뒤에 [next](다른 창을 바로 겹쳐 띄우지 않는다)
    private func then(_ next: @escaping () -> Void) {
        afterSheet = next
        sheet = nil
    }

    var body: some View {
        DrawHomeContent(
            status: draws.status, boxes: draws.boxes, pendingKind: draws.pending?.kind, statusFailed: draws.statusFailed,
            signInRequired: model.shoes.signInRequired, tab: $tab,
            onDraw: { kind, count in Task { await draws.draw(kind, count: count) } },
            onCheck: { Task { await draws.checkPending() } },
            onBoxes: { sheet = .boxes }, onOdds: { sheet = .odds }, onFreeInfo: { sheet = .freeInfo },
            onReload: { Task { await draws.refresh() } }, onBuy: { shop = DrawShopRequest(ask: $0) }, onHistory: { historyOpen = true },
            onRefresh: { await draws.refresh() }, onShop: { shop = DrawShopRequest(ask: nil) },
            onConnect: { sheet = .connect }
        )
        .task { await draws.refresh() }
        // 지갑 주소 연결 완료의 "상급 뽑기 하러 가기"(내 정보 · 설정에서 연결했을 때)
        .onAppear { takePremiumLink() }
        .onChange(of: LinkRouter.shared.pending) { _, _ in takePremiumLink() }
        .onChange(of: draws.busy) { _, busy in if busy { flowOpen = true } }
        .onChange(of: draws.outcome) { _, outcome in if outcome != nil { flowOpen = true } }
        .fullScreenCover(isPresented: $flowOpen, onDismiss: { draws.outcome = nil }) {
            DrawFlowCover(openShoe: { id in
                flowOpen = false
                draws.outcome = nil
                openShoe(id)
            }, close: {
                flowOpen = false
                draws.outcome = nil
            })
        }
        .sheet(item: $sheet, onDismiss: {
            // 지갑 고르기 창에서 돌아오면 첫 연결 선물이 들어왔을 수 있다
            Task { await draws.refresh() }
            let next = afterSheet
            afterSheet = nil
            next?()
        }) { which in
            switch which {
            case .odds: DrawOddsSheet(initialKind: tab)
            case .boxes: BoxSourcesSheet(onShop: { then { shop = DrawShopRequest(ask: nil) } })
            case .freeInfo: DrawFreeEmptySheet(onSeePremium: { then { tab = .premium } })
            case .connect:
                WalletAddressSheet(gift: draws.status?.giftOnLink ?? 0, onOpenDraw: { tab = .premium }).presentationDetents([.large])
            }
        }
        .fullScreenCover(item: $shop) { request in BoxShopView(ask: request.ask) }
        .fullScreenCover(isPresented: $historyOpen) { ChanceHistoryView() }
        .alert(L("dv2_stop_title"), isPresented: Binding(get: { draws.notice != nil }, set: { if !$0 { draws.notice = nil } })) {
            Button(L("dv2_ok"), role: .cancel) { draws.notice = nil }
        } message: {
            Text([L(draws.notice?.textKey ?? "dv2_stop_other"), L("dv2_stop_unused")].joined(separator: "\n"))
        }
    }

}

/// 뽑기 메인 본문(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct DrawHomeContent: View {
    let status: DrawStatus?
    let boxes: BoxStatus?
    let pendingKind: DrawKind?
    let statusFailed: Bool
    let signInRequired: Bool
    @Binding var tab: DrawKind
    let onDraw: (DrawKind, Int) -> Void
    let onCheck: () -> Void
    let onBoxes: () -> Void
    let onOdds: () -> Void
    let onFreeInfo: () -> Void
    let onReload: () -> Void
    let onBuy: (BoxStatus.Kind) -> Void
    let onHistory: () -> Void
    var onRefresh: () async -> Void = {}
    /// "SUP로 상자 사기" 제목 — 상자 사기 판(안드로이드 `onBuyBox(null)`)
    var onShop: () -> Void = {}
    /// 상급 무대의 "지갑 주소 연결하고 N회 받기" — 지갑 고르기 창(안드로이드 블록체인 판 `DrawCardAction.Connect`)
    var onConnect: () -> Void = {}

    var body: some View {
        GeometryReader { proxy in
            let premiumShown = DrawPanels.premiumShown
            let kind: DrawKind = premiumShown ? tab : .free
            let buyViews = buyRows
            let menuCount = status == nil ? 0 : (boxes != nil ? 1 : 0) + 1 + (pendingKind == nil ? 1 : 0)
            let menuHeight: CGFloat = menuCount == 0 ? 0 : CGFloat(menuCount * 64) + 14
            let buyHeight: CGFloat = buyViews.isEmpty ? 0 : CGFloat(52 + buyViews.count * 80) + 14
            let stageHeight = min(640, max(420, proxy.size.height - menuHeight - buyHeight - 30))
            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: 12)
                    stage(kind: kind, tabs: premiumShown).frame(height: stageHeight)
                    if !buyViews.isEmpty {
                        Spacer().frame(height: 14)
                        buyCard(buyViews)
                    }
                    if menuCount > 0 {
                        Spacer().frame(height: 14)
                        WhiteCard {
                            if boxes != nil {
                                MenuRow(systemImage: "gift", title: L("boxes_title")) { onBoxes() }
                                    .accessibilityIdentifier("draw-boxes")
                                CardDivider()
                            }
                            MenuRow(systemImage: "info.circle", title: L("dv2_rules_title")) { onOdds() }
                                .accessibilityIdentifier("draw-rules")
                            if pendingKind == nil {
                                CardDivider()
                                MenuRow(systemImage: "list.bullet", title: L("sb_history"), action: onHistory)
                                    .accessibilityIdentifier("draw-history")
                            }
                        }
                    }
                    Spacer().frame(height: 16)
                }
                .padding(.horizontal, 16)
            }
            .refreshable { await onRefresh() }
        }
    }

    // MARK: - 무대

    private func stage(kind: DrawKind, tabs: Bool) -> some View {
        VStack(spacing: 0) {
            if tabs {
                StageTabs(labels: [L("dv2_free"), L("dv2_premium")], selected: kind == .free ? 0 : 1) { tab = $0 == 0 ? .free : .premium }
            }
            stageBox(kind)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 8)
            stageValue(kind)
            if let detail = panelDetail(kind) {
                Text(detail).font(StepUpFont.sans(14, .semibold)).foregroundStyle(Color.white.opacity(0.8))
                    .multilineTextAlignment(.center).padding(.top, 2)
            }
            Spacer().frame(height: 16)
            stageButtons(kind)
        }
        .padding(18)
        .background(BlueStageBackground())
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .accessibilityIdentifier("draw-\(kind == .free ? "free" : "premium")")
    }

    /// 무대 위 큰 상자 — 고리(가운데 y 0.80 · 폭 0.40 · 높이 34) 위에 상자(폭 = min(300, 칸 × 0.84, 높이 × 1.2))
    private func stageBox(_ kind: DrawKind) -> some View {
        GeometryReader { proxy in
            let w = min(300, proxy.size.width * 0.84, proxy.size.height * 1.2)
            let h = w * 501 / 943
            let top = max(0, proxy.size.height * 0.80 - h * 0.92)
            ZStack(alignment: .top) {
                StageRing(centerY: 0.80, width: 0.40, height: 34)
                BoxArt(kind: kind, gray: status == nil)
                    .frame(width: w)
                    .padding(.top, top)
                    .accessibilityLabel(L("draw_box_description"))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func boxName(_ kind: DrawKind) -> String { L(kind == .premium ? "boxes_premium" : "boxes_normal") }

    @ViewBuilder private func stageValue(_ kind: DrawKind) -> some View {
        let key = kind == .free ? "free" : "premium"
        VStack(spacing: 0) {
            if pendingKind == kind {
                Text(L("dv2_pending_label")).font(StepUpFont.sans(20, .extraBold)).foregroundStyle(.white)
                Text(L("dv2_pending_value")).font(StepUpFont.sans(34, .extraBold)).foregroundStyle(.white).padding(.vertical, 10)
            } else {
                Text(boxName(kind))
                    .font(StepUpFont.sans(20, .extraBold)).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                if let status = status {
                    NumText(text: L("dv2_count", status.shownLeft(kind)), numSize: 64, color: .white, unitSize: 22)
                        .accessibilityIdentifier("draw-\(key)-left")
                } else {
                    Text("—").font(StepUpFont.sans(44, .extraBold)).foregroundStyle(.white).padding(.vertical, 4)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("draw-\(key)-value")
    }

    private func panelDetail(_ kind: DrawKind) -> String? {
        guard let status = status else { return signInRequired ? L("dv3_signed_out_title") : nil }
        if pendingKind == kind { return L("draw_blue_pending_hint") }
        if kind == .free && status.signupLeft > 0 { return L("draw_blue_free_breakdown", status.signupLeft, max(0, status.dailyLeft)) }
        return nil
    }

    @ViewBuilder private func stageButtons(_ kind: DrawKind) -> some View {
        let key = kind == .free ? "free" : "premium"
        if let status = status {
            if pendingKind != nil {
                StagePill(text: L("dv2_action_check")) { onCheck() }
                    .accessibilityIdentifier("draw-\(key)-action")
            } else if status.canDraw(kind) {
                let many = min(DrawStore.batch, status.shownLeft(kind))
                HStack(spacing: 12) {
                    if many >= 2 {
                        StagePill(text: L("v13_draw_n", many), glass: true) { onDraw(kind, many) }
                            .containerRelativeFrame(.horizontal) { w, _ in (w - 32 - 36 - 12) * 0.42 }
                            .accessibilityIdentifier("draw-\(key)-many")
                    }
                    StagePill(text: L("sb_draw_one")) { onDraw(kind, 1) }
                        .accessibilityIdentifier("draw-\(key)-action")
                }
            } else if kind == .free {
                StagePill(text: L("dv2_action_free_info")) { onFreeInfo() }
                    .accessibilityIdentifier("draw-\(key)-action")
            } else if !status.walletLinked && status.giftOnLink > 0 {
                // 상급 기회가 없고 지갑 주소를 연결한 적이 없으면 여기서 바로 연결(안드로이드 블록체인 판 `PremiumMode.Connect`)
                StagePill(text: L("dv2_action_connect", status.giftOnLink)) { onConnect() }
                    .accessibilityIdentifier("draw-\(key)-connect")
            } else {
                // 그 밖에 상급 기회가 없으면 받는 길로(기회 받는 방법의 상급 쪽 — 상급 상자)
                StagePill(text: L("dv2_rules_title")) { onOdds() }
                    .accessibilityIdentifier("draw-\(key)-action")
            }
        } else if signInRequired {
            StagePill(text: L("dv2_action_sign_in"), enabled: false) {}
        } else if statusFailed {
            StagePill(text: L("dv2_action_reload")) { onReload() }
        } else {
            StagePill(text: L("dv2_action_loading"), enabled: false) {}
        }
    }

    // MARK: - SUP로 상자 사기(안드로이드 `DrawBoxBuyCard`)

    private var buyRows: [BoxStatus.Kind] {
        guard status != nil, let boxes = boxes, !signInRequired else { return [] }
        return [BoxStatus.Kind.normal, .premium].filter { boxes.block($0) != .notSelling }
    }

    private func buyCard(_ kinds: [BoxStatus.Kind]) -> some View {
        WhiteCard {
            HStack(spacing: 0) {
                Button { onShop() } label: {
                    Text(L("sb_buy_with_sup")).font(StepUpFont.sans(17, .bold)).tracking(-0.03 * 17).foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                Button { onOdds() } label: {
                    Text(L("dv2_rules_odds")).font(StepUpFont.sans(14, .semibold)).foregroundStyle(StepUpColors.accentText)
                        .padding(.horizontal, 8).padding(.vertical, 12)
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 16).padding(.trailing, 8).padding(.top, 6)
            ForEach(Array(kinds.enumerated()), id: \.offset) { pair in
                if pair.offset > 0 { CardDivider() }
                if let boxes = boxes { buyRow(pair.element, boxes) }
            }
        }
        .accessibilityIdentifier("draw-box-buy")
    }

    private func buyRow(_ kind: BoxStatus.Kind, _ boxes: BoxStatus) -> some View {
        let normal = kind == .normal
        let ink = normal ? ShoePalette.stageBlue : ShoePalette.cardViolet
        let block = boxes.block(kind)
        let limit = normal ? boxes.normalLimit : boxes.premiumLimit
        let bought = normal ? boxes.normalBought : boxes.premiumBought
        let sub: String
        switch block {
        case .limit: sub = L(normal ? "boxes_block_limit_day" : "boxes_block_limit_week")
        case .balance: sub = L("boxes_block_balance")
        default: sub = L(normal ? "sb_left_today" : "sb_left_week", max(0, limit - bought))
        }
        return HStack(spacing: 0) {
            BoxArt(kind: normal ? .free : .premium).frame(width: 72)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(L(normal ? "boxes_normal" : "boxes_premium")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                NumText(text: L("price_sup", EconomyFormat.sup(boxes.price(kind))), numSize: 20, color: ink, unitSize: 13)
                Text(sub).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Spacer().frame(width: 10)
            Button { onBuy(kind) } label: {
                Text(L("boxes_buy")).font(StepUpFont.sans(16, .extraBold)).foregroundStyle(block == nil ? Color.white : StepUpColors.tertiaryLabel)
                    .lineLimit(1).padding(.horizontal, 16).frame(minWidth: 72, minHeight: 44)
                    .background(Capsule().fill(block == nil ? ink : StepUpColors.fill))
            }
            .buttonStyle(PressScale())
            .disabled(block != nil)
            .accessibilityIdentifier("draw-box-buy-\(normal ? "normal" : "premium")-action")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 80)
    }
}

extension BoxStatus.Kind: Identifiable {
    var id: String { rawValue }
}

// MARK: - 뽑은 뒤(꽉 찬 화면)

/// 안드로이드 `DrawRequestScreen` → `DrawOpeningScreen` → `DrawResultScreen`, 여러 번이면 `DrawBatchScreen` → `DrawBatchResultScreen`
struct DrawFlowCover: View {
    @Environment(AppModel.self) private var model
    let openShoe: (Int64) -> Void
    let close: () -> Void

    @State private var opened: Int64?
    @State private var batchDone = false

    private var draws: DrawStore { model.draws }

    /// 여러 번 뽑기 — 뽑는 중과 다 받은 뒤가 같은 화면(뒤집은 카드가 그대로 남게)
    private var batch: (kind: DrawKind, total: Int, got: [Int64], done: Bool)? {
        if let outcome = draws.outcome, outcome.total > 1 {
            return (outcome.kind, outcome.total, outcome.shoeIds, true)
        }
        if case .drawing(let kind, done: _, total: let total) = draws.phase, total > 1 {
            return (kind, total, draws.batchGot, false)
        }
        return nil
    }

    var body: some View {
        Group {
            if let outcome = draws.outcome, outcome.total > 1, batchDone || outcome.shoeIds.isEmpty {
                DrawBatchResultView(outcome: outcome, shoes: outcome.shoeIds.compactMap { model.shoes.sneaker($0) }, name: { model.shoes.name($0) },
                                    again: min(DrawStore.batch, draws.status?.shownLeft(outcome.kind) ?? 0),
                                    onAgain: { n in Task { await draws.draw(outcome.kind, count: n) } }, openShoe: openShoe, close: close)
            } else if let batch {
                DrawBatchView(kind: batch.kind, total: batch.total, shoes: batch.got.compactMap { model.shoes.sneaker($0) },
                              got: batch.got.count, name: { model.shoes.name($0) }, done: batch.done) { batchDone = true }
            } else if let outcome = draws.outcome {
                if let id = outcome.shoeIds.first, let shoe = model.shoes.sneaker(id) {
                    if opened == id {
                        DrawResultView(outcome: outcome, shoe: shoe, name: model.shoes.name(shoe), stats: model.shoes.stats(shoe),
                                       canAgain: (draws.status?.canDraw(outcome.kind) ?? false) && (outcome.left ?? 0) > 0,
                                       onAgain: { Task { await draws.draw(outcome.kind) } }, openShoe: openShoe, close: close)
                    } else {
                        DrawOpeningView(kind: outcome.kind, shoe: shoe) { opened = id }
                    }
                } else {
                    Color.clear.onAppear(perform: close)
                }
            } else {
                switch draws.phase {
                case .drawing(let kind, done: _, total: _), .checking(let kind):
                    DrawRequestView(kind: kind, close: close)
                case .idle:
                    Color.clear
                }
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .onChange(of: draws.busy) { _, busy in if busy { batchDone = false } }
    }
}

/// 흐름 머리(안드로이드 `DrawFlowBar` — 높이 56, 뒤로 · 가운데 제목 18 Bold · 오른쪽)
private struct DrawFlowBar<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ZStack {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("cd_back"))
                Spacer()
                trailing()
            }
            Text(title).font(StepUpFont.sans(18, .bold)).foregroundStyle(StepUpColors.label).lineLimit(1)
                .padding(.horizontal, 60).accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 56)
    }
}

/// 흐름 큰 제목(가운데, 기울인 굵은 28) · 한 줄(15 Medium)
private struct DrawFlowHeadline: View {
    let title: String
    let sub: String?

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(StepUpFont.sans(28, .black)).italic().foregroundStyle(StepUpColors.label).multilineTextAlignment(.center)
            if let sub {
                Text(sub).ui(15, .medium, line: 1.45).foregroundStyle(StepUpColors.secondaryLabel).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// DRAW10 — 결과 확인 중(버튼 없음, 섞는 소리는 DrawStore 가 낸다)
private struct DrawRequestView: View {
    let kind: DrawKind
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DrawFlowBar(title: L("dv2_check_header"), onBack: close) { EmptyView() }
            ScrollView {
                VStack(spacing: 0) {
                    DrawFlowHeadline(title: L("draw_blue_request_head"), sub: L("draw_blue_request_sub")).padding(.top, 20)
                    ZStack(alignment: .bottom) {
                        StageRing(alpha: 0.35, centerY: 0.86, width: 0.46).colorMultiply(StepUpColors.primary)
                        BoxArt(kind: kind).frame(maxWidth: 280).padding(.bottom, 30)
                    }
                    .frame(maxWidth: 420).frame(height: 260).padding(.top, 16)
                    ProgressView().controlSize(.large).padding(.top, 18)
                    Text(L("dv2_wait")).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 12).padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
            }
        }
        .accessibilityIdentifier("draw-requesting")
    }
}

/// DRAW11 — 상자 열기(약 2초, 동작 줄이기면 0.2초 · 건너뛰기). 몸통 · 뚜껑 그림으로 뚜껑이 열리고 신발이 올라온다
private struct DrawOpeningView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: DrawKind
    let shoe: ServerSneaker
    let finish: () -> Void
    @State private var start = Date()

    var body: some View {
        VStack(spacing: 0) {
            DrawFlowBar(title: L(kind == .free ? "dv2_free" : "dv2_premium"), onBack: finish) {
                Button(action: finish) {
                    Text(L("dv2_skip")).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel).padding(.horizontal, 12).frame(minHeight: 48)
                }
            }
            ScrollView {
                VStack(spacing: 0) {
                    DrawFlowHeadline(title: L("draw_blue_opening_head"), sub: nil).padding(.top, 16)
                    UnboxingStage(shoe: shoe, kind: kind, start: start, reduced: reduceMotion || AccountPrefs.reducedMotion)
                        .frame(maxWidth: 420)
                        .padding(.top, 8)
                    Text(L("draw_blue_opening_note")).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center).padding(.top, 8).padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
            }
        }
        .task {
            FeedbackCue.drawFlip.play()
            let reduced = reduceMotion || AccountPrefs.reducedMotion
            start = Date()
            try? await Task.sleep(for: .milliseconds(reduced ? 200 : 2_000))
            finish()
        }
        .accessibilityIdentifier("draw-opening")
    }
}

/// DRAW12 · 13 · 14 — 빵빠레 위 등급 칩 · 이름(32) · No. · 신발 · 능력치 넷 · 남은 수 · 닫기 + 한 번 더 뽑기
struct DrawResultView: View {
    let outcome: DrawStore.Outcome
    let shoe: ServerSneaker
    let name: String
    let stats: [V3Stat]
    let canAgain: Bool
    let onAgain: () -> Void
    let openShoe: (Int64) -> Void
    let close: () -> Void
    @State private var share: Image?

    var body: some View {
        let white = Color.white
        ZStack {
            DrawFanfare(rarity: shoe.rarity)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if let share {
                        ShareLink(item: share, message: Text(L("v13_draw_share_new", name)),
                                  preview: SharePreview(L("share_sheet_title"), image: share)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(white)
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel(L("v13_draw_share"))
                    }
                }
                .frame(minHeight: 56)
                VStack(spacing: 0) {
                    GradeChip(rarity: shoe.rarity, inverted: true, big: true)
                    Text(name).font(StepUpFont.sans(32, .extraBold)).foregroundStyle(white)
                        .multilineTextAlignment(.center).lineLimit(2).lineSpacing(6).padding(.top, 12)
                    NumText(text: String(format: "No.%04lld", shoe.serialNumber), numSize: 18, color: white.opacity(0.72), unitSize: 16)
                        .padding(.top, 6)
                }
                .accessibilityElement(children: .combine)
                ZStack {
                    StageRing(centerY: 0.80, width: 0.40, height: 30)
                    ShoeImage(shoe, trim: false).scaleEffect(1.3).offset(y: -8)
                }
                .aspectRatio(1.3, contentMode: .fit)
                .frame(maxWidth: 420)
                .frame(maxHeight: .infinity)
                .accessibilityLabel(L("dv2_result_cd", name, shoe.rarity.title))
                resultStats
                HStack(spacing: 8) {
                    Text(L(outcome.kind == .free ? "dv2_result_free_left" : "dv2_result_premium_left"))
                        .font(StepUpFont.sans(15, .semibold)).foregroundStyle(white.opacity(0.72))
                    if let left = outcome.left {
                        NumText(text: L("dv2_count", left), numSize: 20, color: white, unitSize: 14)
                    } else {
                        Text(L("dv2_pending_value")).font(StepUpFont.sans(15, .bold)).foregroundStyle(white)
                    }
                }
                .padding(.top, 14)
                if canAgain {
                    Button { openShoe(shoe.id) } label: {
                        Text(L("dv2_open_shoes")).font(StepUpFont.sans(15, .bold)).foregroundStyle(white.opacity(0.85))
                            .padding(.horizontal, 12).frame(minHeight: 52)
                    }
                    .padding(.top, 2)
                } else {
                    Spacer().frame(height: 14)
                }
                HStack(spacing: 12) {
                    StagePill(text: L("dv2_close"), glass: true, action: close)
                        .containerRelativeFrame(.horizontal) { w, _ in (w - 40 - 12) * 0.42 }
                    if canAgain {
                        StagePill(text: L("dv2_draw_again"), ink: ShoePalette.resultNavy) {
                            onAgain()
                        }
                    } else {
                        StagePill(text: L("dv2_open_shoes"), ink: ShoePalette.resultNavy) { openShoe(shoe.id) }
                    }
                }
                .frame(minHeight: 58)
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 20)
        }
        .task {
            FeedbackCue.reveal(shoe.rarity).play()
            let renderer = ImageRenderer(content: DrawShareCard(shoe: shoe, name: name, summary: nil, title: L("v13_draw_new_shoe")))
            renderer.scale = 3
            if let image = renderer.uiImage { share = Image(uiImage: image) }
        }
        .accessibilityIdentifier("draw-result")
    }

    /// 능력치 넷 — 이름(15 SemiBold 78%) 위 · 값(30 숫자) 아래, 고르게
    private var resultStats: some View {
        return HStack(spacing: 0) {
            ForEach(stats) { stat in
                VStack(spacing: 2) {
                    Text(stat.label).font(StepUpFont.sans(15, .semibold)).foregroundStyle(Color.white.opacity(0.78))
                    switch stat.value {
                    case .number(let n, let unit):
                        NumText(text: unit.map { $0 == "%" ? n + $0 : L("v4s_minutes", n) } ?? n, numSize: 30, color: .white, unitSize: 15)
                    case .words(let w):
                        Text(w).font(StepUpFont.sans(20, .bold)).foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// S-408 — 뽑는 중: 큰 카드 한 장(뒷면 → 가장 좋은 신발) · 아래 작은 카드 다섯 칸씩(받은 만큼 0.12초 간격으로 뒤집기)
struct DrawBatchView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: DrawKind
    let total: Int
    let shoes: [ServerSneaker]
    /// 받은 수(서버가 답한 만큼)
    let got: Int
    let name: (ServerSneaker) -> String
    let done: Bool
    let onDone: () -> Void

    @State private var turns: [Int: Double] = [:]
    @State private var bigTurn: Double = 0

    private var best: ServerSneaker? { shoes.max { ($0.rarity.order, $1.id) < ($1.rarity.order, $0.id) } }
    private var reduced: Bool { reduceMotion || AccountPrefs.reducedMotion }

    var body: some View {
        VStack(spacing: 0) {
            DrawFlowBar(title: L("v13_draw_drawing"), onBack: { if done { onDone() } }) {
                if done {
                    Button(action: onDone) {
                        Text(L("dv2_skip")).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel).padding(.horizontal, 12).frame(minHeight: 48)
                    }
                }
            }
            ScrollView {
                VStack(spacing: 0) {
                    TurnCard(turn: bigTurn, back: { DrawCardBack(premium: kind == .premium, big: true) }) {
                        if let best { V12ShoeCard(shoe: best, name: name(best)) }
                    }
                    .frame(maxWidth: 220)
                    .containerRelativeFrame(.horizontal) { w, _ in min(220, w * 0.5) }
                    .padding(.top, 16)
                    .accessibilityLabel(L("v13_draw_drawing_cd", min(got, total), total))
                    Spacer().frame(height: 36)
                    VStack(spacing: 12) {
                        ForEach(Array(stride(from: 0, to: total, by: 5)), id: \.self) { start in
                            HStack(spacing: 8) {
                                ForEach(start..<start + 5, id: \.self) { i in
                                    if i < total {
                                        TurnCard(turn: turns[i] ?? 0, back: { DrawCardBack(premium: kind == .premium, big: false) }) {
                                            if i < shoes.count { V12ShoeCard(shoe: shoes[i], name: "", mini: true) }
                                        }
                                        .frame(maxWidth: .infinity)
                                    } else {
                                        Color.clear.frame(maxWidth: .infinity)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .onChange(of: got, initial: true) { _, count in
            for i in 0..<min(count, total) where turns[i] == nil {
                turns[i] = 0
                let delay = 0.12 * Double(i % 5)
                if reduced {
                    turns[i] = 1
                } else {
                    withAnimation(.easeInOut(duration: 0.48).delay(delay)) { turns[i] = 1 }
                }
            }
        }
        .task(id: done) {
            guard done, best != nil else { return }
            if !reduced { try? await Task.sleep(for: .milliseconds(600)) }
            SoundPlayer.shared.stop(.drawShuffle)
            FeedbackCue.drawFlip.play()
            if reduced { bigTurn = 1 } else { withAnimation(.easeInOut(duration: 0.9)) { bigTurn = 1 } }
            if !reduced { try? await Task.sleep(for: .milliseconds(900)) }
            if let best { FeedbackCue.reveal(best.rarity).play() }
            try? await Task.sleep(for: .milliseconds(reduced ? 200 : 700))
            onDone()
        }
        .accessibilityIdentifier("draw-batch")
    }
}

/// S-364 — 빵빠레(가장 높은 등급, 가운데 0.3) 위 "N회 뽑기"(34) · 등급별 수 칩 · 받은 신발 두 줄 카드 · 한 번 더 N회 · 확인
struct DrawBatchResultView: View {
    let outcome: DrawStore.Outcome
    let shoes: [ServerSneaker]
    let name: (ServerSneaker) -> String
    let again: Int
    let onAgain: (Int) -> Void
    let openShoe: (Int64) -> Void
    let close: () -> Void
    @State private var share: Image?

    private var best: ServerSneaker? { shoes.max { ($0.rarity.order, $1.id) < ($1.rarity.order, $0.id) } }

    var body: some View {
        ZStack {
            DrawFanfare(rarity: best?.rarity ?? .common, centerY: 0.3)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if let share, let best {
                        ShareLink(item: share, message: Text(L("v13_draw_share_ten", shoes.count, best.rarity.title)),
                                  preview: SharePreview(L("share_sheet_title"), image: share)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel(L("v13_draw_share"))
                    }
                }
                .frame(minHeight: 56)
                Text(L("v13_draw_n", shoes.count)).font(StepUpFont.sans(34, .extraBold)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    ForEach(Array(counts.enumerated()), id: \.offset) { pair in
                        NumText(text: L("v13_draw_tier_count", pair.element.0.title, pair.element.1), numSize: 19, color: .white, unitSize: 17)
                            .padding(.horizontal, 18).padding(.vertical, 8)
                            .background(Capsule().fill(pair.element.0.tierColor))
                    }
                }
                .padding(.top, 14)
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(Array(stride(from: 0, to: shoes.count, by: 2)), id: \.self) { start in
                            HStack(spacing: 12) {
                                BatchCard(shoe: shoes[start], name: name(shoes[start])) { openShoe(shoes[start].id) }
                                if start + 1 < shoes.count {
                                    BatchCard(shoe: shoes[start + 1], name: name(shoes[start + 1])) { openShoe(shoes[start + 1].id) }
                                } else {
                                    Color.clear.frame(maxWidth: .infinity)
                                }
                            }
                        }
                        if let note = noteText {
                            Text(note).ui(14, .medium, line: 1.4).foregroundStyle(Color.white.opacity(0.8)).multilineTextAlignment(.center).padding(.top, 4)
                        }
                        if let left = outcome.left {
                            Text(L("v13_draw_left", left)).ui(14, .semibold).foregroundStyle(Color.white.opacity(0.8))
                        }
                    }
                    .padding(.top, 18).padding(.bottom, 8)
                }
                HStack(spacing: 12) {
                    if again >= 2 {
                        StagePill(text: L("v13_draw_again_n", again), glass: true) {
                            onAgain(again)
                        }
                        .containerRelativeFrame(.horizontal) { w, _ in (w - 32 - 12) * 0.42 }
                    }
                    StagePill(text: L("v13_draw_ok"), ink: ShoePalette.resultNavy, action: close)
                }
                .padding(.top, 8).padding(.bottom, 12)
            }
            .padding(.horizontal, 16)
        }
        .task {
            guard let best else { return }
            let summary = counts.map { L("v13_draw_tier_count", $0.0.title, $0.1) }.joinedShown()
            let renderer = ImageRenderer(content: DrawShareCard(shoe: best, name: name(best), summary: summary,
                                                                title: L("v13_draw_batch_title", shoes.count)))
            renderer.scale = 3
            if let image = renderer.uiImage { share = Image(uiImage: image) }
        }
        .accessibilityIdentifier("draw-batch-result")
    }

    private var noteText: String? {
        if outcome.unsure { return L("v13_draw_unsure") }
        if outcome.stop != nil { return L("v13_draw_stopped", outcome.total, shoes.count) }
        return nil
    }

    /// 등급별 수 — 높은 등급부터
    private var counts: [(ShoeRarity, Int)] {
        ShoeRarity.allCases.reversed().compactMap { r in
            let n = shoes.filter { $0.rarity == r }.count
            return n > 0 ? (r, n) : nil
        }
    }
}

/// 받은 신발 한 장(안드로이드 `BatchCard`) — 등급 옅은 바탕(일반 흰), 오른쪽 위 등급 칩, 가운데 신발, 아래 이름(16 Bold #10192C). 레어부터 빛 테두리 3
private struct BatchCard: View {
    let shoe: ServerSneaker
    let name: String
    let action: () -> Void

    var body: some View {
        let glow = shoe.rarity != .common
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 24).fill(shoe.rarity.gradeTint)
                ShoeImage(shoe, trim: false).aspectRatio(1.7, contentMode: .fit).containerRelativeFrame(.horizontal) { w, _ in (w - 32 - 12) / 2 * 0.74 }
                    .padding(.top, 6).padding(.bottom, 34)
                VStack {
                    HStack { Spacer(); GradeChip(rarity: shoe.rarity) }.padding(.top, 10).padding(.trailing, 10)
                    Spacer()
                    Text(name).font(StepUpFont.sans(16, .bold)).foregroundStyle(ShoePalette.rgb(0x10192C)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 16).padding(.trailing, 12).padding(.bottom, 12)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 118)
            .overlay { if glow { RoundedRectangle(cornerRadius: 24).stroke(shoe.rarity.tierColor, lineWidth: 3) } }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: glow ? shoe.rarity.tierColor.opacity(0.5) : .clear, radius: 7)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("v13_draw_cell_cd", name, shoe.rarity.title))
    }
}

/// 공유 그림(9 : 16) — 가장 높은 등급 신발 · 이름 · 등급별 수 · 바닥 글
struct DrawShareCard: View {
    let shoe: ServerSneaker
    let name: String
    let summary: String?
    let title: String

    var body: some View {
        VStack(spacing: 18) {
            Text(title).font(StepUpFont.sans(22, .bold)).foregroundStyle(Color.white.opacity(0.8))
            ShoeImage(shoe).frame(width: 300, height: 220)
            GradeChip(rarity: shoe.rarity, inverted: true, big: true)
            Text(name).font(StepUpFont.sans(26, .extraBold)).foregroundStyle(.white).multilineTextAlignment(.center)
            if let summary {
                Text(summary).font(StepUpFont.sans(16, .semibold)).foregroundStyle(Color.white.opacity(0.75)).multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            Text(L("share_card_footer")).font(StepUpFont.sans(14, .medium)).foregroundStyle(Color.white.opacity(0.6))
        }
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
        .frame(width: 360, height: 640)
        .background(LinearGradient(colors: [ShoePalette.resultNavyDeep, ShoePalette.resultNavy], startPoint: .top, endPoint: .bottom))
    }
}
