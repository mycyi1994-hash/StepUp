import SwiftUI

/// 상자 받는 곳 3판(안드로이드 `BoxSourcesSheet` · `BoxSourcesContent` — 시안 04). 일반 상자: 오늘 러닝 걸음 막대(서버 문턱마다 상자) · 출석 ·
/// 러너 레벨. 상급 상자: 한 주 러닝 막대 · 연속 목표 칸 · 신발 레벨 5 · 10 · 15 · 20. 아래 "SUP로 상자 사기". 숫자는 모두 서버 값.
struct BoxSourcesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// "SUP로 상자 사기 ›" — 이 시트를 닫고 상자 사기 판(16)으로(안드로이드 onShop)
    var onShop: () -> Void = {}
    @State private var stepBox: RunStepBox?

    var body: some View {
        let draws = model.draws
        CareSheet(onClose: { dismiss() }) {
            // 안드로이드 DrawSheetPanel — 제목은 22, 본문은 16(RunSpec.Gutter) 안쪽
            Text(L("boxes_title")).ui(24, .extraBold).foregroundStyle(StepUpColors.label).padding(.trailing, 48).padding(.leading, 2)
                .accessibilityAddTraits(.isHeader)
            BoxSourcesContent(
                boxes: draws.boxes, loading: draws.boxes == nil && !draws.boxesFailed, failed: draws.boxesFailed,
                streak: BoxStreak.cells(model.run.home.rewards, need: draws.boxes?.streakDays ?? 0),
                stepBox: stepBox, runnerOn: model.run.home.runnerLevel != nil, onShop: onShop
            )
            .padding(.horizontal, -4)
            if draws.boxes == nil && draws.boxesFailed {
                PrimaryButton(title: L("dv2_action_reload"), arrow: false) { Task { await draws.refreshBoxes() } }
            }
        }
        .presentationDetents([.large])
        .task {
            await draws.refreshBoxes()
            // 하루 걸음 상자(0128) — 서버 값. 꺼졌거나 못 읽으면 카드가 없다
            if let box = await model.run.home.api.stepBoxClaim(), box.on { stepBox = box }
        }
        .accessibilityIdentifier("draw-sheet-boxes")
    }
}

/// 연속 칸 — 첫 칸의 날(한국 날짜) · 채운 칸 수 · 칸 수(안드로이드 `streakCells`). 오늘 것이 아니거나 없으면 nil
struct BoxStreak: Equatable {
    let start: String
    let done: Int
    let need: Int

    static func cells(_ daily: RunDailyRewards?, need: Int, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> BoxStreak? {
        let today = RunGameDay.of(nowMs)
        guard let daily, need > 0, daily.isFor(today: today), let boxIn = daily.streakBoxIn else { return nil }
        let paid = daily.goalPaid != nil
        let done = min(need, max(0, need - boxIn - (paid ? 0 : 1)))
        let back = paid ? max(0, done - 1) : done
        return BoxStreak(start: RunGameDay.of(nowMs - Int64(back) * 86_400_000), done: done, need: need)
    }
}

/// 상자 받는 곳 안(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct BoxSourcesContent: View {
    let boxes: BoxStatus?
    let loading: Bool
    let failed: Bool
    let streak: BoxStreak?
    /// 하루 걸음 상자(0128 step_box_claim) — 꺼졌거나 모르면 nil
    var stepBox: RunStepBox?
    let runnerOn: Bool
    let onShop: () -> Void

