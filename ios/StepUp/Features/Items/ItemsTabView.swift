import SwiftUI

/// 아이템 탭 3판(안드로이드 `BagScreen` + `BagBodyV3`) — 머리(로고 · SUP), 제목 "아이템"(30), 남색 머리 카드(가진 아이템 N개 · 밤 스댕이 ·
/// 전체 / 러닝 / 바로 / 상자), 보상 이벤트 줄 · 경험치 병, 3열 카드(아이템 다섯 + 상자). 카드를 누르면 자세히 시트, "쓰기"는 쓰기 시트, 상자 "열기"는 뽑기.
struct ItemsTabView: View {
    enum Filter: String, CaseIterable { case all, run, now, box }

    enum Card: Identifiable, Equatable {
        case item(ItemKind, qty: Int, value: Double?, noShoe: Bool)
        case box(DrawKind, qty: Int, canOpen: Bool, checking: Bool)

        var id: String {
            switch self {
            case .item(let k, _, _, _): return k.rawValue
            case .box(let k, _, _, _): return "box-" + k.rawValue
            }
        }
        var qty: Int {
            switch self {
            case .item(_, let q, _, _), .box(_, let q, _, _): return q
            }
        }
        func inFilter(_ f: Filter) -> Bool {
            switch (f, self) {
            case (.all, _): return true
            case (.run, .item(let k, _, _, _)): return k.runPick
            case (.now, .item(let k, _, _, _)): return !k.runPick
            case (.box, .box): return true
            default: return false
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var filter: Filter = .all
    @State private var selected: ItemKind?
    @State private var useStep = false
    @State private var using = false
    @State private var message: String?
    @State private var request: String?
    @State private var bottleOpen = false
    @State private var opening: DrawKind?
    @State private var used: ItemKind?

    private var items: ItemsStore { model.items }

    var body: some View {
        VStack(spacing: 0) {
            ShellHeader(balance: model.shoes.economy?.balance, bell: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("tab_items")).font(StepUpFont.sans(30, .extraBold)).tracking(-0.045 * 30)
                        .foregroundStyle(StepUpColors.label)
                        .padding(.horizontal, 20).padding(.top, 6)
                        .accessibilityAddTraits(.isHeader)
                    BagHeadCard(total: total, filter: $filter).padding(.horizontal, 16).padding(.top, 12)
                    problemRow
                    if let event = items.bag?.event, event.endsAtMs > EconomyTime.nowMillis() {
                        eventLine(event)
                    }
                    if let v5 = model.shoes.v5, v5.on, v5.bottleXp > 0 {
                        XpBottleCard(xp: v5.bottleXp) { bottleOpen = true }.padding(.horizontal, 16).padding(.top, 10)
                    }
                    if let cards {
                        let shown = cards.filter { $0.inFilter(filter) }
                        let rows = stride(from: 0, to: shown.count, by: 3).map { Array(shown[$0..<min($0 + 3, shown.count)]) }
                        ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                            HStack(alignment: .top, spacing: 10) {
                                ForEach(pair.element) { card in
                                    BagCardView(card: card) { tap(card) } onAction: { act(card) }
                                }
                                ForEach(0..<(3 - pair.element.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .padding(.top, pair.offset == 0 ? 16 : 10)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                    }
                    Spacer().frame(height: 28)
                }
            }
            .refreshable { await reload() }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .task { await reload() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await reload() } } }
        .fullScreenCover(isPresented: $bottleOpen) { XpBottleSheet() }
        .sheet(isPresented: Binding(get: { selected != nil }, set: { if !$0 && !using { selected = nil; useStep = false; message = nil } })) {
            if let kind = selected { itemSheet(kind) }
        }
        .fullScreenCover(item: $opening) { kind in
            BoxOpenHost(kind: kind) { opening = nil }
        }
        .fullScreenCover(item: $used) { kind in
            let durability = kind == .durabilityReset
            let economy = model.shoes.economy
            BagUsedScreen(
                headline: L(durability ? "iv3_used_durability" : "iv3_used_energy"),
                big: durability ? "100%" : economy.map { BagFormat.value(($0.energyMax * 10).rounded() / 10) },
                sub: durability ? model.shoes.equipped.map { model.shoes.name($0) } : L("iv3_row_energy"),
                shoe: durability ? model.shoes.equipped : nil, kind: kind
            ) { used = nil }
        }
    }

    private func reload() async {
        await items.refresh()
        await model.draws.refresh()
        if !model.shoes.loaded { await model.shoes.refresh() }
    }

    // MARK: - 값

    private var boxCards: [Card] {
        let status = model.draws.status
        var kinds: [DrawKind] = [.free]
        // 상급 상자 칸도 늘(기회가 0 이어도 — `DrawPanels`, 안드로이드 `PREMIUM_PANEL_SHOWN`)
        if status != nil, DrawPanels.premiumShown { kinds.append(.premium) }
        return kinds.map { kind in
            .box(kind, qty: status?.shownLeft(kind) ?? -1,
                 canOpen: model.draws.pending == nil && (status?.canDraw(kind) ?? false),
                 checking: model.draws.pending?.kind == kind)
        }
    }

    private var cards: [Card]? {
        if let bag = items.bag {
            let shoe = model.shoes.equipped
            return ItemKind.allCases.map { kind in
                let qty = bag.qty(kind)
                return .item(kind, qty: qty, value: bag.value(kind), noShoe: kind == .durabilityReset && shoe == nil && qty > 0)
            } + boxCards
        }
        if items.loadFailed || items.signInRequired {
            return ItemKind.allCases.map { .item($0, qty: -1, value: nil, noShoe: false) } + boxCards
        }
        return nil
    }

    private var total: Int? {
        guard let bag = items.bag else { return nil }
        return bag.total + boxCards.reduce(0) { $0 + max(0, $1.qty) }
    }

    // MARK: - 줄

    @ViewBuilder private var problemRow: some View {
        if items.bag == nil && (items.loadFailed || items.signInRequired) {
            HStack {
                Text(L(items.signInRequired ? "v13_bag_sign_in" : "v13_bag_load_failed")).stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.label).frame(maxWidth: .infinity, alignment: .leading)
                if !items.signInRequired {
                    Button { Task { await reload() } } label: {
                        Text(L("bag_retry")).ui(14, .bold).foregroundStyle(StepUpColors.accentText)
                            .padding(.horizontal, 14).padding(.vertical, 7).background(Capsule().fill(StepUpColors.fill))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20).padding(.top, 12)
        }
    }

    private func eventLine(_ event: RewardEvent) -> some View {
        let formatter = DateFormatter()
        formatter.dateFormat = L("v13_bag_event_date")
        let until = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(event.endsAtMs) / 1000))
        return HStack(spacing: 4) {
            Image(systemName: "bolt.fill").font(.system(size: 13)).foregroundStyle(StepUpColors.accentText)
            Text(L("v13_bag_event", until, BagFormat.value(event.mult))).ui(14, .semibold).foregroundStyle(StepUpColors.accentText)
        }
        .padding(.horizontal, 20).padding(.top, 4)
    }

    // MARK: - 누름

    private func tap(_ card: Card) {
        if case .item(let kind, let qty, _, _) = card, qty >= 0 {
            selected = kind
            useStep = false
            message = nil
            request = nil
        }
    }

    private func act(_ card: Card) {
        switch card {
        case .item(let kind, _, _, let noShoe):
            if noShoe {
                NotificationCenter.default.post(name: .stepUpOpenTab, object: "shoes")
                return
            }
            selected = kind
            useStep = true
            message = nil
            request = nil
        case .box(let kind, _, _, let checking):
            opening = kind
            if checking { Task { await model.draws.checkPending() } }
        }
    }

    // MARK: - 시트

    @ViewBuilder private func itemSheet(_ kind: ItemKind) -> some View {
        let qty = items.bag?.qty(kind) ?? 0
        let value = items.bag?.value(kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !useStep || kind.runPick {
                    detailContent(kind, qty: qty, value: value)
                } else {
                    useContent(kind, qty: qty)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(using)
    }

    private var wornDurability: Int? { model.shoes.equipped?.durabilityPercent }

    private func energyText() -> String? {
        guard let e = model.shoes.economy else { return nil }
        return "\(BagFormat.value((e.energyLeft * 10).rounded() / 10)) / \(BagFormat.value((e.energyMax * 10).rounded() / 10))"
    }

    @ViewBuilder private func detailContent(_ kind: ItemKind, qty: Int, value: Double?) -> some View {
        let dark = UITraitCollection.current.userInterfaceStyle == .dark
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24).fill(dark ? ShoePalette.rgb(0x172236) : ShoePalette.rgb(0xF3F5FC))
            RadialGradient(colors: [BagFormat.tint(kind).opacity(dark ? 0.28 : 0.22), .clear], center: .center, startRadius: 0, endRadius: 200)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            itemImage(kind).frame(width: 168, height: 168).saturation(qty > 0 ? 1 : 0).opacity(qty > 0 ? 1 : 0.75)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(L("v13_bag_n", max(0, qty))).ui(15, .bold).foregroundStyle(dark ? ShoePalette.ink : .white)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(dark ? ShoePalette.rgb(0xF6F7FA) : ShoePalette.rgb(0x10192C)))
                .padding(16)
        }
        .frame(height: 210)
        Text(L(kind.nameKey)).font(StepUpFont.sans(25, .extraBold)).tracking(-0.045 * 25).foregroundStyle(StepUpColors.label)
            .padding(.top, 18).accessibilityAddTraits(.isHeader)
        Text(BagFormat.short(kind, value)).ui(14, .bold).foregroundStyle(StepUpColors.accentText)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(StepUpColors.accentText.opacity(0.12)))
            .padding(.top, 8)
        Text(BagFormat.description(kind, value)).font(StepUpFont.sans(15.5, .regular)).tracking(-0.025 * 15.5)
            .foregroundStyle(StepUpColors.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 15)
            .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.fillSecondary))
            .padding(.top, 14)
        let rows: [(String, String)] = {
            if kind.runPick {
                return [(L("iv3_row_run"), L("iv3_row_run_value")), (L("iv3_row_where"), L("iv3_row_where_value")), (L("iv3_row_have"), L("v13_bag_n", qty))]
            }
            if kind == .durabilityReset {
                var out: [(String, String)] = []
                if let shoe = model.shoes.equipped { out.append((L("iv3_worn"), model.shoes.name(shoe))) }
                if let d = wornDurability { out.append((L("iv3_durability"), "\(d)%")) }
                return out
            }
            return energyText().map { [(L("iv3_row_energy"), $0)] } ?? []
        }()
        if !rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                    if pair.offset > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                    HStack {
                        Text(pair.element.0).font(StepUpFont.sans(15, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
                        Spacer()
                        Text(pair.element.1).font(StepUpFont.sans(16, .bold)).foregroundStyle(StepUpColors.label).lineLimit(1)
                    }
                    .frame(minHeight: 52)
                }
            }
            .padding(.horizontal, 16)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(StepUpColors.separator, lineWidth: 1))
            .padding(.top, 12)
        }
        if !kind.runPick {
            Spacer().frame(height: 18)
            if kind == .durabilityReset && model.shoes.equipped == nil && qty > 0 {
                PrimaryButton(title: L("v13_bag_pick_shoe"), arrow: false) {
                    selected = nil
                    NotificationCenter.default.post(name: .stepUpOpenTab, object: "shoes")
                }
            } else if qty > 0 {
                PrimaryButton(title: L("v12_bag_use"), arrow: false) { useStep = true; message = nil }
            } else {
                PrimaryButton(title: L("iv3_none"), state: .disabled, arrow: false) {}
            }
        }
    }

    @ViewBuilder private func useContent(_ kind: ItemKind, qty: Int) -> some View {
        let durabilityItem = kind == .durabilityReset
        let shoe = durabilityItem ? model.shoes.equipped : nil
        let economy = model.shoes.economy
        Text(L("iv3_use_title", L(kind.nameKey))).font(StepUpFont.sans(24, .extraBold)).tracking(-0.045 * 24)
            .foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
        HStack(spacing: 12) {
            Group {
                if let shoe { ShoeImage(shoe) } else { itemImage(kind).frame(width: 72, height: 72) }
            }
            .frame(width: 104, height: 76)
            VStack(alignment: .leading, spacing: 0) {
                if let shoe {
                    Text(model.shoes.name(shoe)).ui(17, .bold).foregroundStyle(StepUpColors.label).lineLimit(2)
                    Text(L("iv3_worn")).ui(13).foregroundStyle(StepUpColors.secondaryLabel)
                    Spacer().frame(height: 10)
                }
                HStack(alignment: .bottom) {
                    Text(L(durabilityItem ? "iv3_durability" : "iv3_row_energy")).ui(14).foregroundStyle(StepUpColors.secondaryLabel)
                    Spacer()
                    if let v = durabilityItem ? wornDurability.map({ "\($0)%" }) : energyText() {
                        Text(v).ui(15, .bold).foregroundStyle(StepUpColors.label)
                    }
                }
                let fraction: Double? = durabilityItem ? wornDurability.map { Double($0) / 100 }
                    : economy.flatMap { $0.energyMax > 0 ? $0.energyLeft / $0.energyMax : nil }
                if let fraction {
                    V3Bar(fraction: fraction, color: fraction < 0.3 ? ShoePalette.rgb(0xF5A524) : ShoePalette.rgb(0x14B88A), height: 12)
                        .padding(.top, 8)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        .padding(.top, 16)
        let from: String? = durabilityItem ? wornDurability.map { "\($0)%" } : economy.map { BagFormat.value(($0.energyLeft * 10).rounded() / 10) }
        let to: String? = durabilityItem ? "100%" : economy.map { BagFormat.value(($0.energyMax * 10).rounded() / 10) }
        if let from, let to {
            HStack(spacing: 18) {
                Text(from).font(StepUpFont.number(40)).foregroundStyle(StepUpColors.tertiaryLabel)
                Image(systemName: "arrow.right").font(.system(size: 20, weight: .semibold)).foregroundStyle(StepUpColors.secondaryLabel)
                Text(to).font(StepUpFont.number(40)).foregroundStyle(ShoePalette.rgb(0x14B88A))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
        }
        if let message {
            Text(message).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.label)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12)
        }
        HStack(spacing: 10) {
            SecondaryButton(title: L("dv2_close"), enabled: !using) { selected = nil; useStep = false; message = nil }
                .containerRelativeFrame(.horizontal) { w, _ in (w - 40 - 10) * 0.38 }
            PrimaryButton(title: L("v12_bag_use"), state: using ? .loading : (qty > 0 && (!durabilityItem || shoe != nil) ? .idle : .disabled), arrow: false) {
                Task { await use(kind) }
            }
        }
        .padding(.top, 22)
    }

    private func use(_ kind: ItemKind) async {
        guard !using else { return }
        using = true
        let key = request ?? EconomyAPI.requestId()
        request = key
        let answer = await items.use(kind, request: key, sneakerId: nil)
        using = false
        switch answer {
        case .ok:
            FeedbackCue.itemUse.play()
            request = nil
            selected = nil
            useStep = false
            message = nil
            used = kind
        case .rejected(let reason):
            request = nil
            message = L(ItemUseError.key(reason))
        case .retry:
            message = L("v13_bag_use_failed")
        case .signInRequired:
            message = L("v13_bag_sign_in")
        }
    }

    private func itemImage(_ kind: ItemKind) -> some View {
        Group {
            if let image = BundleImage.named(kind.imageName) { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear }
        }
    }
}

/// 짧은 효과 · 설명 · 빛 색(안드로이드 `shortEffect` · `itemDescription` · `itemTint` · `formatValue`)
enum BagFormat {
    static func value(_ v: Double) -> String {
        if v == v.rounded(.down) { return String(Int64(v)) }
        var s = String(format: "%.1f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    static func short(_ kind: ItemKind, _ v: Double?) -> String {
        switch kind {
        case .runBooster, .rewardDouble: return L("item_effect_reward", value(v ?? (kind == .rewardDouble ? 2 : 1.5)))
        case .energyDrink:
            let pct = Int(((v ?? 0.5) * 100).rounded())
            return pct == 50 ? L("iv3_eff_energy_half") : L("iv3_eff_energy_pct", pct)
        case .durabilityReset: return L("iv3_eff_durability")
        case .energyReset: return L("iv3_eff_energy_full")
        }
    }

    static func description(_ kind: ItemKind, _ v: Double?) -> String {
        switch kind {
        case .runBooster, .rewardDouble: return L("iv3_desc_reward", value(v ?? (kind == .rewardDouble ? 2 : 1.5)))
        case .energyDrink:
            let pct = Int(((v ?? 0.5) * 100).rounded())
            return pct == 50 ? L("iv3_desc_drink_half") : L("iv3_desc_drink_pct", pct)
        case .durabilityReset: return L("iv3_desc_durability")
        case .energyReset: return L("iv3_desc_energy")
        }
    }

    static func tint(_ kind: ItemKind) -> Color {
        switch kind {
        case .runBooster: return ShoePalette.rgb(0x9BE15D)
        case .rewardDouble: return ShoePalette.rgb(0xFFC24A)
        case .energyDrink: return ShoePalette.rgb(0x4C8DFF)
        case .durabilityReset: return ShoePalette.rgb(0xFF6B6B)
        case .energyReset: return ShoePalette.rgb(0x9B87FF)
        }
    }
}

/// 남색 머리 카드(안드로이드 `BagHeadCard` — 둥근 26, #0E1424, 안 20 · 16 · 18 · 16): 가진 아이템 · 수 46 · 개 · 밤 스댕이 78 · 글자 탭
struct BagHeadCard: View {
    let total: Int?
    @Binding var filter: ItemsTabView.Filter

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("iv3_have")).ui(14, .medium).foregroundStyle(ShoePalette.silver)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(total.map(String.init) ?? "–").font(StepUpFont.number(46)).foregroundStyle(.white)
                        Text(L("iv3_unit")).ui(17, .semibold).foregroundStyle(ShoePalette.silver)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer()
                NightPup().frame(width: 78, height: 78)
            }
            Spacer().frame(height: 14)
            HStack(spacing: 4) {
                ForEach(ItemsTabView.Filter.allCases, id: \.self) { f in
                    let on = f == filter
                    Button { filter = f } label: {
                        Text(L("iv3_filter_" + f.rawValue)).ui(15, on ? .bold : .semibold)
                            .foregroundStyle(on ? Color.white : ShoePalette.rgb(0x8C96AB)).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(RoundedRectangle(cornerRadius: 12).fill(on ? ShoePalette.rgb(0x3D74FA) : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 16).fill(ShoePalette.rgb(0x1A2236)))
        }
        .padding(.leading, 20).padding(.trailing, 16).padding(.top, 18).padding(.bottom, 16)
        .background(RoundedRectangle(cornerRadius: 26).fill(ShoePalette.ink))
        .overlay { RoundedRectangle(cornerRadius: 26).stroke(StepUpColors.rim, lineWidth: 1).opacity(UITraitCollection.current.userInterfaceStyle == .dark ? 1 : 0) }
    }
}

/// 밤 스댕이 동그라미 — home_pup_night 의 스댕이 얼굴 쪽(가로 0.535 · 세로 0.56 가운데, 한 변 = 폭 × 0.62)
private struct NightPup: View {
    var body: some View {
        Group {
            if let image = BundleImage.named("home_pup_night"), let cg = image.cgImage {
                let w = CGFloat(cg.width)
                let h = CGFloat(cg.height)
                let side = min(w * 0.62, h)
                let x = min(max(0, w * 0.535 - side / 2), w - side)
                let y = min(max(0, h * 0.56 - side / 2), h - side)
                if let crop = cg.cropping(to: CGRect(x: x, y: y, width: side, height: side)) {
                    Image(uiImage: UIImage(cgImage: crop)).resizable().scaledToFill()
                }
            }
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(ShoePalette.rgb(0x2E3A5C), lineWidth: 2))
        .accessibilityHidden(true)
    }
}

/// 카드 하나(안드로이드 `BagCardView`) — 둥근 22, 그림(0.92 비율 칸 · 아이템 86% · 상자 96%), 개수 알약, 이름 15 Bold, 효과 13, 버튼 42
struct BagCardView: View {
    @Environment(\.colorScheme) private var scheme
    let card: ItemsTabView.Card
    let onTap: () -> Void
    let onAction: () -> Void

    var body: some View {
        let has = card.qty > 0
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                GeometryReader { proxy in
                    image
                        .frame(width: proxy.size.width * scale, height: proxy.size.height * scale)
                        .saturation(has ? 1 : 0)
                        .opacity(has ? 1 : 0.5)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .aspectRatio(0.92, contentMode: .fit)
                CountPill(qty: card.qty)
            }
            Spacer().frame(height: 6)
            Text(title).font(StepUpFont.sans(15, .bold)).tracking(-0.03 * 15).foregroundStyle(StepUpColors.label)
                .multilineTextAlignment(.center).lineLimit(2).lineSpacing(1)
            if case .item(let kind, _, let value, let noShoe) = card {
                Text(noShoe ? L("v13_bag_no_shoe") : BagFormat.short(kind, value)).ui(13).foregroundStyle(StepUpColors.secondaryLabel)
                    .lineLimit(1).padding(.top, 3)
            }
            Spacer(minLength: 0)
            button
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 22).fill(scheme == .dark ? StepUpColors.card : Color.white))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.rim, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture { if card.qty >= 0, case .item = card { onTap() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bag-\(card.id)")
    }

    private var scale: CGFloat { if case .box = card { return 0.96 } else { return 0.86 } }

    private var title: String {
        switch card {
        case .item(let k, _, _, _): return L(k.nameKey)
        case .box(let k, _, _, _): return L(k == .premium ? "boxes_premium" : "boxes_normal")
        }
    }

    @ViewBuilder private var image: some View {
        let name: String = {
            switch card {
            case .item(let k, _, _, _): return k.imageName
            case .box(let k, _, _, _): return k == .premium ? "draw_box_closed_premium" : "draw_box_closed_free"
            }
        }()
        if let ui = BundleImage.named(name) { Image(uiImage: ui).resizable().scaledToFit() } else { Color.clear }
    }

    @ViewBuilder private var button: some View {
        switch card {
        case .item(let kind, let qty, _, let noShoe):
            if noShoe {
                CardButton(text: L("v13_bag_pick_shoe"), violet: false, enabled: true, action: onAction)
            } else if !kind.runPick {
                CardButton(text: L("v12_bag_use"), violet: false, enabled: qty > 0, action: onAction)
            }
        case .box(_, _, let canOpen, let checking):
            CardButton(text: L("iv3_open"), violet: true, enabled: canOpen || checking, action: onAction)
        }
    }
}

private struct CardButton: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    let violet: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        let dark = scheme == .dark
        let colors: (Color, Color) = {
            if !enabled { return (StepUpColors.fillSecondary, StepUpColors.onDisabled) }
            if !violet { return (StepUpColors.primary, .white) }
            return dark ? (ShoePalette.rgb(0x2A2352), ShoePalette.rgb(0xC3B5FF)) : (ShoePalette.rgb(0xEFEAFF), ShoePalette.rgb(0x6B4FE0))
        }()
        Button(action: action) {
            Text(text).font(StepUpFont.sans(15, .bold)).foregroundStyle(colors.1).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Capsule().fill(colors.0))
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .padding(.top, 10)
    }
}

