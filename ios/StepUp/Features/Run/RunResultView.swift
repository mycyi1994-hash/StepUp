import MapKit
import StoreKit
import SwiftUI

/// 러닝 결과 3판 — 혼자 러닝(안드로이드 `RunV3Result` · `FreeResultV3`, WalkScreen.kt).
/// 머리(✕ · 러닝 결과 · ✓ 기록 저장됨 · ⋯) → 경로 지도 → 큰 거리 + 혼자 러닝 알약 → 시간 · 평균 페이스 · 걸음 → 알림 줄 → 보상 → 신은 신발 → 완료.
/// 보상은 서버가 답한 뒤에만 "받은 SUP" 금액(확인 전에는 "예상 보상" · 확인 중).
struct RunResultView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.requestReview) private var requestReview
    let run: SavedRun

    @State private var reviewAsked = false
    @State private var more = false
    @State private var deleteSheet = false
    @State private var deleting = false
    @State private var deleteFailed = false
    @State private var reasonSheet = false
    @State private var repairShoe: ServerSneaker?
    @State private var supPending = false
    @State private var shareOpen = false

    var body: some View {
        let shoe = model.shoes.sneakers.first { $0.id == run.sneakerId } ?? model.shoes.equipped
        let wornText = model.run.home.wornPercent.map { L("roots_run_worn_result", $0) } ?? L("run_shoe_worn_result")
        let track = RunTrack.decode(run.track)
        RunV3ResultContent(
            ui: RunV3ResultUi.solo(run, wornText: wornText),
            reward: RunV3Reward.of(run, status: RunRewardStatus.of(run, uploading: model.run.uploading, online: model.run.online,
                                                                    needsSignIn: model.run.needsSignIn)),
            shoe: shoe,
            shoeName: shoe.map { model.shoes.name($0) },
            shoePercent: nil,
            deleteFailed: deleteFailed,
            deleting: deleting,
            actions: RunV3ResultActions(
                onDone: { model.run.dismissResult() },
                onMore: { more = true },
                onReason: { reasonSheet = true },
                onHistory: { openRecords() },
                onRepair: repairAction(shoe),
                onRetryDelete: { delete() },
                onDeleteBack: { deleteFailed = false }
            ),
            map: { track.count >= 2 ? AnyView(RunResultRouteMap(track: track)) : nil }
        )
        .sheet(isPresented: $more) {
            RunV3ResultMoreSheet(
                onShare: { more = false; shareOpen = true },
                onRecords: { more = false; openRecords() },
                onDelete: { more = false; deleteSheet = true },
                onClose: { more = false }
            )
        }
        .sheet(isPresented: $deleteSheet) {
            RunDeleteSheet(subject: deleteSubject, busy: deleting, onDelete: { delete() }, onCancel: { deleteSheet = false })
                .interactiveDismissDisabled(deleting)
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
        .sheet(item: $repairShoe) { shoe in
            ShoeRepairSheet(shoe: shoe).environment(model)
        }
        .sheet(isPresented: $shareOpen) {
            RunShareSheet(run: run, shoe: shoe, shoeName: shoe.map { model.shoes.name($0) }, onDismiss: { shareOpen = false })
        }
        // 서버가 적립을 확인한 러닝 · 확인된 러닝 3번 이상 · 30일에 한 번(내 정보 묶음의 `ReviewRequest`)
        .onChange(of: run.upload, initial: true) { _, upload in
            askReview(upload)
            // 서버가 적립을 확인한 순간에만 sfx_sup_receive — 이 화면에서 "확인 전"을 본 뒤에만(안드로이드 WalkScreen)
            if upload == .signed {
                if supPending, (run.pointsAwarded ?? 0) > 0 { FeedbackCue.supReceive.play() }
                supPending = false
            } else if run.needsUpload {
                supPending = true
            }
        }
    }

    /// 고칠 내구도가 있거나 이 러닝에서 다 썼으면 "수리"(안드로이드 `repairable(it) || lastShoeWornOut`)
    private func repairAction(_ shoe: ServerSneaker?) -> (() -> Void)? {
        guard let shoe, shoe.durabilityNow < shoe.durabilityMax || run.shoeWornOut == true else { return nil }
        return { repairShoe = shoe }
    }

    private var deleteSubject: String {
        let date = Date(timeIntervalSince1970: TimeInterval(run.startedAt) / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L("date_month_day")
        let km = RunV3ResultUi.gpsKm(run).map { String(format: "%.2f", $0) } ?? "—"
        let minSec = L("run_min_sec", Int(run.elapsedSec / 60), Int(run.elapsedSec % 60))
        return L("run_delete_subject", formatter.string(from: date), km, minSec)
    }

    /// 안드로이드 결과의 삭제 — 이 폰의 기록만 지운다. 서버로 올리는 중이면 지우지 않는다(확인이 끝나지 않는다)
    private func delete() {
        deleting = true
        let outcome = model.run.deleteRun(startedAt: run.startedAt)
        deleting = false
        deleteSheet = false
        switch outcome {
        case .deleted, .missing:
            openRecords()
        case .uploading:
            deleteFailed = true
        }
    }

    private func openRecords() {
        model.run.dismissResult()
        LinkRouter.shared.open(.records)
    }

    private func askReview(_ upload: SavedRun.Upload) {
        guard !reviewAsked, upload == .signed else { return }
        reviewAsked = true
        Task {
            // 안드로이드 `ReviewAfterRun` — 축하 연출 뒤 2.5초, 이 계정의 러닝 수(서버가 확인한 이 러닝 포함)
            try? await Task.sleep(for: .seconds(2.5))
            guard ReviewRequest.shouldAskAfterRun(runs: model.run.myRuns.count, confirmed: true) else { return }
            ReviewRequest.markShown()
            requestReview()
        }
    }
}

/// 결과 화면 값(안드로이드 `RunV3ResultUi` — 혼자 러닝 몫)
struct RunV3ResultUi: Equatable {
    var title: String
    var pill: String?
    var distance: String
    var time: String
    var pace: String
    var steps: String?
    /// 과속 패널티 · 신발 다 씀 — 빨간 줄(글, 이름표)
    var alerts: [RunV3Alert] = []

    struct RunV3Alert: Equatable {
        var text: String
        var tag: String
    }

    /// 거리는 GPS 로 잰 거리만(안드로이드 `freeResultKm` — 걸음으로 셈한 거리로 채우지 않는다)
    static func gpsKm(_ run: SavedRun) -> Double? {
        let points = RunTrack.decode(run.track)
        guard points.count >= 2 else { return nil }
        var meters = 0.0
        for i in 1..<points.count { meters += haversineMeters(points[i - 1].geo, points[i].geo) }
        let km = meters / 1000
        return km > 0 ? km : nil
    }

    /// 안드로이드 `formatDuration` — 1시간 넘으면 H:MM:SS, 아니면 MM:SS
    static func duration(_ sec: Int64) -> String {
        let h = sec / 3600, m = (sec % 3600) / 60, s = sec % 60
        return h > 0 ? String(format: "%ld:%02ld:%02ld", h, m, s) : String(format: "%02ld:%02ld", m, s)
    }

    /// 안드로이드 `formatPacePrime` — 6′11″
    static func pacePrime(_ secPerKm: Int64) -> String {
        String(format: "%ld′%02ld″", secPerKm / 60, secPerKm % 60)
    }

    static func solo(_ run: SavedRun, wornText: String) -> RunV3ResultUi {
        let km = gpsKm(run)
        // 안드로이드 `freeAveragePaceSec` — 50m 넘게 · 시간이 있을 때만
        let pace: String = {
            guard let km, km >= 0.05, run.elapsedSec > 0 else { return "—" }
            return pacePrime(Int64(Double(run.elapsedSec) / km))
        }()
        var alerts: [RunV3Alert] = []
        if run.overspeedStopped { alerts.append(.init(text: L("run_overspeed_result"), tag: "run-result-overspeed")) }
        if run.shoeWornOut == true { alerts.append(.init(text: wornText, tag: "run-result-shoe-worn")) }
        return RunV3ResultUi(
            title: L("run_result_title"),
            pill: L("rv3_chip_solo"),
            distance: km.map { String(format: "%.2f", $0) } ?? "—",
            time: duration(run.elapsedSec),
            pace: pace,
            steps: run.countedSteps > 0 ? RunV3Reward.grouped(run.countedSteps) : nil,
            alerts: alerts
        )
    }
}

/// 보상 칸 값(안드로이드 `ResultReward` + `Settle`)
struct RunV3Reward: Equatable {
    enum Settle: Equatable { case done, pending, void, notPaid }

    var label: String
    var amount: String
    var settle: Settle
    var notes: [String] = []
    var reason: String? = nil
    var signIn = false

    static func grouped(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// 안드로이드 `rewardAmount` — 1 아래면 소수 2자리, 그 밖은 1자리로 내린다(`formatSupDown`)
    static func amount(_ value: Double) -> String {
        let digits = abs(value) < 1 ? 2 : 1
        let ledger = (value * 10_000).rounded() / 10_000
        let scale = pow(10.0, Double(digits))
        let down = (ledger * scale).rounded(.down) / scale
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        f.roundingMode = .down
        f.locale = Locale(identifier: "en_US_POSIX")
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: down)) ?? String(format: "%.\(digits)f", down)
    }

    /// 안드로이드 `voidReasonText` — 꾸민 위치 · 서버 까닭 · 기본 글
    static func voidText(_ run: SavedRun) -> String {
        if run.mockLocation { return L("finish_simulated") }
        if let raw = run.verdictReason, !raw.isEmpty,
           let kind = RunVerdictReason.kinds(raw).first(where: { $0 != .noRouteReward }) {
            return L(kind.stringKey)
        }
        return L("run_void_default")
    }

    /// 안드로이드 `finishRewardLines`
    static func of(_ run: SavedRun, status: RunRewardStatus) -> RunV3Reward {
        let reward = L("result_reward")
        let voided = run.localVerdict == .void || run.serverVerdict == "VOID"
        if voided {
            let text = voidText(run)
            return RunV3Reward(label: reward, amount: "0", settle: .void, notes: [text], reason: text)
        }
        switch status {
        case .confirmed(let points, _) where points > 0:
            return RunV3Reward(label: reward, amount: "+" + amount(points), settle: .done)
        case .confirmed:
            return RunV3Reward(label: reward, amount: "0", settle: .notPaid, notes: [L("finish_no_reward")])
        case .rejected:
            return RunV3Reward(label: reward, amount: "0", settle: .notPaid, notes: [L("finish_rejected")])
        case .voided:
            // 올릴 것이 없다(걸음 · 시간 0) — "정산 대기"로 영영 두지 않는다
            return RunV3Reward(label: reward, amount: "0", settle: .notPaid, notes: [L("finish_no_steps")])
        case .signIn:
            return RunV3Reward(label: L("result_estimated_reward"), amount: "", settle: .pending,
                               notes: [L("finish_sign_in_needed")], signIn: true)
        case .checking, .waiting:
            return RunV3Reward(label: L("result_estimated_reward"), amount: "", settle: .pending)
        }
    }
}

