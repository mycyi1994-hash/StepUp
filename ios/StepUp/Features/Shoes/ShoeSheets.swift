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
        ShoeRepairContent(
            current: current, name: store.name(current), free: free, cost: cost, balance: balance, partial: partial,
            unsentRuns: unsentRuns, freeNextMs: store.repairRule?.freeNextMs, stage: stage, wasPartial: wasPartial,
            onSend: { units, expected in Task { await send(units: units, expected: expected) } }, onClose: { dismiss() }
        )
        .presentationDetents([.large])
        .task { await store.refresh() }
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

/// 수리 시트의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다). 값은 겉 시트가 서버 사본에서 붙인다
struct ShoeRepairContent: View {
    @Environment(\.colorScheme) private var scheme
    let current: ServerSneaker
    let name: String
    let free: Bool
    let cost: Double
    let balance: Double?
    let partial: (units: Int, cost: Double)?
    let unsentRuns: Bool
    let freeNextMs: Int64?
    let stage: ShoeRepairSheet.Stage
    let wasPartial: Bool
    let onSend: (Int?, Double?) -> Void
    let onClose: () -> Void

    private var short: Double? {
        guard let balance, !free, cost > balance else { return nil }
        return cost - balance
    }

    var body: some View {
        CareSheet(onClose: onClose) {
            switch stage {
            case .done(let wasFree):
                CareSheetTitle(title: L("care_repair_done_title"), subtitle: subtitle)
                hero(to: nil)
                Text(wasPartial ? L("v4s_repair_partial_done") : wasFree ? L("v4s_repair_free_done") : L("care_repair_done_body"))
                    .ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                PrimaryButton(title: L("care_done"), arrow: false) { onClose() }
                    .accessibilityIdentifier("repair-done")
            case .signIn:
                CareSheetTitle(title: L("care_sign_in_title"), subtitle: nil)
                Text(L("care_sign_in_repair")).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            default:
                quote
            }
        }
    }

    private var subtitle: String { name + " " + String(format: "No. %04lld", current.mintNumber) }
    private var dark: Bool { scheme == .dark }