/// 개수 알약 — 있으면 파랑 → 보라 · 흰 테두리 1.5, 0 이면 회색, 모르면 "–"
private struct CountPill: View {
    @Environment(\.colorScheme) private var scheme
    let qty: Int

    var body: some View {
        let has = qty > 0
        Text(qty < 0 ? "–" : L("v13_bag_n", qty)).font(StepUpFont.sans(13, .bold))
            .foregroundStyle(has ? Color.white : StepUpColors.secondaryLabel).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background {
                if has {
                    Capsule().fill(LinearGradient(colors: [ShoePalette.rgb(0x3D74FA), ShoePalette.rgb(0x7B5CFF)], startPoint: .leading, endPoint: .trailing))
                } else {
                    Capsule().fill(scheme == .dark ? ShoePalette.rgb(0x2A3246) : ShoePalette.rgb(0xE3E6EC))
                }
            }
            .overlay { if has { Capsule().stroke(Color.white, lineWidth: 1.5) } }
    }
}

/// 상자 장면을 뽑기 상태에 잇는다(안드로이드 `BagScreen` 의 opening 부분) — 결과 신발은 서버가 정한다
private struct BoxOpenHost: View {
    @Environment(AppModel.self) private var model
    let kind: DrawKind
    let close: () -> Void