struct RunV3ResultActions {
    var onDone: () -> Void = {}
    var onMore: () -> Void = {}
    var onReason: () -> Void = {}
    var onHistory: () -> Void = {}
    var onRepair: (() -> Void)? = nil
    var onRetryDelete: () -> Void = {}
    var onDeleteBack: () -> Void = {}
}

/// 결과 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct RunV3ResultContent: View {
    let ui: RunV3ResultUi
    let reward: RunV3Reward?
    let shoe: ServerSneaker?
    let shoeName: String?
    let shoePercent: Int?
    var deleteFailed = false
    var deleting = false
    var actions = RunV3ResultActions()
    let map: () -> AnyView?

    @Environment(\.colorScheme) private var scheme

    private var accent: Color { scheme == .dark ? RunV3Colors.blueDark : RunV3Colors.blue }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                // 혼자 러닝은 아래 칸이 적다 — 지도를 더 크게(너비의 66%, 170 ~ 320)
                let mapHeight = min(320, max(170, (proxy.size.width) * 0.66))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if deleteFailed {
                            failureBanner
                            Spacer().frame(height: 12)
                        }
                        mapFrame.frame(height: mapHeight)
                        Spacer().frame(height: 12)
                        distanceRow
                        Spacer().frame(height: 10)
                        Rectangle().fill(StepUpColors.separator).frame(height: 1)
                        Spacer().frame(height: 14)
                        HStack(alignment: .top, spacing: 0) {
                            stat(L("stat_time"), ui.time, "run-result-time")
                            stat(L("run_label_pace"), ui.pace, "run-result-pace")
                            stat(L("stat_steps"), ui.steps ?? "—", "run-result-steps")
                        }
                        ForEach(ui.alerts, id: \.tag) { alert in alertLine(alert) }
                        if let reward {
                            sectionTitle(L("result_reward"))
                            RunV3RewardCard(reward: reward, accent: accent, onReason: actions.onReason, onHistory: actions.onHistory)
                        }
                        if let shoe {
                            Spacer().frame(height: 12)
                            RunShoeCardV3(shoe: shoe, name: shoeName ?? "", percent: shoePercent, onRepair: actions.onRepair)
                        }
                        Spacer().frame(height: 16)
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("run-result-scroll")
            }
            bottom
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 8)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .accessibilityIdentifier("run-result")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button(action: actions.onDone) {
                Image(systemName: "xmark").font(.system(size: 21, weight: .semibold)).foregroundStyle(StepUpColors.label)
                    .frame(width: 48, height: 48).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("common_close"))
            .accessibilityIdentifier("run-result-close")
            Text(ui.title).ktext(21, .black).foregroundStyle(StepUpColors.label).lineLimit(1)
                .padding(.leading, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("run-result-header")
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 19)).foregroundStyle(StepUpColors.success)
                Text(L("rv3_saved")).ktext(15, .bold).foregroundStyle(StepUpColors.success).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("run-result-saved")
            if !deleteFailed {
                Button(action: actions.onMore) {
                    Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(L("run_free_more"))
                .accessibilityIdentifier("run-result-more")
            }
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
                content.accessibilityIdentifier("run-result-map")
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "map").font(.system(size: 40)).foregroundStyle(RunTone.label)
                    Text(L("run_result_route_none")).runText(17, .bold).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                }
                .padding(20)
                .accessibilityIdentifier("run-result-no-route")
            }
        }
        .clipShape(shape)
        .stepUpRim(shape, .surface)
        .accessibilityIdentifier("run-result-map-frame")
    }

    private var distanceRow: some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ui.distance).runNumber(76).foregroundStyle(StepUpColors.label).lineLimit(1).fixedSize()
                    .accessibilityIdentifier("run-result-distance")
                Text("km").ktext(26, .medium).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let pill = ui.pill {
                Text(pill).ktext(15, .bold).foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(accent))
                    .accessibilityIdentifier("run-result-pill")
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

    private func alertLine(_ alert: RunV3ResultUi.RunV3Alert) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 18)).foregroundStyle(StepUpColors.live)
            Text(alert.text).ktext(14.5, .bold).foregroundStyle(StepUpColors.live)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.errorFill))
        .padding(.top, 12)
        .accessibilityIdentifier(alert.tag)
    }

    private var failureBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("run_delete_failed")).ktext(15, .bold).foregroundStyle(StepUpColors.live)
            Text(L("run_free_try_again")).ktext(14).foregroundStyle(StepUpColors.secondaryLabel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.errorFill))
        .accessibilityIdentifier("run-delete-failed")
    }

    @ViewBuilder private var bottom: some View {
        if deleteFailed {
            GeometryReader { p in
                HStack(spacing: 10) {
                    SecondaryButton(title: L("runflow_discard_back"), enabled: !deleting, action: actions.onDeleteBack)
                        .frame(width: (p.size.width - 10) * 0.42)
                        .accessibilityIdentifier("run-delete-back")
                    PrimaryButton(title: L("run_free_retry"), state: deleting ? .loading : .idle, action: actions.onRetryDelete)
                        .accessibilityIdentifier("run-delete-retry")
                }
            }
            .frame(height: StepUpMetrics.buttonHeight)
        } else {
            PrimaryButton(title: L("finish_done"), action: actions.onDone)
                .accessibilityIdentifier("run-result-done")
        }
    }
}

