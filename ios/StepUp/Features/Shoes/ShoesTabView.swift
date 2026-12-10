import SwiftUI

/// 신발 탭(안드로이드 `CustomizeScreen` + 앱 셸 `MainHeader`) — 머리(로고 · SUP), 위 글자 탭 "내 신발 · 뽑기"(`S2ShoesSections` — 좌우 20 · 위 6),
/// 내 신발은 `MyShoesV3`(파란 무대 · 보유 목록), 뽑기는 `DrawHome`.
struct ShoesTabView: View {
    enum Page: Hashable { case mine, draw }

    enum Route: Hashable {
        case detail(Int64)
        case forge(Int64)
        case dex
        case market
        case marketModel(MarketModelKey)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var section: Page = .mine
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ShellHeader(balance: model.shoes.economy?.balance, bell: section == .draw)
                StepUpTabs(items: [L("shoes_section_mine"), L("tab_draw")], selected: section == .draw ? 1 : 0) {
                    section = $0 == 1 ? .draw : .mine
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .accessibilityIdentifier("shoes-sections")

                switch section {
                case .mine:
                    MyShoesView(open: { path.append(.detail($0)) }, openDex: { path.append(.dex) })
                case .draw:
                    DrawView(openShoe: { path.append(.detail($0)) })
                }
            }
            .background(StepUpColors.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .detail(let id):
                    ShoeDetailView(shoeId: id, openForge: { path.append(.forge(id)) }, openMarket: { path.append(.market) })
                case .forge(let id):
                    ShoeForgeView(targetId: id)
                case .market:
                    MarketBoardView(openModel: { path.append(.marketModel($0)) })
                case .marketModel(let key):
                    MarketModelView(key: key)
                case .dex:
                    SneakerDexView(shoes: model.shoes.sneakers, name: { model.shoes.name($0) }, onOpen: { path.append(.detail($0)) })
                }
            }
        }
        .task { await model.shoes.refresh() }
        // 뽑기로 가는 링크(알림 · 지갑 주소 연결 완료) — 뽑기 칸을 연다. 상급 칸 고르기는 뽑기 화면이 받는다(`drawPremium`)
        .onAppear { openDrawLink() }
        .onChange(of: LinkRouter.shared.pending) { _, _ in openDrawLink() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.shoes.refresh() } }
        }
    }

    private func openDrawLink() {
        switch LinkRouter.shared.pending {
        case .draw:
            path = []
            section = .draw
            LinkRouter.shared.consume()
        case .drawPremium:
            path = []
            section = .draw
        default: break
        }
    }
}

extension ShoesStore {
    /// 신발 한 켤레의 능력치 넷(효율 · 착화감 · 내구도 · 5판이면 행운)
    func stats(_ shoe: ServerSneaker) -> [V3Stat] {
        ShoeStats.v3(shoe, tops: repairRule?.tops ?? ShoeGradeTops.fallback, v5: v5?.shoe(shoe.id))
    }
}

