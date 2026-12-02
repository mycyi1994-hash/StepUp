import SwiftUI

// 크루 · 번개 러닝 결과(안드로이드 `walk/RunV3Result.kt` 의 Crew · Flash 갈래, 결과 3판 after-13 · 14) —
// 머리 ✕ · 제목 · 기록 저장됨 · ⋯ / 지도(너비 48%) / 크루 줄 "퇴근런 크루, 4명 함께 출발" / 큰 거리 + 만나서 · 랜선 · ⚡번개 알약 /
// 시간 · 평균 페이스 · 걸음 / 함께 달린 사람(번개) / 보상(정산이 끝나면 이름 | 값 줄 + 받은 SUP, 꼭 필요할 때 한 문장) / 알림 줄 → 주 버튼.
// 금액은 서버가 확인한 뒤에만(`RunV3Reward` — 러닝 묶음과 같은 셈).

enum TogetherResultKindV3: Equatable { case crew, flash }

/// 보상 칸의 이름 | 값 한 줄(안드로이드 `CrewRewardRow`)
struct CrewRewardLineV3: Equatable {
    let label: String
    let value: String
    var tag: String? = nil
}

/// 함께 달린 사람 한 줄(안드로이드 `RunV3Together`)
struct TogetherRanV3: Equatable, Identifiable {
    let id: String
    let name: String
    let me: Bool
    let km: Double?
    let goalKm: Double?
    let live: Bool
}

/// 결과 화면 값(안드로이드 `RunV3ResultUi` 의 Crew · Flash 몫)
struct TogetherResultUiV3: Equatable {
    var kind: TogetherResultKindV3
    var title: String
    var crewLine: String?
    var pill: String?
    var distance: String
    var time: String
    var pace: String
    var steps: String?
    var notes: [String] = []
    var together: [TogetherRanV3] = []
}

/// 결과 그림(상태 없음 — 캡처도 이것)
struct TogetherResultV3Content: View {
    let ui: TogetherResultUiV3
    let reward: RunV3Reward?
    let rows: [CrewRewardLineV3]
    let sentence: String?
    let shareLabel: String
    /// 크루는 공유가 주 버튼(+ 아래 "완료"), 번개는 ⋯ 안
    let sharePrimary: Bool
    var onDone: () -> Void = {}
    var onMore: () -> Void = {}
    var onShare: () -> Void = {}
    var onReason: () -> Void = {}
    var onHistory: () -> Void = {}
    let map: () -> AnyView?
    @Environment(\.colorScheme) private var scheme

