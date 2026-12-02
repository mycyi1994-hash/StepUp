import SwiftUI

/// 러너 레벨 시트(안드로이드 `RunnerLevelInfoSheet` — 시안 02): 보라 카드(Lv · 다음 레벨까지 걸음 · 막대), 하루 에너지 · 러너 걸음 두 칸,
/// 다음 보상(서버 `rewards` 로만 센다). 주 행동은 "확인" 하나
struct RunnerLevelSheet: View {
    let level: RunnerLevel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    static let violet = Color(red: 0x7B / 255, green: 0x5C / 255, blue: 1)
    private static let violetSoft = Color(red: 0xF0 / 255, green: 0xEC / 255, blue: 1)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("rl_info_title")).stepUpText(StepUpType.navTitle).foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    card
                    HStack(spacing: 12) {
                        if let minutes = level.energyMinutes {
                            fact(L("pv3_rl_energy"), "\(minutes)", L("pv3_unit_min"))
                        }
                        fact(L("pv3_rl_steps"), Self.steps(level.steps), nil)
                    }
                    let next = level.nextRewards
                    if !next.isEmpty {
                        Text(L("pv3_rl_next")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label).padding(.top, 4)
                        VStack(spacing: 0) {
                            ForEach(Array(next.enumerated()), id: \.offset) { index, item in
                                if index > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                                rewardLine(at: item.level, kind: item.kind)
                            }
                        }
                    }
                }
            }
            PrimaryButton(title: L("common_ok"), arrow: false) { dismiss() }
                .accessibilityIdentifier("runner-level-info-ok")
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 16)
        .background(StepUpColors.elevated.ignoresSafeArea())
    }

    private var card: some View {
        HStack(spacing: 18) {
            Text("Lv.\(level.level)").font(StepUpFont.number(56)).foregroundStyle(.white).lineLimit(1)
            VStack(alignment: .leading, spacing: 10) {
                Text(level.stepsToNext.map { L("rl_card_to_next", Self.steps($0)) } ?? L("rl_card_max"))
                    .font(StepUpFont.sans(16, .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                LevelBar(progress: level.progress, track: .white.opacity(0.3), fill: .white, height: 10)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background(RoundedRectangle(cornerRadius: 28).fill(Self.violet))
        .accessibilityElement(children: .combine)
    }

    private func fact(_ label: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(StepUpFont.sans(15, .semibold)).foregroundStyle(StepUpColors.secondaryLabel)
            NumberWithUnit(value: value, unit: unit, size: 28)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
    }

    private func rewardLine(at: Int, kind: RunnerLevel.RewardKind) -> some View {
        HStack(spacing: 16) {
            Text("Lv.\(at)")
                .font(StepUpFont.number(18))
                .foregroundStyle(Self.violet)
                .frame(width: 58, height: 58)
                .background(Circle().fill(scheme == .dark ? Self.violet.opacity(0.22) : Self.violetSoft))
            Text(L(Self.rewardKey(kind))).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
            Spacer()
        }
        .padding(.vertical, 8)
        .frame(minHeight: 78)
        .accessibilityElement(children: .combine)
    }

    static func rewardKey(_ kind: RunnerLevel.RewardKind) -> String {
        switch kind {
        case .freeBox: return "boxes_normal"
        case .giftBox: return "boxes_premium"
        case .badge: return "pv3_rl_badge"
        }
    }

    static func steps(_ n: Int64) -> String {
        n.formatted(.number.locale(Locale(identifier: "en_US")))
    }
}