    /// 안드로이드 `RepairHero` — 고리 196(선 13) · 가운데 옅은 원 150 · 신발 128 × 96, 아래 "15.6분 → 60분"(34 · 단위 0.5)
    private func hero(to: Int?) -> some View {
        let green = CarePalette.repairAfter(dark: dark)
        let maxD = max(1, current.durabilityMax)
        let nowF = Double(min(max(0, current.durabilityNow), maxD)) / Double(maxD)
        let toF = to.map { Double($0) / Double(maxD) }
        let unit = L("v4s_unit_min_suffix")
        let fmt = { (u: Int) in CareFormat.minutes(Double(u) / 5) + unit }
        var value = ShoeText.care(fmt(current.durabilityNow), 34, to != nil ? CarePalette.repairNow : StepUpColors.label, unitScale: 0.5)
        if let to {
            var arrow = AttributedString("  →  ")
            arrow.font = StepUpFont.sans(24, .regular)
            arrow.foregroundColor = StepUpColors.secondaryLabel
            value += arrow
            value += ShoeText.care(fmt(to), 34, green, unitScale: 0.5)
        } else {
            value += ShoeText.care(" / " + fmt(maxD), 22, StepUpColors.secondaryLabel, unitScale: 0.6)
        }
        return VStack(spacing: 10) {
            ZStack {
                CareRing(now: nowF, after: toF, nowColor: (toF ?? 0) > nowF ? CarePalette.repairNow : green,
                         afterColor: green.opacity(0.55), stroke: 13)
                Circle().fill(StepUpColors.fillSecondary).frame(width: 150, height: 150)
                ShoeImage(current).frame(width: 128, height: 96)
            }
            .frame(width: 196, height: 196)
            Text(value).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("repair-durability")
    }

    private func supDown(_ v: Double) -> String { EconomyFormat.supDown(v) + " SUP" }

    private func row(_ label: String, _ value: AttributedString) -> some View {
        HStack {
            Text(label).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            Spacer(minLength: 10)
            Text(value).lineLimit(1)
        }
        .frame(minHeight: 44)
    }

    @ViewBuilder private var quote: some View {
        CareSheetTitle(title: L("care_repair_title"), subtitle: subtitle)
        if current.missingDurability <= 0 {
            hero(to: nil)
            Text(L("care_repair_not_needed_title")).ui(17, .bold).foregroundStyle(StepUpColors.label)
            Text(L("care_repair_not_needed_body")).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            PrimaryButton(title: L("common_close"), arrow: false) { onClose() }
        } else {
            if stage == .changed {
                Text(L("care_repair_changed")).ui(14, .semibold).foregroundStyle(StepUpColors.accentText)
            }
            hero(to: partial.map { current.durabilityNow + $0.units } ?? current.durabilityMax)
            VStack(spacing: 0) {
                HStack {
                    Text(L("care_repair_cost")).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                    Spacer(minLength: 10)
                    if free {
                        Text(L("sv3c_repair_free")).ui(15, .extraBold).foregroundStyle(CarePalette.repairAfter(dark: dark))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(Capsule().fill(CarePalette.repairAfter(dark: dark).opacity(0.14)))
                    } else {
                        Text(ShoeText.care(CareFormat.supExact(partial?.cost ?? cost) + " SUP", 19, StepUpColors.label)).lineLimit(1)
                    }
                }
                .frame(minHeight: 48)
                if let balance {
                    row(L("care_balance"), ShoeText.care(supDown(balance), 17, StepUpColors.label))
                    row(L("care_after_repair"), ShoeText.care(supDown(max(0, balance - (partial?.cost ?? cost))), 17, StepUpColors.label))
                } else {
                    row(L("care_balance"), AttributedString("— SUP"))
                    row(L("care_after_repair"), AttributedString("— SUP"))
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
            if !free, let next = freeNextMs, next > EconomyTime.nowMillis() {
                Text(L("v4s_repair_free_next", Int(((next - EconomyTime.nowMillis()) + 3_599_999) / 3_600_000)))
                    .ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
            if let line = stageLine {
                Text(line).ui(14, .semibold).foregroundStyle(stage == .refused ? StepUpColors.live : StepUpColors.secondaryLabel)
            }
            if let short, partial == nil {
                Text(L("care_short", CareFormat.supExact(short))).ui(14, .semibold).foregroundStyle(StepUpColors.live)
            }
            if unsentRuns {
                Text(L("care_repair_unsent_runs")).ui(14, .semibold).foregroundStyle(StepUpColors.accentText)
                    .accessibilityIdentifier("repair-unsent-runs")
            }
            if let partial {
                Text(L("v4s_repair_partial_body", CareFormat.minutes(Double(partial.units) / 5))).ui(14, .semibold)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityIdentifier("repair-partial-note")
                PrimaryButton(title: stage == .sending ? L("care_repairing") : L("v4s_repair_partial_action", CareFormat.supExact(partial.cost)),
                              state: stage == .sending ? .loading : .idle) {
                    onSend(partial.units, partial.cost)
                }
                .accessibilityIdentifier("repair-partial")
            } else {
                PrimaryButton(
                    title: stage == .sending ? L("care_repairing")
                        : free ? L("v4s_repair_free_action") : L("care_repair_action", CareFormat.supExact(cost)),
                    state: stage == .sending ? .loading : (short != nil ? .disabled : .idle)
                ) {
                    onSend(nil, nil)
                }
                .accessibilityIdentifier("repair-confirm")
            }
            if stage == .changed {
                SecondaryButton(title: L("common_cancel")) { onClose() }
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

}

// MARK: - 포인트 나누기

/// 포인트 셈(안드로이드 `PointsBasis` · `ShoeRules.efficiencyWithPoints` …) — 등급마다 포인트 1 의 폭(bps)
enum PointsMath {
    static let rateBps: [ShoeRarity: Double] = [.common: 100, .rare: 110, .epic: 125, .legendary: 140, .redline: 160, .finish: 180]
    static let comfortCapBps = 7000

    static func rate(_ s: ServerSneaker) -> Double { rateBps[s.rarity] ?? 100 }
    static func effBps(_ s: ServerSneaker, _ p: Int) -> Int {
        Int(((10_000 + Double(s.efficiencyBaseBps)) * (1 + rate(s) * Double(p) / 10_000)).rounded()) - 10_000
    }
    static func comfortRaw(_ s: ServerSneaker, _ p: Int) -> Int {
        10_000 - Int(((10_000 - Double(s.comfortBaseBps)) / (1 + rate(s) * Double(p) / 10_000)).rounded())
    }
    static func durMax(_ s: ServerSneaker, _ p: Int) -> Int {
        s.durabilityBase + Int((Double(s.durabilityBase) * rate(s) * Double(p) / 10_000).rounded())
    }
    static func effIndex(_ s: ServerSneaker, _ p: Int) -> Double { 100 + Double(effBps(s, p)) / 100 }
    static func comfortIndex(_ s: ServerSneaker, _ p: Int) -> Double {
        100 / (1 - Double(min(min(max(comfortRaw(s, p), 0), comfortCapBps), 9999)) / 10_000)
    }
    /// 가득에서 달리는 분 — 내구도 ÷ (5 × 효율 포인트 배수)
    static func life(_ s: ServerSneaker, dur: Int, eff: Int) -> Double {
        Double(durMax(s, dur)) / 5 / (1 + rate(s) * Double(eff) / 10_000)
    }
}

/// 포인트 나누기 3판(안드로이드 `PointsBody` — 남은 포인트 카드 · 줄(아이콘 · 이름 · 지금 → 나눈 뒤 · 빗금 막대 · − n +) ·
/// 하루 약 +N SUP · 한 줄 · 추천대로 + 저장 → 확인 → 끝)
struct ShoePointsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker

    enum Step { case edit, confirm, done }

    @State private var draft: PointsDraft
    @State private var preview: PointsPreview?
    @State private var sending = false
    @State private var step: Step = .edit
    @State private var message: String?
    @State private var request = EconomyAPI.requestId()

    init(shoe: ServerSneaker) {
        self.shoe = shoe
        _draft = State(initialValue: PointsDraft(shoe: shoe, luck: 0))
    }

    private var store: ShoesStore { model.shoes }
    private var luckNow: Int { store.v5?.shoe(shoe.id)?.pointsLuck ?? 0 }
    private var saved: PointsDraft { PointsDraft(shoe: shoe, luck: luckNow) }

    var body: some View {
        ShoePointsContent(
            shoe: shoe, name: store.name(shoe), luckNow: luckNow, v5On: store.v5?.on == true, preview: preview, sending: sending,
            message: message, draft: $draft, step: $step, onSend: { Task { await send() } }, onClose: { dismiss() }
        )
        .presentationDetents([.large])
        .onChange(of: step) { _, now in if now == .confirm { message = nil } }
        .task {
            draft = saved
            if case .ok(let maybe) = await store.api.pointsPreview(shoe.id), let value = maybe, value.matches(shoe) { preview = value }
        }
    }

    private func send() async {
        sending = true
        message = nil
        let answer = await store.api.setPoints(shoe.id, draft, request: request)
        sending = false
        switch answer {
        case .ok:
            FeedbackCue.shoeLevelUp.play()
            step = .done
            await store.refresh()
        case .retry:
            message = L("points_error_offline")
        case .rejected:
            request = EconomyAPI.requestId()
            await store.refresh()
            if let fresh = store.sneaker(shoe.id) { draft = PointsDraft(shoe: fresh, luck: store.v5?.shoe(fresh.id)?.pointsLuck ?? 0) }
            message = L("points_error_rejected")
            step = .edit
        case .signInRequired:
            message = L("points_error_sign_in")
        }
    }
}

/// 포인트 나누기의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다). 고르는 값(draft) · 단계는 겉 시트가 쥔다
struct ShoePointsContent: View {
    @Environment(\.colorScheme) private var scheme
    let shoe: ServerSneaker
    let name: String
    /// 행운에 나눠 둔 포인트(5판 — 서버 값)
    let luckNow: Int
    let v5On: Bool
    let preview: PointsPreview?
    let sending: Bool
    let message: String?
    @Binding var draft: PointsDraft
    @Binding var step: ShoePointsSheet.Step
    let onSend: () -> Void
    let onClose: () -> Void

    private var saved: PointsDraft { PointsDraft(shoe: shoe, luck: luckNow) }
    private var capacity: Int { PointsDraft.capacity(shoe, luck: luckNow) }
    private var floor: PointsDraft { PointsDraft.floor(shoe, luck: luckNow) }
    private var free: Int { capacity - draft.sum }
    private var dark: Bool { scheme == .dark }

    var body: some View {
        CareSheet(onClose: onClose) {
            switch step {
            case .edit:
                CareSheetTitle(title: L("sv3c_points_title"))
                freeCard
                rows(editable: true)
                if let gain = dayGain { gainLine(gain) }
                Text(shoe.pointsRespec ? L("points_note_respec") : L("points_note_final")).ui(13, .medium)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                if let message { Text(message).ui(14, .semibold).foregroundStyle(StepUpColors.live) }
                buttons
            case .confirm:
                CareSheetTitle(title: L("points_confirm_title"), subtitle: nameNo)
                rows(editable: false)
                Text(lowers ? L("points_confirm_respec") : L("points_confirm_body")).ui(15, .semibold).foregroundStyle(StepUpColors.label)
                if let message { Text(message).ui(14, .semibold).foregroundStyle(StepUpColors.live) }
                if sending {
                    PrimaryButton(title: L("points_sending"), state: .loading) {}
                } else {
                    HStack(spacing: 12) {
                        SecondaryButton(title: L("common_cancel")) { step = .edit }
                        PrimaryButton(title: L("points_send")) { onSend() }
                    }
                }
            case .done:
                CareSheetTitle(title: L("points_done_title"), subtitle: nameNo)
                rows(editable: false)
                PrimaryButton(title: L("care_done")) { onClose() }
            }
        }
    }

    private var nameNo: String { name + " " + String(format: "No. %04lld", shoe.mintNumber) }
    private var lowers: Bool {
        draft.efficiency < saved.efficiency || draft.comfort < saved.comfort || draft.durability < saved.durability || draft.luck < saved.luck
    }

    /// 남은 포인트 카드(안드로이드 `RemainingPointsCard` — 파랑 둥근 24, 안 22 · 18): "남은 포인트" 15 · 수 44 · " / N" 22, 오른쪽 점
    private var freeCard: some View {
        let added: [CareStat] = Array(repeating: CareStat.efficiency, count: max(0, draft.efficiency - saved.efficiency))
            + Array(repeating: .comfort, count: max(0, draft.comfort - saved.comfort))
            + Array(repeating: .durability, count: max(0, draft.durability - saved.durability))
            + Array(repeating: .luck, count: max(0, draft.luck - saved.luck))
        let of = added.count + max(0, free)
        let dots: [CareStat?] = added.map { $0 } + Array(repeating: nil, count: max(0, free))
        let d: CGFloat = dots.count <= 6 ? 28 : (dots.count <= 9 ? 22 : 15)
        let gap: CGFloat = dots.count <= 9 ? 4 : 3
        let perRow = dots.count <= 9 ? max(1, dots.count) : (dots.count + 1) / 2
        return HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("points_free")).ui(15, .semibold).foregroundStyle(Color.white.opacity(0.88))
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text("\(free)").font(StepUpFont.number(44)).foregroundStyle(.white)
                    if of > 0 { Text(ShoeText.care(" / \(of)", 22, Color.white.opacity(0.8))).padding(.bottom, 4) }
                }
            }
            Spacer()
            if (1...16).contains(dots.count) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(Array(stride(from: 0, to: dots.count, by: perRow)), id: \.self) { start in
                        HStack(spacing: gap) {
                            ForEach(start..<min(start + perRow, dots.count), id: \.self) { i in
                                if let stat = dots[i] {
                                    Circle().fill(mix(stat.color(dark: false), .white, stat == .efficiency ? 0.6 : 0.3))
                                        .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 2)).frame(width: d, height: d)
                                } else {
                                    Circle().stroke(Color.white.opacity(0.55), lineWidth: 2).frame(width: d, height: d)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.primary))
        .accessibilityElement(children: .combine)
    }

    private func mix(_ a: Color, _ b: Color, _ f: CGFloat) -> Color {
        var (r1, g1, b1, r2, g2, b2): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0, 0, 0)
        UIColor(a).getRed(&r1, green: &g1, blue: &b1, alpha: nil)
        UIColor(b).getRed(&r2, green: &g2, blue: &b2, alpha: nil)
        return Color(red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f)
    }

    private func rows(editable: Bool) -> some View {
        let total = capacity
        let effEnd = max(100 + Double(ShoeGradeTops.fallback[shoe.rarity.rawValue]?.efficiencyHi ?? 8000) / 100, PointsMath.effIndex(shoe, total))
        let cmfEnd = max(100 / (1 - Double(ShoeGradeTops.fallback[shoe.rarity.rawValue]?.comfortHi ?? 4444) / 10_000), PointsMath.comfortIndex(shoe, total))
        let durEnd = PointsMath.life(shoe, dur: total, eff: 0)
        let unit = L("v4s_unit_min_suffix")
        var items: [(CareStat, String, String, String, Double, Double, WritableKeyPath<PointsDraft, Int>)] = [
            (.efficiency, L("my_shoes_stat_efficiency"), EconomyFormat.whole(Int(PointsMath.effIndex(shoe, saved.efficiency).rounded())),
             EconomyFormat.whole(Int(PointsMath.effIndex(shoe, draft.efficiency).rounded())),
             PointsMath.effIndex(shoe, saved.efficiency) / effEnd, PointsMath.effIndex(shoe, draft.efficiency) / effEnd, \.efficiency),
            (.comfort, L("sdv_stat_comfort"), EconomyFormat.whole(Int(PointsMath.comfortIndex(shoe, saved.comfort).rounded())),
             EconomyFormat.whole(Int(PointsMath.comfortIndex(shoe, draft.comfort).rounded())),
             PointsMath.comfortIndex(shoe, saved.comfort) / cmfEnd, PointsMath.comfortIndex(shoe, draft.comfort) / cmfEnd, \.comfort),
            (.durability, L("sdv_stat_durability"),
             CareFormat.minutes(PointsMath.life(shoe, dur: saved.durability, eff: saved.efficiency)) + unit,
             CareFormat.minutes(PointsMath.life(shoe, dur: draft.durability, eff: draft.efficiency)) + unit,
             PointsMath.life(shoe, dur: saved.durability, eff: saved.efficiency) / durEnd,
             PointsMath.life(shoe, dur: draft.durability, eff: draft.efficiency) / durEnd, \.durability),
        ]
        if v5On {
            items.append((.luck, L("v5_stat_luck"), "\(saved.luck)", "\(draft.luck)", Double(saved.luck) / Double(max(1, total)),
                          Double(draft.luck) / Double(max(1, total)), \.luck))
        }
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { pair in
                let it = pair.element
                if pair.offset > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                pointsRow(stat: it.0, label: it.1, now: editable || step != .done ? it.2 : it.3, next: it.3,
                          changed: step != .done && (draft[keyPath: it.6] != saved[keyPath: it.6] || it.2 != it.3),
                          nowF: step == .done ? it.5 : it.4, afterF: it.5, key: it.6, editable: editable)
            }
        }
    }

    /// 한 줄(안드로이드 `PointsRowV3` — 최소 78, 위아래 10): 칸 48 · 14 · 이름 17 + 값 · 빗금 막대 10 · 8 · − n +
    private func pointsRow(stat: CareStat, label: String, now: String, next: String, changed: Bool, nowF: Double, afterF: Double,
                           key: WritableKeyPath<PointsDraft, Int>, editable: Bool) -> some View {
        let color = stat.color(dark: dark)
        var value = ShoeText.care(now, 16, StepUpColors.secondaryLabel)
        if changed {
            var arrow = AttributedString("  →  ")
            arrow.font = StepUpFont.sans(15, .bold)
            arrow.foregroundColor = color
            value += arrow
            value += ShoeText.care(next, 17, color)
        }
        let canAdd = free > 0 && (stat != .comfort || PointsMath.comfortRaw(shoe, draft.comfort + 1) <= PointsMath.comfortCapBps)
        let floorValue = floor[keyPath: key]
        return HStack(spacing: 0) {
            Image(systemName: stat.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 14.4).fill(color))
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(label).font(StepUpFont.sans(17, .bold)).tracking(-0.03 * 17).foregroundStyle(StepUpColors.label).lineLimit(1)
                    Text(value).lineLimit(1)
                }
                HatchedBar(now: nowF, after: afterF, color: color).frame(height: 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 8)
            HStack(spacing: 0) {
                if editable {
                    stepCircle("−", bg: StepUpColors.fill, fg: StepUpColors.label, enabled: !sending && draft[keyPath: key] > floorValue) {
                        draft[keyPath: key] -= 1
                    }
                    .accessibilityLabel(L("points_remove_cd", label))
                }
                Text("\(draft[keyPath: key])").font(StepUpFont.number(24)).foregroundStyle(StepUpColors.label).frame(minWidth: 30)
                    .accessibilityLabel(L("points_count_cd", label, draft[keyPath: key]))
                if editable {
                    stepCircle("+", bg: color, fg: .white, enabled: !sending && canAdd) { draft[keyPath: key] += 1 }
                        .accessibilityLabel(L("points_add_cd", label))
                }
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 78)
    }

