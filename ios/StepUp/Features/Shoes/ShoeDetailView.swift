import SwiftUI

/// 신발 상세(안드로이드 `SneakerDetailScreen` · `ShoeDetailV3`) — 능력치 · 내구도 · 레벨 · 경험치 %, 신기 · 이름 바꾸기 · 수리 · 포인트 · 강화
struct ShoeDetailView: View {
    @Environment(AppModel.self) private var model
    let shoeId: Int64
    let openForge: () -> Void

    @State private var sheet: Sheet?
    @State private var wearing = false
    @State private var toast: String?

    enum Sheet: Identifiable {
        case repair, points, rename, luck
        var id: Int { hashValue }
    }

    private var store: ShoesStore { model.shoes }

    var body: some View {
        Group {
            if let shoe = store.sneaker(shoeId) {
                content(shoe)
            } else if store.loaded {
                StateMessage(title: L("sdv_missing_title"), detail: L("sdv_missing_body"))
            } else {
                ProgressView(L("sdv_loading")).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("sdv_title"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { which in
            if let shoe = store.sneaker(shoeId) {
                switch which {
                case .repair: ShoeRepairSheet(shoe: shoe)
                case .points: ShoePointsSheet(shoe: shoe)
                case .rename: ShoeRenameSheet(shoe: shoe)
                case .luck: LuckOddsSheet(shoe: shoe)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast { ToastText(text: toast) }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    @ViewBuilder private func content(_ shoe: ServerSneaker) -> some View {
        let v5 = store.v5?.shoe(shoe.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 그림 · 이름
                VStack(spacing: 10) {
                    GradeStage(shoe: shoe)
                        .frame(maxWidth: 340)
                        .frame(maxWidth: .infinity)
                    RarityTag(rarity: shoe.rarity)
                    Button { sheet = .rename } label: {
                        HStack(spacing: 6) {
                            Text(store.name(shoe))
                                .stepUpText(StepUpType.section)
                                .foregroundStyle(StepUpColors.label)
                                .multilineTextAlignment(.center)
                            Image(systemName: "pencil")
                                .foregroundStyle(StepUpColors.secondaryLabel)
                        }
                    }
                    .accessibilityLabel(L("home_shoe_rename"))
                    .accessibilityIdentifier("shoe-rename")
                    Text(L("sdv_level_no", shoe.level, Int(shoe.mintNumber)))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .accessibilityLabel(L("sdv_level_no_cd", shoe.level, Int(shoe.mintNumber)))
                    if shoe.equipped {
                        Text(L("sdv_status_wearing"))
                            .stepUpText(StepUpType.smallButton)
                            .foregroundStyle(StepUpColors.accentText)
                    }
                }
                .frame(maxWidth: .infinity)

                if let damaged = v5?.damaged, damaged {
                    Text(L("v5_damaged_line"))
                        .stepUpText(StepUpType.rowSubtitle)
                        .foregroundStyle(StepUpColors.live)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.errorFill))
                }

                levelCard(shoe)
                statsCard(shoe, v5: v5)
                durabilityCard(shoe)

                if shoe.hasPoints, shoe.inApp {
                    pointsRow(shoe)
                }

                actions(shoe)
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 32)
        }
        .refreshable { await store.refresh() }
    }

    private func levelCard(_ shoe: ServerSneaker) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ValueRow(title: L("sdv_info_level"), value: L("upg_level_of", shoe.level, shoe.maxLevel))
            if shoe.atMaxLevel {
                Text(L("upg_reached_max"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            } else if let pct = store.xpPct[shoe.id] {
                ThinBar(fraction: pct / 100)
                Text(L("shoe_xp_next", EconomyFormat.sup(pct)))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(16)
        .stepUpCard()
    }

    private func statsCard(_ shoe: ServerSneaker, v5: StatV5Snapshot.Shoe?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("my_shoes_stats"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
            ValueRow(title: L("my_shoes_stat_efficiency"), value: "\(shoe.efficiencyIndex)")
            if let v5 {
                ValueRow(title: L("sdv_stat_comfort"), value: "+\(EconomyFormat.sup(v5.comfortPct))%")
                Button { sheet = .luck } label: {
                    HStack(spacing: 6) {
                        ValueRow(title: L("v5_stat_luck"), value: EconomyFormat.sup(v5.luck))
                        Image(systemName: "info.circle").foregroundStyle(StepUpColors.secondaryLabel)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shoe-luck-odds")
            } else {
                ValueRow(title: L("sdv_stat_comfort"), value: "\(shoe.comfortIndex)")
            }
        }
        .padding(16)
        .stepUpCard()
        .accessibilityIdentifier("shoe-stats")
    }

    private func durabilityCard(_ shoe: ServerSneaker) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ValueRow(title: L("sdv_stat_durability"), value: "\(shoe.durabilityNow) / \(shoe.durabilityMax)")
            }
            ThinBar(fraction: Double(shoe.durabilityPercent) / 100,
                    tint: shoe.durabilityPercent <= 20 ? StepUpColors.live : StepUpColors.primary)
            HStack {
                Text(L("v4s_minutes", "\(shoe.minutesLeft)"))
                Spacer()
                Text(L("v4s_full_minutes", shoe.minutesFull))
            }
            .stepUpText(StepUpType.caption)
            .foregroundStyle(StepUpColors.secondaryLabel)
            if shoe.missingDurability > 0, shoe.inApp {
                Button(L("care_repair")) { sheet = .repair }
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.live)
                    .accessibilityIdentifier("shoe-repair")
            }
        }
        .padding(16)
        .stepUpCard()
    }

    private func pointsRow(_ shoe: ServerSneaker) -> some View {
        Button { sheet = .points } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(shoe.pointsFree > 0 ? L("points_notice_title", shoe.pointsFree) : L("sv3c_points_title"))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.label)
                        .multilineTextAlignment(.leading)
                    if shoe.pointsFree > 0 {
                        Text(L("points_notice_body"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(16)
            .stepUpCard()
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("shoe-points")
    }

    @ViewBuilder private func actions(_ shoe: ServerSneaker) -> some View {
        VStack(spacing: 12) {
            if !shoe.equipped, shoe.inApp {
                PrimaryButton(title: wearing ? L("sdv_wear_busy") : L("sdv_wear"), state: wearing ? .loading : .idle, arrow: false) {
                    Task { await wear(shoe) }
                }
                .accessibilityIdentifier("shoe-wear")
            }
            if shoe.inApp, !shoe.atMaxLevel, shoe.hasPoints {
                SecondaryButton(title: L("care_upgrade_open"), action: openForge)
                    .accessibilityIdentifier("shoe-upgrade")
            }
        }
    }

    private func wear(_ shoe: ServerSneaker) async {
        wearing = true
        let answer = await store.equip(shoe.id)
        wearing = false
        switch answer {
        case .ok:
            FeedbackCue.equip.play()
            show(L("sdv_worn_toast", store.name(shoe)))
        case .signInRequired: show(L("care_sign_in_wear"))
        case .retry: show(L("sdv_error_unknown_title"))
        case .rejected: show(L("sdv_error_title"))
        }
    }

    private func show(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if toast == text { toast = nil }
        }
    }
}