/// 보상 카드(안드로이드 `RewardCard` — 혼자 러닝은 줄 없이 "받은 SUP" 한 줄)
private struct RunV3RewardCard: View {
    let reward: RunV3Reward
    let accent: Color
    let onReason: () -> Void
    let onHistory: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(reward.settle == .done ? L("rv3_received") : reward.label).ktext(17, .bold).foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("run-result-reward-label")
                switch reward.settle {
                case .done:
                    Text(reward.amount).runNumber(34).foregroundStyle(accent).lineLimit(1)
                        .accessibilityIdentifier("run-result-reward")
                case .pending:
                    HStack(spacing: 8) {
                        if !reward.amount.isEmpty {
                            Text(reward.amount).runNumber(28).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                                .accessibilityIdentifier("run-result-reward")
                        }
                        chip(L("run_checking"), "run-result-settle-pending")
                    }
                case .void:
                    chip(L("run_reward_void"), "run-result-settle-void")
                case .notPaid:
                    chip(L("run_reward_not_paid"), "run-result-settle-rejected")
                }
            }
            .frame(minHeight: 70)
            let reasons: [String] = {
                switch reward.settle {
                case .pending: return reward.notes
                case .notPaid: return [reward.notes.first ?? L("run_reward_not_paid_note")]
                case .void: return [reward.reason ?? L("run_void_default")]
                case .done: return []
                }
            }()
            if !reasons.isEmpty || reward.settle == .void || reward.settle == .notPaid || reward.signIn {
                Rectangle().fill(StepUpColors.separator).frame(height: 1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(reasons.enumerated()), id: \.offset) { _, line in
                        Text(line).ktext(14).foregroundStyle(StepUpColors.secondaryLabel)
                            .padding(.vertical, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("run-result-reward-note")
                    }
                    switch reward.settle {
                    case .void: link(L("run_details_more"), onReason, "run-result-void-reason")
                    case .notPaid: link(L("run_reward_history"), onHistory, "run-result-history")
                    default: EmptyView()
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 18)
        .background(shape.fill(StepUpColors.card))
        .clipShape(shape)
        .stepUpRim(shape, .surface)
        .accessibilityIdentifier("run-result-reward-card")
    }

    private func chip(_ text: String, _ tag: String) -> some View {
        Text(text).stepUpText(StepUpType.smallButton).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(StepUpColors.fill))
            .accessibilityIdentifier(tag)
    }

    private func link(_ text: String, _ action: @escaping () -> Void, _ tag: String) -> some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(text).stepUpText(StepUpType.smallButton)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(StepUpColors.accentText)
            .frame(minHeight: 40)
            .padding(.horizontal, 2)
        }
        .padding(.top, 6)
        .accessibilityIdentifier(tag)
    }
}