    static let levels = [5, 10, 15, 20]
    private let stageBlue = ShoePalette.rgb(0x2453E6)
    private let checkGreen = ShoePalette.rgb(0x14B88A)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let boxes {
                groupHead(.free, L("boxes_normal"), L("dv2_rules_daily"))
                let runs = boxes.runBoxes.filter { $0.steps > 0 }.sorted { $0.steps < $1.steps }
                if !runs.isEmpty {
                    labelValue(L("sb_today_run"), L("sb_steps_value", EconomyFormat.whole(max(0, boxes.stepsToday))), StepUpColors.accentText)
                    MarkerBar(value: boxes.stepsToday, marks: runs.map { ($0.steps, $0.got) }, kind: .free, color: stageBlue)
                }
                cardGrid(normalCards(boxes))
                Spacer().frame(height: 0)
                groupHead(.premium, L("boxes_premium"), nil)
                if boxes.weekTarget > 0 {
                    labelValue(L("sb_week_run"), L("sb_steps_value", EconomyFormat.whole(max(0, boxes.stepsWeek))), ShoePalette.cardViolet)
                    MarkerBar(value: boxes.stepsWeek, marks: [(boxes.weekTarget, boxes.weekGot)], kind: .premium, color: ShoePalette.cardViolet)
                }
                if let streak {
                    sectionLabel(L("v13_boxes_streak", streak.need))
                    streakRow(streak)
                }
                sectionLabel(L("sb_shoe_level"))
                levelRow(boxes.levelsGot)
                if runnerOn {
                    cardGrid([AnyView(noteCard(L("sb_runner_level"), L("v13_boxes_runner5")))])
                }
                Button(action: onShop) {
                    HStack(spacing: 2) {
                        Text(L("sb_buy_with_sup")).ui(17, .bold)
                        Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(StepUpColors.accentText)
                    .padding(.horizontal, 8).frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("boxes-buy-link")
            } else {
                Text(L(failed && !loading ? "boxes_failed" : "boxes_loading")).ui(16, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
    }

    private func normalCards(_ boxes: BoxStatus) -> [AnyView] {
        var cards: [AnyView] = []
        if boxes.dailyFree > 0 {
            cards.append(AnyView(softCard {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Circle().fill(checkGreen))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("boxes_check_in")).ui(17, .bold).foregroundStyle(StepUpColors.label)
                        Text(L("boxes_per_day", boxes.dailyFree)).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                }
            }))
        }
        if let stepBox, stepBox.need > 0 { cards.append(AnyView(dayStepsCard(stepBox))) }
        if runnerOn { cards.append(AnyView(noteCard(L("sb_runner_level"), L("v13_boxes_runner")))) }
        return cards
    }

    private func groupHead(_ kind: DrawKind, _ name: String, _ trailing: String?) -> some View {
        HStack(spacing: 10) {
            BoxArt(kind: kind).frame(width: 56)
            Text(name).ui(19, .extraBold).foregroundStyle(StepUpColors.label).frame(maxWidth: .infinity, alignment: .leading)
            if let trailing { Text(trailing).ui(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel) }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).ui(17, .bold).foregroundStyle(StepUpColors.label).padding(.top, 8)
    }

