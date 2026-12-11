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

    var body: some View {
        CareSheet(onClose: { dismiss() }) {
            LuckOddsContent(odds: odds, loaded: loaded, onClose: { dismiss() })
        }
        .presentationDetents([.large])
        .accessibilityIdentifier("luck-odds")
        .task {
            if case .ok(let value) = await model.shoes.api.luckOdds(shoe.id) { odds = value }
            loaded = true
        }
    }

    static let startColor = Color(red: 0x24 / 255, green: 0x53 / 255, blue: 0xE6 / 255)
    static let findColor = Color(red: 0x7B / 255, green: 0x5C / 255, blue: 0xFF / 255)
    static let rewardColor = Color(red: 0x16 / 255, green: 0xB2 / 255, blue: 0x7F / 255)
    static let crewColor = Color(red: 0xE3 / 255, green: 0x9B / 255, blue: 0x1D / 255)

    /// 0.12 → "12" · 0.085 → "8.5"(안드로이드 `pctShort`)
    static func pctShort(_ v: Double) -> String {
        let s = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v * 100)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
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

    var body: some View {
        let targets = BottlePour.targets(store.sneakers)
        XpBottleContent(
            bottleXp: xp, targets: targets, selected: targets.contains { $0.id == picked } ? picked : nil, busy: pouring, message: message,
            name: { store.name($0) }, xpPct: { store.xpPct[$0.id] }, tank: { store.xpTank[$0.id] },
            onSelect: { id in if !pouring { picked = id; message = nil } },
            onPour: { Task { await pour() } },
            onBack: { if !pouring { dismiss() } }
        )
        .interactiveDismissDisabled(pouring)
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

/// 행운 표 안(안드로이드 `LuckOddsContent` — 3판 10-luck, 상태 없는 그림 — 캡처도 이것을 그린다)
struct LuckOddsContent: View {
    let odds: LuckOdds?
    let loaded: Bool
    let onClose: () -> Void
    @State private var more = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("v5_stat_luck")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).padding(.trailing, 48)
                .accessibilityAddTraits(.isHeader)
            Spacer().frame(height: 16)
            if let o = odds {
                valueCard(o.luck)
                Spacer().frame(height: 10)
                row("figure.run", LuckOddsSheet.startColor, L("sv3a_luck_start"), L("sv3a_luck_start_when"), o.start, "luck-odds-start")
                divider
                row("star", LuckOddsSheet.findColor, L("sv3a_luck_find"), L("sv3a_luck_find_when", 5), o.find, "luck-odds-find")
                divider
                row("dollarsign.circle", LuckOddsSheet.rewardColor, L("sv3a_luck_reward"), L("sv3a_luck_reward_when"), o.reward, "luck-odds-reward")
                divider
                // 크루 러닝에서는 확률이 아니라 늘 발동한다(서버도 굴리지 않는다)
                row("person.3.fill", LuckOddsSheet.crewColor, L("sv3a_luck_crew"), L("sv3a_luck_crew_when"), 1, "luck-odds-crew")
                Button { more.toggle() } label: {
                    HStack {
                        Text(L("run_details_more")).ui(14, .semibold)
                        Spacer(minLength: 0)
                        Image(systemName: more ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("luck-odds-more-toggle")
                if more { details(o) }
            } else if loaded {
                Text(L("v5_odds_failed")).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                    .accessibilityIdentifier("luck-odds-failed")
            }
            Spacer().frame(height: 16)
            PrimaryButton(title: L("v13_items_done"), arrow: false, action: onClose)
                .accessibilityIdentifier("luck-odds-close")
        }
    }

    private var divider: some View { Rectangle().fill(StepUpColors.separator).frame(height: 1) }

    private func valueCard(_ luck: Double) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("sv3a_luck_card")).ui(15, .semibold).foregroundStyle(Color.white.opacity(0.9))
                Text(LuckOdds.num(luck)).font(StepUpFont.number(46)).foregroundStyle(.white)
            }
            Spacer(minLength: 0)
            Image(systemName: "star").font(.system(size: 30, weight: .regular)).foregroundStyle(.white)
                .frame(width: 72, height: 72).background(Circle().fill(Color.white.opacity(0.22)))
                .accessibilityHidden(true)
        }
        .padding(.leading, 22).padding(.trailing, 18).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 24).fill(LinearGradient(
            colors: [Color(red: 0xF5 / 255, green: 0xB3 / 255, blue: 0x3A / 255), LuckOddsSheet.crewColor], startPoint: .leading, endPoint: .trailing)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("luck-odds-value")
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ sub: String, _ p: Double, _ tag: String) -> some View {
        HStack(spacing: 0) {
            Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 15).fill(color))
                .accessibilityHidden(true)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).ui(17, .bold).foregroundStyle(StepUpColors.label)
                Text(sub).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                V3Bar(fraction: p, color: color, height: 7).padding(.top, 8).padding(.trailing, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ShoeText.withUnit(LuckOddsSheet.pctShort(p), "%", 24, unitScale: 0.9)).foregroundStyle(color)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(tag)
    }

    private func details(_ o: LuckOdds) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if o.tiers.count == 3 { line(L("v5_odds_tiers", LuckOdds.pct(o.tiers[0]), LuckOdds.pct(o.tiers[1]), LuckOdds.pct(o.tiers[2]))) }
            line(L("v5_odds_daily", o.findDailyCap))
            line(L("v5_odds_damage", LuckOdds.num(o.damageMult)))
            let loot = [("S", "v5_tier_s"), ("M", "v5_tier_m"), ("L", "v5_tier_l")].compactMap { key, label -> String? in
                let parts = (o.loot[key] ?? []).map { LuckOddsSheet.lootName($0.0) + " " + LuckOdds.pct($0.1) }
                return parts.isEmpty ? nil : L("cj_label_value", L(label), parts.joinedShown())
            }
            if !loot.isEmpty {
                Text(L("v5_odds_loot_head")).ui(15, .bold).foregroundStyle(StepUpColors.label).padding(.top, 4)
                ForEach(loot, id: \.self) { line($0) }
            }
            let effects = o.effects.compactMap(LuckOddsSheet.effectLine)
            if !effects.isEmpty {
                Text(L("v5_odds_effects_head")).ui(15, .bold).foregroundStyle(StepUpColors.label).padding(.top, 4)
                ForEach(effects, id: \.self) { line($0) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.fill))
        .accessibilityIdentifier("luck-odds-more")
    }

    private func line(_ text: String) -> some View {
        Text(text).ui(13, .medium).monospacedDigit().foregroundStyle(StepUpColors.secondaryLabel).fixedSize(horizontal: false, vertical: true)
    }
}