    private var accent: Color {
        let dark = scheme == .dark
        if ui.kind == .crew { return dark ? tvHex(0xFF7A5DF5) : RunV3Colors.violet }
        return dark ? RunV3Colors.blueDark : RunV3Colors.blue
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                let mapHeight: CGFloat = min(320, max(170, proxy.size.width * 0.48))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        mapFrame.frame(height: mapHeight)
                        Spacer().frame(height: 12)
                        if let crewLine = ui.crewLine {
                            Text(crewLine).ktext(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                                .accessibilityIdentifier("run-result-crew")
                        }
                        distanceRow
                        Spacer().frame(height: 10)
                        Rectangle().fill(StepUpColors.separator).frame(height: 1)
                        Spacer().frame(height: 14)
                        HStack(alignment: .top, spacing: 0) {
                            stat(L("stat_time"), ui.time, "run-result-time")
                            stat(L("run_label_pace"), ui.pace, "run-result-pace")
                            stat(L("stat_steps"), ui.steps ?? "—", "run-result-steps")
                        }
                        if !ui.together.isEmpty { togetherCard }
                        if let reward {
                            sectionTitle(L("result_reward"))
                            TogetherRewardCardV3(reward: reward, rows: rows, sentence: sentence, accent: accent,
                                                 onReason: onReason, onHistory: onHistory)
                        }
                        ForEach(ui.notes, id: \.self) { note in
                            Text(note).ktext(14).foregroundStyle(StepUpColors.secondaryLabel).padding(.top, 12)
                        }
                        Spacer().frame(height: 16)
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }
            bottom.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("run-result")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button(action: onDone) {
                Image(systemName: "xmark").font(.system(size: 21, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 48, height: 48).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("common_close"))
            Text(ui.title).ktext(21, .black).foregroundStyle(StepUpColors.label).lineLimit(1)
                .padding(.leading, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 19)).foregroundStyle(StepUpColors.success)
                Text(L("rv3_saved")).ktext(15, .bold).foregroundStyle(StepUpColors.success).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Button(action: onMore) {
                Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("run_free_more"))
        }
        .frame(minHeight: 56)
        .padding(.leading, 6)
        .padding(.trailing, 10)
    }

    private var mapFrame: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        return ZStack {
            StepUpColors.mapBackground
            if let content = map() {
                content
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "map").font(.system(size: 40)).foregroundStyle(RunTone.label)
                    Text(L("run_result_route_none")).runText(17, .bold).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                }
                .padding(20)
            }
        }
        .clipShape(shape)
        .stepUpRim(shape, .surface)
    }

    private var distanceRow: some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ui.distance).runNumber(76).foregroundStyle(StepUpColors.label).lineLimit(1).fixedSize()
                Text("km").ktext(26, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let pill = ui.pill {
                HStack(spacing: 3) {
                    if ui.kind == .flash {
                        Image(systemName: "bolt.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(RunV3Colors.flag)
                    }
                    Text(pill).ktext(15, .bold).foregroundStyle(.white).lineLimit(1)
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(accent))
            }
        }
    }

    private func stat(_ label: String, _ value: String, _ tag: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).ktext(14).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
            Text(value).runNumber(34).foregroundStyle(StepUpColors.label).lineLimit(1).fixedSize()
                .frame(minHeight: 38)
                .accessibilityIdentifier(tag)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).ktext(17, .black).foregroundStyle(StepUpColors.label)
            .padding(.top, 22).padding(.bottom, 10)
    }

    private var togetherCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("rv3_together_ran"))
            TogetherResultCardV3 {
                ForEach(Array(ui.together.enumerated()), id: \.element.id) { i, ran in
                    if i > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 1) }
                    TogetherRanLineV3(ran: ran, accent: accent)
                }
            }
        }
    }

    @ViewBuilder private var bottom: some View {
        if sharePrimary {
            VStack(spacing: 2) {
                PrimaryButton(title: shareLabel, arrow: false, systemImage: "paperplane", action: onShare)
                Button(action: onDone) {
                    Text(L("finish_done")).ktext(16, .bold).foregroundStyle(StepUpColors.accentText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        } else {
            PrimaryButton(title: L("finish_done"), action: onDone)
        }
    }
}

/// 결과 카드 면(안드로이드 `ResultCard`) — 둥근 24 · 안쪽 18
struct TogetherResultCardV3<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(StepUpColors.card))
            .stepUpRim(shape, .surface)
    }
}

/// 함께 달린 사람 한 줄 — 얼굴 · 이름 · 진행 막대 + "5km 중 5.00km" · 도착 / 달리는 중(안드로이드 `TogetherLine`)
private struct TogetherRanLineV3: View {
    let ran: TogetherRanV3
    let accent: Color

    var body: some View {
        let arrived: Bool = { if let g = ran.goalKm, let k = ran.km { return k >= g - 0.005 }; return false }()
        HStack(spacing: 0) {
            if ran.me { PupFace(size: 46, ring: accent, ringWidth: 3) } else { PersonDot(key: ran.id, size: 46) }
            Spacer().frame(width: 14)
            Text(ran.me ? L("rv3_me") : ran.name).ktext(17, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                .frame(width: 68, alignment: .leading)
            progress.frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 14)
            if arrived {
                Text(L("rv3_arrived")).ktext(15, .bold).foregroundStyle(StepUpColors.success)
            } else if ran.live && !ran.me {
                Text(L("rv3_running")).ktext(14).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var progress: some View {
        if let goal = ran.goalKm, goal > 0, let km = ran.km {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5).fill(StepUpColors.fill)
                        RoundedRectangle(cornerRadius: 5).fill(accent).frame(width: geo.size.width * min(1, max(0, km / goal)))
                    }
                }
                .frame(height: 9)
                Text(L("rv3_of_goal", crewKmShort(goal), String(format: "%.2f", km))).ktext(14).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
            }
        } else if let km = ran.km {
            Text(L("rv3_km", String(format: "%.2f", km))).ktext(14).foregroundStyle(StepUpColors.secondaryLabel)
        }
    }
}

/// 거의 정수면 정수 "5", 아니면 "4.5"(안드로이드 `kmShort`)
func crewKmShort(_ km: Double) -> String {
    abs(km - km.rounded()) < 0.05 ? String(Int(km.rounded())) : String(format: "%.1f", km)
}

/// 보상 — 정산이 끝났으면 이름 | 값 줄 뒤에 "받은 SUP" 합. 확인 전 · 무효 · 받지 못함은 그 상태와 까닭(안드로이드 `RewardCard`)
private struct TogetherRewardCardV3: View {
    let reward: RunV3Reward
    let rows: [CrewRewardLineV3]
    let sentence: String?
    let accent: Color
    let onReason: () -> Void
    let onHistory: () -> Void