    private func stepCircle(_ mark: String, bg: Color, fg: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            FeedbackCue.stepper.play()
            action()
        } label: {
            Text(mark).font(StepUpFont.sans(22, .bold)).foregroundStyle(fg)
                .frame(width: 40, height: 40).background(Circle().fill(bg)).opacity(enabled ? 1 : 0.35)
                .frame(width: 48, height: 48).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// 하루 약 +N SUP(안드로이드 `pointsDayGain` — 빼는 포인트가 있거나 값이 없으면 숨김)
    private var dayGain: String? {
        guard let preview, !lowers else { return nil }
        var sum = 0.0
        let adds = [(draft.efficiency - saved.efficiency, preview.perEfficiency), (draft.comfort - saved.comfort, preview.comfortCapped ? 0 : preview.perComfort),
                    (draft.durability - saved.durability, preview.perDurability)]
        for (n, per) in adds where n > 0 {
            guard let per, per.isFinite else { return nil }
            sum += per * Double(n)
        }
        return sum >= 0.005 ? EconomyFormat.sup(sum) : nil
    }

    private func gainLine(_ sup: String) -> some View {
        HStack {
            Text(L("sv3c_points_day")).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            Spacer()
            Text(ShoeText.care("+\(sup) SUP", 24, StepUpColors.accentText))
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fillSecondary))
    }

