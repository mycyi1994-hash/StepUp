import SwiftUI

/// 뽑기(안드로이드 `MysteryBoxScreen` · `DrawHome` · `DrawBatchScreens` · `DrawSheets` · `BoxSheets`) — 스토어 판과 같다.
/// 무료 뽑기 · 10회(한 번씩 차례로) · 상급은 선물(GIFT)이 있을 때만 · 확률 시트 · 상자 받는 곳 · 상자 사기 · 결과를 잃으면 이어 확인.
struct DrawView: View {
    @Environment(AppModel.self) private var model
    let openShoe: (Int64) -> Void

    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case odds, boxes
        var id: String { rawValue }
    }

    private var draws: DrawStore { model.draws }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let status = draws.status {
                    if draws.pending != nil {
                        pendingCard
                    }
                    freeCard(status)
                    if status.rewardLeft > 0 {
                        premiumCard(status)
                    }
                    links
                } else if draws.statusFailed {
                    StateMessage(title: L("dv2_load_failed_title"), detail: L("dv2_load_failed_body"),
                                 actionTitle: L("dv2_action_reload")) { Task { await draws.refresh() } }
                } else {
                    ProgressView(L("draw_blue_subtitle_loading")).frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 24)
        }
        .refreshable { await draws.refresh() }
        .task { await draws.refresh() }
        .overlay { if draws.busy { drawingOverlay } }
        .sheet(item: $sheet) { which in
            switch which {
            case .odds: DrawOddsSheet()
            case .boxes: BoxesSheet()
            }
        }
        .sheet(isPresented: Binding(get: { draws.outcome != nil }, set: { if !$0 { draws.outcome = nil } })) {
            if let outcome = draws.outcome {
                DrawResultSheet(outcome: outcome, openShoe: { id in
                    draws.outcome = nil
                    openShoe(id)
                })
            }
        }
        .overlay(alignment: .bottom) {
            if let added = draws.runReward {
                ToastText(text: L("dv2_run_reward", added))
                    .accessibilityIdentifier("draw-run-reward")
                    .task {
                        try? await Task.sleep(for: .seconds(3))
                        draws.runReward = nil
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: draws.runReward)
        .alert(L("dv2_stop_title"), isPresented: Binding(get: { draws.notice != nil }, set: { if !$0 { draws.notice = nil } })) {
            Button(L("dv2_ok"), role: .cancel) { draws.notice = nil }
        } message: {
            Text([L(draws.notice?.textKey ?? "dv2_stop_other"), L("dv2_stop_unused")].joined(separator: "\n"))
        }
    }

    private var pendingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("dv2_check_header"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            Text(L("dv2_check_note"))
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
            PrimaryButton(title: L("dv2_action_check"), arrow: false) { Task { await draws.checkPending() } }
                .accessibilityIdentifier("draw-check")
        }
        .padding(16)
        .stepUpCard()
    }

    private func freeCard(_ status: DrawStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("dv2_free"))
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                Spacer()
                Text(L("dv2_count", status.freeLeft))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityIdentifier("draw-free-left")
            }
            if status.signupLeft > 0 {
                Text(L("draw_blue_free_breakdown", status.signupLeft, max(0, status.dailyLeft)))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if status.freeLeft == 0 {
                Text(L("dv2_free_empty_title"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            drawButtons(.free, left: status.shownLeft(.free), canDraw: status.canDraw(.free), title: L("dv2_action_free"))
        }
        .padding(16)
        .stepUpCard()
    }

    private func premiumCard(_ status: DrawStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("dv2_premium"))
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                Spacer()
                Text(L("dv2_count", status.shownLeft(.premium)))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityIdentifier("draw-premium-left")
            }
            Text(L("dv2_premium_now"))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            drawButtons(.premium, left: status.shownLeft(.premium), canDraw: status.canDraw(.premium), title: L("dv2_action_premium"))
        }
        .padding(16)
        .stepUpCard()
    }

    @ViewBuilder private func drawButtons(_ kind: DrawKind, left: Int, canDraw: Bool, title: String) -> some View {
        let blocked = draws.busy || draws.pending != nil
        PrimaryButton(title: title, state: canDraw && !blocked ? .idle : .disabled, arrow: false) {
            Task { await draws.draw(kind) }
        }
        .accessibilityIdentifier("draw-\(kind.rawValue.lowercased())-one")
        if left >= 2 {
            let count = min(DrawStore.batch, left)
            SecondaryButton(title: L("v13_draw_n", count), enabled: canDraw && !blocked) {
                Task { await draws.draw(kind, count: count) }
            }
            .accessibilityIdentifier("draw-\(kind.rawValue.lowercased())-many")
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            linkRow(L("boxes_title"), detail: L("boxes_sub")) { sheet = .boxes }
                .accessibilityIdentifier("draw-boxes")
            Divider().overlay(StepUpColors.separator)
            linkRow(L("dv2_rules_odds"), detail: nil) { sheet = .odds }
                .accessibilityIdentifier("draw-odds")
        }
        .padding(.horizontal, 16)
        .stepUpCard()
    }

    private func linkRow(_ title: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    if let detail {
                        Text(detail)
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var drawingOverlay: some View {
        ZStack {
            StepUpColors.sheetScrim.ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().tint(StepUpColors.onPrimary)
                switch draws.phase {
                case .drawing(_, done: let done, total: let total) where total > 1:
                    Text(L("v13_draw_drawing_cd", min(done + 1, total), total))
                case .checking:
                    Text(L("dv2_check_head"))
                default:
                    Text(L("draw_blue_request_head"))
                }
            }
            .stepUpText(StepUpType.rowTitle)
            .foregroundStyle(StepUpColors.onPrimary)
            .padding(24)
            .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(Color.black.opacity(0.7)))
        }
        .accessibilityIdentifier("draw-busy")
    }
}