/// ⋯ 시트 — 기록 공유 · 내 러닝 기록 보기 · 삭제(안드로이드 `RunSheet` 안 FreeRunButton 셋)
struct RunV3ResultMoreSheet: View {
    let onShare: () -> Void
    let onRecords: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onClose) {
            VStack(spacing: 10) {
                Button(action: onShare) {
                    sheetLabel(L("run_share_record"), icon: "square.and.arrow.up", fill: StepUpColors.fill, ink: StepUpColors.label)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-result-share")
                Button(action: onRecords) {
                    sheetLabel(L("run_open_records"), icon: nil, fill: StepUpColors.fill, ink: StepUpColors.label)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-result-records")
                Button(action: onDelete) {
                    sheetLabel(L("run_delete"), icon: nil, fill: RunTone.dangerText, ink: .white)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-result-delete")
            }
            .padding(.top, 30)
        }
        .fitSheet()
    }

    private func sheetLabel(_ title: String, icon: String?, fill: Color, ink: Color) -> some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).font(.system(size: 18, weight: .semibold)) }
            Text(title).stepUpText(StepUpType.button).lineLimit(1)
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
        .background(Capsule().fill(fill))
        .contentShape(Capsule())
    }
}

/// 이 기록을 삭제할까요?(안드로이드 `DeleteSheetContent`) — 기록 삭제(빨강) · 취소
struct RunDeleteSheet: View {
    let subject: String
    let busy: Bool
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        RunSheetPanel(onClose: nil) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("run_delete_title")).runText(20, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                Text(subject).runText(16, .bold).foregroundStyle(RunTone.text)
                Text(L("run_delete_body")).runText(14, .medium, height: 1.5).foregroundStyle(RunTone.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 20)
            Button(action: onDelete) {
                Group {
                    if busy { ProgressView().tint(.white) } else { Text(L("run_delete_confirm")).stepUpText(StepUpType.button) }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                .background(Capsule().fill(RunTone.dangerText))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScale())
            .disabled(busy)
            .accessibilityIdentifier("run-delete-confirm")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_cancel"), enabled: !busy, action: onCancel)
                .accessibilityIdentifier("run-delete-cancel")
        }
        .fitSheet()
    }
}