    /// 추천대로(테두리 — 서버 추천이 있을 때만, 42%) + 저장(58%, 화살표 없음)
    private var buttons: some View {
        let add: PointsDraft? = preview?.recommend.flatMap { r in
            r.sum > 0 && r.sum <= shoe.pointsFree
                ? PointsDraft(efficiency: saved.efficiency + r.efficiency, comfort: saved.comfort + r.comfort, durability: saved.durability + r.durability, luck: saved.luck)
                : nil
        }
        let all: PointsDraft? = shoe.pointsRespec ? preview?.recommendAll.flatMap { r in
            r.sum <= capacity ? PointsDraft(efficiency: r.efficiency, comfort: r.comfort, durability: r.durability, luck: 0) : nil
        } : nil
        let recommend = add ?? all
        let canSave = draft != saved && free >= 0
        return HStack(spacing: 10) {
            if let recommend {
                Button { draft = recommend } label: {
                    Text(L("sv3c_points_recommend")).stepUpText(StepUpType.button)
                        .foregroundStyle(recommend != draft ? StepUpColors.accentText : StepUpColors.onDisabled)
                        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .background(Capsule().fill(StepUpColors.card))
                        .overlay(Capsule().stroke(recommend != draft ? StepUpColors.accentText : StepUpColors.onDisabled, lineWidth: 2))
                }
                .buttonStyle(PressScale())
                .disabled(recommend == draft)
                .containerRelativeFrame(.horizontal) { w, _ in (w - 40 - 10) * 0.42 }
                .accessibilityIdentifier("points-recommend")
            }
            PrimaryButton(title: L("sv3c_points_save"), state: canSave ? .idle : .disabled, arrow: false) { step = .confirm }
                .accessibilityIdentifier("points-save")
        }
        .padding(.top, 4)
    }

}

