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
    /// 넣기 전 신발 · 넣은 재료(결과 화면이 앞뒤를 맞대고 그림을 그린다)
    @State private var sentBefore: ServerSneaker?
    @State private var sentItems: [ForgeXp.Item] = []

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
                ForgeDoneContent(
                    result: result, before: sentBefore, after: store.sneaker(targetId),
                    name: store.sneaker(targetId).map { store.name($0) } ?? sentBefore.map { store.name($0) } ?? "",
                    maxLevel: materials?.targetMaxLevel ?? sentBefore?.maxLevel ?? 20, needBefore: materials?.targetNeed,
                    critMult: materials?.critMult, items: sentItems,
                    itemName: { item in ShoesStore.modelName(modelId: item.modelId, faction: "NONE", rarity: item.rarity, variant: item.variant) },
                    onDetail: { dismiss() },
                    onMore: {
                        stage = .loading
                        Task { await load() }
                    },
                    tops: store.repairRule?.tops ?? ShoeGradeTops.fallback
                )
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
        sentBefore = store.sneaker(targetId)
        sentItems = selected.compactMap { id in materials?.items.first { $0.id == id } }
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

/// 강화 결과(안드로이드 `XpDoneBody` — 레벨업이면 "Lv. 12 → Lv. 13" · 포인트 · 세 줄, 아니면 "경험치 +N%"). 실패 화면은 없다
struct ForgeDoneContent: View {
    @Environment(\.colorScheme) private var scheme
    let result: ForgeXp.Result
    let before: ServerSneaker?
    let after: ServerSneaker?
    let name: String
    let maxLevel: Int
    let needBefore: Int?
    let critMult: Double?
    let items: [ForgeXp.Item]
    let itemName: (ForgeXp.Item) -> String
    let onDetail: () -> Void
    let onMore: () -> Void
    /// 효율 · 착화감 막대 끝 — 등급의 최고값(서버 shoe_rules_v4, 못 읽었으면 앱의 기본 표)
    var tops: [String: (efficiencyHi: Int, comfortHi: Int)] = ShoeGradeTops.fallback

