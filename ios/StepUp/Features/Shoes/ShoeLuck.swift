import SwiftUI

extension Array where Element == String {
    /// 보이는 조각을 그 언어의 쉼표로(안드로이드 `joinShown` — 한 · 영 ", " · 일 「、」 · 중 「，」), 빈 조각은 뺀다
    func joinedShown() -> String {
        let sep: String
        switch Locale.current.language.languageCode?.identifier {
        case "ja": sep = "、"
        case "zh": sep = "，"
        default: sep = ", "
        }
        return filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: sep)
    }
}

// MARK: - 행운 확률

/// 행운 확률 시트(안드로이드 `LuckOddsSheet` — 서버 `luck_odds`, 5판에서만). 값은 서버 표 그대로, 꾸준함 · 흐름 · 게이지 전의 기본 값
struct LuckOddsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker

    @State private var odds: LuckOdds?
    @State private var loaded = false
    @State private var more = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: L("v5_stat_luck")) { dismiss() }
                if let odds {
                    valueCard(odds.luck)
                    VStack(spacing: 0) {
                        row("figure.run", Self.startColor, L("sv3a_luck_start"), L("sv3a_luck_start_when"), odds.start)
                        Divider().overlay(StepUpColors.separator)
                        row("star", Self.findColor, L("sv3a_luck_find"), L("sv3a_luck_find_when", 5), odds.find)
                        Divider().overlay(StepUpColors.separator)
                        row("dollarsign.circle", Self.rewardColor, L("sv3a_luck_reward"), L("sv3a_luck_reward_when"), odds.reward)
                        Divider().overlay(StepUpColors.separator)
                        row("person.3", Self.crewColor, L("sv3a_luck_crew"), L("sv3a_luck_crew_when"), 1)
                    }
                    .padding(.horizontal, 16)
                    .stepUpCard()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { more.toggle() }
                    } label: {
                        HStack {
                            Text(L("run_details_more"))
                            Image(systemName: more ? "chevron.up" : "chevron.down")
                        }
                        .stepUpText(StepUpType.smallButton)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    .accessibilityIdentifier("luck-odds-more")
                    if more { details(odds) }
                } else if loaded {
                    Text(L("v5_odds_failed"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 24)
                }
                PrimaryButton(title: L("v13_items_done"), arrow: false) { dismiss() }
                    .accessibilityIdentifier("luck-odds-close")
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
        .task {
            if case .ok(let value) = await model.shoes.api.luckOdds(shoe.id) { odds = value }
            loaded = true
        }
    }

    static let startColor = Color(red: 0x24 / 255, green: 0x53 / 255, blue: 0xE6 / 255)
    static let findColor = Color(red: 0x7B / 255, green: 0x5C / 255, blue: 0xFF / 255)
    static let rewardColor = Color(red: 0x16 / 255, green: 0xB2 / 255, blue: 0x7F / 255)
    static let crewColor = Color(red: 0xE3 / 255, green: 0x9B / 255, blue: 0x1D / 255)

    private func valueCard(_ luck: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("sv3a_luck_card"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(Color.white.opacity(0.9))
                Text(LuckOdds.num(luck))
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
            }
            Spacer()
            Image(systemName: "star")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Color.white.opacity(0.22)))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 24).fill(LinearGradient(
            colors: [Color(red: 0xF5 / 255, green: 0xB3 / 255, blue: 0x3A / 255), Self.crewColor], startPoint: .leading, endPoint: .trailing)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("luck-odds-value")
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ sub: String, _ p: Double) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 15).fill(color))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(sub)
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                ThinBar(fraction: p, tint: color)
            }
            Text(LuckOdds.pct(p))
                .stepUpText(StepUpType.numberRow)
                .foregroundStyle(color)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func details(_ odds: LuckOdds) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if odds.tiers.count == 3 {
                line(L("v5_odds_tiers", LuckOdds.pct(odds.tiers[0]), LuckOdds.pct(odds.tiers[1]), LuckOdds.pct(odds.tiers[2])))
            }
            line(L("v5_odds_daily", odds.findDailyCap))
            line(L("v5_odds_damage", LuckOdds.num(odds.damageMult)))
            let loot = [("S", "v5_tier_s"), ("M", "v5_tier_m"), ("L", "v5_tier_l")].compactMap { key, label -> String? in
                let parts = (odds.loot[key] ?? []).map { Self.lootName($0.0) + " " + LuckOdds.pct($0.1) }
                return parts.isEmpty ? nil : L("cj_label_value", L(label), parts.joinedShown())
            }
            if !loot.isEmpty {
                Text(L("v5_odds_loot_head"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                    .padding(.top, 4)
                ForEach(loot, id: \.self) { line($0) }
            }
            let effects = odds.effects.compactMap(Self.effectLine)
            if !effects.isEmpty {
                Text(L("v5_odds_effects_head"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                    .padding(.top, 4)
                ForEach(effects, id: \.self) { line($0) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stepUpCard()
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .stepUpText(StepUpType.rowSubtitle)
            .foregroundStyle(StepUpColors.secondaryLabel)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func effectLine(_ e: LuckOdds.Effect) -> String? {
        switch e.kind {
        case "CRIT": return L("v5_eff_crit", LuckOdds.pct(e.chance), LuckOdds.num(e.size))
        case "XP_RUN": return L("v5_eff_xp_run", LuckOdds.pct(e.chance), LuckOdds.num(e.size))
        case "BONUS_POINT": return L("v5_eff_bonus", LuckOdds.pct(e.chance), LuckOdds.num(e.size))
        case "AWAKEN": return L("v5_eff_awaken", LuckOdds.pct(e.chance), LuckOdds.pct(e.size))
        case "LIMIT": return L("v5_eff_limit", LuckOdds.pct(e.chance), e.count ?? 0, e.cap ?? 16)
        default: return nil
        }
    }

    /// "XP300" · "SHARD1" · "BOX" · 아이템 종류
    static func lootName(_ what: String) -> String {
        if what.hasPrefix("XP") { return L("v5_loot_xp", EconomyFormat.whole(Int(what.dropFirst(2)) ?? 0)) }
        switch what {
        case "SHARD1": return L("v5_loot_shard1")
        case "SHARD2": return L("v5_loot_shard2")
        case "BOX": return L("v5_loot_box")
        default: return ItemKind(rawValue: what).map { L($0.nameKey) } ?? what
        }
    }
}

// MARK: - 경험치 병

/// 경험치 병 카드(아이템 탭 — 5판이고 병이 비지 않았을 때만). 안드로이드 `XpBottleCard`
struct XpBottleCard: View {
    let xp: Int64
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                Image(systemName: "flask.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.white)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("v5_bottle_title"))
                        .stepUpText(StepUpType.rowTitle)
                    Text(L("v5_bottle_body", EconomyFormat.whole(Int(xp))))
                        .stepUpText(StepUpType.caption)
                        .opacity(0.82)
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(Color.white)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 20).fill(XpBottleSheet.violet))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("xp-bottle")
    }
}

/// 붓는 화면(서버 `xp_bottle_pour` — 한 번에 다 붓는다). 만렙 · 예전 신발은 고를 수 없다
struct XpBottleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Int64?
    @State private var pouring = false
    @State private var message: String?

    static let violet = Color(red: 0x6D / 255, green: 0x4A / 255, blue: 0xF0 / 255)

    private var store: ShoesStore { model.shoes }
    private var xp: Int64 { store.v5?.on == true ? store.v5?.bottleXp ?? 0 : 0 }
    private var targets: [ServerSneaker] { BottlePour.targets(store.sneakers).sorted { ($0.level, $0.id) > ($1.level, $1.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: L("v5_bottle_title")) { dismiss() }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("sv3c_bottle_have"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .opacity(0.85)
                    Text(EconomyFormat.whole(Int(xp)))
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Color.white)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 24).fill(Self.violet))
                Text(targets.isEmpty ? L("v5_bottle_none") : L("sv3c_bottle_pick"))
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                VStack(spacing: 0) {
                    ForEach(targets) { shoe in
                        Button { picked = shoe.id } label: { targetRow(shoe) }
                            .buttonStyle(.plain)
                            .disabled(pouring)
                            .accessibilityAddTraits(picked == shoe.id ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .stepUpCard()
                if let message {
                    Text(message)
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.accentText)
                }
                PrimaryButton(title: xp > 0 ? L("sv3c_bottle_pour", EconomyFormat.whole(Int(xp))) : L("v5_bottle_pour"),
                              state: pouring ? .loading : (picked != nil && xp > 0 ? .idle : .disabled), arrow: false) {
                    Task { await pour() }
                }
                .accessibilityIdentifier("xp-bottle-pour")
            }
            .padding(StepUpMetrics.gutter)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func targetRow(_ shoe: ServerSneaker) -> some View {
        HStack(spacing: 12) {
            GradeStage(shoe: shoe, small: true).frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.name(shoe))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                    .lineLimit(1)
                Text(L("upg_level", shoe.level))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                if let pct = store.xpPct[shoe.id] {
                    Text(L("shoe_xp_next", EconomyFormat.sup(pct)))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer()
            Image(systemName: picked == shoe.id ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundStyle(picked == shoe.id ? Self.violet : StepUpColors.tertiaryLabel)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func pour() async {
        guard let picked else { return }
        pouring = true
        message = nil
        let answer = await store.api.pourBottle(picked)
        // 답을 잃었어도 서버에서는 부어졌을 수 있다 — 늘 다시 읽는다
        await store.refresh()
        pouring = false
        if case .ok(let result) = answer, result.ok {
            FeedbackCue.shoeLevelUp.play()
            message = L("v5_bottle_done", EconomyFormat.whole(Int(result.poured)))
        } else {
            FeedbackCue.error.play()
            message = L("v5_bottle_failed")
        }
    }
}
