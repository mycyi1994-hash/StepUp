import SwiftUI

extension DrawKind: Identifiable {
    var id: String { rawValue }
}

/// 무료 · 상급 뽑기 기회(안드로이드 `FreeChancesSheet` · `PremiumChancesSheet` 스토어 판 — 기회 내역의 남은 기회 칸).
/// 무료: 받아 둔 상자(가입 선물이 있던 계정만) · 오늘 무료 → 지금 사용할 수 있는 기회. 상급: 가진 상급 상자 → 남은 상급 뽑기.
/// 숫자는 서버가 준 남은 수만. 아래 "무료로 1회 뽑기"(상급) · 닫기, "기회 받는 방법 ›"
struct DrawChancesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let kind: DrawKind
    let onDraw: (DrawKind) -> Void
    let onRules: () -> Void

    var body: some View {
        let draws = model.draws
        DrawChancesContent(kind: kind, status: draws.status, canDraw: draws.pending == nil && (draws.status?.canDraw(kind) ?? false),
                           onDraw: { onDraw(kind) }, onRules: onRules, onClose: { dismiss() })
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .accessibilityIdentifier(kind == .free ? "draw-sheet-free" : "draw-sheet-premium")
    }
}

/// 시트의 몸(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct DrawChancesContent: View {
    let kind: DrawKind
    let status: DrawStatus?
    let canDraw: Bool
    let onDraw: () -> Void
    let onRules: () -> Void
    let onClose: () -> Void

    var body: some View {
        let free = kind == .free
        VStack(alignment: .leading, spacing: 0) {
            DrawSheetHead(title: L(free ? "dv2_free_sheet_title" : "dv2_premium_sheet_title"),
                          subtitle: L(free ? "dv2_free_sheet_sub" : "update_reward_sheet_sub"), onClose: onClose)
            VStack(alignment: .leading, spacing: 0) {
                if let status {
                    if free {
                        if status.signupGranted > 0 { DrawSheetLine(label: L("dv2_signup_gift"), value: L("dv2_count", status.signupLeft)) }
                        DrawSheetLine(label: L("dv2_daily"), value: L("dv2_count", status.dailyLeft))
                    } else {
                        DrawSheetLine(label: L("update_reward_line"), value: L("dv2_count", max(0, status.rewardLeft)))
                    }
                    RunDivider().padding(.vertical, 6)
                    HStack {
                        Text(L(free ? "dv2_free_now" : "dv2_premium_now")).ui(18, .semibold).foregroundStyle(StepUpColors.label)
                        Spacer(minLength: 8)
                        NumText(text: L("dv2_count", free ? status.freeLeft : status.shownLeft(.premium)), numSize: 32,
                                color: StepUpColors.accentText, unitSize: 17)
                    }
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(free ? "draw-sheet-free-total" : "draw-sheet-premium-total")
                }
                Button(action: onRules) {
                    HStack(spacing: 0) {
                        Text(L("dv2_rules_title")).ui(15, .semibold)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(RunTone.cobaltText)
                    .padding(.horizontal, 14).frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("draw-sheet-rules-link")
            }
            .padding(.top, 14)
            Spacer(minLength: 12)
            PrimaryButton(title: L(free ? "dv2_action_free" : "dv2_action_premium"), state: canDraw ? .idle : .disabled, arrow: false,
                          systemImage: "play.fill", action: onDraw)
                .accessibilityIdentifier("draw-sheet-draw")
            DrawSheetTextButton(title: L("dv2_close"), action: onClose)
        }
        .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(StepUpColors.card.ignoresSafeArea())
    }
}

/// 무료 기회를 모두 쓴 뒤의 안내(안드로이드 `FreeEmptySheet` — 무대의 "무료 기회 안내"). 상급 칸이 보이면 "상급 뽑기 보기"
struct DrawFreeEmptySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSeePremium: () -> Void

    var body: some View {
        let draws = model.draws
        DrawFreeEmptyContent(dailyTotal: draws.status?.dailyTotal ?? 0,
                             premiumShown: (draws.status?.rewardLeft ?? 0) > 0 || draws.pending?.kind == .premium,
                             onSeePremium: onSeePremium, onClose: { dismiss() })
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .accessibilityIdentifier("draw-sheet-free-empty")
    }
}

struct DrawFreeEmptyContent: View {
    let dailyTotal: Int
    let premiumShown: Bool
    let onSeePremium: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DrawSheetHead(title: L("dv2_free_empty_title"), subtitle: nil, onClose: onClose)
            if dailyTotal > 0 {
                Text(L("draw_blue_free_empty_daily", dailyTotal)).ui(17, .bold, line: 1.5).foregroundStyle(StepUpColors.label)
            }
            Text(L("dv2_free_empty_body")).ui(15, .medium, line: 1.5).foregroundStyle(StepUpColors.secondaryLabel)
            Image(systemName: "ticket").font(.system(size: 48, weight: .regular)).foregroundStyle(RunTone.cobaltText)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            PrimaryButton(title: L("dv2_ok"), arrow: false, action: onClose).accessibilityIdentifier("draw-sheet-ok")
            if premiumShown {
                DrawSheetTextButton(title: L("dv2_see_premium"), action: onSeePremium).accessibilityIdentifier("draw-sheet-see-premium")
            }
        }
        .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(StepUpColors.card.ignoresSafeArea())
    }
}

/// 안내창 머리(안드로이드 `DrawSheetPanel` — 굵은 제목 26 · 한 줄 설명 · 오른쪽 둥근 회색 ✕)
struct DrawSheetHead: View {
    let title: String
    let subtitle: String?
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).ui(26, .extraBold, line: 1.25).foregroundStyle(StepUpColors.label).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).ui(15, .medium, line: 1.45).foregroundStyle(StepUpColors.secondaryLabel) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(width: 36, height: 36).background(Circle().fill(StepUpColors.fill))
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("dv2_close"))
            .accessibilityIdentifier("draw-sheet-close-x")
        }
    }
}

/// 이름 — 값 한 줄(안드로이드 `SheetLine`)
struct DrawSheetLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).ui(17, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            Spacer(minLength: 8)
            Text(value).ui(19, .bold).foregroundStyle(StepUpColors.label)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }
}

/// 보조 행동 글자 버튼(안드로이드 `RunTextAction`)
struct DrawSheetTextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).ui(15, .semibold).foregroundStyle(RunTone.cobaltText)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.plain)
    }
}
