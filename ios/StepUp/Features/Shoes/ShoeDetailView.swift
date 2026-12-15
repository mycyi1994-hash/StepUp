import SwiftUI

/// 신발 상세 3판(안드로이드 `DetailBodyV3` + `SneakerDetailScreen` 의 아래 줄) — 위 가득 파란 무대(머리 · 신발 · 고리), 28 겹쳐 올린 아래 판:
/// 이름 · 등급 칩 · Lv · No. · 레벨 고리, 능력치 넷 막대(행운은 5판만 — 누르면 행운 표), 수리 · 강화 · 포인트 · 이름 네 칸,
/// 아래 주 버튼(안 신은 신발 "이 신발 신기" · 신은 신발이 곧 닳으면 "수리하기" · 신은 신발은 없음).
struct ShoeDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let shoeId: Int64
    let openForge: () -> Void
    /// ⋯ 신발 관리의 "신발 거래소"(안드로이드 `onOpenMarket` — 없으면 줄이 없다)
    var openMarket: (() -> Void)?

    @State private var sheet: Sheet?
    @State private var wearing = false
    @State private var toast: String?

    enum Sheet: Identifiable {
        case repair, points, rename, luck, manage, record
        var id: Int { hashValue }
    }

    private var store: ShoesStore { model.shoes }

    var body: some View {
        Group {
            if let shoe = store.sneaker(shoeId) {
                content(shoe)
            } else if store.loaded {
                VStack {
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(StepUpColors.label)
                                .frame(width: 48, height: 48)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    StateMessage(title: L("sdv_missing_title"), detail: L("sdv_missing_body"))
                    Spacer()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { which in
            if let shoe = store.sneaker(shoeId) {
                switch which {
                case .repair: ShoeRepairSheet(shoe: shoe)
                case .points: ShoePointsSheet(shoe: shoe)
                case .rename: ShoeRenameSheet(shoe: shoe)
                case .luck: LuckOddsSheet(shoe: shoe)
                case .manage: manageSheet(shoe)
                case .record: ShoeRecordSheet(shoe: shoe)
                }
            }
        }
    }

    @ViewBuilder private func content(_ shoe: ServerSneaker) -> some View {
        ShoeDetailContent(
            shoe: shoe, name: store.name(shoe), stats: store.stats(shoe), xpPct: store.xpPct[shoe.id], anyWorn: store.equipped != nil,
            wearing: wearing, toast: toast,
            onBack: { dismiss() }, onMore: { sheet = .manage }, onRename: { sheet = .rename }, onRepair: { sheet = .repair },
            onUpgrade: openForge, onPoints: { sheet = .points }, onLuck: { sheet = .luck }, onWear: { Task { await wear(shoe) } },
            onRefresh: { await store.refresh() }
        )
    }

    /// ⋯ 신발 관리(안드로이드 `ManageSheet`) — 제목 25 · 이름 · 번호, 줄(수리 · 판매하기(거래 멈춤 — 늘 막힘) · 스탯 포인트)
    private func manageSheet(_ shoe: ServerSneaker) -> some View {
        let pointsOn = shoe.inApp && (shoe.pointsFree > 0 || shoe.pointsRespec)
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("care_manage_title")).font(StepUpFont.sans(25, .extraBold)).tracking(-0.02 * 25).foregroundStyle(StepUpColors.label)
                Text(store.name(shoe) + " " + String(format: "No. %04lld", shoe.mintNumber)).ui(15, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .padding(.trailing, 40)
            Spacer().frame(height: 2)
            manageRow(L("care_repair"), L("care_durability_now", "\(shoe.durabilityPercent)%"), enabled: shoe.repairable) { sheet = .repair }
            manageRow(L("care_sell"), L("market_trading_paused_short"), enabled: false) {}
            if shoe.hasPoints {
                let note: String = shoe.pointsFree > 0 ? L("points_manage_free", shoe.pointsFree)
                    : shoe.pointsRespec ? L("points_manage_respec") : L("v4s_points_manage_done", ["COMMON": 2, "RARE": 3, "EPIC": 4, "LEGENDARY": 5, "REDLINE": 6, "FINISH": 8][shoe.rarity.rawValue] ?? 2)
                manageRow(L("points_title"), note, enabled: pointsOn) { sheet = .points }
            }
            manageRow(L("care_record"), nil, enabled: true) { sheet = .record }
            // 시세판 입구 — 거래는 쉬는 중이어도 시세 · 거두기는 된다
            if let openMarket {
                manageRow(L("sv3c_market_title"), nil, enabled: true) {
                    sheet = nil
                    openMarket()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func manageRow(_ title: String, _ desc: String?, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).ui(17, .bold, line: 1.3).foregroundStyle(StepUpColors.label)
                if let desc { Text(desc).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel) }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(StepUpColors.fillSecondary))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(StepUpColors.separator, lineWidth: 1))
            .opacity(enabled ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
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
            try? await Task.sleep(for: .seconds(2))
            if toast == text { toast = nil }
        }
    }
}

/// 신발 상세 본문(상태 없는 그림 — 화면 캡처도 이것을 그린다)
struct ShoeDetailContent: View {
    let shoe: ServerSneaker
    let name: String
    let stats: [V3Stat]
    let xpPct: Double?
    let anyWorn: Bool
    let wearing: Bool
    let toast: String?
    let onBack: () -> Void
    let onMore: () -> Void
    let onRename: () -> Void
    let onRepair: () -> Void
    let onUpgrade: () -> Void
    let onPoints: () -> Void
    let onLuck: () -> Void
    let onWear: () -> Void
    var onRefresh: () async -> Void = {}

    var body: some View {
        GeometryReader { root in
            let stageHeight = min(330, max(236, root.size.height * 0.36))
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        stage(shoe, height: stageHeight + root.safeAreaInsets.top, top: root.safeAreaInsets.top)
                        VStack(alignment: .leading, spacing: 0) {
                            head(shoe)
                            Spacer().frame(height: 14)
                            statCard(shoe)
                            Spacer().frame(height: 12)
                            tiles(shoe)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                        .background(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28).fill(StepUpColors.background))
                        .padding(.top, -28)
                    }
                }
                .ignoresSafeArea(edges: .top)
                .refreshable { await onRefresh() }
                bottomBar(shoe)
            }
        }
    }

    private func backRow(_ shoe: ServerSneaker?) -> some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(shoe == nil ? StepUpColors.label : .white)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("shoe-detail-back")
            Text(L("sdv_title")).ui(22, .extraBold).foregroundStyle(shoe == nil ? StepUpColors.label : .white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if shoe?.equipped == true {
                Text(L("run_shoe_pick_wearing")).ui(13, .bold).foregroundStyle(ShoePalette.stageMid).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(Color.white))
            }
            if shoe != nil {
                Button(action: onMore) {
                    Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("sdv_more"))
                .accessibilityIdentifier("shoe-more")
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 56)
    }

    /// 무대 — 높이 = 화면 × 0.36(236 ~ 330), 빛 (0.5, 0.42) · 고리 (0.5, 0.80) 폭 0.32. 신발은 폭 0.78 · 높이 0.58, 아래 0.14
    private func stage(_ shoe: ServerSneaker, height: CGFloat, top: CGFloat) -> some View {
        let inner = height - top
        return ZStack(alignment: .top) {
            ShoeStageBackground(lightAt: UnitPoint(x: 0.5, y: 0.42), ring: UnitPoint(x: 0.5, y: 0.80), ringWidth: 0.32)
            VStack(spacing: 0) {
                Spacer().frame(height: top)
                backRow(shoe)
                Spacer(minLength: 0)
                Button(action: onRename) {
                    ShoeImage(shoe)
                        .frame(height: inner * 0.58)
                        .containerRelativeFrame(.horizontal) { w, _ in w * 0.78 }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("v12_rename"))
                .accessibilityIdentifier("shoe-name")
                Spacer().frame(height: inner * 0.14 + 28)
            }
        }
        .frame(height: height + 28)
    }

    /// 이름(긴 이름 23 · 아니면 28 ExtraBold, 줄 높이 1.2) · 등급 칩 · Lv(20) · No.(16 숫자 글꼴 tertiary) — 오른쪽 레벨 고리 92
    private func head(_ shoe: ServerSneaker) -> some View {
                return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).ui(name.count > 12 ? 23 : 28, .extraBold, line: 1.2).foregroundStyle(StepUpColors.label)
                    .lineLimit(2).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("shoe-detail-name")
                Spacer().frame(height: 8)
                HStack(spacing: 10) {
                    TierChip(rarity: shoe.rarity)
                    LevelText(level: shoe.level, color: StepUpColors.secondaryLabel, size: 20)
                }
                Spacer().frame(height: 6)
                Text(String(format: "No.%04lld", shoe.mintNumber)).uiNum(16).foregroundStyle(StepUpColors.tertiaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LevelRing(level: shoe.level, maxed: shoe.atMaxLevel, pct: xpPct)
        }
        .padding(.horizontal, 4)
    }

    /// 능력치 넷 — 이름 16 SemiBold(폭 78) · 막대 8(오른쪽 18) · 값 21. 줄 최소 49, 사이 선
    private func statCard(_ shoe: ServerSneaker) -> some View {
        return VStack(spacing: 0) {
            ForEach(Array(stats.enumerated()), id: \.element.id) { pair in
                let stat = pair.element
                if pair.offset > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                Button {
                    if stat.kind == .luck { onLuck() }
                } label: {
                    HStack(spacing: 0) {
                        Text(stat.label).ui(16, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                            .frame(width: 78, alignment: .leading)
                        V3Bar(fraction: stat.fraction, color: stat.color, height: 8).padding(.trailing, 18)
                        StatValueText(value: stat.value, size: 21, color: stat.hot ? StepUpColors.live : StepUpColors.label)
                    }
                    .frame(minHeight: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shoe-cell-\(stat.kind.rawValue)")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 2)
        .v3Card(24)
    }

    /// 수리 · 강화 · 포인트 · 이름 네 칸(사이 10) — 못 쓰면 흐리게(45%)
    private func tiles(_ shoe: ServerSneaker) -> some View {
        let pointsOn = shoe.inApp && shoe.hasPoints && (shoe.pointsFree > 0 || shoe.pointsRespec)
        return HStack(spacing: 10) {
            DetailTile(systemImage: "wrench.adjustable", label: L("v12_repair_short"), enabled: shoe.repairable && shoe.inApp,
                       tint: shoe.repairUrgent && shoe.repairable ? ShoePalette.low : nil) { onRepair() }
                .accessibilityIdentifier("shoe-durability-repair")
            DetailTile(systemImage: "star", label: L("sv3a_tile_upgrade"), enabled: true, action: onUpgrade)
                .accessibilityIdentifier("shoe-upgrade-open")
            DetailTile(systemImage: "plus.circle", label: L("sv3a_tile_points"), enabled: pointsOn,
                       badge: pointsOn && shoe.pointsFree > 0 ? shoe.pointsFree : nil) { onPoints() }
                .accessibilityIdentifier("shoe-care-points")
            DetailTile(systemImage: "pencil", label: L("sv3a_tile_name"), enabled: true) { onRename() }
                .accessibilityIdentifier("shoe-rename")
        }
    }

    /// 아래 줄(안드로이드 `wearBar`) — 알림 · 첫 신발 안내(14 Medium) · 주 버튼
    @ViewBuilder private func bottomBar(_ shoe: ServerSneaker) -> some View {
        let repairPrimary = shoe.equipped && shoe.repairUrgent && shoe.repairable && !wearing
        if !shoe.equipped || repairPrimary || toast != nil {
            VStack(spacing: 0) {
                if let toast {
                    ToastText(text: toast).padding(.bottom, 10)
                } else if !shoe.equipped && !wearing && !anyWorn {
                    Text(L("care_first_hint")).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.bottom, 10)
                }
                if !shoe.equipped {
                    PrimaryButton(title: wearing ? L("sdv_wear_busy") : L("sdv_wear"), state: wearing ? .loading : (shoe.inApp ? .idle : .disabled)) {
                        onWear()
                    }
                    .accessibilityIdentifier("detail-primary-action")
                } else if repairPrimary {
                    PrimaryButton(title: L("care_repair"), arrow: false) { onRepair() }
                        .accessibilityIdentifier("detail-primary-repair")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(StepUpColors.background)
        }
    }

}

/// 레벨 고리 92(선 8) — 다음 레벨까지 채운 양(보라 → 밝은 파랑 → 보라), 가운데 "Lv.N"(22) · "38%"(15). 만렙이면 가득
private struct LevelRing: View {
    let level: Int
    let maxed: Bool
    let pct: Double?

    var body: some View {
        let fraction = pct.map { $0 / 100 } ?? (maxed ? 1 : 0)
        ZStack {
            Circle().inset(by: 4).stroke(StepUpColors.fill, lineWidth: 8)
            if fraction > 0 {
                Circle().inset(by: 4)
                    .trim(from: 0, to: min(1, fraction))
                    .stroke(AngularGradient(colors: [ShoePalette.comfort, ShoePalette.stageLight, ShoePalette.comfort], center: .center),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text("Lv.\(level)").uiNum(22).foregroundStyle(StepUpColors.label)
                if let pct, !maxed {
                    let tenths = Int((pct * 10).rounded())
                    Text(ShoeText.withUnit("\(tenths / 10).\(tenths % 10)", "%", 15, unitScale: 0.85))
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
        }
        .frame(width: 92, height: 92)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shoe-level-ring")
    }
}

/// 네 칸 하나(안드로이드 `DetailTile`) — 최소 84, 아이콘 칸 40(둥근 12, 색 9% · 어두운 테마 18%) · 이름 15 Bold. 포인트는 주황 수
private struct DetailTile: View {
    @Environment(\.colorScheme) private var scheme
    let systemImage: String
    let label: String
    let enabled: Bool
    var tint: Color?
    var badge: Int?
    let action: () -> Void

    var body: some View {
        let ink = tint ?? StepUpColors.accentText
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: systemImage)
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(ink)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 12).fill(ink.opacity(scheme == .dark ? 0.18 : 0.09)))
                    if let badge {
                        Text("\(badge)").uiNum(12).foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(ShoePalette.low))
                            .offset(x: 8, y: -6)
                    }
                }
                Text(label).ui(15, .bold, line: 1.2).foregroundStyle(StepUpColors.label).lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.vertical, 11)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 84)
            .v3Card(20)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
    }
}