    private var draws: DrawStore { model.draws }

    private var phase: BoxPhase {
        if let notice = draws.notice { return .stopped(L(notice.textKey)) }
        switch draws.phase {
        case .drawing: return .opening
        case .checking: return .checking(busy: true, unknown: false)
        case .idle: break
        }
        if let outcome = draws.outcome {
            if let id = outcome.shoeIds.last, let shoe = model.shoes.sneaker(id) {
                let canMore = draws.pending == nil && (outcome.left ?? 0) > 0 && (draws.status?.canDraw(outcome.kind) ?? false)
                return .result(shoe, name: model.shoes.name(shoe), canMore: canMore)
            }
            if outcome.unsure { return .checking(busy: false, unknown: true) }
        }
        if draws.pending != nil { return .checking(busy: false, unknown: false) }
        return .ready
    }

    var body: some View {
        let phase = phase
        let waiting = phase == .opening || phase == .checking(busy: true, unknown: false)
        BoxOpenScene(
            kind: kind, left: draws.status?.shownLeft(kind) ?? 1, phase: phase,
            onOpen: { start() }, onCheck: { Task { await draws.checkPending() } }, onMore: { start() }, onClose: { finish() }
        )
        .onChange(of: waiting) { _, now in
            if now { FeedbackCue.drawShuffle.play() } else { SoundPlayer.shared.stop(.drawShuffle) }
        }
        .onChange(of: resultId(phase)) { _, id in
            guard id != nil, case .result(let shoe, _, _) = phase else { return }
            FeedbackCue.drawFlip.play()
            Task {
                try? await Task.sleep(for: .milliseconds(280))
                FeedbackCue.reveal(shoe.rarity).play()
            }
        }
        .onDisappear { SoundPlayer.shared.stop(.drawShuffle) }
    }

    private func resultId(_ phase: BoxPhase) -> Int64? {
        if case .result(let shoe, _, _) = phase { return shoe.id }
        return nil
    }

    private func start() {
        draws.outcome = nil
        draws.notice = nil
        Task { await draws.draw(kind) }
    }

    private func finish() {
        draws.outcome = nil
        draws.notice = nil
        close()
    }
}