/// 뽑기 결과 — 뒷면 카드가 차례로 뒤집히며 공개(안드로이드 `DrawFlowScreens` · `DrawBatchScreens`). 한 켤레면 크게, 여럿이면 3칸 격자.
/// 뒤집을 때 sfx_gacha_flip, 다 뒤집으면 가장 높은 등급의 공개 소리 하나. 모션 줄이기면 바로 앞면.
/// 상자를 연 것도 뽑기라 같은 연출이다(산 상자는 뽑기 수로 쌓인다).
struct DrawResultSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let outcome: DrawStore.Outcome
    let openShoe: (Int64) -> Void

    /// 앞면이 된 카드 수
    @State private var shown = 0
    @State private var shareImage: Image?

    private var shoes: [ServerSneaker] { outcome.shoeIds.compactMap { model.shoes.sneaker($0) } }
    private var best: ServerSneaker? { shoes.max { ($0.rarity.order, $1.id) < ($1.rarity.order, $0.id) } }
    private var revealed: Bool { shown >= shoes.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    SheetHeader(title: outcome.total > 1 ? L("v13_draw_batch_title", outcome.total)
                                                         : (outcome.kind == .free ? L("dv2_result_free") : L("dv2_result_premium"))) { dismiss() }
                    if revealed, let shareImage, let best {
                        ShareLink(item: shareImage, message: Text(shareText(best)),
                                  preview: SharePreview(L("share_sheet_title"), image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(StepUpColors.label)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(L("v13_draw_share"))
                        .accessibilityIdentifier("draw-share")
                    }
                }
                if shoes.count == 1, let shoe = shoes.first {
                    VStack(spacing: 10) {
                        FlipCard(faceUp: shown > 0) {
                            GradeStage(shoe: shoe)
                        }
                        .frame(maxWidth: 320)
                        RarityTag(rarity: shoe.rarity).opacity(revealed ? 1 : 0)
                        Text(model.shoes.name(shoe))
                            .stepUpText(StepUpType.section)
                            .foregroundStyle(StepUpColors.label)
                            .multilineTextAlignment(.center)
                            .opacity(revealed ? 1 : 0)
                        Text(L("dv2_result_added"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                            .opacity(revealed ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(revealed ? L("dv2_result_cd", model.shoes.name(shoe), shoe.rarity.title) : "")
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(Array(shoes.enumerated()), id: \.element.id) { pair in
                            let shoe = pair.element
                            Button { openShoe(shoe.id) } label: {
                                FlipCard(faceUp: pair.offset < shown) {
                                    VStack(spacing: 4) {
                                        GradeStage(shoe: shoe, small: true)
                                        RarityTag(rarity: shoe.rarity)
                                    }
                                    .padding(6)
                                }
                            }
                            .buttonStyle(PressScale())
                            .disabled(!revealed)
                            .accessibilityLabel(pair.offset < shown ? L("v13_draw_cell_cd", model.shoes.name(shoe), shoe.rarity.title) : "")
                        }
                    }
                }
                if revealed {
                    if let left = outcome.left {
                        ValueRow(title: outcome.kind == .free ? L("dv2_result_free_left") : L("dv2_result_premium_left"),
                                 value: L("dv2_count", left))
                    }
                    if outcome.unsure {
                        Text(L("v13_draw_unsure"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                    } else if outcome.stop != nil {
                        Text(L("v13_draw_stopped", outcome.total, outcome.shoeIds.count))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    PrimaryButton(title: L("v13_draw_ok"), arrow: false) { dismiss() }
                        .accessibilityIdentifier("draw-result-ok")
                    if outcome.shoeIds.count == 1, let id = outcome.shoeIds.first {
                        SecondaryButton(title: L("dv2_open_shoes")) { openShoe(id) }
                    }
                } else {
                    SecondaryButton(title: L("dv2_skip")) { revealAll() }
                        .accessibilityIdentifier("draw-reveal-all")
                }
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
        .interactiveDismissDisabled(!revealed)
        .task { await reveal() }
    }

    /// 한 장씩 뒤집는다(첫 장 0.45초 뒤, 그다음 0.3초 간격)
    private func reveal() async {
        if reduceMotion || AccountPrefs.reducedMotion {
            revealAll()
            return
        }
        try? await Task.sleep(for: .milliseconds(450))
        while shown < shoes.count {
            if Task.isCancelled { return }
            FeedbackCue.drawFlip.play()
            withAnimation(.easeInOut(duration: 0.35)) { shown += 1 }
            try? await Task.sleep(for: .milliseconds(shoes.count > 1 ? 300 : 400))
        }
        finish()
    }

    private func revealAll() {
        guard !revealed else { return }
        withAnimation(.easeInOut(duration: 0.25)) { shown = shoes.count }
        finish()
    }

    private func finish() {
        guard shareImage == nil, let best else { return }
        FeedbackCue.reveal(best.rarity).play()
        let card = DrawShareCard(shoe: best, name: model.shoes.name(best),
                                 summary: shoes.count > 1 ? tierSummary : nil,
                                 title: shoes.count > 1 ? L("v13_draw_batch_title", shoes.count) : L("v13_draw_new_shoe"))
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
    }

    /// 등급별 수(높은 등급부터) — "레전더리 1, 레어 3"
    private var tierSummary: String {
        ShoeRarity.allCases.reversed().compactMap { rarity -> String? in
            let n = shoes.filter { $0.rarity == rarity }.count
            return n > 0 ? L("v13_draw_tier_count", rarity.title, n) : nil
        }.joinedShown()
    }

    private func shareText(_ best: ServerSneaker) -> String {
        shoes.count > 1 ? L("v13_draw_share_ten", shoes.count, best.rarity.title) : L("v13_draw_share_new", model.shoes.name(best))
    }
}

/// 뒷면 ↔ 앞면 카드(y 축으로 돌린다)
struct FlipCard<Front: View>: View {
    let faceUp: Bool
    @ViewBuilder let front: () -> Front

    var body: some View {
        ZStack {
            front()
                .opacity(faceUp ? 1 : 0)
                .rotation3DEffect(.degrees(faceUp ? 0 : -180), axis: (x: 0, y: 1, z: 0))
            CardBack()
                .opacity(faceUp ? 0 : 1)
                .rotation3DEffect(.degrees(faceUp ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        }
    }
}

/// 카드 뒷면 — 남색 면 · 로고 글자
private struct CardBack: View {
    var body: some View {
        GradeOctagon()
            .fill(LinearGradient(colors: [Color(red: 0.07, green: 0.16, blue: 0.38), Color(red: 0.03, green: 0.07, blue: 0.16)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(GradeOctagon().stroke(Color.white.opacity(0.35), lineWidth: 2))
            .overlay(
                Text("StepUP")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.85))
                    .minimumScaleFactor(0.4)
                    .padding(8)
            )
            .aspectRatio(GradeStage.ratio, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

/// 공유 그림(9 : 16) — 가장 높은 등급 신발 · 이름 · 등급별 수 · 바닥 글
private struct DrawShareCard: View {
    let shoe: ServerSneaker
    let name: String
    let summary: String?
    let title: String

    var body: some View {
        VStack(spacing: 18) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.8))
            GradeStage(shoe: shoe).frame(width: 300)
            Text(shoe.rarity.title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(shoe.rarity.color)
            Text(name)
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
            if let summary {
                Text(summary)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            Text(L("share_card_footer"))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.6))
        }
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
        .frame(width: 360, height: 640)
        .background(LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.16), Color(red: 0.07, green: 0.16, blue: 0.38)],
                                   startPoint: .top, endPoint: .bottom))
    }
}

/// 등급별 확률(서버 `draw_odds` — 뽑기가 쓰는 표 그대로). 못 읽었으면 표를 두지 않는다
struct DrawOddsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: L("dv2_rules_title")) { dismiss() }
                VStack(alignment: .leading, spacing: 8) {
                    ValueRow(title: L("dv2_rules_daily"), value: L("dv2_free"))
                    ValueRow(title: L("dv2_rules_signup"), value: L("dv2_free"))
                }
                .padding(16)
                .stepUpCard()
                if let odds = model.draws.odds {
                    Text(L("dv2_rules_odds"))
                        .stepUpText(StepUpType.section)
                        .foregroundStyle(StepUpColors.label)
                    table(L("dv2_free"), odds.free)
                    if !odds.premium.isEmpty { table(L("dv2_premium"), odds.premium) }
                }
                Text(L("dv2_rules_note"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("draw-odds-sheet")
    }

    private func table(_ title: String, _ rows: [(ShoeRarity, Int)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                ValueRow(title: pair.element.0.title, value: DrawOdds.percent(pair.element.1) + "%", valueColor: pair.element.0.color)
            }
        }
        .padding(16)
        .stepUpCard()
    }
}

/// 상자 받는 곳 · 사기(서버 0116 `box_status` · `box_buy`). 산 상자는 무료(일반) · 상급 뽑기 수로 쌓인다 — 열기는 뽑기다.
/// 확률은 사기 화면에서 바로 확인할 수 있게 확률 표를 함께 둔다(App Store 3.1.1).
struct BoxesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirm: BoxStatus.Kind?
    @State private var buying = false
    @State private var line: String?
    /// 응답을 잃고 다시 눌러도 한 번만(같은 번호)
    @State private var request = EconomyAPI.requestId()

    private var draws: DrawStore { model.draws }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: L("boxes_title")) { dismiss() }
                if let boxes = draws.boxes {
                    Text(L("boxes_sub"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    receive(boxes)
                    buyCard(boxes, .normal)
                    buyCard(boxes, .premium)
                    if let line {
                        Text(line)
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.accentText)
                    }
                    if let odds = draws.odds {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("dv2_rules_odds"))
                                .stepUpText(StepUpType.rowTitle)
                                .foregroundStyle(StepUpColors.label)
                            oddsLine(L("boxes_normal"), odds.free)
                            if !odds.premium.isEmpty { oddsLine(L("boxes_premium"), odds.premium) }
                        }
                        .padding(16)
                        .stepUpCard()
                    }
                    Text(L("boxes_rules_note"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                } else if draws.boxesFailed {
                    StateMessage(title: L("boxes_failed"), actionTitle: L("boxes_retry")) { Task { await draws.refreshBoxes() } }
                } else {
                    ProgressView(L("boxes_loading")).frame(maxWidth: .infinity).padding(.top, 24)
                }
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
        .task { await draws.refreshBoxes() }
        .alert(confirm == .premium ? L("boxes_confirm_title_premium") : L("boxes_confirm_title_normal"),
               isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button(L("common_cancel"), role: .cancel) { confirm = nil }
            if let kind = confirm, let boxes = draws.boxes {
                Button(L("boxes_confirm_buy", EconomyFormat.sup(boxes.price(kind)))) {
                    Task { await buy(kind) }
                }
            }
        } message: {
            if let kind = confirm, let boxes = draws.boxes {
                Text(L(kind == .premium ? "boxes_confirm_body_premium" : "boxes_confirm_body_normal", EconomyFormat.sup(boxes.price(kind))))
            }
        }
    }

    private func receive(_ boxes: BoxStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ValueRow(title: L("boxes_check_in"), value: L("boxes_per_day", boxes.dailyFree))
            if !boxes.runBoxes.isEmpty {
                ValueRow(title: L("boxes_run", EconomyFormat.whole(boxes.stepsToday)),
                         value: L("boxes_entry_runs", boxes.runBoxes.filter(\.got).count, boxes.runBoxes.count))
            }
            if boxes.weekTarget > 0 {
                ValueRow(title: L("boxes_week", EconomyFormat.whole(boxes.stepsWeek)),
                         value: boxes.weekGot ? L("boxes_got") : L("boxes_steps_progress", EconomyFormat.whole(boxes.stepsWeek), EconomyFormat.whole(boxes.weekTarget)))
            }
            if boxes.streakDays > 0 {
                ValueRow(title: L("boxes_streak", boxes.streakDays), value: L("boxes_streak_value", boxes.streakDays))
            }
            ValueRow(title: L("boxes_levels"), value: L("boxes_levels_value"))
        }
        .padding(16)
        .stepUpCard()
    }

    private func buyCard(_ boxes: BoxStatus, _ kind: BoxStatus.Kind) -> some View {
        let block = boxes.block(kind)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind == .normal ? L("boxes_normal") : L("boxes_premium"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Spacer()
                Text(L("price_sup", EconomyFormat.sup(boxes.price(kind))))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
            }
            Text(kind == .normal ? L("boxes_buy_today", boxes.normalBought, boxes.normalLimit)
                                 : L("boxes_buy_week", boxes.premiumBought, boxes.premiumLimit))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            if let block {
                Text(blockText(block, kind))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.live)
            }
            SecondaryButton(title: L("boxes_buy_line", EconomyFormat.sup(boxes.price(kind))), enabled: block == nil && !buying) {
                confirm = kind
            }
            .accessibilityIdentifier("boxes-buy-\(kind.rawValue.lowercased())")
        }
        .padding(16)
        .stepUpCard()
    }

    private func oddsLine(_ title: String, _ rows: [(ShoeRarity, Int)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
            Text(rows.map { "\($0.0.title) \(DrawOdds.percent($0.1))%" }.joinedShown())
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.label)
        }
    }

    private func blockText(_ block: BoxStatus.Block, _ kind: BoxStatus.Kind) -> String {
        switch block {
        case .notSelling: return L("boxes_block_selling")
        case .limit: return kind == .normal ? L("boxes_block_limit_day") : L("boxes_block_limit_week")
        case .balance: return L("boxes_block_balance")
        }
    }

    private func buy(_ kind: BoxStatus.Kind) async {
        confirm = nil
        buying = true
        let answer = await draws.buy(kind, request: request)
        buying = false
        switch answer {
        case .bought(let kind):
            request = EconomyAPI.requestId()
            line = kind == .normal ? L("boxes_bought_normal") : L("boxes_bought_premium")
        case .refused(let key):
            request = EconomyAPI.requestId()
            if key == "boxes_block_limit_day", let boxes = draws.boxes {
                line = L("boxes_refused_limit_day", boxes.normalLimit)
            } else if key == "boxes_block_limit_week", let boxes = draws.boxes {
                line = L("boxes_refused_limit_week", boxes.premiumLimit)
            } else {
                line = L(key)
            }
        case .retry:
            line = L("boxes_retry_note")
        case .signIn:
            line = L("boxes_refused_sign_in")
        }
    }
}