/// 내 신발(안드로이드 `MyShoesReady` 3판) — 위 14, 신은 신발 무대, 24, "보유 신발 N · 정렬 ⌄", 등급 칩 줄, 10, 보유 신발 줄(사이 12), 아래 24
struct MyShoesView: View {
    /// 안드로이드 `VaultSorts` 차례 — 기본 최근 받은 순
    enum Sort: String, CaseIterable, Identifiable {
        case recent, rarity, level, durability
        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .recent: return "items_sort_recent"
            case .rarity: return "items_sort_rarity"
            case .level: return "items_sort_level"
            case .durability: return "v13_sort_durability"
            }
        }

        /// 안드로이드 `vaultSorted` — 최근 = 받은 차례(서버 번호) 내림
        func sorted(_ shoes: [ServerSneaker]) -> [ServerSneaker] {
            switch self {
            case .recent: return shoes.sorted { $0.id > $1.id }
            case .rarity: return shoes.sorted { ($0.rarity.order, $0.id) > ($1.rarity.order, $1.id) }
            case .level: return shoes.sorted { ($0.level, $0.rarity.order, $0.id) > ($1.level, $1.rarity.order, $1.id) }
            case .durability:
                return shoes.sorted { $0.durabilityPercent != $1.durabilityPercent ? $0.durabilityPercent < $1.durabilityPercent : $0.id > $1.id }
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var sort: Sort = .recent
    @State private var filter: ShoeRarity?
    @State private var sortOpen = false
    @State private var repairId: Int64?
    let open: (Int64) -> Void
    var openDex: (() -> Void)?

    private var store: ShoesStore { model.shoes }

    var body: some View {
        Group {
            if !store.loaded {
                ScrollView {
                    if store.signInRequired {
                        StateMessage(title: L("care_sign_in_title")).padding(.top, 56)
                    } else if store.loadFailed {
                        StateMessage(title: L("sdv_load_failed_title"), detail: L("sdv_load_failed_body"),
                                     actionTitle: L("sdv_reload")) { Task { await store.refresh() } }
                            .padding(.top, 56)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                    }
                }
            } else if store.sneakers.isEmpty {
                ScrollView {
                    StateMessage(title: L("sdv_empty_title"), detail: L("sdv_empty_body")).padding(.top, 56)
                }
            } else {
                ready
            }
        }
        .refreshable { await store.refresh() }
        .sheet(isPresented: $sortOpen) { sortSheet }
        .sheet(item: Binding(get: { repairId.flatMap { store.sneaker($0) } }, set: { repairId = $0?.id })) { shoe in
            ShoeRepairSheet(shoe: shoe)
        }
    }

    private var ready: some View {
        MyShoesList(shoes: store.sneakers, equipped: store.equipped, name: { store.name($0) }, stats: { store.stats($0) },
                    sort: sort, filter: $filter, onOpen: open, onRepair: { repairId = $0 }, onSort: { sortOpen = true }, onOpenDex: openDex)
    }

    /// 정렬 시트(안드로이드 `RunSheet` 안 — 제목 22 ExtraBold, 줄 52 · 고른 줄 파랑 Bold + ✓)
    private var sortSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("v13_sort_title")).ui(22, .extraBold).foregroundStyle(StepUpColors.label)
            Spacer().frame(height: 10)
            ForEach(Sort.allCases) { key in
                let on = key == sort
                Button {
                    sort = key
                    sortOpen = false
                } label: {
                    HStack {
                        Text(L(key.titleKey)).ui(16, on ? .bold : .medium)
                            .foregroundStyle(on ? StepUpColors.accentText : StepUpColors.label)
                        Spacer()
                        if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(StepUpColors.accentText) }
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .presentationDetents([.height(320)])
        .presentationDragIndicator(.visible)
    }
}

/// 내 신발 본문(상태 없는 그림 — 화면 캡처도 이것을 그린다). 안드로이드 `MyShoesReady` 의 차례 · 간격
struct MyShoesList: View {
    let shoes: [ServerSneaker]
    let equipped: ServerSneaker?
    let name: (ServerSneaker) -> String
    let stats: (ServerSneaker) -> [V3Stat]
    let sort: MyShoesView.Sort
    @Binding var filter: ShoeRarity?
    let onOpen: (Int64) -> Void
    let onRepair: (Int64) -> Void
    let onSort: () -> Void
    var onOpenDex: (() -> Void)?

    var body: some View {
        let shown = sort.sorted(shoes.filter { filter == nil || $0.rarity == filter })
        ScrollView {
            VStack(spacing: 0) {
                Spacer().frame(height: 14)
                if let worn = equipped {
                    MineStage(shoe: worn, name: name(worn), stats: stats(worn), canRepair: worn.repairable,
                              onOpen: { onOpen(worn.id) }, onRepair: { onRepair(worn.id) })
                    Spacer().frame(height: 24)
                }
                listHead
                chips
                Spacer().frame(height: 10)
                VStack(spacing: 12) {
                    ForEach(shown) { shoe in
                        MineRow(shoe: shoe, name: name(shoe), stats: stats(shoe)) { onOpen(shoe.id) }
                    }
                }
                Spacer().frame(height: 24)
            }
        }
        .accessibilityIdentifier("my-shoes")
    }

    /// "보유 신발 12"(20 ExtraBold · 수 20 숫자 글꼴 파랑) · 오른쪽 정렬(15 SemiBold · ⌄ 20)
    private var listHead: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(L("my_shoes_owned")).ui(20, .extraBold).foregroundStyle(StepUpColors.label)
                    .accessibilityAddTraits(.isHeader)
                Text("\(shoes.count)").uiNum(20).foregroundStyle(StepUpColors.accentText)
                    .accessibilityIdentifier("vault-count")
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if let onOpenDex {
                Button(action: onOpenDex) {
                    Text(L("dex_title")).ui(14, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                        .padding(10).frame(minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shoe-open-dex")
            }
            Button(action: onSort) {
                HStack(spacing: 0) {
                    Text(L(sort.titleKey)).ui(15, .semibold).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).frame(width: 20, height: 20)
                }
                .foregroundStyle(StepUpColors.secondaryLabel)
                .padding(.horizontal, 10)
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("vault-sort")
        }
        .padding(.leading, StepUpMetrics.gutter)
        .padding(.trailing, 8)
    }

    /// 등급 칩 줄(안드로이드 `MineChips` — 높이 44 알약, 사이 8, 좌우 16 · 위아래 4)
    private var chips: some View {
        let counts: [(ShoeRarity?, Int)] = [(nil, shoes.count)] + ShoeRarity.allCases.compactMap { r in
            let n = shoes.filter { $0.rarity == r }.count
            return n > 0 ? (r, n) : nil
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(counts.enumerated()), id: \.offset) { pair in
                    MineChip(label: pair.element.0?.title ?? L("vault_filter_all"), count: pair.element.1, on: pair.element.0 == filter) {
                        filter = pair.element.0
                    }
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.vertical, 4)
        }
    }
}

/// 등급 칩 하나 — 고른 칩은 진한 알약(어두운 테마 흰 알약), 아니면 카드 면 + 선
private struct MineChip: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    let count: Int
    let on: Bool
    let action: () -> Void

    var body: some View {
        let dark = scheme == .dark
        let onBg = dark ? Color.white : ShoePalette.ink
        let onInk = dark ? ShoePalette.ink : Color.white
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label).ui(15, on ? .bold : .semibold)
                Text("\(count)").uiNum(15)
            }
            .foregroundStyle(on ? onInk : StepUpColors.secondaryLabel)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(Capsule().fill(on ? onBg : StepUpColors.card))
            .overlay { if !on { Capsule().stroke(dark ? StepUpColors.separator : ShoePalette.chipLine, lineWidth: 1) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }
}

