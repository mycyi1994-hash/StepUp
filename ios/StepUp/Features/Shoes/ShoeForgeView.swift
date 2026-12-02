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
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button { dismiss() } label: {
                    Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("cd_back"))
                Text(L("upg_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(minHeight: 60)
            switch stage {
            case .loading:
                ProgressView(L("upg_loading")).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ScrollView {
                    StateMessage(title: L("upg_load_failed_title"), detail: L("upg_load_failed_body"),
                                 actionTitle: L("upg_reload")) { Task { await load() } }
                        .padding(.horizontal, 20)
                }
            case .blocked(let reason):
                ScrollView {
                    StateMessage(title: L(ForgeXp.targetBlockKey(reason)),
                                 detail: reason == "RUNNING" ? L("fxp_crew_running_body") : L("fxp_rejected_note"))
                        .padding(.horizontal, 20)
                }
            case .done(let result):
                ScrollView { VStack(alignment: .leading, spacing: 16) { doneView(result) }.padding(.horizontal, 20).padding(.bottom, 32) }
            default:
                picker
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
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
        if let materials {
            ForgeEditContent(
                shoe: store.sneaker(targetId), name: store.sneaker(targetId).map { store.name($0) } ?? "", materials: materials,
                selected: selected, quote: quote, quoting: quoting, sending: stage == .sending, unknown: stage == .unknown, message: message,
                itemName: { item in store.nicknames[item.id] ?? ShoesStore.modelName(modelId: item.modelId, faction: "NONE", rarity: item.rarity, variant: item.variant) },
                precious: { item in !item.precious.isEmpty || store.nicknames[item.id] != nil },
                onToggle: { toggle($0, max: materials.maxMaterials) },
                onBulk: {
                    selected = ForgeXp.bulkPick(materials.items, max: materials.maxMaterials)
                    Task { await requote() }
                },
                onPrimary: {
                    if stage == .unknown { Task { await send(again: true) } }
                    else if quote == nil { Task { await requote() } }
                    else if preciousSelected.isEmpty { Task { await add() } } else { confirmPrecious = true }
                }
            )
        } else {
            StateMessage(title: L("sdv_missing_title"), detail: L("sdv_missing_body")).padding(.horizontal, 20)
            Spacer()
        }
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

/// 강화 고르기 3판(안드로이드 `XpEditingHead` · `XpTargetCard` · `XpMaterialRowV3` · `XpEditingButton` — 상태 없는 그림)
struct ForgeEditContent: View {
    let shoe: ServerSneaker?
    let name: String
    let materials: ForgeXp.Materials
    let selected: [Int64]
    let quote: ForgeXp.Quote?
    let quoting: Bool
    let sending: Bool
    let unknown: Bool
    let message: String?
    let itemName: (ForgeXp.Item) -> String
    let precious: (ForgeXp.Item) -> Bool
    let onToggle: (ForgeXp.Item) -> Void
    let onBulk: () -> Void
    let onPrimary: () -> Void

    private var full: Bool { selected.count >= materials.maxMaterials }
    private var maxed: Bool { materials.targetNeed == nil }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 16) {
                        targetCard
                        materialsHead
                        if materials.critChance > 0 {
                            Text(L("fxp_crit_line", ForgeXp.formatChance(materials.critChance), ForgeXp.formatMult(materials.critMult)))
                                .ui(13, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                                .accessibilityIdentifier("upgrade-crit-odds")
                        }
                        if !materials.items.contains(where: usable) && selected.isEmpty {
                            StateMessage(title: L("fxp_empty_title"), detail: L("fxp_empty_body"))
                        }
                    }
                    .padding(.bottom, 16)
                    ForEach(materials.items) { item in
                        row(item).padding(.bottom, 10)
                    }
                    if quote?.overflowPossible == true {
                        Text(L("fxp_overflow")).ui(14, .medium).foregroundStyle(StepUpColors.label)
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill))
                            .accessibilityIdentifier("upgrade-overflow")
                    }
                    if let message {
                        Text(message).ui(14, .medium).foregroundStyle(StepUpColors.live).padding(.top, 10)
                    }
                    if unknown {
                        Text(L("fxp_unknown_note")).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 10)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
            PrimaryButton(title: buttonTitle, state: sending || quoting ? .loading : (selected.isEmpty ? .disabled : .idle), action: onPrimary)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
                .accessibilityIdentifier("upgrade-primary")
        }
    }

    private func usable(_ item: ForgeXp.Item) -> Bool { item.block == nil && item.value > 0 }

    private var buttonTitle: String {
        let count = selected.count
        if unknown { return L("fxp_action_retry") }
        if count == 0 { return L("fxp_need_pick") }
        if quoting { return L("upg_quoting") }
        guard let quote else { return L("fxp_action_retry") }
        let action = quote.levels > 0 ? L("fxp_action_level_up") : L("fxp_action_add")
        return L("cj_paren", action, L("v13_upg_pairs", count))
    }

    /// 흰 카드 — 이름 · 등급, 다음 레벨까지, 고리 안 신발 · Lv · "60.4% → 95.1%", 아래 "넣으면 최소 +N%"
    private var targetCard: some View {
        let need = materials.targetNeed
        let nowTenths = ForgeXp.tenths(pct: materials.targetPct).map { min($0, 999) } ?? ForgeXp.tenths(materials.targetXp, need: need).map { min($0, 999) }
        let nowText = nowTenths.map(ForgeXp.formatPct) ?? L("upg_rate_unknown")
        let pickedGain = selected.reduce(0) { sum, id in sum + (materials.items.first { $0.id == id }?.value ?? 0) }
        var after: String?
        var afterFraction: Double?
        var caption: String?
        if let quote, quote.levels > 0 {
            after = quote.pctAfter == nil ? L("upg_level_of", quote.levelAfter, materials.targetMaxLevel)
                : L("v13_upg_after_level", quote.levelAfter, ForgeXp.formatPct(ForgeXp.tenths(pct: quote.pctAfter) ?? 0))
            afterFraction = 1
        } else if let quote {
            let t = ForgeXp.tenths(pct: quote.pctAfter)
            after = t.map(ForgeXp.formatPct)
            afterFraction = t.map { Double($0) / 1000 }
            caption = L("fxp_bar_after_min", ForgeXp.formatGain(ForgeXp.tenths(quote.gain, need: need) ?? 0))
        } else if !selected.isEmpty, let need, need > 0 {
            let total = materials.targetXp + pickedGain
            let fills = total >= need
            let afterTenths = min(fills ? 1000 : 999, total * 1000 / need)
            after = fills ? L("fxp_bar_level_up") : ForgeXp.formatPct(afterTenths)
            afterFraction = fills ? 1 : Double(afterTenths) / 1000
            caption = L("fxp_bar_after_min", ForgeXp.formatGain(ForgeXp.tenths(pickedGain, need: need) ?? 0))
        }
        let value = after.map { "\(nowText) → \($0)" } ?? nowText
        let remaining = need.map { $0 - materials.targetXp - (quote?.gain ?? pickedGain) }.flatMap { $0 > 0 ? $0 : nil }
        return VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).ui(19, .bold).foregroundStyle(StepUpColors.label).lineLimit(2)
                    if let shoe { GradeChip(rarity: shoe.rarity) }
                }
                Spacer(minLength: 8)
                if let remaining {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(L("sv3c_forge_next")).ui(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                        Text(ShoeText.withUnit(EconomyFormat.whole(remaining), nil, 20)).foregroundStyle(StepUpColors.label)
                    }
                    .accessibilityIdentifier("upgrade-xp-remaining")
                }
            }
            ZStack {
                CareRing(now: Double(nowTenths ?? 1000) / 1000, after: afterFraction, nowColor: CarePalette.xpViolet,
                         afterColor: CarePalette.xpViolet.opacity(0.26), stroke: 16, nowGradient: [CarePalette.xpViolet, CarePalette.xpBlue])
                    .frame(width: 236, height: 236)
                VStack(spacing: 0) {
                    if let shoe { ShoeImage(shoe).frame(width: 150, height: 96) }
                    Text(ShoeText.withUnit(L("upg_level", materials.targetLevel), nil, 30, unitScale: 1)).foregroundStyle(StepUpColors.label)
                    Text(ShoeText.withUnit(value, nil, 16, unitScale: 0.9))
                        .foregroundStyle(after != nil ? CarePalette.xpViolet : StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center).lineLimit(2).frame(width: 170)
                        .accessibilityIdentifier("upgrade-xp-value")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            if let caption {
                Text(caption).ui(13, .regular).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 8)
                    .accessibilityIdentifier("upgrade-xp-caption")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 26).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(StepUpColors.rim, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("upgrade-xp-bar")
    }

    /// "넣을 신발 2 / 10" · 오른쪽 "남는 신발 넣기 ›"
    private var materialsHead: some View {
        let canBulk = !maxed && !full && materials.items.contains { usable($0) && !selected.contains($0.id) && !precious($0) }
        return HStack(spacing: 8) {
            Text(L("sv3c_forge_materials")).ui(22, .extraBold).foregroundStyle(StepUpColors.label)
            Text(L("fxp_count", selected.count, materials.maxMaterials)).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("upgrade-count")
            Button(action: onBulk) {
                Text(L("fxp_bulk") + " ›").ui(15, .bold).foregroundStyle(canBulk ? StepUpColors.accentText : StepUpColors.tertiaryLabel)
                    .padding(6)
            }
            .buttonStyle(.plain)
            .disabled(!canBulk || sending)
            .accessibilityIdentifier("upgrade-bulk")
        }
    }

    private func row(_ item: ForgeXp.Item) -> some View {
        let on = selected.contains(item.id)
        let ok = usable(item)
        let blockText = ok ? nil : L(ForgeXp.blockKey(item.block ?? "NO_VALUE"))
        return Button { onToggle(item) } label: {
            HStack(spacing: 0) {
                ShoeImage(modelId: item.modelId, rarity: item.rarity, variant: item.variant)
                    .padding(6)
                    .frame(width: 92, height: 64)
                    .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fillSecondary))
                    .opacity(ok || on ? 1 : 0.45)
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 5) {
                    Text(itemName(item)).ui(17, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    HStack(spacing: 8) {
                        GradeChip(rarity: item.rarity)
                        Text(ShoeText.withUnit(L("upg_level", item.level), nil, 16, unitScale: 1)).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    if blockText == nil && precious(item) {
                        Text(L("fxp_precious_tag")).ui(12, .semibold).foregroundStyle(CarePalette.xpViolet).lineLimit(1)
                    }
                }
                .opacity(ok || on ? 1 : 0.55)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                if let blockText {
                    Text(blockText).ui(13, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.trailing).lineLimit(2).frame(width: 84, alignment: .trailing)
                } else {
                    Text(ShoeText.withUnit("+" + EconomyFormat.whole(item.value), nil, 19)).foregroundStyle(CarePalette.xpViolet).lineLimit(1)
                        .fixedSize()
                    Spacer().frame(width: 12)
                    ZStack {
                        Circle().stroke(on ? CarePalette.xpViolet : StepUpColors.separator, lineWidth: 2).frame(width: 34, height: 34)
                        if on {
                            Circle().fill(CarePalette.xpViolet).frame(width: 34, height: 34)
                            Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(minHeight: 84)
            .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(on ? CarePalette.xpViolet : StepUpColors.rim, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .disabled(sending || !((ok && !full) || on))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("xp-row-\(item.id)")
    }
}