/// 빗금 막대(안드로이드 `HatchedBar`) — 지금 몫은 색, 더해질 몫은 같은 색 빗금(18% 바탕 · 65% 막대 3 / 간격 6), 줄어드는 몫은 25%
struct HatchedBar: View {
    let now: Double
    let after: Double
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let h = size.height
            let n = min(1, max(0, now))
            let a = min(1, max(0, after))
            let full = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: h / 2)
            ctx.fill(full, with: .color(Color(uiColor: UIColor(StepUpColors.fill))))
            if a > n {
                let start = size.width * n
                let end = size.width * a
                var clip = ctx
                clip.clip(to: Path(CGRect(x: start, y: 0, width: end - start, height: h)))
                clip.fill(full, with: .color(color.opacity(0.18)))
                var x = start + 2
                while x < end {
                    clip.fill(Path(roundedRect: CGRect(x: x, y: 0, width: 3, height: h), cornerRadius: 1), with: .color(color.opacity(0.65)))
                    x += 6
                }
            } else if n > a {
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: size.width * n, height: h), cornerRadius: h / 2), with: .color(color.opacity(0.25)))
            }
            let solid = min(n, a)
            if solid > 0 {
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: max(size.width * solid, h), height: h), cornerRadius: h / 2), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 이름 바꾸기