    var body: some View {
        TogetherResultCardV3 {
            if reward.settle == .done {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        Text(row.label).ktext(16).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.value.hasPrefix("+") || row.value.hasPrefix("-") ? row.value : "+" + row.value)
                            .runNumber(24).foregroundStyle(StepUpColors.label).lineLimit(1)
                    }
                    .frame(minHeight: 62)
                    Rectangle().fill(StepUpColors.separator).frame(height: 1)
                }
            }
            HStack(spacing: 0) {
                Text(reward.settle == .done ? L("rv3_received") : reward.label).ktext(17, .bold).foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                amount
            }
            .frame(minHeight: 70)
            let reasons = reasonLines
            if !reasons.isEmpty || reward.settle == .void || reward.settle == .notPaid {
                Rectangle().fill(StepUpColors.separator).frame(height: 1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(reasons.enumerated()), id: \.offset) { _, line in
                        Text(line).ktext(14).foregroundStyle(StepUpColors.secondaryLabel).padding(.vertical, 2)
                    }
                    if reward.settle == .void { link(L("run_details_more"), onReason) }
                    if reward.settle == .notPaid { link(L("run_reward_history"), onHistory) }
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityIdentifier("run-result-reward-card")
    }

    private var reasonLines: [String] {
        switch reward.settle {
        case .pending: return reward.notes
        case .notPaid: return [reward.notes.first ?? L("run_reward_not_paid_note")]
        case .void: return [reward.reason ?? L("run_void_default")]
        case .done: return sentence.map { [$0] } ?? []
        }
    }

    @ViewBuilder private var amount: some View {
        switch reward.settle {
        case .done:
            Text(reward.amount).runNumber(34).foregroundStyle(accent).lineLimit(1).accessibilityIdentifier("run-result-reward")
        case .pending:
            HStack(spacing: 8) {
                if !reward.amount.isEmpty { Text(reward.amount).runNumber(28).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1) }
                chip(L("run_checking"))
            }
        case .void: chip(L("run_reward_void"))
        case .notPaid: chip(L("run_reward_not_paid"))
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text).ktext(14, .bold).foregroundStyle(StepUpColors.secondaryLabel)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(StepUpColors.fill))
    }

    private func link(_ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).ktext(14, .bold).foregroundStyle(StepUpColors.accentText).padding(.top, 8)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 서버 값을 붙인 결과

/// 크루 · 번개 러닝의 결과 — 러닝 탭이 모임 러닝이면 이것을 띄운다
struct TogetherRunResultView: View {
    @Environment(AppModel.self) private var model
    let run: SavedRun

    @State private var more = false
    @State private var shareOpen = false
    @State private var reasonSheet = false