/// 지난 러닝 경로(안드로이드 `LiveRouteMap(markers = Pin)` — 길 0xFF2F6BFF · 흰 테두리, 출발 점 · 끝 화살표)
struct RunResultRouteMap: View {
    let track: [TrackPoint]

    private static let route = Color(argb: 0xFF2F6BFF)

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: [.zoom, .pan]) {
            MapPolyline(coordinates: track.map(\.geo.coordinate))
                .stroke(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            MapPolyline(coordinates: track.map(\.geo.coordinate))
                .stroke(Self.route, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
            if let first = track.first {
                Annotation("", coordinate: first.geo.coordinate) {
                    Circle().fill(Color(argb: 0xFF1B2440)).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Self.route, lineWidth: 4))
                }
            }
            if let last = track.last {
                Annotation("", coordinate: last.geo.coordinate) {
                    ZStack {
                        Circle().fill(Self.route).frame(width: 30, height: 30).overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                        Image(systemName: "location.north.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            .rotationEffect(.degrees(-45))
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }
}

extension View {
    /// 내용 높이만큼 올라오는 시트(안드로이드 `RunSheet`) — 면 RunTone.sheet · 위 모서리 28 · 시스템 손잡이 없음
    func fitSheet() -> some View { modifier(FitSheet()) }
}

private struct FitSheet: ViewModifier {
    @State private var height: CGFloat = 320

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { height = proxy.size.height }
                    .onChange(of: proxy.size.height) { _, h in height = h }
            })
            .presentationDetents([.height(height)])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(RunTone.sheetRadius)
            .presentationBackground(RunTone.sheet)
    }
}