/// 이름 바꾸기 3판(안드로이드 `ShoeRenameContent` — 이 폰에만): 제목 24 · 파란 카드(바뀐 이름이 바로) · 입력 칸 · N/20 · 저장 · 원래 이름으로
struct ShoeRenameSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker
    @State private var draft = ""

    private var original: String { ShoesStore.modelName(shoe) }

    var body: some View {
        CareSheet(onClose: { dismiss() }) {
            ShoeRenameContent(shoe: shoe, original: original, draft: $draft, hasNickname: model.shoes.nicknames[shoe.id] != nil,
                              onSave: { save(draft) }, onReset: { save(nil) })
        }
        .presentationDetents([.large])
        .onAppear { draft = model.shoes.nicknames[shoe.id] ?? original }
    }

    private func save(_ name: String?) {
        let trimmed = name?.trimmingCharacters(in: .whitespaces)
        model.shoes.rename(shoe.id, to: trimmed == original ? nil : trimmed)
        dismiss()
    }
}

/// 이름 바꾸기 안(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct ShoeRenameContent: View {
    let shoe: ServerSneaker
    let original: String
    @Binding var draft: String
    let hasNickname: Bool
    let onSave: () -> Void
    let onReset: () -> Void

    var body: some View {
        let shown = draft.trimmingCharacters(in: .whitespaces).isEmpty ? original : draft.trimmingCharacters(in: .whitespaces)
        let count = draft.unicodeScalars.count
        VStack(alignment: .leading, spacing: 0) {
            Text(L("shoe_rename_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).padding(.trailing, 48)
                .accessibilityAddTraits(.isHeader)
            Spacer().frame(height: 16)
            ZStack(alignment: .leading) {
                ShoeStageBackground(lightAt: UnitPoint(x: 0.7, y: 0.4), ring: UnitPoint(x: 0.74, y: 0.84), ringWidth: 0.2)
                GeometryReader { proxy in
                    ShoeImage(shoe).frame(width: proxy.size.width * 0.46, height: 100)
                        .position(x: proxy.size.width - 8 - proxy.size.width * 0.23, y: proxy.size.height - 14 - 50)
                }
                VStack(alignment: .leading, spacing: 8) {
                    TierChip(rarity: shoe.rarity, onStage: true, small: true)
                    Text(shown).ui(shown.count > 10 ? 19 : 23, .extraBold).foregroundStyle(.white).lineLimit(2)
                }
                .padding(.leading, 22)
                .containerRelativeFrame(.horizontal, alignment: .leading) { w, _ in 22 + (w - 40) * 0.52 }
            }
            .frame(height: 136)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            Spacer().frame(height: 18)
            HStack(spacing: 8) {
                TextField(original, text: $draft)
                    .ui(17, .medium).foregroundStyle(StepUpColors.label)
                    .submitLabel(.done).onSubmit(onSave)
                    .onChange(of: draft) { _, value in
                        if value.unicodeScalars.count > ShoeNickname.maxLength {
                            draft = String(String.UnicodeScalarView(value.unicodeScalars.prefix(ShoeNickname.maxLength)))
                        }
                    }
                    .accessibilityIdentifier("shoe-rename-field")
                if !draft.isEmpty {
                    Button { draft = "" } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Circle().fill(StepUpColors.secondaryLabel))
                    }
                    .accessibilityLabel(L("run_course_clear_text"))
                }
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.separator, lineWidth: 1))
            Text(ShoeText.withUnit("\(count)/\(ShoeNickname.maxLength)", nil, 15)).foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 8).padding(.trailing, 4)
            Spacer().frame(height: 18)
            PrimaryButton(title: L("shoe_rename_save"), arrow: false, action: onSave)
                .accessibilityIdentifier("shoe-rename-save")
            if hasNickname {
                Button(action: onReset) {
                    Text(L("shoe_rename_reset")).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .accessibilityIdentifier("shoe-rename-reset")
            }
        }
    }
}