    var body: some View {
        let kind: TogetherResultKindV3 = run.group?.kind == .flash ? .flash : .crew
        let track = RunTrack.decode(run.track)
        let reward = RunV3Reward.of(run, status: RunRewardStatus.of(run, uploading: model.run.uploading, online: model.run.online,
                                                                    needsSignIn: model.run.needsSignIn))
        let breakdown = crewBreakdown(kind: kind)
        TogetherResultV3Content(
            ui: ui(kind),
            reward: reward,
            rows: breakdown.0,
            sentence: reward.settle == .done ? breakdown.1 : nil,
            shareLabel: L(kind == .crew ? "run_share" : "run_share_record"),
            sharePrimary: kind == .crew,
            onDone: { model.run.dismissResult() }, onMore: { more = true }, onShare: { shareOpen = true },
            onReason: { reasonSheet = true }, onHistory: { model.run.dismissResult(); LinkRouter.shared.open(.records) },
            map: {
                guard track.count >= 2 else { return nil }
                return AnyView(RunTileMap(track: track.map(\.geo), here: nil, follow: false, markers: .pin,
                                          routeColor: UIColor(kind == .crew ? RunV3Colors.violet : Color(argb: 0xFF2F6BFF)), interactive: true)
                    .overlay { MapAttribution() })
            })
        .sheet(isPresented: $more) {
            RunV3ResultMoreSheet(
                onShare: { more = false; shareOpen = true },
                onRecords: { more = false; model.run.dismissResult(); LinkRouter.shared.open(.records) },
                onDelete: {
                    more = false
                    if case .uploading = model.run.deleteRun(startedAt: run.startedAt) { return }
                    LinkRouter.shared.open(.records)
                },
                onClose: { more = false })
        }
        .sheet(isPresented: $shareOpen) {
            let shoe = model.shoes.sneakers.first { $0.id == run.sneakerId } ?? model.shoes.equipped
            RunShareSheet(run: run, shoe: shoe, shoeName: shoe.map { model.shoes.name($0) }, onDismiss: { shareOpen = false })
        }
        .sheet(isPresented: $reasonSheet) {
            RunSheetPanel(onClose: { reasonSheet = false }) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("run_void_sheet_title")).runText(20, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                    Text(RunV3Reward.voidText(run)).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 20)
                PrimaryButton(title: L("run_close"), arrow: false) { reasonSheet = false }
            }
            .fitSheet()
        }
    }

    private func ui(_ kind: TogetherResultKindV3) -> TogetherResultUiV3 {
        let km = RunV3ResultUi.gpsKm(run)
        let pace: String = {
            guard let km, km >= 0.05, run.elapsedSec > 0 else { return "—" }
            return RunV3ResultUi.pacePrime(Int64(Double(run.elapsedSec) / km))
        }()
        let party = model.together
        let started = max(1, run.group?.partySize ?? 1)
        let title = party.crewResult?.crewName ?? run.group?.title ?? ""
        var ui = TogetherResultUiV3(
            kind: kind, title: L(kind == .crew ? "rv3_result_crew" : "rv3_result_flash"),
            crewLine: kind == .crew ? (started > 1 ? L("run_crew_started_room_n", title, started) : L("run_crew_started_room_solo", title)) : nil,
            pill: kind == .flash ? L("post_cat_flash") : roomPill,
            distance: km.map { String(format: "%.2f", $0) } ?? "—", time: RunV3ResultUi.duration(run.elapsedSec), pace: pace,
            steps: run.countedSteps > 0 ? RunV3Reward.grouped(run.countedSteps) : nil)
        if kind == .crew, let xp = party.crewResult?.xp, let after = xp.levelAfter, after > (xp.levelBefore ?? Int.max) {
            ui.notes.append(L("crew_result_level_up", after))
        }
        if kind == .flash { ui.together = flashTogether(km: km) }
        return ui
    }

    /// 만나서 · 랜선(이 폰이 아는 방이면)
    private var roomPill: String? {
        let party = model.together
        guard let state = party.state, state.id == run.group?.partyId else { return nil }
        return L(state.isRemote ? "rv3_remote" : "rv3_meet")
    }

    /// 함께 달린 사람 — 나 + 거리 · 고른 거리를 아는 사람(둘 이상일 때만)
    private func flashTogether(km: Double?) -> [TogetherRanV3] {
        let party = model.together
        guard let state = party.state, state.id == run.group?.partyId else { return [] }
        let me = state.me
        var rows = [TogetherRanV3(id: me?.userId ?? "me", name: me?.name ?? "", me: true, km: km, goalKm: me?.goalKm.map(Double.init), live: false)]
        let live = state.status == "RUNNING"
        for m in state.people where !m.me && (m.km != nil || m.goalKm != nil) {
            rows.append(TogetherRanV3(id: m.userId, name: m.name ?? "", me: false, km: m.km, goalKm: m.goalKm.map(Double.init), live: live))
        }
        return rows.count > 1 ? rows : []
    }

    /// 크루 보상 줄 · 한 문장(안드로이드 WalkScreen 의 crewBreakdown) — 서버가 정산하기 전에는 줄 없이 한 문장
    private func crewBreakdown(kind: TogetherResultKindV3) -> ([CrewRewardLineV3], String?) {
        guard kind == .crew, run.upload == .signed else { return ([], nil) }
        let party = model.together
        guard let outcome = party.crewResult else { return ([], party.resultPending ? nil : L("crew_result_not_crew")) }
        guard outcome.settled == true, let base = outcome.reward?.base, let total = outcome.reward?.total else {
            return ([], L("crew_reward_settle_later"))
        }
        var rows: [CrewRewardLineV3] = []
        if total > 0 {
            rows.append(CrewRewardLineV3(label: L("crew_reward_row_shoe"), value: String(format: "%.2f", base)))
            if outcome.bonus?.status == "CONFIRMED", let n = outcome.bonus?.count, n >= 2 {
                rows.append(CrewRewardLineV3(label: L("crew_reward_row_together", n), value: "+" + String(format: "%.2f", outcome.reward?.headcount ?? 0)))
            }
            if let level = outcome.reward?.level, level > 0 {
                rows.append(CrewRewardLineV3(label: L("crew_reward_row_level", outcome.xp?.levelBefore ?? 1), value: "+" + String(format: "%.2f", level)))
            }
        }
        // 함께 달린 사람은 친구가 올릴 때마다 더해진다(0120 — 출발 뒤 24시간) · 공용 체력이 바닥났다
        let sentence: String?
        if RunController.nowMs() - run.startedAt < 24 * 3_600_000 {
            sentence = L("crew_reward_more_coming")
        } else if (outcome.reason ?? "").contains("크루 체력을 다 썼습니다") {
            sentence = L("crew_reward_pool_out")
        } else {
            sentence = nil
        }
        return (rows, sentence)
    }
}