/// 보상 칸 — 서버 답(signed · rejected)이 있을 때만 금액 · "적립 완료". 결과 화면 · 기록 상세가 함께 쓴다
struct RunRewardCard: View {
    @Environment(AppModel.self) private var model
    let run: SavedRun

    var body: some View {
        reward
    }

    private var status: RunRewardStatus {
        RunRewardStatus.of(run, uploading: model.run.uploading, online: model.run.online, needsSignIn: model.run.needsSignIn)
    }

    @ViewBuilder private var reward: some View {
        switch status {
        case .confirmed(let points, let reasons):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_done"))
                    .stepUpText(StepUpType.caption)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                Text(L("dr_tick_goal", SupText.earned(points)))
                    .stepUpText(StepUpType.numberRow)
                    .foregroundStyle(StepUpColors.label)
                reasonLine(reasons, zero: points <= 0)
            }
        case .rejected(let reasons):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_rejected"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                reasonLine(reasons, zero: true)
            }
        case .voided(let mock):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("result_settle_void"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
                Text(mock ? L("run_reason_mock") : L("run_reason_none"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
            }
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                Text(L("run_checking"))
                    .stepUpText(StepUpType.rowTitle)
                    .foregroundStyle(StepUpColors.label)
            }
        case .waiting:
            Text(L("result_settle_pending"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
        case .signIn:
            Text(L("onb_login_again_title"))
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
        }
    }

    @ViewBuilder private func reasonLine(_ kinds: [RunVerdictReason.Kind], zero: Bool) -> some View {
        let sentences = kinds.map { L($0.stringKey) }.joined(separator: " ")
        if zero {
            Text(sentences.isEmpty ? L("run_reason_none") : L("run_reason_zero", sentences))
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
        } else if !sentences.isEmpty {
            Text(sentences)
                .stepUpText(StepUpType.rowSubtitle)
                .foregroundStyle(StepUpColors.secondaryLabel)
        }
    }

}

/// 결과 화면의 보상 칸 — 서버 답(signed · rejected)이 있을 때만 금액 · "적립 완료"
enum RunRewardStatus: Equatable {
    case confirmed(points: Double, reasons: [RunVerdictReason.Kind])
    case rejected(reasons: [RunVerdictReason.Kind])
    /// 폰이 무효로 보아 서버로 보내지 않는 러닝
    case voided(mock: Bool)
    case checking
    /// 끊겨 나중에 보낸다
    case waiting
    case signIn