    private var dark: Bool { scheme == .dark }
    private var critColor: Color { dark ? ShoePalette.rgb(0xFFC53D) : ShoePalette.rgb(0xA35A00) }
    private var maxed: Bool { result.needAfter == nil }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 4) {
                        Text(L(result.leveledUp ? "fxp_done_level_kicker" : "fxp_done_xp_kicker")).ui(17, .bold).foregroundStyle(StepUpColors.accentText)
                        Text(result.leveledUp ? L("fxp_done_level_title", result.levelBefore, result.levelAfter)
                             : L("fxp_done_xp_title", ForgeXp.formatGain(ForgeXp.tenths(result.gain, need: needBefore ?? result.needAfter) ?? 0)))
                            .font(StepUpFont.sans(30, .extraBold)).tracking(-0.6).foregroundStyle(StepUpColors.label)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    if let shoe = after ?? before { header(shoe) }
                    bar
                    if result.leveledUp, let before, let after {
                        let gained = after.pointsTotal - before.pointsTotal
                        if gained > 0 { gainLine(L("upg_points_got", gained), strong: true) }
                        statRows(before, after)
                    }
                    if result.leveledUp, ((result.levelBefore + 1)...max(result.levelBefore + 1, result.levelAfter)).contains(where: { $0 % 5 == 0 }),
                       result.levelAfter > result.levelBefore {
                        gainLine(L("fxp_done_full"), strong: false)
                    }
                    if !result.levelBoxes.isEmpty { gainLine(L("fxp_done_boxes", result.levelBoxes.count), strong: false) }
                    if result.crits > 0, let mult = critMult ?? result.materials.first(where: { $0.crit && $0.own > 0 }).map({ Double($0.value - $0.inherit) / Double($0.own) }) {
                        Text(L("fxp_done_crit", result.crits, ForgeXp.formatMult(mult))).ui(15, .bold).foregroundStyle(critColor)
                    }
                    if !items.isEmpty { thumbs }
                    if result.overflow > 0 {
                        notice(L("fxp_done_overflow"))
                    } else if maxed {
                        notice(L("upg_reached_max"))
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
            VStack(spacing: 10) {
                PrimaryButton(title: L("upg_back_detail"), action: onDetail).accessibilityIdentifier("upgrade-primary")
                if !maxed {
                    Button(action: onMore) {
                        Text(L("fxp_done_more")).ui(18, .bold).foregroundStyle(StepUpColors.label)
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .background(Capsule().fill(StepUpColors.fill))
                            .overlay(Capsule().stroke(StepUpColors.rim, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("upgrade-next")
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
        }
        .accessibilityIdentifier("upgrade-xp-done")
    }

    /// 남색 카드(그림만) · 이름 · 등급 + No. · "Lv. 13 / 26"
    private func header(_ shoe: ServerSneaker) -> some View {
        HStack(spacing: 14) {
            V12ShoeCard(shoe: shoe, name: name, mini: true, miniLabels: false).frame(width: 168 * 0.72)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).ui(21, .bold).foregroundStyle(StepUpColors.label).lineLimit(3)
                HStack(spacing: 8) {
                    GradeChip(rarity: shoe.rarity)
                    Text(String(format: "No. %04lld", shoe.serialNumber)).ui(14, .medium).monospacedDigit().foregroundStyle(StepUpColors.secondaryLabel)
                }
                Text(L("upg_level_of", result.levelAfter, maxLevel)).ui(22, .bold).monospacedDigit().foregroundStyle(StepUpColors.accentText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// 통 — 레벨이 오르면 새 레벨의 통, 아니면 넣기 전 → 넣은 뒤
    private var bar: some View {
        let afterTenths = result.needAfter == nil ? 1000 : min(999, ForgeXp.tenths(pct: result.pctAfter) ?? 0)
        let afterFraction = Double(afterTenths) / 1000
        let beforeFraction = result.leveledUp ? afterFraction
            : max(0, afterFraction - Double(ForgeXp.tenths(result.gain, need: needBefore ?? result.needAfter) ?? 0) / 1000)
        return VStack(alignment: .leading, spacing: 8) {
            HatchedBar(now: beforeFraction, after: afterFraction, color: CarePalette.xpViolet).frame(height: 14)
            if !maxed {
                Text(L("fxp_done_progress", ForgeXp.formatPct(afterTenths), result.levelAfter + 1)).ui(15, .semibold)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
    }

    private func gainLine(_ text: String, strong: Bool) -> some View {
        Text(text).ui(strong ? 18 : 15, strong ? .extraBold : .bold).foregroundStyle(StepUpColors.accentText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func notice(_ text: String) -> some View {
        Text(text).ui(14, .medium).foregroundStyle(StepUpColors.label).padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fill))
    }

    /// 레벨 · 효율 · 착화감 — 남색 줄(안드로이드 `UpgradeStatRows`)
    private func statRows(_ before: ServerSneaker, _ after: ServerSneaker) -> some View {
        let stats = ShoeStats.v3(after, tops: tops, v5: nil)
        let eff = stats.first { $0.kind == .efficiency }
        let comfort = stats.first { $0.kind == .comfort }
        return VStack(spacing: 14) {
            statRow(L("sdv_info_level"), fraction: Double(result.levelAfter) / Double(max(1, maxLevel)),
                    from: Double(result.levelBefore) / Double(max(1, maxLevel)), color: ShoePalette.rgb(0xFFBA2F)) {
                Text("\(result.levelBefore) → ").foregroundColor(.white) + Text("\(result.levelAfter)").foregroundColor(ShoePalette.rgb(0xFFD45A))
                    + Text(" / \(maxLevel)").foregroundColor(.white.opacity(0.6))
            }
            statRow(L("my_shoes_stat_efficiency"), fraction: eff?.fraction ?? 0, from: nil, color: ShoePalette.rgb(0x46D6F5)) {
                Text("\(Int(after.efficiencyIndexExact.rounded(.down)))").foregroundColor(.white)
            }
            statRow(L("sdv_stat_comfort"), fraction: comfort?.fraction ?? 0, from: nil, color: ShoePalette.rgb(0xA77BF3)) {
                Text("\(Int(after.comfortIndexExact.rounded(.down)))").foregroundColor(.white)
            }
        }
    }

    private func statRow(_ label: String, fraction: Double, from: Double?, color: Color, value: () -> Text) -> some View {
        HStack(spacing: 14) {
            Text(label).ui(17, .bold).foregroundStyle(.white).frame(width: 64, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(ShoePalette.rgb(0x071735))
                    Capsule().fill(color.opacity(0.45)).frame(width: proxy.size.width * min(1, fraction))
                    Capsule().fill(color).frame(width: proxy.size.width * min(1, from ?? fraction))
                }
            }
            .frame(height: 14)
            value().font(StepUpFont.number(20)).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 60)
        .background(RoundedRectangle(cornerRadius: 22).fill(ShoePalette.rgb(0x112C57)))
    }

    /// 넣은 재료 — 한 줄에 셋, 대성공이면 금빛 칸에 "대성공 ×2"
    private var thumbs: some View {
        let crits = Dictionary(uniqueKeysWithValues: result.materials.filter(\.crit).map { m -> (Int64, String) in
            let mult = critMult ?? (m.own > 0 ? Double(m.value - m.inherit) / Double(m.own) : nil)
            return (m.id, mult.map { L("fxp_crit_tag", ForgeXp.formatMult($0)) } ?? L("fxp_bar_level_up"))
        })
        let rows = stride(from: 0, to: items.count, by: 3).map { Array(items[$0..<min($0 + 3, items.count)]) }
        return VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(row) { item in
                        thumb(item, crit: crits[item.id]).containerRelativeFrame(.horizontal) { w, _ in (w - 40 - 16) / 3 }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func thumb(_ item: ForgeXp.Item, crit: String?) -> some View {
        let face: [Color] = dark ? [ShoePalette.rgb(0x5A3A06), ShoePalette.rgb(0x8A5A0C), ShoePalette.rgb(0x3E2804)]
            : [ShoePalette.rgb(0xFFF6D8), ShoePalette.rgb(0xFFE08A), ShoePalette.rgb(0xFFF0C0)]
        return VStack(spacing: 0) {
            ShoeImage(modelId: item.modelId, rarity: item.rarity, variant: item.variant, trim: false).aspectRatio(1.45, contentMode: .fit)
            Text(itemName(item)).ui(12, .semibold).lineLimit(1)
                .foregroundStyle(crit != nil ? (dark ? ShoePalette.rgb(0xFFF3C4) : ShoePalette.rgb(0x5A3600)) : StepUpColors.label)
            if let crit {
                Text(crit).ui(12, .extraBold).foregroundStyle(ShoePalette.rgb(0x3A2200)).lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(LinearGradient(colors: [ShoePalette.rgb(0xE59A12), ShoePalette.rgb(0xFFD45A), ShoePalette.rgb(0xE59A12)],
                                                              startPoint: .leading, endPoint: .trailing)))
                    .padding(.top, 4)
            }
        }
        .padding(6)
        .background {
            if crit != nil {
                RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: face, startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                RoundedRectangle(cornerRadius: 18).fill(StepUpColors.card)
            }
        }
        .overlay {
            if crit != nil {
                RoundedRectangle(cornerRadius: 18).stroke(LinearGradient(colors: [ShoePalette.rgb(0xFFD45A), ShoePalette.rgb(0xE59A12)],
                                                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
            } else {
                RoundedRectangle(cornerRadius: 18).stroke(StepUpColors.rim, lineWidth: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