/// 무대 — 지금 신은 신발(안드로이드 `MineStage`). 누르면 그 신발 상세, 고칠 내구도가 있으면 내구도 옆 수리 칩
struct MineStage: View {
    let shoe: ServerSneaker
    let name: String
    let stats: [V3Stat]
    let canRepair: Bool
    let onOpen: () -> Void
    let onRepair: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ShoeStageBackground(lightAt: UnitPoint(x: 0.62, y: 0.42), ring: UnitPoint(x: 0.70, y: 0.86), ringWidth: 0.19)
            GeometryReader { proxy in
                ShoeImage(shoe)
                    .frame(width: proxy.size.width * 0.56, height: 128)
                    .position(x: proxy.size.width - 6 - proxy.size.width * 0.28, y: proxy.size.height - 22 - 64)
            }
            HStack {
                Spacer()
                Text(L("run_shoe_pick_wearing")).ui(14, .bold).foregroundStyle(ShoePalette.stageMid).lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(Color.white))
            }
            .padding(.top, 16).padding(.trailing, 16)
            HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).ui(name.count > 10 ? 20 : 24, .extraBold, line: 1.2).foregroundStyle(.white)
                    .lineLimit(2).accessibilityAddTraits(.isHeader)
                Spacer().frame(height: 8)
                HStack(spacing: 8) {
                    TierChip(rarity: shoe.rarity, onStage: true, small: true)
                    LevelText(level: shoe.level, color: .white, size: 16)
                }
                Spacer().frame(height: 10)
                let rows = stride(from: 0, to: stats.count, by: 2).map { Array(stats[$0..<min($0 + 2, stats.count)]) }
                ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(pair.element) { stat in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(stat.label).ui(12, .medium).foregroundStyle(Color.white.opacity(0.78)).lineLimit(1)
                                HStack(spacing: 6) {
                                    StatValueText(value: stat.value, size: 21, color: stat.hot ? ShoePalette.rgb(0xFFC2A8) : .white)
                                    if stat.kind == .durability && canRepair {
                                        Button(action: onRepair) {
                                            Image(systemName: "wrench.adjustable")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .frame(width: 28, height: 28)
                                                .background(Circle().fill(Color.white.opacity(0.22)))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(L("care_repair"))
                                        .accessibilityIdentifier("shoe-durability-repair")
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if pair.element.count == 1 { Spacer().frame(maxWidth: .infinity) }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.leading, 22).padding(.top, 20).padding(.bottom, 18)
            .containerRelativeFrame(.horizontal, alignment: .leading) { w, _ in 22 + (w - StepUpMetrics.gutter * 2 - 22) * 0.5 }
            Spacer(minLength: 0)
            }
        }
        .frame(minHeight: 196)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .contentShape(RoundedRectangle(cornerRadius: 28))
        .onTapGesture(perform: onOpen)
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, StepUpMetrics.gutter)
        .accessibilityIdentifier("shoe-hero")
    }
}

/// 목록 한 줄(안드로이드 `MineRow`) — 그림 88(등급 옅은 바탕 · 둥근 18) · 이름 18 ExtraBold · 등급 칩 · Lv · 능력치 넷(12 · 17 · 막대 4)
struct MineRow: View {
    @Environment(\.colorScheme) private var scheme
    let shoe: ServerSneaker
    let name: String
    let stats: [V3Stat]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 18).fill(shoe.rarity.wash(dark: scheme == .dark))
                    ShoeImage(shoe).padding(6).opacity(shoe.wornOut ? 0.5 : 1)
                    if shoe.equipped {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(StepUpColors.primary))
                            .overlay(Circle().stroke(StepUpColors.card, lineWidth: 2))
                            .offset(x: 4, y: -4)
                    }
                }
                .frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(name).ui(18, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1).layoutPriority(-1)
                        TierChip(rarity: shoe.rarity, small: true)
                        LevelText(level: shoe.level, color: StepUpColors.secondaryLabel, size: 15)
                    }
                    Spacer().frame(height: 8)
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(stats) { stat in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(stat.label).ui(12).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1).fixedSize()
                                StatValueText(value: stat.value, size: 17, color: stat.hot ? StepUpColors.live : StepUpColors.label)
                                Spacer().frame(height: 5)
                                V3Bar(fraction: stat.fraction, color: stat.color, height: 4)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(14)
            .v3Card(22)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .padding(.horizontal, StepUpMetrics.gutter)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([name, shoe.rarity.title].joinedShown())
        .accessibilityValue(shoe.equipped ? L("my_shoes_wearing") : "")
        .accessibilityIdentifier("shoe-choice-\(shoe.id)")
    }
}
