import SwiftUI

/// 러닝 시작 메뉴(안드로이드 `RunStartMenuContent`) — 혼자 러닝만 열려 있다. 챌린지 · 코스 · 다이어트는 잠긴 채 "준비 중"
/// (안드로이드 `RunMenuLocks`), 크루 · 번개는 함께 뛰기 탭. 아래 링크는 내 기록.
struct RunStartMenuView: View {
    let onSolo: () -> Void
    let onRecords: () -> Void

    @State private var soonShown = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button(action: onSolo) {
                    HStack(spacing: 14) {
                        Image(systemName: "figure.run")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(StepUpColors.onPrimary)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(StepUpColors.primary))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("hv3_solo"))
                                .stepUpText(StepUpType.section)
                                .foregroundStyle(StepUpColors.label)
                            Text(L("hv3_solo_sub"))
                                .stepUpText(StepUpType.rowSubtitle)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    .padding(18)
                    .runCard()
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-solo")

                lockedRow("runflow_goal", "runflow_goal_desc", "flag.checkered")
                lockedRow("runflow_course", "runflow_course_desc", "map")
                lockedRow("runflow_diet", "runflow_diet_desc", "flame")

                Button(action: onRecords) {
                    HStack {
                        Text(L("hv3_records"))
                            .stepUpText(StepUpType.rowTitle)
                            .foregroundStyle(StepUpColors.label)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(StepUpColors.secondaryLabel)
                    }
                    .frame(minHeight: StepUpMetrics.rowMinHeight)
                    .padding(.horizontal, 18)
                    .runCard(radius: 18)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("run-records")
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.vertical, 12)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("runflow_menu_title"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("runflow_soon"), isPresented: $soonShown) {
            Button(L("common_ok"), role: .cancel) {}
        } message: {
            Text(L("runflow_soon_toast"))
        }
    }

    /// 잠긴 칸 — 흐리게 · 자물쇠 · "준비 중", 누르면 곧 열린다는 안내만
    private func lockedRow(_ titleKey: String, _ descKey: String, _ systemImage: String) -> some View {
        Button { soonShown = true } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(StepUpColors.fill))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(titleKey)).stepUpText(StepUpType.rowTitle)
                    Text(L(descKey)).stepUpText(StepUpType.caption)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                    Text(L("runflow_soon"))
                }
                .stepUpText(StepUpType.caption)
            }
            .foregroundStyle(StepUpColors.tertiaryLabel)
            .padding(16)
            .runCard(radius: 20)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("runflow_soon_toast"))
    }
}

