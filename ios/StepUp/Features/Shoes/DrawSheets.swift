import SwiftUI

/// 기회 받는 방법 3판(안드로이드 `RulesSheet` · `RulesContent` — 시안 05): 무료 / 상급 탭(상급 칸이 보일 때만), 받는 길(+N회 — 서버 수만),
/// 나오는 신발(등급 칩 · 그 등급 그림 · 확률 — 뽑기가 쓰는 서버 표 그대로). 확률을 못 읽으면 그 묶음을 두지 않는다
struct DrawOddsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var initialKind: DrawKind = .free

    var body: some View {
        let draws = model.draws
        CareSheet(onClose: { dismiss() }) {
            Text(L("dv2_rules_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).padding(.trailing, 48)
                .accessibilityAddTraits(.isHeader)
            DrawRulesContent(
                dailyTotal: draws.status?.dailyTotal ?? 0, odds: draws.odds,
                premiumShown: (draws.status?.rewardLeft ?? 0) > 0 || draws.pending?.kind == .premium, initialKind: initialKind
            )
            .padding(.top, 16)
        }
        .presentationDetents([.large])
        .task { await draws.refresh() }
        .accessibilityIdentifier("draw-sheet-rules")
    }
}

/// 기회 받는 방법의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다). 스토어 판 — 지갑 · 러닝 줄은 없다
struct DrawRulesContent: View {
    let dailyTotal: Int
    let odds: DrawOdds?
    let premiumShown: Bool
    let initialKind: DrawKind
    @State private var picked: DrawKind?

    var body: some View {
        let kind = premiumShown ? (picked ?? initialKind) : .free
        let premium = kind == .premium
        VStack(alignment: .leading, spacing: 0) {
            if premiumShown {
                HStack(spacing: 0) {
                    tab(L("dv2_free"), on: !premium) { picked = .free }
                    tab(L("dv2_premium"), on: premium) { picked = .premium }
                }
                .padding(6)
                .frame(height: 62)
                .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.fill))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.rim, lineWidth: 1))
            }
            let ways: [(String, String)] = premium
                ? [(L("boxes_premium"), L("dv2_plus_one"))]
                : (dailyTotal > 0 ? [(L("dv2_rules_daily"), L("dv2_count_plus", dailyTotal))] : []) + [(L("boxes_normal"), L("dv2_plus_one"))]
            HStack(spacing: 16) {
                BoxArt(kind: kind).frame(width: 120)
                VStack(spacing: 8) {
                    ForEach(Array(ways.enumerated()), id: \.offset) { _, way in
                        HStack {
                            Text(way.0).ui(17, .bold).foregroundStyle(StepUpColors.label)
                            Spacer(minLength: 8)
                            NumText(text: way.1, numSize: 20, color: premium ? ShoePalette.cardViolet : StepUpColors.accentText, unitSize: 13)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 6 + (premiumShown ? 16 : 0))
            .accessibilityIdentifier(premium ? "draw-rules-ways-premium" : "draw-rules-ways-free")
            if let rows = premium ? odds?.premium : odds?.free, !rows.isEmpty {
                Text(L("sb_odds_shoes")).ui(22, .extraBold).foregroundStyle(StepUpColors.label).padding(.top, 26)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                        oddsRow(row.0, row.1)
                    }
                }
                .padding(.top, 6)
                .accessibilityIdentifier(premium ? "draw-odds-premium" : "draw-odds-free")
            }
        }
    }

    private func tab(_ text: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).ui(17, on ? .extraBold : .bold).foregroundStyle(on ? StepUpColors.label : StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 17).fill(on ? StepUpColors.card : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 그 등급의 첫 도감 모델 그림(안드로이드 `gradeArt`)
    static func artModel(_ rarity: ShoeRarity) -> Int? {
        switch rarity {
        case .common: nil
        case .rare: 1_101
        case .epic: 1_201
        case .legendary: 1_301
        case .redline: 1_311
        case .finish: 1_321
        }
    }

    private func oddsRow(_ rarity: ShoeRarity, _ permille: Int) -> some View {
        HStack(spacing: 16) {
            ShoeImage(modelId: Self.artModel(rarity), rarity: rarity, variant: 0).padding(4)
                .frame(width: 80, height: 58)
                .background(RoundedRectangle(cornerRadius: 16).fill(rarity.tierColor.opacity(0.12)))
            GradeChip(rarity: rarity)
            Spacer(minLength: 8)
            NumText(text: DrawOdds.percent(permille) + "%", numSize: 28, color: StepUpColors.label, unitSize: 16)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
    }
}

/// 상자 받는 곳 · 사기(서버 0116 `box_status` · `box_buy`). 산 상자는 무료(일반) · 상급 뽑기 수로 쌓인다 — 열기는 뽑기다.
/// 확률은 사기 화면에서 바로 확인할 수 있게 확률 표를 함께 둔다(App Store 3.1.1).
struct BoxesSheet: View {
    /// "SUP로 상자 사기" 카드의 "사기" — 그 상자의 확인 창을 바로
    var confirmFirst: BoxStatus.Kind?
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
        .task {
            await draws.refreshBoxes()
            if let confirmFirst, draws.boxes?.block(confirmFirst) == nil { confirm = confirmFirst }
        }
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