    static func of(_ run: SavedRun, uploading: Bool, online: Bool, needsSignIn: Bool) -> RunRewardStatus {
        switch run.upload {
        case .signed:
            let points = run.pointsAwarded ?? 0
            return .confirmed(points: points, reasons: RunVerdictReason.signedNote(points: points, verdictReason: run.verdictReason ?? "")?.kinds ?? [])
        case .rejected:
            return .rejected(reasons: RunVerdictReason.rejectedNote(uploadError: run.uploadError).kinds)
        case .pending, .failed:
            if !run.needsUpload { return .voided(mock: run.mockLocation) }
            if needsSignIn { return .signIn }
            if uploading { return .checking }
            if !online || run.upload == .failed { return .waiting }
            return .checking
        }
    }
}

/// 받은 SUP 글 — 서버 소수 4자리로 맞춘 뒤 소수 1자리로 내린다(안드로이드 `formatSupDown` — 올려 보이지 않는다)
enum SupText {
    static func earned(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let ledger = (value * 10_000).rounded() / 10_000
        let down = (ledger * 10).rounded(.down) / 10
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        formatter.roundingMode = .down
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: down)) ?? String(format: "%.1f", down)
    }
}

/// 러닝 공유(안드로이드 `RunShareSheet` — 13차 S-403 ~ S-405) — 카드 셋: 지도(달린 길) · 기록(파란 면) · 신발(신은 신발)
struct RunShareSheet: View {
    let run: SavedRun
    let shoe: ServerSneaker?
    let shoeName: String?
    let onDismiss: () -> Void

    var body: some View {
        let km = RunV3ResultUi.gpsKm(run)
        let distance = km.map { String(format: "%.2f", $0) } ?? "—"
        let time = RunV3ResultUi.duration(run.elapsedSec)
        let pace: String = {
            guard let km, km >= 0.05, run.elapsedSec > 0 else { return "—" }
            return RunV3ResultUi.pacePrime(Int64(Double(run.elapsedSec) / km)) + "/km"
        }()
        let started = Date(timeIntervalSince1970: TimeInterval(run.startedAt) / 1000)
        let date = RecordText.format(started, key: "share_run_date_pattern")
        let hour = RecordPeriod.calendar.component(.hour, from: started)
        let part = L(hour >= 5 && hour <= 10 ? "share_daypart_morning" : hour >= 11 && hour <= 16 ? "share_daypart_day"
                     : hour >= 17 && hour <= 21 ? "share_daypart_evening" : "share_daypart_night")
        let title = L("share_run_title", date, part)
        let track = RunTrack.decode(run.track).map(\.geo)
        let face: ShareCards.ShoeFace? = shoe.map { s in
            ShareCards.ShoeFace(art: BundleImage.visible(ShoeArt.imageName(modelId: s.modelId, faction: s.faction, rarity: s.rarity, variant: s.variant)),
                                tier: L(s.rarity.nameKey), number: String(format: "No. %04lld", s.mintNumber),
                                name: shoeName ?? "", rim: s.rarity.v12Rim)
        }
        let steps = RunV3Reward.grouped(run.countedSteps)
        var options: [ShareCardOption] = []
        if track.count >= 2 {
            options.append(ShareCardOption(key: "map", label: L("share_chip_map")) {
                ShareCards.runMap(track: track, km: distance, time: time, pace: pace, footer: date)
            })
        }
        var stats = [ShareCards.Stat(label: L("share_card_time"), value: time), ShareCards.Stat(label: L("run_label_pace"), value: pace),
                     ShareCards.Stat(label: L("share_card_steps"), value: steps)]
        if let face { stats.append(ShareCards.Stat(label: L("share_card_shoe"), value: face.name)) }
        options.append(ShareCardOption(key: "record", label: L("share_chip_record")) {
            ShareCards.runRecord(title: title, km: distance, stats: stats)
        })
        if let face {
            let line = L("share_run_with_shoe", RunShareSheet.withParticle(face.name, "과", "와"))
            options.append(ShareCardOption(key: "shoe", label: L("share_chip_shoe")) {
                ShareCards.runShoe(shoe: face, line: line, km: distance, time: time, pace: pace)
            })
        }
        return StepUpShareSheet(options: options, text: L("share_run_text", distance, time), onDismiss: onDismiss)
    }

    /// 한국어 조사(안드로이드 `withParticle`) — 받침이 있으면 [withFinal]
    static func withParticle(_ word: String, _ withFinal: String, _ without: String) -> String {
        guard Locale.current.language.languageCode?.identifier == "ko" else { return word }
        guard let last = word.trimmingCharacters(in: .whitespaces).unicodeScalars.last,
              (0xAC00...0xD7A3).contains(last.value) else { return word + without }
        return word + ((last.value - 0xAC00) % 28 != 0 ? withFinal : without)
    }
}
