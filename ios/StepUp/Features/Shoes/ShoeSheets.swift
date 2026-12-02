import SwiftUI

/// 시트 머리 — 제목 · 닫기
struct SheetHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .stepUpText(StepUpType.section)
                .foregroundStyle(StepUpColors.label)
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L("common_close"))
        }
    }
}

// MARK: - 수리

/// 수리 시트(안드로이드 `ShoeRepairSheet` — 서버 0116 `sneaker_repair_v2`). 한 켤레 가득 · 무료가 남았으면 0 SUP.
/// 견적은 서버 신발 값(`repair_cost_per_unit`)으로 보이고, 서버가 다른 값을 보면 고치지 않고 새 값을 돌려준다(QUOTE_CHANGED).
struct ShoeRepairSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker

    enum Stage: Equatable {
        case ready
        case sending
        case done(free: Bool)
        case changed
        case unknown
        case refused
        case signIn
    }

    @State private var stage: Stage = .ready
    @State private var wasPartial = false
    /// 응답을 잃고 다시 보내도 한 번만(같은 번호)
    @State private var request = EconomyAPI.requestId()

    private var store: ShoesStore { model.shoes }
    /// 지금 서버 사본(시트가 열린 사이 다시 읽었으면 그 값)
    private var current: ServerSneaker { store.sneaker(shoe.id) ?? shoe }
    private var free: Bool { current.repairCostPerUnit == 0 || (store.repairRule?.freeReady ?? false) }
    private var cost: Double { free ? 0 : current.fullRepairCost }
    private var balance: Double? { store.economy?.balance }
    private var short: Double? {
        guard let balance, !free, cost > balance else { return nil }
        return cost - balance
    }
    /// 잔고가 모자라면 가진 만큼(내구도 단위 — 서버가 같은 값으로 다시 확인한다)
    private var partial: (units: Int, cost: Double)? {
        guard short != nil, let balance else { return nil }
        return PartialRepair.of(missing: current.missingDurability, perUnit: current.repairCostPerUnit, balance: balance)
    }
    /// 아직 올라가지 않은 러닝 — 올라가면 내구도 · 수리 금액이 바뀐다
    private var unsentRuns: Bool { model.run.pendingUploadCount > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: L("care_repair_title")) { dismiss() }
            switch stage {
            case .done(let wasFree):
                Text(L("care_repair_done_title"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(wasPartial ? L("v4s_repair_partial_done") : wasFree ? L("v4s_repair_free_done") : L("care_repair_done_body"))
                    .stepUpText(StepUpType.body)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Spacer(minLength: 0)
                PrimaryButton(title: L("care_done"), arrow: false) { dismiss() }
            case .signIn:
                StateMessage(title: L("care_sign_in_title"), detail: L("care_sign_in_repair"))
                Spacer(minLength: 0)
            default:
                quote
            }
        }
        .padding(StepUpMetrics.gutter)
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .task { await store.refresh() }
    }

    @ViewBuilder private var quote: some View {
        if current.missingDurability <= 0 {
            StateMessage(title: L("care_repair_not_needed_title"), detail: L("care_repair_not_needed_body"))
            Spacer(minLength: 0)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ValueRow(title: L("sdv_stat_durability"), value: "\(current.durabilityNow) / \(current.durabilityMax)")
                ValueRow(title: L("care_after_repair"), value: "\(current.durabilityMax) / \(current.durabilityMax)")
                ValueRow(title: L("care_repair_cost"), value: free ? L("sv3c_repair_free") : L("price_sup", EconomyFormat.sup(cost)))
                if let balance {
                    ValueRow(title: L("care_balance"), value: L("price_sup", EconomyFormat.sup(balance)))
                }
            }
            .padding(16)
            .stepUpCard()
            if let hours = store.repairRule?.freeHours, hours > 0, free {
                Text(L("v4s_repair_free_body", hours))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            } else if let next = store.repairRule?.freeNextMs, next > EconomyTime.nowMillis() {
                Text(L("v4s_repair_free_next", Int(((next - EconomyTime.nowMillis()) + 3_599_999) / 3_600_000)))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if let line = stageLine {
                Text(line)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(stage == .refused ? StepUpColors.live : StepUpColors.secondaryLabel)
            }
            if let short {
                Text(L("care_short", EconomyFormat.sup(short)))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.live)
            }
            if unsentRuns {
                Text(L("care_repair_unsent_runs"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.accentText)
                    .accessibilityIdentifier("repair-unsent-runs")
            }
            if let partial {
                Text(L("v4s_repair_partial_body", "\(partial.units / 5)"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityIdentifier("repair-partial-note")
            }
            Spacer(minLength: 0)
            if let partial {
                PrimaryButton(
                    title: stage == .sending ? L("care_repairing") : L("v4s_repair_partial_action", EconomyFormat.sup(partial.cost)),
                    state: stage == .sending ? .loading : .idle,
                    arrow: false
                ) {
                    Task { await send(units: partial.units, expected: partial.cost) }
                }
                .accessibilityIdentifier("repair-partial")
            } else {
                PrimaryButton(
                    title: stage == .sending ? L("care_repairing")
                        : free ? L("v4s_repair_free_action") : L("care_repair_action", EconomyFormat.sup(cost)),
                    state: stage == .sending ? .loading : (short != nil ? .disabled : .idle),
                    arrow: false
                ) {
                    Task { await send() }
                }
                .accessibilityIdentifier("repair-send")
            }
        }
    }

    private var stageLine: String? {
        switch stage {
        case .changed: return L("care_repair_changed")
        case .unknown: return L("care_repair_unknown_body")
        case .refused: return L("care_block_other")
        default: return nil
        }
    }

    private func send(units: Int? = nil, expected partialCost: Double? = nil) async {
        let target = current
        let expected = partialCost ?? cost
        stage = .sending
        let answer = await store.api.repair(target.id, points: units ?? target.missingDurability, request: request, expected: expected)
        switch answer {
        case .ok(let result):
            if result.ok {
                FeedbackCue.repairDone.play()
                wasPartial = units != nil
                stage = .done(free: result.free)
                await store.refresh()
            } else {
                // 값이 바뀌었다 — 새 값으로 다시 보이고 새 요청 번호
                request = EconomyAPI.requestId()
                await store.refresh()
                stage = .changed
            }
        case .retry:
            // 같은 번호로 다시 보내면 서버가 두 번 고치지 않는다
            stage = .unknown
        case .rejected:
            FeedbackCue.error.play()
            request = EconomyAPI.requestId()
            await store.refresh()
            stage = .refused
        case .signInRequired:
            stage = .signIn
        }
    }
}

// MARK: - 포인트 나누기

/// 포인트 나누기(안드로이드 `ShoePointsSheet` · `ShoePointsSheetV5` — 서버 0130 `sneaker_points_set_v5`). 나눈 뒤의 합계를 보낸다.
/// 늘리기만 된다(다시 나누기가 남은 신발만 줄일 수 있다). 미리보기(0119)는 어림값 — "약"을 붙인다.
struct ShoePointsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker

    @State private var draft: PointsDraft
    @State private var preview: PointsPreview?
    @State private var sending = false
    @State private var confirming = false
    @State private var message: String?
    @State private var done = false
    @State private var request = EconomyAPI.requestId()

    init(shoe: ServerSneaker) {
        self.shoe = shoe
        _draft = State(initialValue: PointsDraft(shoe: shoe, luck: 0))
    }

    private var store: ShoesStore { model.shoes }
    private var v5: StatV5Snapshot.Shoe? { store.v5?.shoe(shoe.id) }
    private var luckNow: Int { v5?.pointsLuck ?? 0 }
    private var capacity: Int { PointsDraft.capacity(shoe, luck: luckNow) }
    private var floor: PointsDraft { PointsDraft.floor(shoe, luck: luckNow) }
    private var left: Int { capacity - draft.sum }
    private var changed: Bool { draft != PointsDraft(shoe: shoe, luck: luckNow) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: L("sv3c_points_title")) { dismiss() }
                if done {
                    Text(L("points_done_title"))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    PrimaryButton(title: L("care_done"), arrow: false) { dismiss() }
                } else {
                    ValueRow(title: L("points_free"), value: "\(left)")
                        .padding(16)
                        .stepUpCard()
                    VStack(spacing: 0) {
                        stepper(L("my_shoes_stat_efficiency"), value: \.efficiency, floor: floor.efficiency, worth: preview?.perEfficiency)
                        Divider().overlay(StepUpColors.separator)
                        stepper(L("sdv_stat_comfort"), value: \.comfort, floor: floor.comfort, worth: preview?.perComfort)
                        Divider().overlay(StepUpColors.separator)
                        stepper(L("sdv_stat_durability"), value: \.durability, floor: floor.durability, worth: preview?.perDurability)
                        if store.v5?.on == true {
                            Divider().overlay(StepUpColors.separator)
                            stepper(L("v5_stat_luck"), value: \.luck, floor: floor.luck, worth: nil)
                        }
                    }
                    .padding(.horizontal, 16)
                    .stepUpCard()
                    if store.v5?.on == true {
                        Text(L("v5_points_curve"))
                            .stepUpText(StepUpType.caption)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    previewLines
                    Text(shoe.pointsRespec ? L("points_confirm_respec") : L("points_note_final"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    if let message {
                        Text(message)
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.live)
                    }
                    PrimaryButton(title: sending ? L("points_sending") : L("sv3c_points_save"),
                                  state: sending ? .loading : (changed && left >= 0 ? .idle : .disabled), arrow: false) {
                        confirming = true
                    }
                    .accessibilityIdentifier("points-save")
                }
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
        .task {
            draft = PointsDraft(shoe: shoe, luck: luckNow)
            if case .ok(let maybe) = await store.api.pointsPreview(shoe.id), let value = maybe, value.matches(shoe) {
                preview = value
            }
        }
        .alert(L("points_confirm_title"), isPresented: $confirming) {
            Button(L("common_cancel"), role: .cancel) {}
            Button(L("points_send")) { Task { await send() } }
        } message: {
            Text(shoe.pointsRespec ? L("points_confirm_respec") : L("points_confirm_body"))
        }
    }

    @ViewBuilder private var previewLines: some View {
        if let preview {
            VStack(alignment: .leading, spacing: 8) {
                if preview.mine == true {
                    Text(L("ers_preview_basis_mine", preview.runs))
                } else if preview.mine == false, let minutes = preview.avgMin {
                    Text(L("ers_preview_basis_default", minutes))
                }
                HStack(spacing: 12) {
                    if let add = preview.recommend, add.sum > 0, add.sum <= shoe.pointsFree {
                        Button(L("sv3c_points_recommend")) {
                            draft = PointsDraft(efficiency: shoe.pointsEfficiency + add.efficiency, comfort: shoe.pointsComfort + add.comfort,
                                                durability: shoe.pointsDurability + add.durability, luck: luckNow)
                        }
                        .accessibilityIdentifier("points-recommend")
                    }
                    if shoe.pointsRespec, let all = preview.recommendAll, all.sum <= capacity {
                        Button(L("ers_points_recommend_all")) {
                            draft = PointsDraft(efficiency: all.efficiency, comfort: all.comfort, durability: all.durability, luck: 0)
                        }
                    }
                }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.accentText)
            }
            .stepUpText(StepUpType.caption)
            .foregroundStyle(StepUpColors.secondaryLabel)
        }
    }

    private func stepper(_ title: String, value: WritableKeyPath<PointsDraft, Int>, floor: Int, worth: Double?) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                if let worth {
                    Text(worth > 0 ? L("ers_preview_worth", EconomyFormat.sup(worth)) : L("ers_preview_worth_none"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer()
            Button {
                draft[keyPath: value] -= 1
                FeedbackCue.stepper.play()
            } label: { Image(systemName: "minus.circle.fill").font(.system(size: 28)) }
                .disabled(sending || draft[keyPath: value] <= floor)
                .accessibilityLabel(L("points_remove_cd", title))
            Text("\(draft[keyPath: value])")
                .stepUpText(StepUpType.numberRow)
                .foregroundStyle(StepUpColors.label)
                .frame(minWidth: 36)
                .accessibilityLabel(L("points_count_cd", title, draft[keyPath: value]))
            Button {
                draft[keyPath: value] += 1
                FeedbackCue.stepper.play()
            } label: { Image(systemName: "plus.circle.fill").font(.system(size: 28)) }
                .disabled(sending || left <= 0)
                .accessibilityLabel(L("points_add_cd", title))
        }
        .foregroundStyle(StepUpColors.primary)
        .padding(.vertical, 12)
    }

    private func send() async {
        sending = true
        message = nil
        let answer = await store.api.setPoints(shoe.id, draft, request: request)
        sending = false
        switch answer {
        case .ok:
            FeedbackCue.shoeLevelUp.play()
            done = true
            await store.refresh()
        case .retry:
            message = L("points_error_offline")
        case .rejected:
            request = EconomyAPI.requestId()
            await store.refresh()
            if let fresh = store.sneaker(shoe.id) { draft = PointsDraft(shoe: fresh, luck: store.v5?.shoe(fresh.id)?.pointsLuck ?? 0) }
            message = L("points_error_rejected")
        case .signInRequired:
            message = L("points_error_sign_in")
        }
    }
}

// MARK: - 이름 바꾸기

/// 이름 바꾸기(이 폰에만 — 안드로이드 `ShoeRenameSheet`)
struct ShoeRenameSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: L("shoe_rename_title")) { dismiss() }
            TextField(ShoesStore.modelName(shoe), text: $text)
                .stepUpText(StepUpType.body)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
                .onChange(of: text) { _, value in
                    if value.unicodeScalars.count > ShoeNickname.maxLength {
                        text = String(String.UnicodeScalarView(value.unicodeScalars.prefix(ShoeNickname.maxLength)))
                    }
                }
                .accessibilityIdentifier("rename-field")
            HStack {
                Text(L("shoe_rename_body", ShoesStore.modelName(shoe)))
                Spacer()
                Text(L("shoe_rename_count", text.unicodeScalars.count, ShoeNickname.maxLength))
            }
            .stepUpText(StepUpType.caption)
            .foregroundStyle(StepUpColors.secondaryLabel)
            Spacer(minLength: 0)
            PrimaryButton(title: L("shoe_rename_save"), arrow: false) {
                model.shoes.rename(shoe.id, to: text)
                dismiss()
            }
            .accessibilityIdentifier("rename-save")
            SecondaryButton(title: L("shoe_rename_reset")) {
                model.shoes.rename(shoe.id, to: nil)
                dismiss()
            }
        }
        .padding(StepUpMetrics.gutter)
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.medium])
        .onAppear { text = model.shoes.nicknames[shoe.id] ?? "" }
    }
}
