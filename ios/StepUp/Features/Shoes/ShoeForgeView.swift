import SwiftUI

/// 경험치 강화(안드로이드 `ShoeUpgradeScreen` · `ShoeForgeV3` — 서버 0118 forge_xp_*).
/// 재료 고르기(3칸 격자) → 견적(서버) → 넣기(요청 번호 — 다시 보내도 한 번) → 결과. 실패가 없고 넣은 신발은 사라진다.
struct ShoeForgeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let targetId: Int64

    enum Stage: Equatable {
        case loading
        case failed
        case blocked(String)
        case picking
        case sending
        case unknown
        case done(ForgeXp.Result)
    }

    @State private var stage: Stage = .loading
    @State private var materials: ForgeXp.Materials?
    @State private var selected: [Int64] = []
    @State private var quote: ForgeXp.Quote?
    @State private var quoting = false
    @State private var message: String?
    @State private var confirmPrecious = false
    /// 넣기 요청 번호 · 그때의 재료 · 견적 — 응답을 잃으면 같은 것으로 다시
    @State private var key = EconomyAPI.requestId()
    @State private var sentMaterials: [Int64] = []
    @State private var sentQuote = ""

    private var store: ShoesStore { model.shoes }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch stage {
                case .loading:
                    ProgressView(L("upg_loading")).frame(maxWidth: .infinity).padding(.top, 40)
                case .failed:
                    StateMessage(title: L("upg_load_failed_title"), detail: L("upg_load_failed_body"),
                                 actionTitle: L("upg_reload")) { Task { await load() } }
                case .blocked(let reason):
                    StateMessage(title: L(ForgeXp.targetBlockKey(reason)),
                                 detail: reason == "RUNNING" ? L("fxp_crew_running_body") : L("fxp_rejected_note"))
                case .done(let result):
                    doneView(result)
                default:
                    picker
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 32)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("upg_title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .alert(L("fxp_precious_title"), isPresented: $confirmPrecious) {
            Button(L("common_cancel"), role: .cancel) {}
            Button(L("fxp_precious_confirm"), role: .destructive) { Task { await add() } }
        } message: {
            Text(preciousText)
        }
    }

    // MARK: - 고르기

    @ViewBuilder private var picker: some View {
        if let shoe = store.sneaker(targetId), let materials {
            HStack(spacing: 12) {
                ShoeImage(shoe).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.name(shoe))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("upg_level_of", materials.targetLevel, materials.targetMaxLevel))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            bar(materials)
            HStack {
                Text(L("fxp_materials_title"))
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                Spacer()
                Text(L("fxp_count", selected.count, materials.maxMaterials))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Text(L("fxp_materials_rule", materials.maxMaterials))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            if materials.items.isEmpty {
                StateMessage(title: L("fxp_empty_title"), detail: L("fxp_empty_body"))
            } else {
                let bulk = ForgeXp.bulkPick(materials.items, max: materials.maxMaterials)
                if !bulk.isEmpty {
                    Button(L("fxp_bulk")) {
                        selected = bulk
                        Task { await requote() }
                    }
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.accentText)
                    .disabled(stage == .sending)
                    .accessibilityIdentifier("forge-bulk")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(materials.items) { item in
                        MaterialCell(item: item, selected: selected.contains(item.id))
                            .onTapGesture { toggle(item, max: materials.maxMaterials) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("forge-material-\(item.id)")
                    }
                }
            }
            if materials.critChance > 0 {
                Text(L("fxp_crit_line", ForgeXp.formatChance(materials.critChance), ForgeXp.formatMult(materials.critMult)))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if quote?.overflowPossible == true {
                Text(L("fxp_overflow"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.live)
            }
            Text(L("fxp_burn_note"))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            if let message {
                Text(message)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.live)
            }
            if stage == .unknown {
                Text(L("fxp_unknown_note"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                PrimaryButton(title: L("fxp_action_retry"), arrow: false) { Task { await send(again: true) } }
                    .accessibilityIdentifier("forge-retry")
            } else {
                PrimaryButton(
                    title: selected.isEmpty ? L("fxp_need_pick") : L("fxp_action_add"),
                    state: stage == .sending || quoting ? .loading : (quote == nil ? .disabled : .idle),
                    arrow: false
                ) {
                    if preciousSelected.isEmpty { Task { await add() } } else { confirmPrecious = true }
                }
                .accessibilityIdentifier("forge-add")
            }
        } else {
            StateMessage(title: L("sdv_missing_title"), detail: L("sdv_missing_body"))
        }
    }

    private func bar(_ materials: ForgeXp.Materials) -> some View {
        let nowTenths = ForgeXp.tenths(pct: materials.targetPct) ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Text(L("fxp_bar_title"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            ThinBar(fraction: Double(min(999, nowTenths)) / 1000)
            if let quote {
                let gain = ForgeXp.formatGain(ForgeXp.tenths(quote.gain, need: quote.needBefore) ?? 0)
                Text(quote.levels > 0 ? L("fxp_bar_after_levels_min", quote.levelAfter, ForgeXp.formatPct(ForgeXp.tenths(pct: quote.pctAfter) ?? 0))
                                      : L("fxp_bar_after_min", gain))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.accentText)
            } else {
                Text(L("fxp_bar_pick_hint"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(16)
        .stepUpCard()
    }

    private var preciousSelected: [ForgeXp.Item] {
        (materials?.items ?? []).filter { selected.contains($0.id) && !$0.precious.isEmpty }
    }

    /// 아까운 까닭 — 이름 붙인 신발은 앱이 더한다
    private var preciousText: String {
        var reasons: [String] = []
        for item in (materials?.items ?? []) where selected.contains(item.id) {
            var keys = item.precious
            if store.nicknames[item.id] != nil { keys.append("NICKNAMED") }
            for key in keys {
                let text = L(ForgeXp.preciousKey(key))
                if !reasons.contains(text) { reasons.append(text) }
            }
        }
        return ([L("fxp_precious_body")] + reasons).joined(separator: "\n")
    }

    private func toggle(_ item: ForgeXp.Item, max: Int) {
        guard stage == .picking else { return }
        if let index = selected.firstIndex(of: item.id) {
            selected.remove(at: index)
        } else {
            guard item.block == nil, item.value > 0 else {
                message = L(ForgeXp.blockKey(item.block ?? "NO_VALUE"))
                return
            }
            guard selected.count < max else {
                message = L("fxp_row_full", max)
                return
            }
            selected.append(item.id)
        }
        FeedbackCue.select.play()
        message = nil
        Task { await requote() }
    }

    // MARK: - 서버

    private func load() async {
        if store.sneaker(targetId) == nil { await store.refresh() }
        switch await store.api.forgeMaterials(targetId) {
        case .ok(.ok(let value)):
            materials = value
            selected = selected.filter { id in value.items.contains { $0.id == id && $0.block == nil } }
            stage = .picking
            await requote()
        case .ok(.error(let reason)):
            stage = .blocked(reason)
        case .signInRequired, .retry, .rejected:
            stage = .failed
        }
    }

    private func requote() async {
        quote = nil
        guard !selected.isEmpty else { return }
        let asked = selected
        quoting = true
        let answer = await store.api.forgeQuote(targetId, materials: asked)
        quoting = false
        guard asked == selected else { return }
        switch answer {
        case .ok(.ok(let value)):
            quote = value
        case .ok(.error(let reason)):
            if reason == "MATERIAL_UNAVAILABLE" || reason == "NO_VALUE" {
                message = L("fxp_changed_title")
                await load()
            } else {
                message = L(ForgeXp.targetBlockKey(reason))
            }
        default:
            message = L("upg_load_failed_body")
        }
    }

    private func add() async {
        guard let quote else { return }
        key = EconomyAPI.requestId()
        sentMaterials = selected
        sentQuote = quote.quoteVersion
        await send(again: false)
    }

    private func send(again: Bool) async {
        stage = .sending
        message = nil
        FeedbackCue.upgradeCharge.play()
        let answer = await store.api.forgeAdd(key: key, target: targetId, materials: sentMaterials, quote: sentQuote)
        switch answer {
        case .ok(.ok(let result)):
            SoundPlayer.shared.stop(.upgradeCharge)
            (result.levels > 0 ? FeedbackCue.shoeLevelUp : FeedbackCue.upgradeSuccess).play()
            stage = .done(result)
            selected = []
            quote = nil
            await store.refresh()
        case .ok(.error(let reason)):
            SoundPlayer.shared.stop(.upgradeCharge)
            FeedbackCue.error.play()
            stage = .picking
            message = reason == "QUOTE_CHANGED" ? L("fxp_quote_changed") : L(ForgeXp.targetBlockKey(reason))
            await load()
        case .retry:
            // 같은 요청 번호로 다시 보내면 서버가 처음 결과를 돌려준다(두 번 태우지 않는다)
            stage = .unknown
        case .rejected:
            stage = .picking
            message = L("fxp_rej_other")
        case .signInRequired:
            stage = .unknown
            message = L("care_sign_in_title")
        }
    }

    // MARK: - 결과

    @ViewBuilder private func doneView(_ result: ForgeXp.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(result.levels > 0 ? L("fxp_done_level_kicker") : L("fxp_done_xp_kicker"))
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.accentText)
            Text(result.levels > 0 ? L("fxp_done_level_title", result.levelBefore, result.levelAfter)
                                   : L("fxp_done_xp_title", ForgeXp.formatGain(ForgeXp.tenths(result.gain, need: quoteNeed) ?? 0)))
                .stepUpText(StepUpType.largeTitle)
                .foregroundStyle(StepUpColors.label)
            if let pct = ForgeXp.tenths(pct: result.pctAfter), let shoe = store.sneaker(targetId), !shoe.atMaxLevel {
                Text(L("fxp_done_progress", ForgeXp.formatPct(pct), result.levelAfter + 1))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
            }
            if result.crits > 0, let mult = materials?.critMult {
                Text(L("fxp_done_crit", result.crits, ForgeXp.formatMult(mult)))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.accentText)
            }
            if !result.levelBoxes.isEmpty {
                Text(L("fxp_done_boxes", result.levelBoxes.count))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if result.overflow > 0 {
                Text(L("fxp_done_overflow"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stepUpCard()
        PrimaryButton(title: L("upg_back_detail"), arrow: false) { dismiss() }
        if store.sneaker(targetId).map({ !$0.atMaxLevel }) ?? false {
            SecondaryButton(title: L("fxp_done_more")) {
                stage = .loading
                Task { await load() }
            }
        }
    }

    /// 결과의 % 기준 — 넣기 전 통(견적이 지워졌으면 재료 화면의 통)
    private var quoteNeed: Int? { materials?.targetNeed }
}

/// 재료 한 칸(3칸 격자)
private struct MaterialCell: View {
    @Environment(AppModel.self) private var model
    let item: ForgeXp.Item
    let selected: Bool

    var body: some View {
        VStack(spacing: 4) {
            ShoeImage(modelId: item.modelId, rarity: item.rarity, variant: item.variant)
                .frame(height: 60)
            RarityTag(rarity: item.rarity)
            Text(L("level_chip", item.level))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            if item.block != nil || item.value <= 0 {
                Text(L(ForgeXp.blockKey(item.block ?? "NO_VALUE")))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.live)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            } else if let pct = ForgeXp.tenths(pct: item.pct) {
                Text(ForgeXp.formatGain(pct))
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.accentText)
            }
            if !item.precious.isEmpty || model.shoes.nicknames[item.id] != nil {
                Text(L("fxp_precious_tag"))
                    .stepUpText(StepUpType.unit)
                    .foregroundStyle(StepUpColors.live)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .opacity(item.block == nil && item.value > 0 ? 1 : 0.5)
        .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(selected ? StepUpColors.primary.opacity(0.14) : StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius)
            .stroke(selected ? StepUpColors.primary : StepUpColors.rim, lineWidth: selected ? 2 : StepUpMetrics.rimWidth))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
