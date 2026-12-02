import SwiftUI

/// 러너 레벨 시트(안드로이드 `RunnerLevelInfoSheet` — 제목 "러너 레벨" · 본문 [RunnerLevelSheetBody] · 확인 하나)
struct RunnerLevelSheet: View {
    let level: RunnerLevel
    @Environment(\.dismiss) private var dismiss

    static let violet = Color(red: 0x7B / 255, green: 0x5C / 255, blue: 1)
    static let violetSoft = Color(red: 0xF0 / 255, green: 0xEC / 255, blue: 1)

    var body: some View {
        StepUpSheet(title: L("rl_info_title")) {
            RunnerLevelSheetBody(level: level)
        } actions: {
            PrimaryButton(title: L("common_ok"), arrow: false) { dismiss() }
                .accessibilityIdentifier("runner-level-info-ok")
        }
    }
}

/// 아래에서 올라오는 시트 틀(안드로이드 `RunSheetPanel` + `BlueSheet` compactTitle) — 위 손잡이(36 × 4), 좌우 44(판 20 + 안 24),
/// 제목 24 ExtraBold, 본문 위 16, 아래 행동
struct StepUpSheet<Body: View, Actions: View>: View {
    let title: String
    @ViewBuilder let content: Body
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(StepUpColors.handle).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.bottom, 34)
            Text(title).runText(24, .extraBold).foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
            ScrollView {
                content.padding(.top, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            actions.padding(.top, 16)
        }
        .padding(.horizontal, 44)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(StepUpColors.elevated.ignoresSafeArea())
    }
}

/// 본문 — 보라 카드(Lv 56 · 다음 레벨까지 · 막대 10), 하루 에너지 · 러너 걸음 두 칸, 다음 보상(서버 `rewards` 로만)
struct RunnerLevelSheetBody: View {
    let level: RunnerLevel
    @Environment(\.colorScheme) private var scheme

    /// "다음 레벨까지 5,800걸음" — 안드로이드처럼 한 줄로 서는 폭이면 한 줄(390pt 폭은 393dp 보다 3 좁아 넘칠 때만 조금 줄인다), 그래도 안 되면 두 줄
    private func nextLine(_ text: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(text).runText(16, .bold).foregroundStyle(.white).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text(text).runText(15, .bold).foregroundStyle(.white).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text(text).runText(16, .bold).foregroundStyle(.white).lineLimit(2)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                Text("Lv.\(level.level)").numberText(56).foregroundStyle(.white).lineLimit(1)
                VStack(alignment: .leading, spacing: 10) {
                    nextLine(level.stepsToNext.map { L("rl_card_to_next", Self.steps($0)) } ?? L("rl_card_max"))
                    LevelBar(progress: level.progress, track: .white.opacity(0.3), fill: .white, height: 10)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 28).fill(RunnerLevelSheet.violet))
            .accessibilityElement(children: .combine)

            HStack(spacing: 12) {
                if let minutes = level.energyMinutes {
                    fact(L("pv3_rl_energy"), "\(minutes)", L("pv3_unit_min"))
                }
                fact(L("pv3_rl_steps"), Self.steps(level.steps), nil)
            }
            let next = level.nextRewards
            if !next.isEmpty {
                Text(L("pv3_rl_next")).font(StepUpFont.sans(20, .extraBold)).tracking(20 * -0.04)
                    .foregroundStyle(StepUpColors.label).padding(.top, 4)
                VStack(spacing: 0) {
                    ForEach(Array(next.enumerated()), id: \.offset) { index, item in
                        if index > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                        rewardLine(at: item.level, kind: item.kind)
                    }
                }
            }
        }
    }

    private func fact(_ label: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).runText(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            V3Number(value: value, unit: unit, size: 28, unitSize: 15)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
    }

    private func rewardLine(at: Int, kind: RunnerLevel.RewardKind) -> some View {
        HStack(spacing: 16) {
            Text("Lv.\(at)").numberText(18).foregroundStyle(RunnerLevelSheet.violet)
                .frame(width: 58, height: 58)
                .background(Circle().fill(scheme == .dark ? RunnerLevelSheet.violet.opacity(0.22) : RunnerLevelSheet.violetSoft))
            Text(L(Self.rewardKey(kind))).runText(19, .bold).foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity, alignment: .leading)
            switch kind {
            case .badge:
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 0xF5 / 255, green: 0xB6 / 255, blue: 0x40 / 255),
                                                  Color(red: 0xE0 / 255, green: 0x8A / 255, blue: 0x12 / 255)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
            case .freeBox, .giftBox:
                if let image = BundleImage.named(kind == .giftBox ? "draw_box_closed_premium" : "draw_box_closed_free") {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: 76, height: 52)
                }
            }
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

    static func steps(_ n: Int64) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }
}
