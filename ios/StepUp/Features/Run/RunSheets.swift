import SwiftUI
import UIKit

// MARK: - 오늘의 활동

/// 오늘의 활동 시트(안드로이드 `TodayActivity` · 오늘의 보상 시트) — 오늘 러닝 걸음과 목표 · 남은 걸음, 러닝 시간 · 오늘의 SUP(서버가 확인한 것만),
/// 이번 주(주간 상급 상자 · 스텝 서지) · 연속, 목표 바꾸기(4,000 ~ 20,000 · 500 단위 — 서버 규칙, 바꾼 목표는 오늘 달렸으면 내일부터).
struct RunTodaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Int?
    @State private var savedLine: String?
    @State private var failed = false

    private var home: RunHomeModel { model.run.home }

    var body: some View {
        let today = RunGameDay.of(RunController.nowMs())
        let rewards = home.rewards.flatMap { $0.isFor(today: today) ? $0 : nil }
        let runs = model.run.myRuns.filter { RunGameDay.of($0.startedAt) == today }
        VStack(alignment: .leading, spacing: 0) {
            Text(L("home_activity_title"))
                .stepUpText(StepUpType.navTitle)
                .foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    stepsCard(rewards)
                    HStack(spacing: 10) {
                        tile(L("home_activity_run_time"), runTimeText(runs), unit: L("home_activity_minutes"))
                        tile(L("home_activity_sup"), supText(runs), unit: nil)
                    }
                    if runs.contains(where: \.needsUpload) {
                        Text(L("home_activity_sup_note"))
                            .stepUpText(StepUpType.caption)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    if let rewards { weekCard(rewards, today: today) }
                    goalCard(rewards)
                }
                .padding(.bottom, 12)
            }
            PrimaryButton(title: L("home_activity_ok"), arrow: false) { dismiss() }
                .accessibilityIdentifier("today-ok")
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 12)
        .background(StepUpColors.elevated.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func stepsCard(_ rewards: RunDailyRewards?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("dr_sheet_today", RunGrouped.text(rewards?.goal ?? home.goalRule.defaultGoal)))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel)
            Text(rewards.map { RunGrouped.text($0.rewardStepsToday) } ?? "—")
                .stepUpText(StepUpType.numberLarge)
                .foregroundStyle(StepUpColors.label)
                .accessibilityIdentifier("today-steps")
            if let rewards, rewards.goal > 0 {
                RunBar(fraction: Double(rewards.rewardStepsToday) / Double(rewards.goal), color: StepUpColors.success)
                let left = rewards.goal - rewards.rewardStepsToday
                Text(left <= 0 ? L("home_activity_done") : L("home_activity_left", RunGrouped.text(left)))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(left <= 0 ? StepUpColors.success : StepUpColors.secondaryLabel)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .runCard(radius: 20)
        .accessibilityElement(children: .combine)
    }

    private func tile(_ title: String, _ value: String, unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value).stepUpText(StepUpType.numberRow).foregroundStyle(StepUpColors.label).lineLimit(1).minimumScaleFactor(0.6)
                if let unit { Text(unit).stepUpText(StepUpType.unit).foregroundStyle(StepUpColors.secondaryLabel) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .runCard(radius: 18)
        .accessibilityElement(children: .combine)
    }

    private func runTimeText(_ runs: [SavedRun]) -> String {
        let seconds = runs.filter { $0.localVerdict != .void }.reduce(Int64(0)) { $0 + max(0, $1.elapsedSec) }
        return String(seconds / 60)
    }

    /// 서버가 확인한 러닝의 적립만 — 확인 전이 있고 확인된 것이 없으면 "확인 중"
    private func supText(_ runs: [SavedRun]) -> String {
        let signed = runs.filter { $0.upload == .signed }
        if signed.isEmpty { return runs.contains(where: \.needsUpload) ? L("home_activity_checking") : "—" }
        return SupText.earned(signed.reduce(0) { $0 + ($1.pointsAwarded ?? 0) })
    }

    private func weekCard(_ rewards: RunDailyRewards, today: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("dr_week_title")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
            if rewards.weekTarget > 0 {
                Text(L("dr_week_box", RunGrouped.text(rewards.weekTarget)))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                RunBar(fraction: rewards.weekGot ? 1 : Double(rewards.stepsWeek) / Double(rewards.weekTarget))
            }
            if let target = rewards.surgeTarget, target > 0, let reward = rewards.surgeReward {
                Text(L("dr_surge", RunGrouped.text(target), RunDailyBar.supText(reward)))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            if let streak = rewards.streakNow(today: today) {
                Text(L("dr_streak_title")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).padding(.top, 4)
                if streak > 0 {
                    Text(L("dr_streak_today", streak)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
                if let boxIn = rewards.streakBoxIn {
                    Text(boxIn <= 0 ? L("dr_streak_box_today") : L("dr_streak_box_in", boxIn))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                if let best = rewards.streakBest, best > 0 {
                    Text(L("dr_streak_best", best)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.tertiaryLabel)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .runCard(radius: 20)
    }

    private func goalCard(_ rewards: RunDailyRewards?) -> some View {
        let rule = home.goalRule
        let current = draft ?? rewards?.goalNext ?? rewards?.goal ?? rule.defaultGoal
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("dr_goal_change")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
            if let next = rewards?.goalNext {
                Text(L("dr_goal_next", RunGrouped.text(next))).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
            }
            HStack(spacing: 16) {
                stepButton("minus", enabled: current > rule.min) { draft = rule.fit(current - rule.step) }
                Text(L("home_goal_steps", RunGrouped.text(current)))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("today-goal-value")
                stepButton("plus", enabled: current < rule.max) { draft = rule.fit(current + rule.step) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: draft = rule.fit(current + rule.step)
                case .decrement: draft = rule.fit(current - rule.step)
                default: break
                }
            }
            Text(savedLine ?? (failed ? L("chat_notify_error") : L("dr_goal_rule")))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(failed ? StepUpColors.live : StepUpColors.secondaryLabel)
            if let draft, draft != (rewards?.goalNext ?? rewards?.goal) {
                Button {
                    Task { await save(draft, rewards: rewards) }
                } label: {
                    Text(L("dr_goal_change"))
                        .stepUpText(StepUpType.smallButton)
                        .foregroundStyle(StepUpColors.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(StepUpColors.primary))
                }
                .disabled(home.savingGoal)
                .accessibilityIdentifier("today-goal-save")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .runCard(radius: 20)
    }

    private func stepButton(_ systemImage: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(StepUpColors.fill))
                .foregroundStyle(enabled ? StepUpColors.label : StepUpColors.tertiaryLabel)
        }
        .disabled(!enabled)
        .accessibilityHidden(true)
    }

    private func save(_ goal: Int, rewards: RunDailyRewards?) async {
        failed = false
        guard let saved = await home.setGoal(goal) else {
            failed = true
            return
        }
        draft = nil
        let now = home.rewards
        if let next = now?.goalNext, let today = now?.goal {
            savedLine = L("dr_goal_next_saved", RunGrouped.text(next), RunGrouped.text(today))
        } else if now?.goal == saved {
            savedLine = L("dr_goal_from_today")
        } else {
            savedLine = L("dr_goal_from_tomorrow_today", RunGrouped.text(rewards?.goal ?? saved))
        }
    }
}

// MARK: - 러너 레벨 알림

/// 레벨업 · 처음 본 요약(안드로이드 `RunnerLevelUi` 의 알림 시트) — 닫아야 본 것으로 적는다
struct RunnerLevelNoticeSheet: View {
    let notice: RunnerLevelNotice
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "figure.run.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(RunnerLevelSheet.violet)
                .padding(.top, 28)
                .accessibilityHidden(true)
            Text(L(title)).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            VStack(spacing: 8) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
            }
            Spacer(minLength: 0)
            PrimaryButton(title: L("common_ok"), arrow: false, action: onClose)
                .accessibilityIdentifier("runner-level-notice-ok")
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(StepUpColors.elevated.ignoresSafeArea())
        .presentationDetents([.medium])
        .interactiveDismissDisabled()
    }

    private var title: String {
        if case .welcome = notice { return "rl_welcome_title" }
        return "rl_up_title"
    }

    private var lines: [String] {
        switch notice {
        case .welcome(let level, let free, let gift, _):
            let head: String
            if free > 0 && gift > 0 { head = L("rl_welcome_both", level, free, gift) }
            else if free > 0 { head = L("rl_welcome_free", level, free) }
            else if gift > 0 { head = L("rl_welcome_gift", level, gift) }
            else { head = L("rl_welcome_none", level) }
            return [head, L("rl_welcome_note")]
        case .levelUp(let from, let to, let energyFrom, let energyTo, let free, let gift, let badge, _):
            var out = [L("rl_up_levels", from, to)]
            if let energyFrom, let energyTo { out.append(L("rl_up_energy", energyFrom, energyTo)) }
            if free > 0 && gift > 0 { out.append(L("rl_up_boxes_both", free, gift)) }
            else if free > 0 { out.append(L("rl_up_boxes_free", free)) }
            else if gift > 0 { out.append(L("rl_up_boxes_gift", gift)) }
            if let badge { out.append(L("rl_up_badge", badge)) }
            return out
        }
    }
}

// MARK: - 신발 고르기(출발 전)

/// 출발 전 신발 바꾸기(안드로이드 `ShoePickList`) — 내 신발 목록, **1초 꾹** 눌러야 신는다(신발 탭과 같은 `sneaker_equip`).
/// 서버가 확인한 뒤 점검으로 돌아간다. 못 바꾸면 한 줄.
struct RunShoePickSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var pressing: Int64?
    @State private var busy = false
    @State private var failed = false

    private var store: ShoesStore { model.shoes }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("run_shoe_pick_title"))
                .stepUpText(StepUpType.navTitle)
                .foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
            Text(failed ? L("run_shoe_pick_failed") : L("run_shoe_pick_hint"))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(failed ? StepUpColors.live : StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(store.sneakers.filter(\.inApp)) { shoe in
                        row(shoe)
                    }
                }
                .padding(.vertical, 8)
            }
            Button(L("run_free_check_back")) { dismiss() }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 12)
        .background(StepUpColors.elevated.ignoresSafeArea())
        .presentationDetents([.large])
        .task { if !store.loaded { await store.refresh() } }
    }

    private func row(_ shoe: ServerSneaker) -> some View {
        let held = pressing == shoe.id
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.name(shoe)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).lineLimit(2)
                Text(L("run_free_check_grade_level", L(shoe.rarity.nameKey), shoe.level))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
            Spacer(minLength: 8)
            if shoe.equipped {
                Text(L("run_shoe_pick_wearing")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.accentText)
            }
            Text(verbatim: "\(shoe.durabilityPercent)%").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
        }
        .padding(16)
        .background(alignment: .leading) {
            // 꾹 누르는 동안 1초에 걸쳐 차오른다
            GeometryReader { proxy in
                Rectangle().fill(StepUpColors.primary.opacity(0.18))
                    .frame(width: held ? proxy.size.width : 0)
                    .animation(held ? .linear(duration: 1) : .easeOut(duration: 0.15), value: held)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .runCard(radius: 18)
        .scaleEffect(held ? 0.97 : 1)
        .animation(.easeOut(duration: 0.15), value: held)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1, perform: {
            pressing = nil
            Task { await pick(shoe) }
        }, onPressingChanged: { down in
            pressing = down && !busy && !shoe.equipped ? shoe.id : nil
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(shoe.equipped ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { Task { await pick(shoe) } }
        .accessibilityIdentifier("run-shoe-pick-row")
    }

    private func pick(_ shoe: ServerSneaker) async {
        guard !busy else { return }
        if shoe.equipped {
            dismiss()
            return
        }
        busy = true
        defer { busy = false }
        failed = false
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        guard case .ok = await store.equip(shoe.id) else {
            failed = true
            return
        }
        await model.run.home.refresh()
        dismiss()
    }
}
