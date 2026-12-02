import SwiftUI

/// 아이템 탭 — 가방(안드로이드 `BagScreen` · `BagV3`, 서버 0106). 개수 · 값은 서버 값.
/// 바로 쓰는 아이템(내구도 초기화권 · 하루 할당량 초기화권)은 여기서 쓰고, 러닝 아이템은 출발 전에 고른다(`ItemsStore`).
struct ItemsTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var using: ItemKind?
    @State private var busy = false
    @State private var toast: String?
    /// 누른 한 번마다 하나 — 끊겨 다시 눌러도 서버가 한 번만 쓴다
    @State private var request = EconomyAPI.requestId()
    /// 끊겨 결과를 모르는 종류 — 같은 것을 다시 누르면 같은 요청 번호로 보낸다
    @State private var retryKind: ItemKind?
    @State private var bottleOpen = false

    private var items: ItemsStore { model.items }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let v5 = model.shoes.v5, v5.on, v5.bottleXp > 0 {
                        XpBottleCard(xp: v5.bottleXp) { bottleOpen = true }
                    }
                    if let bag = items.bag {
                        if let event = bag.event, event.endsAtMs > EconomyTime.nowMillis() {
                            eventCard(event)
                        }
                        Text(L("v13_bag_count", bag.items.filter { $0.qty > 0 }.count, bag.total))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                        section(L("bag_section_now"), hint: nil, rows: bag.items.filter { !$0.kind.runPick })
                        section(L("bag_section_run"), hint: L("bag_run_item_note"), rows: bag.items.filter { $0.kind.runPick })
                        if bag.total == 0 {
                            Text(L("v13_bag_empty"))
                                .stepUpText(StepUpType.rowSubtitle)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                    } else if items.signInRequired {
                        StateMessage(title: L("v13_bag_sign_in"))
                    } else if items.loadFailed {
                        StateMessage(title: L("v13_bag_load_failed"), actionTitle: L("bag_retry")) { Task { await items.refresh() } }
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    }
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.bottom, 24)
            }
            .refreshable { await items.refresh() }
            .background(StepUpColors.background.ignoresSafeArea())
            .navigationTitle(L("tab_items"))
            .overlay(alignment: .bottom) {
                if let toast { ToastText(text: toast) }
            }
            .animation(.easeInOut(duration: 0.2), value: toast)
        }
        .task {
            await items.refresh()
            if !model.shoes.loaded || model.shoes.equipped == nil { await model.shoes.refresh() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await items.refresh() } }
        }
        .sheet(isPresented: $bottleOpen) { XpBottleSheet() }
        .confirmationDialog(using.map { L("iv3_use_title", L($0.nameKey)) } ?? "",
                            isPresented: Binding(get: { using != nil }, set: { if !$0 { using = nil } }),
                            titleVisibility: .visible) {
            if let kind = using {
                Button(L("v12_bag_use")) { Task { await use(kind) } }
                Button(L("common_cancel"), role: .cancel) { using = nil }
            }
        } message: {
            if let kind = using { Text(useDetail(kind)) }
        }
    }

    private func eventCard(_ event: RewardEvent) -> some View {
        let formatter = DateFormatter()
        formatter.dateFormat = L("v13_bag_event_date")
        let date = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(event.endsAtMs) / 1000))
        return Text(L("v13_bag_event", date, EconomyFormat.multiplier(event.mult)))
            .stepUpText(StepUpType.rowTitle)
            .foregroundStyle(StepUpColors.onPrimary)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius).fill(StepUpColors.primary))
    }

    @ViewBuilder private func section(_ title: String, hint: String?, rows: [BagItem]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                if let hint {
                    Text(hint)
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                        if pair.offset > 0 { Divider().overlay(StepUpColors.separator) }
                        row(pair.element)
                    }
                }
                .padding(.horizontal, 16)
                .stepUpCard()
            }
        }
    }

    private func row(_ item: BagItem) -> some View {
        HStack(spacing: 12) {
            Group {
                if let image = BundleImage.named(item.kind.imageName) {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: "shippingbox.fill").resizable().scaledToFit().padding(8)
                        .foregroundStyle(StepUpColors.primary)
                }
            }
            .frame(width: 52, height: 52)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(item.kind.nameKey))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(effect(item))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 8)
            Text(L("v13_bag_n", item.qty))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(item.qty > 0 ? StepUpColors.label : StepUpColors.tertiaryLabel)
            if !item.kind.runPick {
                Button(L("v12_bag_use")) {
                    if retryKind != item.kind { request = EconomyAPI.requestId() }
                    using = item.kind
                }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(item.qty > 0 && !busy ? StepUpColors.accentText : StepUpColors.onDisabled)
                .disabled(item.qty <= 0 || busy)
                .accessibilityIdentifier("bag-use-\(item.kind.rawValue.lowercased())")
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }

    /// 효과 한 줄 — 값은 서버 값
    private func effect(_ item: BagItem) -> String {
        switch item.kind {
        case .runBooster, .rewardDouble:
            return L("item_effect_reward", EconomyFormat.multiplier(item.value ?? 1))
        case .energyDrink:
            return L("item_effect_energy", Int(((item.value ?? 1) * 100).rounded()))
        case .durabilityReset:
            return L("item_effect_durability")
        case .energyReset:
            return L("item_effect_energy_reset")
        }
    }

    private func useDetail(_ kind: ItemKind) -> String {
        switch kind {
        case .durabilityReset:
            if let shoe = model.shoes.equipped {
                return L("bag_use_durability_detail", shoe.durabilityPercent)
            }
            return L("bag_err_no_shoe")
        case .energyReset:
            if let economy = model.shoes.economy {
                return L("bag_use_energy_detail", EconomyFormat.sup(economy.energyLeft))
            }
            return L("iv3_desc_energy")
        default:
            return ""
        }
    }

    private func use(_ kind: ItemKind) async {
        using = nil
        busy = true
        let answer = await items.use(kind, request: request, sneakerId: kind == .durabilityReset ? model.shoes.equipped?.id : nil)
        busy = false
        retryKind = nil
        switch answer {
        case .ok(let left):
            FeedbackCue.itemUse.play()
            request = EconomyAPI.requestId()
            show(L("v13_bag_used_toast", L(kind.nameKey), left))
        case .rejected(let reason):
            FeedbackCue.error.play()
            request = EconomyAPI.requestId()
            show(L(ItemUseError.key(reason)))
        case .retry:
            retryKind = kind
            show(L("v13_bag_use_failed"))
        case .signInRequired:
            show(L("v13_bag_sign_in"))
        }
    }

    private func show(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if toast == text { toast = nil }
        }
    }
}