/// 경험치 병 화면 본문(안드로이드 `XpBottleContent` — 3판 11-bottle, 상태 없는 그림)
struct XpBottleContent: View {
    let bottleXp: Int64
    let targets: [ServerSneaker]
    let selected: Int64?
    let busy: Bool
    let message: String?
    let name: (ServerSneaker) -> String
    let xpPct: (ServerSneaker) -> Double?
    /// 통(서버 값) — 모르면 미리보기를 그리지 않는다
    var tank: (ServerSneaker) -> ShoeXpTank? = { _ in nil }
    let onSelect: (Int64) -> Void
    let onPour: () -> Void
    let onBack: () -> Void

    var body: some View {
        let pick = targets.first { $0.id == selected }
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button(action: onBack) {
                    Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("cd_back"))
                Text(L("v5_bottle_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(minHeight: 60)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    Text(L(targets.isEmpty ? "v5_bottle_none" : "sv3c_bottle_pick"))
                        .ui(targets.isEmpty ? 16 : 22, targets.isEmpty ? .medium : .extraBold).foregroundStyle(StepUpColors.label)
                        .padding(.top, 22).padding(.bottom, 12)
                    ForEach(targets) { shoe in
                        row(shoe).padding(.bottom, 10)
                    }
                    if let pick, let pickTank = tank(pick) {
                        BottlePreviewCard(name: name(pick), level: pick.level, tank: pickTank, bottleXp: bottleXp).padding(.top, 4)
                    }
                    if let message {
                        Text(message).ui(15, .semibold).foregroundStyle(StepUpColors.accentText).padding(.top, 12)
                            .accessibilityIdentifier("xp-bottle-message")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
            PrimaryButton(
                title: bottleXp > 0 ? L("sv3c_bottle_pour", EconomyFormat.whole(Int(bottleXp))) : L("v5_bottle_pour"),
                state: busy ? .loading : (pick == nil || bottleXp <= 0 ? .disabled : .idle), action: onPour
            )
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
            .accessibilityIdentifier("xp-bottle-pour")
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }

    /// 보라 카드 — 점 무늬 · 병 그림 · "가진 경험치" · 큰 숫자
    private var hero: some View {
        HStack(spacing: 26) {
            BottleArt().frame(width: 82, height: 104)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("sv3c_bottle_have")).ui(16, .semibold).foregroundStyle(Color.white.opacity(0.85))
                Text(EconomyFormat.whole(Int(bottleXp))).font(StepUpFont.number(52)).foregroundStyle(.white).lineLimit(1)
                    .accessibilityIdentifier("xp-bottle-amount")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26).padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 150)
        .background {
            ZStack {
                CarePalette.xpViolet
                Canvas { ctx, size in
                    let step: CGFloat = 22
                    var y = step / 2
                    while y < size.height {
                        var x = step / 2
                        while x < size.width {
                            ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)), with: .color(.white.opacity(0.13)))
                            x += step
                        }
                        y += step
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("xp-bottle-hero")
    }

    private func row(_ shoe: ServerSneaker) -> some View {
        let on = shoe.id == selected
        return Button { onSelect(shoe.id) } label: {
            HStack(spacing: 0) {
                ShoeImage(shoe).frame(width: 88, height: 66)
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 6) {
                    Text(name(shoe)).ui(17, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    HStack(spacing: 8) {
                        GradeChip(rarity: shoe.rarity)
                        Text(ShoeText.withUnit(L("upg_level", shoe.level), nil, 17)).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let pct = xpPct(shoe) {
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(ShoeText.withUnit("\(Int(pct))%", nil, 18)).foregroundStyle(StepUpColors.label)
                        HatchedBar(now: pct / 100, after: pct / 100, color: CarePalette.xpViolet).frame(height: 7)
                    }
                    .frame(width: 60)
                    Spacer().frame(width: 12)
                }
                ZStack {
                    Circle().stroke(on ? CarePalette.xpViolet : StepUpColors.separator, lineWidth: 2).frame(width: 26, height: 26)
                    if on {
                        Circle().fill(CarePalette.xpViolet).frame(width: 26, height: 26)
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(minHeight: 92)
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(on ? CarePalette.xpViolet : StepUpColors.rim, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("xp-bottle-shoe-\(shoe.id)")
    }
}

/// 병 그림(안드로이드 `BottleArt`) — 흰 선 병 · 옅은 보라 물 · 거품 둘
struct BottleArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let line = max(2, w * 0.06)
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.3, y: 0, width: w * 0.4, height: h * 0.12), cornerRadius: w * 0.06),
                     with: .color(.white.opacity(0.75)))
            let nl = w * 0.36, nr = w * 0.64, top = h * 0.13
            let bl = w * 0.06 + line / 2, br = w * 0.94 - line / 2, bottom = h - line / 2, r = w * 0.16
            var bottle = Path()
            bottle.move(to: CGPoint(x: nl, y: top))
            bottle.addLine(to: CGPoint(x: nl, y: h * 0.24))
            bottle.addQuadCurve(to: CGPoint(x: bl, y: h * 0.42), control: CGPoint(x: bl, y: h * 0.28))
            bottle.addLine(to: CGPoint(x: bl, y: bottom - r))
            bottle.addQuadCurve(to: CGPoint(x: bl + r, y: bottom), control: CGPoint(x: bl, y: bottom))
            bottle.addLine(to: CGPoint(x: br - r, y: bottom))
            bottle.addQuadCurve(to: CGPoint(x: br, y: bottom - r), control: CGPoint(x: br, y: bottom))
            bottle.addLine(to: CGPoint(x: br, y: h * 0.42))
            bottle.addQuadCurve(to: CGPoint(x: nr, y: h * 0.24), control: CGPoint(x: br, y: h * 0.28))
            bottle.addLine(to: CGPoint(x: nr, y: top))
            bottle.closeSubpath()
            ctx.drawLayer { layer in
                layer.clip(to: bottle)
                layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.14)))
                layer.fill(Path(CGRect(x: 0, y: h * 0.55, width: w, height: h)), with: .color(Color(red: 0xB9 / 255, green: 0xA8 / 255, blue: 1)))
            }
            ctx.stroke(bottle, with: .color(.white), style: StrokeStyle(lineWidth: line, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.32 - w * 0.08, y: h * 0.74 - w * 0.08, width: w * 0.16, height: w * 0.16)), with: .color(.white.opacity(0.8)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.5 - w * 0.045, y: h * 0.84 - w * 0.045, width: w * 0.09, height: w * 0.09)), with: .color(.white.opacity(0.8)))
        }
        .accessibilityHidden(true)
    }
}

