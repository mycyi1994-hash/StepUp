import SwiftUI

/// 신발 탭 — 위 글자 탭 "내 신발 · 뽑기"(안드로이드 `CustomizeScreen` · `S2ShoesSections`, 13차부터 보관함은 내 신발 격자와 합침)
struct ShoesTabView: View {
    enum Page: Hashable { case mine, draw }

    enum Route: Hashable {
        case detail(Int64)
        case forge(Int64)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var section: Page = .mine
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("", selection: $section) {
                    Text(L("shoes_section_mine")).tag(Page.mine)
                    Text(L("tab_draw")).tag(Page.draw)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.vertical, 8)
                .accessibilityIdentifier("shoes-sections")

                switch section {
                case .mine:
                    MyShoesView { path.append(.detail($0)) }
                case .draw:
                    DrawView(openShoe: { path.append(.detail($0)) })
                }
            }
            .background(StepUpColors.background.ignoresSafeArea())
            .navigationTitle(L("tab_customize"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let balance = model.shoes.economy?.balance {
                        Text(L("price_sup", EconomyFormat.sup(balance)))
                            .stepUpText(StepUpType.smallButton)
                            .foregroundStyle(StepUpColors.label)
                            .accessibilityIdentifier("shoes-balance")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .detail(let id):
                    ShoeDetailView(shoeId: id, openForge: { path.append(.forge(id)) })
                case .forge(let id):
                    ShoeForgeView(targetId: id)
                }
            }
        }
        .task { await model.shoes.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.shoes.refresh() } }
        }
    }
}

/// 내 신발 — 신은 신발 카드 + 보유 신발 2열 격자(정렬)
struct MyShoesView: View {
    enum Sort: String, CaseIterable, Identifiable {
        case rarity, level, recent, durability
        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .rarity: return "items_sort_rarity"
            case .level: return "items_sort_level"
            case .recent: return "items_sort_recent"
            case .durability: return "v13_sort_durability"
            }
        }

        func sorted(_ shoes: [ServerSneaker]) -> [ServerSneaker] {
            switch self {
            case .rarity: return shoes.sorted { ($0.rarity.order, $0.level, $0.id) > ($1.rarity.order, $1.level, $1.id) }
            case .level: return shoes.sorted { ($0.level, $0.rarity.order, $0.id) > ($1.level, $1.rarity.order, $1.id) }
            case .recent: return shoes.sorted { $0.id > $1.id }
            case .durability: return shoes.sorted { ($0.durabilityPercent, $0.id) < ($1.durabilityPercent, $1.id) }
            }
        }
    }

    @Environment(AppModel.self) private var model
    @AppStorage("ios_shoes_sort") private var sortRaw = Sort.rarity.rawValue
    let open: (Int64) -> Void

    private var store: ShoesStore { model.shoes }
    private var sort: Sort { Sort(rawValue: sortRaw) ?? .rarity }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !store.loaded {
                    if store.signInRequired {
                        StateMessage(title: L("care_sign_in_title"))
                    } else if store.loadFailed {
                        StateMessage(title: L("sdv_load_failed_title"), detail: L("sdv_load_failed_body"),
                                     actionTitle: L("sdv_reload")) { Task { await store.refresh() } }
                    } else {
                        ProgressView(L("sdv_loading"))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                } else if store.sneakers.isEmpty {
                    StateMessage(title: L("sdv_empty_title"), detail: L("sdv_empty_body"))
                } else {
                    if let wearing = store.equipped {
                        Text(L("v13_shoes_wearing_now"))
                            .stepUpText(StepUpType.section)
                            .foregroundStyle(StepUpColors.label)
                        Button { open(wearing.id) } label: { WearingCard(shoe: wearing) }
                            .buttonStyle(PressScale())
                            .accessibilityIdentifier("shoes-wearing")
                    }
                    HStack {
                        Text(L("my_shoes_owned"))
                            .stepUpText(StepUpType.section)
                            .foregroundStyle(StepUpColors.label)
                        Text("\(store.sneakers.count)")
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                        Spacer()
                        Menu {
                            Picker(L("vault_sort_title"), selection: $sortRaw) {
                                ForEach(Sort.allCases) { Text(L($0.titleKey)).tag($0.rawValue) }
                            }
                        } label: {
                            Label(L(sort.titleKey), systemImage: "arrow.up.arrow.down")
                                .stepUpText(StepUpType.smallButton)
                                .foregroundStyle(StepUpColors.accentText)
                        }
                        .accessibilityLabel(L("vault_sort_cd", L(sort.titleKey)))
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(sort.sorted(store.sneakers)) { shoe in
                            Button { open(shoe.id) } label: { ShoeGridCell(shoe: shoe) }
                                .buttonStyle(PressScale())
                                .accessibilityIdentifier("shoe-cell-\(shoe.id)")
                        }
                    }
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 24)
        }
        .refreshable { await store.refresh() }
    }
}

/// 신은 신발 카드 — 그림 · 이름 · 레벨 · 내구도
private struct WearingCard: View {
    @Environment(AppModel.self) private var model
    let shoe: ServerSneaker

    var body: some View {
        HStack(spacing: 14) {
            ShoeImage(shoe)
                .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                RarityTag(rarity: shoe.rarity)
                Text(model.shoes.name(shoe))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                    .lineLimit(2)
                Text(L("level_chip", shoe.level))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                ThinBar(fraction: Double(shoe.durabilityPercent) / 100, tint: shoe.durabilityPercent <= 20 ? StepUpColors.live : StepUpColors.primary)
                Text(L("shoes_durability_left", "\(shoe.durabilityPercent)%"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stepUpCard()
        .accessibilityElement(children: .combine)
    }
}

/// 격자 한 칸
private struct ShoeGridCell: View {
    @Environment(AppModel.self) private var model
    let shoe: ServerSneaker

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                ShoeImage(shoe)
                    .frame(maxWidth: .infinity)
                    .frame(height: 110)
                if shoe.equipped {
                    Text(L("my_shoes_wearing"))
                        .stepUpText(StepUpType.unit)
                        .foregroundStyle(StepUpColors.onPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(StepUpColors.primary))
                }
            }
            RarityTag(rarity: shoe.rarity)
            Text(model.shoes.name(shoe))
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.label)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text(L("level_chip", shoe.level))
                Spacer()
                Text("\(shoe.durabilityPercent)%")
            }
            .stepUpText(StepUpType.caption)
            .foregroundStyle(StepUpColors.secondaryLabel)
            ThinBar(fraction: Double(shoe.durabilityPercent) / 100, tint: shoe.durabilityPercent <= 20 ? StepUpColors.live : StepUpColors.primary)
        }
        .padding(12)
        .stepUpCard()
        .accessibilityElement(children: .combine)
    }
}