    private func labelValue(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label).ui(17, .bold).foregroundStyle(StepUpColors.label)
            Spacer(minLength: 8)
            NumText(text: value, numSize: 26, color: color, unitSize: 13, unitColor: StepUpColors.secondaryLabel)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private func cardGrid(_ cards: [AnyView]) -> some View {
        VStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: cards.count, by: 2)), id: \.self) { i in
                HStack(spacing: 12) {
                    cards[i].frame(maxWidth: .infinity, maxHeight: .infinity)
                    if i + 1 < cards.count { cards[i + 1].frame(maxWidth: .infinity, maxHeight: .infinity) } else { Color.clear.frame(maxWidth: .infinity) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func softCard<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
            .accessibilityElement(children: .combine)
    }

    /// 하루 걸음 상자 — 기준 · 막대 · 지금 / 기준(서버 값, 안드로이드 `DayStepsCard`)
    private func dayStepsCard(_ box: RunStepBox) -> some View {
        let fraction: CGFloat = box.got ? 1 : min(1, max(0, CGFloat(box.steps) / CGFloat(max(1, box.need))))
        return softCard {
            Text(L("v13_boxes_day_steps", EconomyFormat.whole(box.need))).ui(16.5, .bold, tracking: -0.03).foregroundStyle(StepUpColors.label)
                .lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(StepUpColors.fill)
                    if fraction > 0 { Capsule().fill(stageBlue).frame(width: proxy.size.width * fraction) }
                }
            }
            .frame(height: 8)
            .padding(.top, 10)
            if box.got {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(checkGreen)
                    Text(L("boxes_got")).ui(13.5, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .padding(.top, 6)
            } else {
                NumText(text: EconomyFormat.whole(min(box.steps, box.need)) + " / " + EconomyFormat.whole(box.need), numSize: 15,
                        color: StepUpColors.secondaryLabel)
                    .padding(.top, 6)
            }
        }
        .accessibilityIdentifier("boxes-day-steps")
    }

    private func noteCard(_ title: String, _ body: String) -> some View {
        softCard {
            Text(title).ui(17, .bold).foregroundStyle(StepUpColors.label)
            Text(body).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
        }
    }

    private func streakRow(_ streak: BoxStreak) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<streak.need, id: \.self) { i in
                let on = i < streak.done
                Text(Self.weekday(streak.start, plus: i)).ui(15, .bold).lineLimit(1)
                    .foregroundStyle(on ? Color.white : StepUpColors.tertiaryLabel)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(RoundedRectangle(cornerRadius: 14).fill(on ? ShoePalette.cardViolet : StepUpColors.fillSecondary))
            }
        }
        .accessibilityIdentifier("boxes-streak")
    }

    static func weekday(_ day: String, plus: Int) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = RunGameDay.zone
        guard let base = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              let date = calendar.date(byAdding: .day, value: plus, to: base) else { return "" }
        let format = DateFormatter()
        format.timeZone = RunGameDay.zone
        format.setLocalizedDateFormatFromTemplate("EEE")
        return format.string(from: date)
    }

    private func levelRow(_ got: [Int]) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.levels, id: \.self) { lv in
                let on = got.contains(lv)
                VStack(spacing: 6) {
                    ZStack {
                        Circle().fill(on ? ShoePalette.cardViolet : StepUpColors.fillSecondary).frame(width: 64, height: 64)
                        if on {
                            Image(systemName: "checkmark").font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                        } else {
                            BoxArt(kind: .premium, gray: true).frame(width: 42)
                        }
                    }
                    NumText(text: L("sb_lv", lv), numSize: 16, color: on ? ShoePalette.cardViolet : StepUpColors.secondaryLabel, unitSize: 14)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("boxes-levels")
    }
}

/// 걸음 막대(안드로이드 `MarkerBar`) — 문턱마다 위에 상자(받았으면 색, 아니면 회색) · 아래 문턱 수, 지금 자리에 흰 동그라미. 끝은 가장 큰 문턱의 1.2배
private struct MarkerBar: View {
    let value: Int
    let marks: [(Int, Bool)]
    let kind: DrawKind
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let top = Double(max(1, marks.map(\.0).max() ?? 1)) * 1.2
            let fraction = min(1, max(0, Double(max(0, value)) / top))
            let barY: CGFloat = 46
            ZStack(alignment: .topLeading) {
                Capsule().fill(StepUpColors.fill).frame(width: w, height: 10).offset(y: barY - 5)
                Capsule().fill(color).frame(width: w * fraction, height: 10).offset(y: barY - 5)
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    let x = w * CGFloat(mark.0) / top
                    BoxArt(kind: kind, gray: !mark.1).frame(width: 60).offset(x: x - 30, y: barY - 34)
                    Text(EconomyFormat.whole(mark.0)).font(StepUpFont.number(15))
                        .foregroundStyle(mark.1 || value >= mark.0 ? StepUpColors.label : StepUpColors.secondaryLabel)
                        .frame(width: 80).offset(x: x - 40, y: barY + 14)
                }
                Circle().fill(Color.white).frame(width: 28, height: 28).overlay(Circle().stroke(color, lineWidth: 4))
                    .offset(x: min(max(0, w * fraction - 14), w - 28), y: barY - 14)
            }
        }
        .frame(height: 92)
        .accessibilityHidden(true)
    }
}