/// 고른 신발의 미리보기(안드로이드 `BottlePreview`) — 통에 병을 다 부으면: 통 안에서 끝나면 "Lv.2"와 막대(지금 → 부은 뒤),
/// 통이 차면 "Lv.2 → Lv.3+"(그다음 레벨의 통 크기는 서버만 안다 — 최소 한 레벨)
private struct BottlePreviewCard: View {
    let name: String
    let level: Int
    let tank: ShoeXpTank
    let bottleXp: Int64

    var body: some View {
        let need = Double(max(1, tank.need))
        let fills = tank.xp + bottleXp >= tank.need
        let now = min(1, max(0, Double(tank.xp) / need))
        let after = fills ? 1 : min(1, max(0, Double(tank.xp + bottleXp) / need))
        var value = ShoeText.care(L("upg_level", level), 18, StepUpColors.label, unitScale: 1)
        if fills {
            var arrow = AttributedString("  →  ")
            arrow.font = StepUpFont.sans(15, .regular)
            arrow.foregroundColor = StepUpColors.secondaryLabel
            value += arrow
            value += ShoeText.care(L("upg_level", level + 1) + "+", 18, CarePalette.xpViolet, unitScale: 1)
        }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(name).ui(17, .bold, tracking: -0.03).foregroundStyle(StepUpColors.label).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(value).lineLimit(1).accessibilityIdentifier("xp-bottle-preview-level")
            }
            HatchedBar(now: now, after: after, color: CarePalette.xpViolet).frame(height: 14)
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(StepUpColors.separator, lineWidth: 1))
        .accessibilityIdentifier("xp-bottle-preview")
    }
}