/// 출발 전 신발 확인(안드로이드 `SoloStartV3` · `FreeRunStart` 점검창) — 신은 신발 · 남은 내구도 · 이번 러닝에 적립되는 분,
/// 닳았으면 수리(신발 탭)를 먼저 권한다. "출발" 뒤 확인 창 → 기록 시작.
struct RunShoeCheckSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onGo: () -> Void

    @State private var confirming = false
    @State private var picking = false

    private var home: RunHomeModel { model.run.home }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("v13_check_title"))
                .stepUpText(StepUpType.section)
                .foregroundStyle(StepUpColors.label)
                .padding(.top, 24)

            if let shoe = home.shoe {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("run_free_check_equipped"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    Text(RunShoeText.name(shoe))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("run_free_check_grade_level", L(shoe.tierKey), shoe.level))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                    HStack {
                        Text(L("run_free_check_durability"))
                            .stepUpText(StepUpType.caption)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                        Spacer()
                        Text(verbatim: "\(shoe.percent)%")
                            .stepUpText(StepUpType.rowTitle)
                            .foregroundStyle(shoe.repairUrgent ? StepUpColors.live : StepUpColors.label)
                    }
                    RunBar(fraction: Double(shoe.percent) / 100, color: shoe.repairUrgent ? StepUpColors.live : StepUpColors.primary)
                    Text(lineText(shoe))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(shoe.repairUrgent ? StepUpColors.live : StepUpColors.secondaryLabel)
                        .accessibilityIdentifier("run-check-line")
                }
                .padding(16)
                .runCard(radius: 20)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("home_no_shoe_title"))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                    Text(L("home_no_shoe_body"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .runCard(radius: 20)
            }

            itemPicker

            if home.energySteps == 0 {
                Text(L("run_check_energy_empty"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }

            Spacer(minLength: 0)

            if let shoe = home.shoe, shoe.repairUrgent {
                Button {
                    dismiss()
                    RunTabLinks.openShoes()
                } label: {
                    Text(L("care_repair"))
                        .stepUpText(StepUpType.button)
                        .foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .background(Capsule().fill(StepUpColors.fill))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-check-repair")
            }
            PrimaryButton(title: L(home.shoe?.wornOut == true ? "v13_check_go_anyway" : "run_free_check_go"), arrow: false) {
                confirming = true
            }
            .accessibilityIdentifier("run-check-go")
            HStack {
                Button(L("run_free_check_back")) {
                    model.items.clearPicks()
                    dismiss()
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                Button(L("run_free_check_change")) { picking = true }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("run-check-change-shoe")
            }
            .stepUpText(StepUpType.smallButton)
            .foregroundStyle(StepUpColors.secondaryLabel)
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.bottom, 12)
        .background(StepUpColors.background.ignoresSafeArea())
        .presentationDetents([.large])
        .task {
            model.items.clearPicks()
            await model.items.refresh()
        }
        .sheet(isPresented: $picking) {
            RunShoePickSheet().environment(model)
        }
        .alert(L("solo_confirm_title"), isPresented: $confirming) {
            Button(L("solo_confirm_go")) {
                // 고른 아이템을 이 출발에 싣는다 — 러닝이 켜지면 시작 시각에 묶인다
                model.items.arm()
                onGo()
            }
            Button(L("common_cancel"), role: .cancel) {}
        }
    }

    /// 러닝 아이템 고르기 — 가진 것만, 같은 묶음은 하나 · 이미 켜진 배수로 덮이는 것은 못 고름(ItemsStore 규칙)
    @ViewBuilder private var itemPicker: some View {
        let owned = (model.items.bag?.items ?? []).filter { $0.kind.runPick && $0.qty > 0 }
        if !owned.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("v13_check_items"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                ForEach(owned, id: \.kind) { item in
                    let picked = model.items.picks.contains(item.kind)
                    let covered = model.items.isCovered(item.kind)
                    Button { model.items.toggle(item.kind) } label: {
                        HStack {
                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked ? StepUpColors.primary : StepUpColors.tertiaryLabel)
                            Text(L(item.kind.nameKey))
                                .stepUpText(StepUpType.rowTitle)
                                .foregroundStyle(covered ? StepUpColors.tertiaryLabel : StepUpColors.label)
                            Spacer()
                            Text(L("solo_item_count", item.qty))
                                .stepUpText(StepUpType.caption)
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(covered && !picked)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
            .padding(16)
            .runCard(radius: 20)
        }
    }

    /// 안드로이드 `shoeCheckLineText` — 닳은 뒤 적립 %(서버 worn_rate)를 알면 새 규칙 글, 모르면 예전 글
    private func lineText(_ shoe: RunShoe) -> String {
        let worn = home.wornPercent
        switch RunShoeCheckLine.of(shoe: shoe, energySteps: home.energySteps) {
        case .wornOut:
            return worn.map { L("roots_check_worn", $0) } ?? L("run_free_check_low_durability_none")
        case .low(let minutes):
            return worn.map { L("roots_check_low_minutes", minutes, $0) } ?? L("run_free_check_low_durability_minutes", minutes)
        case .earns(let minutes):
            return worn.map { L("roots_check_earn_minutes", minutes, $0) } ?? L("run_check_earn_minutes", minutes)
        case .energyEnds(let minutes):
            return L("run_check_energy_minutes", minutes)
        case .wornNoEnergy:
            return worn != nil ? L("roots_run_worn_body") : L("run_free_check_low_durability_none")
        case .ready:
            return L("run_free_check_ready")
        }
    }
}

/// 3 · 2 · 1 · 0 → StepUP! 연출(안드로이드 `FreeRunStartMotion` 의 시간표). 기록은 "출발"을 누른 순간 이미 돌고 있다(RECORD_AT = 0) —
/// 이것은 그 위에 얹은 그림일 뿐이라 누르면 바로 걷힌다.
struct RunCountdownOverlay: View {
    let startedAt: Int64
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: false)) { context in
            let t = Int64(context.date.timeIntervalSince1970 * 1000) - startedAt
            ZStack {
                StepUpColors.primary.opacity(0.96).ignoresSafeArea()
                if let digit = RunCountdownTimeline.digit(at: t) {
                    let into = Double(t - (digit == 0 ? RunCountdownTimeline.zeroAt : Int64(3 - digit) * RunCountdownTimeline.stepMs)) / 300
                    Text("\(digit)")
                        .font(StepUpFont.number(180))
                        .foregroundStyle(StepUpColors.onPrimary)
                        .scaleEffect(reduceMotion ? 1 : 0.6 + 0.4 * min(1, max(0, into)))
                        .accessibilityLabel("\(digit)")
                } else {
                    Text(L("run_free_start_wordmark") + "!")
                        .font(StepUpFont.sans(64, .black))
                        .italic()
                        .foregroundStyle(StepUpColors.onPrimary)
                }
                VStack {
                    Spacer()
                    Text(L("solo_countdown_skip"))
                        .stepUpText(StepUpType.caption)
                        .foregroundStyle(StepUpColors.onPrimary.opacity(0.8))
                        .padding(.bottom, 40)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onDone)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: L("solo_countdown_skip"), onDone)
        .task(id: startedAt) {
            let left = RunCountdownTimeline.revealAt - (RunController.nowMs() - startedAt)
            if left > 0 { try? await Task.sleep(for: .milliseconds(left)) }
            onDone()
        }
    }
}
