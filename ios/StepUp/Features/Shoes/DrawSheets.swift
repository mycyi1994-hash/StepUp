import SwiftUI

/// 기회 받는 방법 3판(안드로이드 `RulesSheet` · `RulesContent` — 시안 05): 무료 / 상급 탭(상급 칸이 보일 때만), 받는 길(+N회 — 서버 수만),
/// 나오는 신발(등급 칩 · 그 등급 그림 · 확률 — 뽑기가 쓰는 서버 표 그대로). 확률을 못 읽으면 그 묶음을 두지 않는다
struct DrawOddsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var initialKind: DrawKind = .free

    var body: some View {
        let draws = model.draws
        CareSheet(onClose: { dismiss() }) {
            Text(L("dv2_rules_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).padding(.trailing, 48).padding(.leading, 2)
                .accessibilityAddTraits(.isHeader)
            DrawRulesContent(
                dailyTotal: draws.status?.dailyTotal ?? 0, odds: draws.odds,
                premiumShown: (draws.status?.rewardLeft ?? 0) > 0 || draws.pending?.kind == .premium, initialKind: initialKind,
                linkGift: draws.status?.giftOnLink ?? 0
            )
            .padding(.top, 16)
            .padding(.horizontal, -4)
        }
        .presentationDetents([.large])
        .task { await draws.refresh() }
        .accessibilityIdentifier("draw-sheet-rules")
    }
}

/// 기회 받는 방법의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다). 스토어 판 — 러닝 줄은 없다.
/// 상급의 "지갑 주소 처음 연결 +N회"는 서버가 아직 줄 수(`gift_on_link`)가 있을 때만(0137 — 선물로 들어온다)
struct DrawRulesContent: View {
    let dailyTotal: Int
    let odds: DrawOdds?
    let premiumShown: Bool
    let initialKind: DrawKind
    var linkGift = 0
    @State private var picked: DrawKind?

    var body: some View {
        let kind = premiumShown ? (picked ?? initialKind) : .free
        let premium = kind == .premium
        VStack(alignment: .leading, spacing: 0) {
            if premiumShown {
                HStack(spacing: 0) {
                    tab(L("dv2_free"), on: !premium) { picked = .free }
                    tab(L("dv2_premium"), on: premium) { picked = .premium }
                }
                .padding(6)
                .frame(height: 62)
                .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.fill))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(StepUpColors.rim, lineWidth: 1))
            }
            let ways: [(String, String)] = premium
                ? (linkGift > 0 ? [(L("dv2_rules_first_link"), L("dv2_count_plus", linkGift))] : []) + [(L("boxes_premium"), L("dv2_plus_one"))]
                : (dailyTotal > 0 ? [(L("dv2_rules_daily"), L("dv2_count_plus", dailyTotal))] : []) + [(L("boxes_normal"), L("dv2_plus_one"))]
            HStack(spacing: 16) {
                BoxArt(kind: kind).frame(width: 120)
                VStack(spacing: 8) {
                    ForEach(Array(ways.enumerated()), id: \.offset) { _, way in
                        HStack {
                            Text(way.0).ui(17, .bold).foregroundStyle(StepUpColors.label)
                            Spacer(minLength: 8)
                            NumText(text: way.1, numSize: 20, color: premium ? ShoePalette.cardViolet : StepUpColors.accentText, unitSize: 13)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 6 + (premiumShown ? 16 : 0))
            .accessibilityIdentifier(premium ? "draw-rules-ways-premium" : "draw-rules-ways-free")
            if let rows = premium ? odds?.premium : odds?.free, !rows.isEmpty {
                Text(L("sb_odds_shoes")).ui(22, .extraBold).foregroundStyle(StepUpColors.label).padding(.top, 26)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                        oddsRow(row.0, row.1)
                    }
                }
                .padding(.top, 6)
                .accessibilityIdentifier(premium ? "draw-odds-premium" : "draw-odds-free")
            }
        }
    }

    private func tab(_ text: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).ui(17, on ? .extraBold : .bold).foregroundStyle(on ? StepUpColors.label : StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 17).fill(on ? StepUpColors.card : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 그 등급의 첫 도감 모델 그림(안드로이드 `gradeArt`)
    static func artModel(_ rarity: ShoeRarity) -> Int? {
        switch rarity {
        case .common: nil
        case .rare: 1_101
        case .epic: 1_201
        case .legendary: 1_301
        case .redline: 1_311
        case .finish: 1_321
        }
    }

    private func oddsRow(_ rarity: ShoeRarity, _ permille: Int) -> some View {
        HStack(spacing: 16) {
            ShoeImage(modelId: Self.artModel(rarity), rarity: rarity, variant: 0).padding(4)
                .frame(width: 80, height: 58)
                .background(RoundedRectangle(cornerRadius: 16).fill(rarity.tierColor.opacity(0.12)))
            GradeChip(rarity: rarity)
            Spacer(minLength: 8)
            NumText(text: DrawOdds.percent(permille) + "%", numSize: 28, color: StepUpColors.label, unitSize: 16)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
    }
}
