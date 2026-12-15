import SwiftUI
import UIKit

/// 달리는 중(안드로이드 `RunV3Live` 혼자 러닝 — 2026-12-01 run-01 ~ 04, 네 모드가 같은 틀):
/// 지도 카드(모드 칩 · 러닝 정보 · 잠금 · 띠 카드 / 크게 보기) → 기록 카드(시간 · 거리 · 평균 페이스, 파랑 빗금) →
/// 트랙 카드(스댕이 · km 표지판, 멈추면 방석 스댕이) → 신발 카드 → 일시정지 알약 + 1초 길게 눌러 끝내기. 잠그면 잠금 화면.
struct RunningView: View {
    @Environment(AppModel.self) private var model
    let engine: RunEngine
    let now: Int64

    @State private var showDetails = false
    @State private var goalEdit: Double?
    @State private var fullMap = false
    @State private var discardAsk = false
    @State private var hubOpen = false
    /// 모임 러닝 — 마칠까요 창 · 도착(안드로이드 `confirmStop` · `arrivedFor`) · 크루 체력(`crew_run_today` 의 오늘 크루 체력)
    @State private var finishAsk = false
    /// 함께 달리는 사람(트랙 카드 — 안드로이드 `togetherSheet`)
    @State private var togetherShown = false
    @State private var arrivedFor: Int64 = 0
    @State private var crewPool: CrewPoolRow?

    var body: some View {
        Group {
            if let mode = classicMode {
                RunClassicRunningView(engine: engine, now: now, mode: mode, onOpenCourses: openHub)
            } else {
                freeBody
            }
        }
        // 러닝 코스(안드로이드 `Routes.COURSES`) — 러닝 정보의 "코스 고르기 / 코스 보기"
        .fullScreenCover(isPresented: $hubOpen) {
            RunCourseHubView(onBack: { hubOpen = false }, onRunCourse: { hubOpen = false })
                .environment(model)
        }
    }

    /// 자유 러닝이 아닌 러닝 — 고른 코스가 있으면 코스 러닝, "코스 만들기"로 녹화 중이면 녹화 러닝(안드로이드 `courseRun` · `recordingCourse`).
    /// 크루 · 번개 러닝은 코스 러닝이 아니다
    private var classicMode: RunClassicMode? {
        guard model.run.group == nil else { return nil }
        let courses = model.run.courses
        if courses.recording { return .record }
        if let course = courses.selected, course.hasTrack { return .course(course) }
        return nil
    }

    private func openHub() {
        // 시트가 내려간 뒤에 덮는다(한 번에 둘을 띄우지 않게)
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            hubOpen = true
        }
    }

    @ViewBuilder private var freeBody: some View {
        let seconds = engine.elapsedSec(now: now)
        let distance = String(format: "%.2f", engine.liveKm)
        Group {
            if fullMap {
                RunFullMapView(distance: distance, time: RunV3ResultUi.duration(seconds), paused: engine.paused,
                               onClose: { fullMap = false }) {
                    RunLiveMap(track: engine.track, here: engine.here, others: peers, group: model.run.group != nil)
                }
            } else if let arrival = arrivalShown(seconds: seconds) {
                arrival
            } else {
                RunLiveSoloContent(
                    time: RunClockText.text(seconds: seconds),
                    distance: distance,
                    pace: RunPace.text(secPerKm: RunPace.secPerKm(seconds: seconds, meters: engine.liveKm * 1000)),
                    km: engine.liveKm,
                    paused: engine.paused,
                    band: band,
                    shoe: model.shoes.equipped,
                    shoeName: model.shoes.equipped.map { model.shoes.name($0) },
                    shoePercent: engine.shoePercent(now: now),
                    onPrimary: { if engine.paused { model.run.resume() } else { model.run.pause() } },
                    onStop: { if groupUi == nil { model.run.stop() } else { askFinish() } },
                    onBandAction: bandAction,
                    onDetails: { showDetails = true },
                    onExpandMap: { fullMap = true },
                    group: groupUi,
                    holdToStop: groupUi == nil,
                    onTrack: togetherReady ? { togetherShown = true } : nil,
                    map: { RunLiveMap(track: engine.track, here: engine.here, others: peers, group: model.run.group != nil) }
                )
            }
        }
        .sheet(isPresented: $showDetails) {
            RunDetailsSheet(
                ui: detailsUi(seconds: seconds),
                canDiscard: engine.paused,
                onEditGoal: {
                    showDetails = false
                    // 목표 수정은 멈춘 뒤에(E02) — 적용 · 취소 뒤에도 멈춘 채로 둔다
                    if !engine.paused { model.run.pause() }
                    goalEdit = model.run.goalKm
                },
                onDiscard: { showDetails = false; discardAsk = true },
                onClose: { showDetails = false },
                onCourse: { showDetails = false; openHub() }
            )
        }
        .sheet(isPresented: Binding(get: { goalEdit != nil }, set: { if !$0 { goalEdit = nil } })) {
            if let km = goalEdit {
                RunGoalEditSheet(
                    km: km,
                    onMinus: { goalEdit = max(1.0, km - 0.5) },
                    onPlus: { goalEdit = min(42.0, km + 0.5) },
                    onApply: { model.run.goalKm = km; goalEdit = nil },
                    onCancel: { goalEdit = nil }
                )
            }
        }
        .sheet(isPresented: $finishAsk) { finishSheet(seconds: seconds) }
        .sheet(isPresented: Binding(get: { togetherShown && togetherReady }, set: { togetherShown = $0 })) {
            RunTogetherSheet(members: model.together.state?.people ?? [], myKm: engine.liveKm, myPaused: engine.paused,
                             myShare: model.together.myShare, onShare: { model.together.setMyShare($0) },
                             onClose: { togetherShown = false })
        }
        .onChange(of: arrivalReached, initial: true) { _, reached in
            // 도착 — 한 번 멈추고 도착 화면(저장은 "결과 보기"가 한다)
            guard reached, !engine.paused, arrivedFor != engine.startedAt else { return }
            arrivedFor = engine.startedAt
            model.run.pause()
            SoundPlayer.shared.run(.finish)
        }
        .task(id: crewPoolKey) { await pollCrewPool() }
        .sheet(isPresented: $discardAsk) {
            RunDiscardSheet(time: RunV3ResultUi.duration(seconds), distance: engine.gpsKm > 0 ? String(format: "%.2f", engine.gpsKm) : nil,
                            onDiscard: { discardAsk = false; model.run.discard() },
                            onCancel: { discardAsk = false })
        }
    }

    // MARK: 모임 러닝(번개 · 크루 — 안드로이드 `runV3Prep`)

    private var groupLinked: Bool {
        guard let group = model.run.group else { return false }
        let party = model.together
        return RunV3GroupPrep.linked(group: group, phaseRunning: party.phase == .running, partyId: party.partyId, state: party.state)
    }

    /// 함께 달리는 사람 창 — 방과 이어져 있고 나 말고 한 사람이라도 있을 때(안드로이드 `onTrack`)
    private var togetherReady: Bool {
        groupLinked && (model.together.state?.people ?? []).contains(where: { !$0.me })
    }

    private var groupUi: RunV3GroupUi? {
        guard let group = model.run.group else { return nil }
        return RunV3GroupPrep.ui(group: group, linked: groupLinked, state: model.together.state,
                                 myKm: myKm, runGoalKm: model.run.goalKm, pool: crewPool)
    }

    /// 거리 — 위치가 꺼져 있고 잡힌 적이 없으면 모른다(안드로이드 `timeOnly`)
    private var myKm: Double? {
        if model.run.locationIssue == .off && engine.track.isEmpty { return nil }
        return engine.liveKm
    }

    private var peers: [RunMapPeer] {
        RunV3GroupPrep.peers(linked: groupLinked, state: model.together.state)
    }

    private var arrivalGoal: Double? {
        guard let ui = groupUi else { return nil }
        return RunV3GroupPrep.arrivalGoal(mode: ui.mode, state: model.together.state)
    }

    private var arrivalReached: Bool {
        guard let goal = arrivalGoal, let km = myKm else { return false }
        return km >= goal
    }

    private func arrivalShown(seconds: Int64) -> RunV3ArrivalContent? {
        guard let ui = groupUi, let goal = arrivalGoal, engine.paused, arrivedFor == engine.startedAt else { return nil }
        let title = ui.mode == .flash ? L("rv3_arrived_title", RunV3Text.kmShort(goal)) : L("rv3_course_done")
        let others: [RunV3Runner] = ui.mode == .crewMeet
            ? (model.together.state?.people ?? []).filter { !$0.me }.map { RunV3Runner(id: $0.userId, name: $0.name ?? "", km: $0.km) }
            : []
        return RunV3ArrivalContent(mode: ui.mode, crewName: ui.crewName, crewModeKnown: ui.crewModeKnown, goalKm: goal, title: title,
                                   time: RunClockText.text(seconds: seconds), pace: groupPace(seconds: seconds), others: others,
                                   onResult: { model.run.stop() })
    }

    private func groupPace(seconds: Int64) -> String {
        RunPace.text(secPerKm: RunPace.secPerKm(seconds: seconds, meters: engine.liveKm * 1000))
    }

    /// 모임 러닝의 정지 — 멈추고 마칠지 묻는다(안드로이드 `askEnd`)
    private func askFinish() {
        if !engine.paused { model.run.pause() }
        finishAsk = true
    }

    @ViewBuilder private func finishSheet(seconds: Int64) -> some View {
        let distance = myKm.map { String(format: "%.2f", $0) } ?? "—"
        let save = { finishAsk = false; model.run.stop() }
        let resume = { finishAsk = false; model.run.resume() }
        if model.run.group?.kind == .crew {
            RunCrewFinishSheet(end: crewEnd, distance: distance, time: RunClockText.text(seconds: seconds), pace: groupPace(seconds: seconds),
                               onSave: save, onContinue: resume)
        } else {
            RunFinishSheet(time: RunClassicText.minSec(seconds), km: distance, onSave: save, onContinue: resume, onDiscard: nil,
                           titleKey: "run_crew_finish_title", noteKey: "run_crew_finish_note", saveKey: "run_crew_finish_save")
        }
    }

    /// 진행자 · 참가자 · 혼자(안드로이드 `crewEnd`)
    private var crewEnd: RunCrewFinishSheet.End {
        guard groupLinked, let state = model.together.state, state.people.contains(where: { !$0.me }) else { return .alone }
        return state.iAmHost ? .host : .member
    }

    private var crewPoolKey: String {
        guard let group = model.run.group, group.kind == .crew else { return "" }
        return group.crewId
    }

    /// 크루 체력 — 달리는 동안 15초마다 오늘 크루 체력(읽기만, 박동은 함께 뛰기 묶음이 보낸다)
    private func pollCrewPool() async {
        let crewId = crewPoolKey
        guard !crewId.isEmpty else { crewPool = nil; return }
        while !Task.isCancelled {
            if let today = try? await model.together.server.crewRunToday(crewId) { crewPool = today.pool }
            try? await Task.sleep(for: .seconds(15))
        }
    }

    /// 안드로이드 러닝 정보(자유 러닝) — 거리는 GPS 만, 보상 칸 없음, 측정 까닭만
    private func detailsUi(seconds: Int64) -> RunDetailsUi {
        let goal = model.run.goalKm
        let km = engine.gpsKm
        var reasons: [String] = []
        if engine.flaggedSegments > 0 { reasons.append(L("run_flagged_body", engine.flaggedSegments)) }
        return RunDetailsUi(
            time: RunV3ResultUi.duration(seconds),
            km: km > 0 ? String(format: "%.2f", km) : "—",
            goalKm: goal,
            goalFraction: goal > 0 ? min(1, max(0, km / goal)) : 0,
            speed: speedKmh().map { String(format: "%.1f", $0) } ?? "—",
            durability: engine.shoePercent(now: now).map(String.init) ?? "—",
            reasons: reasons
        )
    }

    /// 안드로이드 `freeSpeedKmh` · `currentSpeedKmh` — 마지막 점과 그 앞 20초 안의 점들로
    private func speedKmh() -> Double? {
        if model.run.locationIssue == .off { return nil }
        if engine.paused { return 0 }
        if engine.gpsLost(now: now) { return nil }
        let track = engine.track
        guard let last = track.last else { return nil }
        if now - last.at > 20_000 && now - engine.lastMoveAt > 10_000 { return 0 }
        if now - last.at > 60_000 || track.count < 2 { return nil }
        var first = track.count - 2
        while first > 0 && track[first - 1].at >= last.at - 20_000 { first -= 1 }
        if last.at - track[first].at > 60_000 { return nil }
        var meters = 0.0
        for i in first..<(track.count - 1) { meters += haversineMeters(track[i].geo, track[i + 1].geo) }
        let sec = Double(last.at - track[first].at) / 1000
        return sec > 0 ? meters / sec * 3.6 : nil
    }

    /// 띠 하나 — 지금 할 수 있는 일 · 러닝이 멈추는 일부터(안드로이드 `v3Band` 차례)
    private var band: RunV3Band? {
        if let alone = aloneText {
            return RunV3Band(icon: "flag", title: L("rv3_alone_title"), body: L("rv3_alone_left", alone), highlight: alone,
                             tone: .violet, tag: "run-crew-alone")
        }
        if let streak = engine.liveOverspeed(now: now) {
            let left = RunOverspeed.secondsLeft(streak, now: now)
            return RunV3Band(icon: "speedometer", title: L("rv3_overspeed_title"), body: L("rv3_overspeed_left", left), highlight: "\(left)",
                             tone: .orange, tag: "run-overspeed")
        }
        if model.run.locationIssue == .off {
            return RunV3Band(icon: "location.slash", title: L("run_free_location_off"), action: L("run_free_settings"), tone: .red, tag: "run-location-off")
        }
        if !engine.paused && engine.isStill(now: now) {
            return RunV3Band(icon: "clock", title: L("run_still_title"), action: L("run_pause"), tag: "run-still")
        }
        if model.run.group != nil, model.together.offline {
            return RunV3Band(icon: "wifi.slash", title: L("run_crew_offline_band"), action: L("run_crew_reconnect_again"), tag: "run-crew-offline")
        }
        if model.run.group?.kind == .crew, !groupLinked {
            return RunV3Band(icon: "link", title: L("run_crew_detached_band"), tag: "run-crew-detached")
        }
        if engine.gpsLost(now: now) {
            return RunV3Band(icon: "scope", title: L("rv3_gps_weak_title"), body: L("rv3_gps_weak_body"), tag: "run-gps-weak")
        }
        if model.run.locationIssue == .approximate {
            return RunV3Band(icon: "scope", title: L("run_gps_approx"), action: L("run_free_settings"), tag: "run-location-approx")
        }
        if let ui = groupUi, ui.poolEmpty, !engine.paused {
            return RunV3Band(icon: "heart", title: L("rv3_pool_empty_title"), body: L("rv3_pool_empty_body"), tone: .violet,
                             tag: "run-crew-pool-empty")
        }
        if engine.shoeWornOut(now: now) {
            let body = model.run.home.wornPercent.map { L("rv3_worn_body_some", $0) } ?? L("rv3_worn_body_none")
            return RunV3Band(icon: "shoe", title: L("rv3_worn_title"), body: body, tone: .red, tag: "run-shoe-worn")
        }
        return nil
    }

    /// 혼자 남은 크루 러닝이 끝나기까지 "m:ss"(안드로이드 `crewAloneLeft`)
    private var aloneText: String? {
        guard model.run.group?.kind == .crew, let until = model.together.aloneUntil else { return nil }
        let left = max(0, Int((until - now + 999) / 1000))
        return String(format: "%d:%02d", left / 60, left % 60)
    }

    private func bandAction() {
        if band?.tag == "run-crew-offline" {
            Task { await model.together.refresh() }
        } else if band?.tag == "run-still" {
            model.run.pause()
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

struct RunV3Band {
    enum Tone { case orange, red, violet, gray }
    var icon: String
    var title: String
    var body: String?
    var highlight: String?
    var action: String?
    var tone: Tone = .gray
    var tag: String
}

enum RunV3Colors {
    static let blue = Color(argb: 0xFF2A55E6)
    static let blueDark = Color(argb: 0xFF3A6CF5)
    static let pausedLight = Color(argb: 0xFF5D6886)
    static let pausedDark = Color(argb: 0xFF2C3550)
    static let stop = Color(argb: 0xFFE5484D)
    static let stopSoft = Color(argb: 0xFFF4A3A5)
    static let flag = Color(argb: 0xFFFFC93C)
    static let orange = Color(argb: 0xFFF2711C)
    static let violet = Color(argb: 0xFF7B5CFF)
    static let green = Color(argb: 0xFF17A974)
    static let amber = Color(argb: 0xFFF0A020)
}

/// 혼자 러닝 달리는 중 그림(상태 없음 — 화면 캡처가 견본 값으로 그린다)
struct RunLiveSoloContent<Map: View>: View {
    let time: String
    let distance: String
    let pace: String
    let km: Double?
    let paused: Bool
    let band: RunV3Band?
    let shoe: ServerSneaker?
    let shoeName: String?
    let shoePercent: Int?
    var onPrimary: () -> Void = {}
    var onStop: () -> Void = {}
    var onBandAction: () -> Void = {}
    /// 러닝 정보(⋯) · 지도 크게 보기 — 안드로이드 `onDetails` · `onExpandMap`
    var onDetails: (() -> Void)? = nil
    var onExpandMap: (() -> Void)? = nil
    /// 화면 캡처 — 정지를 누르고 있는 모습(안드로이드 R5)
    var previewHolding = false
    /// 번개 · 크루 러닝(안드로이드 `RunV3Ui` 의 모드 · 트랙 · 크루 체력) — nil 이면 혼자 러닝
    var group: RunV3GroupUi? = nil
    /// 혼자 러닝은 1초 길게 눌러 끝낸다 — 모임 러닝은 누르면 마칠지 묻는다(onStop 이 창을 연다)
    var holdToStop = true
    /// 트랙 카드를 누르면 함께 달리는 사람(안드로이드 `onTrack`)
    var onTrack: (() -> Void)? = nil
    @ViewBuilder let map: () -> Map

    @State private var locked = false
    @State private var tip: String?
    @Environment(\.colorScheme) private var scheme

    private var mode: RunV3Mode { group?.mode ?? .solo }
    private var accent: Color { RunV3Colors.accent(mode, dark: scheme == .dark) }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                mapCard
                    .layoutPriority(1.45)
                Spacer().frame(height: 12)
                statCard
                Spacer().frame(height: 12)
                trackCard.frame(minHeight: 168).layoutPriority(1)
                if mode == .solo, let shoe {
                    Spacer().frame(height: 10)
                    RunShoeCardV3(shoe: shoe, name: shoeName ?? "", percent: shoePercent)
                }
                Spacer().frame(height: 14)
                RunControlsV3(paused: paused, onPrimary: onPrimary, onStop: onStop, onHint: { tip = L("run_hold_tip") }, holding: previewHolding,
                              holdToStop: holdToStop)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(StepUpColors.background.ignoresSafeArea())
            .accessibilityIdentifier("run-live")
            if let tip {
                Text(tip).ktext(14, .semibold).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(.bottom, 92).padding(.horizontal, 24)
                    .accessibilityIdentifier("run-hold-tip")
            }
            if locked {
                RunV3Lock(time: time, distance: distance, pace: pace, paused: paused, accent: accent,
                          mode: mode, crewName: group?.crewName ?? "", goal: group?.lockGoal,
                          onPrimary: onPrimary, onUnlock: { locked = false })
            }
        }
        .task(id: tip) {
            guard tip != nil else { return }
            try? await Task.sleep(for: .seconds(2.2))
            tip = nil
        }
    }

    private var surface: Color { scheme == .dark ? Color(argb: 0xF00E1626) : Color.white.opacity(0.96) }

    private var mapCard: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        return ZStack(alignment: .topLeading) {
            StepUpColors.mapBackground
            map().accessibilityIdentifier("run-live-map")
            RunV3ModeChip(mode: mode, crewName: group?.crewName ?? "", crewModeKnown: group?.crewModeKnown ?? true, paused: paused)
                .padding(12)
                .padding(.trailing, onDetails != nil ? 104 : 52)
            HStack(spacing: 8) {
                Spacer()
                if let onDetails {
                    mapCircle("ellipsis", L("run_details"), "run-details-open", onDetails)
                }
                mapCircle("lock", L("run_lock"), "run-lock") { locked = true }
            }
            .padding(12)
            if let band {
                VStack { Spacer(); BandCardV3(band: band, onAction: onBandAction).padding(12) }
            } else if let onExpandMap {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        mapCircle("arrow.up.left.and.arrow.down.right", L("run_map_expand"), "run-map-expand", onExpandMap)
                    }
                }
                .padding(12)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity)
        .clipShape(shape)
        .stepUpRim(shape, .surface)
    }

    private func mapCircle(_ icon: String, _ label: String, _ tag: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(StepUpColors.label)
                .frame(width: 44, height: 44).background(Circle().fill(surface)).stepUpRim(Circle(), .surface)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
        .accessibilityIdentifier(tag)
    }

    private var statCard: some View {
        let face = paused ? (scheme == .dark ? RunV3Colors.pausedDark : RunV3Colors.pausedLight) : accent
        let label: (String) -> Text = { Text($0).font(StepUpFont.sans(13.5, .semibold)) }
        // 2026-12-09 테스터 "시간과 거리 숫자가 붙거나 겹친다" — 시간이 길어지면(1:02:33) 한 줄의 거리 · 페이스 칸을 덮었다.
        // 시간은 윗줄 혼자, 거리 · 페이스는 아랫줄 반반(가운데 옅은 선), 숫자 사이는 조금 띄운다(안드로이드 RunV3.kt StatCard)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                label(L("stat_time")).foregroundStyle(.white.opacity(0.85))
                if paused {
                    label(L("run_pause")).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.2)))
                        .accessibilityIdentifier("run-paused-band")
                }
            }
            Text(time).font(StepUpFont.number(56)).tracking(56 * 0.02).foregroundStyle(.white).lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("run-hero-value")
            Spacer().frame(height: 6)
            Rectangle().fill(.white.opacity(0.22)).frame(height: 1)
            Spacer().frame(height: 8)
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    label(L("run_label_distance")).foregroundStyle(.white.opacity(0.85))
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(distance).font(StepUpFont.number(36)).tracking(36 * 0.02).foregroundStyle(.white).lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .accessibilityIdentifier("run-distance-value")
                        Text(verbatim: "km").font(StepUpFont.sans(15, .semibold)).foregroundStyle(.white.opacity(0.9))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle().fill(.white.opacity(0.22)).frame(width: 1).frame(maxHeight: .infinity).padding(.horizontal, 12)
                VStack(alignment: .leading, spacing: 0) {
                    label(L("run_label_pace")).foregroundStyle(.white.opacity(0.85))
                    Text(pace).font(StepUpFont.number(36)).tracking(36 * 0.02).foregroundStyle(.white).lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityIdentifier("run-pace-value")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background {
            RoundedRectangle(cornerRadius: 24).fill(face).overlay {
                if !paused {
                    RunV3CardPattern(mode: mode)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
        }
        .accessibilityElement(children: .combine)
    }

    private var trackCard: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        let dark = scheme == .dark
        return ZStack {
            (dark ? Color(argb: 0xFF17204A) : Color(argb: 0xFF8EC5F5))
            if paused {
                Color(argb: 0xFFFCE7D2)
                BundleArt(name: "pup_soon_cushion", mode: .fill).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing).clipped()
                if dark { Color.black.opacity(0.28) }
            } else {
                PupCrop(name: dark ? "home_pup_night" : "home_pup_track",
                        src: dark ? CGRect(x: 0, y: 40, width: 941, height: 600) : CGRect(x: 0, y: 1225, width: 941, height: 447))
                    .scaledToFill()
                trackBody
            }
            if let pool = group?.pool {
                RunV3PoolChip(fraction: pool, empty: group?.poolEmpty ?? false)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { onTrack?() }
        .accessibilityIdentifier("run-track")
    }

    @ViewBuilder private var trackBody: some View {
        switch group?.track ?? .signposts(km: km) {
        case let .goals(runners, ownGoals, shared):
            RunV3GoalsTrack(runners: runners, ownGoals: ownGoals, sharedGoalKm: shared, accent: accent)
        case let .pack(count, packKm, course, others):
            RunV3PackTrack(count: count, km: packKm, courseKm: course, others: others, accent: accent)
        case let .signposts(signKm):
            SignpostTrack(km: signKm, accent: accent)
        }
    }
}

/// 혼자 러닝 트랙 — 지난 km 표지판 셋 · 끝 깃발 · 내 스댕이 얼굴 + "N.NNkm" 이름표(안드로이드 `SignpostTrack` · `TrackFrame` · `MeMark`)
private struct SignpostTrack: View {
    let km: Double?
    let accent: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let side: CGFloat = 24, barH: CGFloat = 14
            let barY = h - 48 - barH
            let barW = w - side * 2
            let value = km ?? 0
            let passed = Int(value.rounded(.down))
            let first = max(1, passed - 1)
            let signs = Array(first...(first + 2))
            let from = Double(first) - 0.8, to = Double(signs.last!) + 0.6
            let at: (Double) -> CGFloat = { CGFloat(min(1, max(0, ($0 - from) / (to - from)))) }
            let meF = km == nil ? 0 : at(value)
            ZStack(alignment: .topLeading) {
                // 끝 깃발
                Canvas { context, size in
                    context.fill(Path(CGRect(x: size.width * 0.2, y: 0, width: 3, height: size.height)), with: .color(.white))
                    var flag = Path()
                    flag.move(to: CGPoint(x: size.width * 0.2 + 3, y: 2))
                    flag.addLine(to: CGPoint(x: size.width, y: size.height * 0.2))
                    flag.addLine(to: CGPoint(x: size.width * 0.2 + 3, y: size.height * 0.4))
                    flag.closeSubpath()
                    context.fill(flag, with: .color(RunV3Colors.flag))
                }
                .frame(width: 26, height: 44)
                .offset(x: w - side - 22, y: barY - 38)
                // 막대
                Canvas { context, size in
                    let r = size.height / 2
                    context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: r),
                                 with: .color(.white.opacity(scheme == .dark ? 0.78 : 0.72)))
                    if meF > 0 {
                        context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: max(size.height, size.width * meF), height: size.height), cornerRadius: r),
                                     with: .color(accent))
                    }
                    for s in signs {
                        let t = at(Double(s))
                        var tick = Path()
                        tick.move(to: CGPoint(x: size.width * t, y: size.height * 0.22))
                        tick.addLine(to: CGPoint(x: size.width * t, y: size.height * 0.78))
                        context.stroke(tick, with: .color(t <= meF ? .white : Color(argb: 0xFF3B4256)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                }
                .frame(width: barW, height: barH)
                .offset(x: side, y: barY)
                // 표지판
                ForEach(signs, id: \.self) { s in
                    let done = s <= passed
                    Text(L("rv3_km_sign", s)).font(StepUpFont.number(14)).foregroundStyle(done ? .white : accent).lineLimit(1)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 9).fill(done ? accent : .white))
                        .frame(width: 48)
                        .offset(x: side + barW * at(Double(s)) - 24, y: barY + barH + 6)
                }
                // 나
                let label = L("rv3_km", String(format: "%.2f", value))
                let labelW: CGFloat = CGFloat(label.count) * 8 + 24
                let face: CGFloat = 84
                let half = max(labelW, face) / 2
                let lo = half + 4, hi = side * 2 + barW - half - 4
                let x = lo <= hi ? min(hi, max(lo, side + barW * meF)) : (lo + hi) / 2
                let labelTop = barY - 6 - 24
                RunPupFace(size: face, ring: accent)
                    .offset(x: x - face / 2, y: labelTop - face + 6)
                Text(label).font(StepUpFont.sans(13.5, .bold)).foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(width: labelW, height: 24)
                    .background(Capsule().fill(accent))
                    .offset(x: x - labelW / 2, y: labelTop)
                    .accessibilityIdentifier("run-track-me")
            }
        }
        .accessibilityHidden(true)
    }
}

/// 스댕이 얼굴(안드로이드 `RunPupFace`) — 색 고리 3 · 흰 테두리 2 · 그림 조각
struct RunPupFace: View {
    let size: CGFloat
    let ring: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        PupCrop(name: dark ? "home_pup_night" : "home_pup_track",
                src: dark ? CGRect(x: 230, y: 650, width: 580, height: 580) : CGRect(x: 190, y: 600, width: 600, height: 600))
            .clipShape(Circle())
            .padding(2).background(Circle().fill(.white))
            .padding(3).background(Circle().fill(ring))
            .frame(width: size, height: size)
    }
}

/// 띠 카드(안드로이드 `BandCard`) — 둥근 아이콘 44 · 제목 16 ExtraBold · 설명 14(강조 글자는 띠 색) · 파란 작은 버튼
private struct BandCardV3: View {
    let band: RunV3Band
    let onAction: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let (tint, face): (Color, Color) = {
            switch band.tone {
            case .orange: return (RunV3Colors.orange, Color(argb: 0xFFFFE9DA))
            case .red: return (RunV3Colors.stop, Color(argb: 0xFFFFE3E4))
            case .violet: return (RunV3Colors.violet, Color(argb: 0xFFEDE8FF))
            case .gray: return (StepUpColors.secondaryLabel, StepUpColors.fill)
            }
        }()
        HStack(spacing: 14) {
            Image(systemName: band.icon).font(.system(size: 19)).foregroundStyle(tint)
                .frame(width: 44, height: 44).background(Circle().fill(scheme == .dark ? tint.opacity(0.18) : face))
            VStack(alignment: .leading, spacing: 2) {
                Text(band.title).font(StepUpFont.sans(16, .extraBold)).foregroundStyle(StepUpColors.label).lineLimit(2)
                if let body = band.body {
                    bodyText(body, tint: tint).font(StepUpFont.sans(14, .regular)).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let action = band.action {
                Button(action: onAction) {
                    Text(action).font(StepUpFont.sans(15, .bold)).foregroundStyle(StepUpColors.onPrimary).lineLimit(1)
                        .padding(.horizontal, 16).frame(minHeight: 40).background(Capsule().fill(StepUpColors.primary))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("\(band.tag)-action")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
        .stepUpRim(RoundedRectangle(cornerRadius: 22), .surface)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(band.tag)
    }

    private func bodyText(_ body: String, tint: Color) -> Text {
        guard let hl = band.highlight, let range = body.range(of: hl) else { return Text(body) }
        return Text(String(body[..<range.lowerBound])) + Text(hl).foregroundColor(tint).font(StepUpFont.sans(14, .extraBold)) + Text(String(body[range.upperBound...]))
    }
}

/// 신발 카드(안드로이드 `RunShoeCard`) — 그림 64 × 44 · 이름 16 ExtraBold · 남은 분 · 막대 8(35% 아래 주황, 0 빨강)
struct RunShoeCardV3: View {
    let shoe: ServerSneaker
    let name: String
    let percent: Int?
    /// 결과 화면 — 고칠 내구도가 있으면 "수리"(안드로이드 `RunShoeCard(onRepair)`)
    var onRepair: (() -> Void)? = nil

    var body: some View {
        let pct = min(100, max(0, percent ?? Int(shoe.durabilityPct.rounded(.down))))
        let tint = pct <= 0 ? RunV3Colors.stop : (pct < 35 ? RunV3Colors.amber : RunV3Colors.green)
        let full = shoe.minutesFull
        HStack(spacing: 14) {
            ShoeImage(shoe).frame(width: 64, height: 44)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(name).font(StepUpFont.sans(16, .extraBold)).tracking(-0.03 * 16).foregroundStyle(StepUpColors.label).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(shoe.durabilityMax > 0 ? L("v4s_minutes", "\(full * pct / 100)/\(full)") : "\(pct)%")
                        .font(StepUpFont.sans(15, .extraBold))
                        .foregroundStyle(pct <= 0 ? RunV3Colors.stop : (pct < 35 ? RunV3Colors.amber : StepUpColors.secondaryLabel))
                        .accessibilityIdentifier("run-shoe-strip-durability")
                }
                RoundBar(fraction: Double(pct) / 100, fill: AnyShapeStyle(tint), track: StepUpColors.fill, height: 8)
            }
            if let onRepair {
                RepairChip(urgent: pct < 35, tag: "shoe-durability-repair", onClick: onRepair).padding(.leading, -4)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.card))
        .stepUpRim(RoundedRectangle(cornerRadius: 22), .surface)
        .accessibilityIdentifier("run-shoe-strip")
    }
}

/// 일시정지 알약 + 정지(안드로이드 `RunControls` — 혼자 러닝은 1초 길게, 누르는 동안 정지 칸이 넓어지며 빨강이 차오름)
private struct RunControlsV3: View {
    let paused: Bool
    let onPrimary: () -> Void
    let onStop: () -> Void
    let onHint: () -> Void

    let holdToStop: Bool

    @State private var holding: Bool
    @State private var done = false

    init(paused: Bool, onPrimary: @escaping () -> Void, onStop: @escaping () -> Void, onHint: @escaping () -> Void, holding: Bool = false,
         holdToStop: Bool = true) {
        self.paused = paused
        self.onPrimary = onPrimary
        self.onStop = onStop
        self.onHint = onHint
        self.holdToStop = holdToStop
        _holding = State(initialValue: holding)
    }
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            // 일시정지 · 정지 알약 반반(2026-12-09 테스터 "일시정지와 정지가 반반이면" · "버튼이 작다" — 높이 64 → 72, 안드로이드 RunControls)
            let height: CGFloat = 72, gap: CGFloat = 12
            let half = (proxy.size.width - gap) / 2
            let stopW = holding ? proxy.size.width - height - gap : half
            let pauseLabel = L(paused ? "rv3_resume" : "run_pause")
            HStack(spacing: gap) {
                Button(action: onPrimary) {
                    HStack(spacing: 8) {
                        Image(systemName: paused ? "play.fill" : "pause.fill").font(.system(size: 23))
                        if !holding { Text(pauseLabel).font(StepUpFont.sans(19, .bold)).tracking(-0.76).lineLimit(1) }
                    }
                    .foregroundStyle(StepUpColors.onPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule().fill(StepUpColors.primary))
                    .stepUpRim(Capsule(), .primary)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(pauseLabel)
                .accessibilityIdentifier("run-primary-action")
                if !holdToStop {
                    // 모임 러닝 — 누르면 마칠지 묻는 창(안드로이드 `pressable(onClick = onStop)`)
                    Button(action: onStop) { stopFace }
                        .buttonStyle(PressScale())
                        .frame(width: half)
                        .accessibilityLabel(L("v13_run_end"))
                        .accessibilityIdentifier("run-finish")
                } else {
                    stopFace
                    .frame(width: stopW)
                    .onLongPressGesture(minimumDuration: 1, perform: {
                        guard !done else { return }
                        done = true
                        onStop()
                    }, onPressingChanged: { down in
                        withAnimation(.easeOut(duration: 0.18)) { holding = down }
                        if !down && !done { onHint() }
                    })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("v13_run_end"))
                    .accessibilityAction { onHint() }
                    .accessibilityAction(named: L("v13_run_end")) { if !done { done = true; onStop() } }
                    .accessibilityIdentifier("run-finish")
                }
            }
        }
        .frame(height: 72)
    }

    private var stopFace: some View {
        ZStack {
            Capsule().fill(holding ? RunV3Colors.stopSoft : (scheme == .dark ? Color(argb: 0xFF141C2E) : .white))
            GeometryReader { p in
                Rectangle().fill(RunV3Colors.stop).frame(width: holding ? p.size.width : 0)
                    .animation(holding ? .linear(duration: 1) : nil, value: holding)
            }
            .clipShape(Capsule())
            // 정지 칸에도 "종료" 글자(반반이라 무엇인지 보이게), 누르는 동안은 "끝내는 중"
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 5).fill(holding ? .white : RunV3Colors.stop).frame(width: holding ? 14 : 20, height: holding ? 14 : 20)
                Text(L(holding ? "rv3_stopping" : "v13_run_end")).font(StepUpFont.sans(19, .bold))
                    .foregroundStyle(holding ? Color.white : StepUpColors.label).lineLimit(1)
            }
            .padding(.horizontal, 12)
        }
        .stepUpRim(Capsule(), .surface)
    }
}

/// 화면 잠금(안드로이드 `RunV3Lock`) — 잠금 알약 · 스댕이 160 · 혼자 러닝 · 큰 시간 112 · 거리 | 평균 페이스 · 일시정지 + 길게 눌러 풀기
private struct RunV3Lock: View {
    let time: String
    let distance: String
    let pace: String
    let paused: Bool
    let accent: Color
    var mode: RunV3Mode = .solo
    var crewName = ""
    var goal: RunV3LockGoal?
    let onPrimary: () -> Void
    let onUnlock: () -> Void
    @State private var holding = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "lock").font(.system(size: 15))
                Text(L("run_lock")).stepUpText(StepUpType.smallButton)
            }
            .foregroundStyle(StepUpColors.secondaryLabel)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Capsule().fill(StepUpColors.card)).stepUpRim(Capsule(), .surface)
            Spacer()
            RunPupFace(size: 160, ring: .white).overlay(Circle().stroke(accent.opacity(0.12), lineWidth: 6))
            Spacer().frame(height: 22)
            HStack(spacing: 4) {
                if mode == .flash {
                    Image(systemName: "bolt.fill").font(.system(size: 17)).foregroundStyle(RunV3Colors.bolt)
                }
                Text(modeName).font(StepUpFont.sans(16.5, .extraBold)).foregroundStyle(accent).lineLimit(1)
            }
            Text(time).font(StepUpFont.number(112)).foregroundStyle(StepUpColors.label).lineLimit(1).minimumScaleFactor(0.5)
            Spacer().frame(height: 10)
            HStack(spacing: 44) {
                stat(distance, "km")
                stat(pace, L("run_label_pace"))
            }
            if let goal, goal.goal > 0 {
                goalBar(goal)
            }
            Spacer()
            HStack(spacing: 14) {
                Button(action: onPrimary) {
                    HStack(spacing: 10) {
                        Image(systemName: paused ? "play.fill" : "pause.fill").font(.system(size: 20))
                        Text(L(paused ? "rv3_resume" : "run_pause")).font(StepUpFont.sans(19, .bold))
                    }
                    .foregroundStyle(StepUpColors.onPrimary)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(Capsule().fill(StepUpColors.primary))
                    .stepUpRim(Capsule(), .primary)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-lock-primary")
                Image(systemName: "lock.open").font(.system(size: 22)).foregroundStyle(StepUpColors.label)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(holding ? StepUpColors.fill : StepUpColors.card))
                    .overlay(Circle().trim(from: 0, to: holding ? 1 : 0).stroke(StepUpColors.primary, lineWidth: 3)
                        .rotationEffect(.degrees(-90)).animation(holding ? .linear(duration: 1) : nil, value: holding))
                    .stepUpRim(Circle(), .surface)
                    .onLongPressGesture(minimumDuration: 1, perform: onUnlock, onPressingChanged: { holding = $0 })
                    .accessibilityLabel(L("v13_run_unlock_hold"))
                    .accessibilityAction(named: L("v13_run_unlock_hold"), onUnlock)
                    .accessibilityIdentifier("run-unlock")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: dark ? [Color(argb: 0xFF0B1430), Color(argb: 0xFF05070D)]
                                   : [Color(argb: 0xFFE6ECFF), Color(argb: 0xFFF9FAFF), .white], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityIdentifier("run-locked")
    }

    private var modeName: String {
        switch mode {
        case .flash: return L("post_cat_flash")
        case .solo: return L("rv3_chip_solo")
        case .crewMeet, .crewRemote: return crewName
        }
    }

    /// 목표 막대(안드로이드 `lockGoal` — 모임 러닝만)
    private func goalBar(_ goal: RunV3LockGoal) -> some View {
        let f: CGFloat = CGFloat(min(1, max(0, goal.km / goal.goal)))
        return VStack(spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7).fill(accent.opacity(0.14))
                    if f > 0 { RoundedRectangle(cornerRadius: 7).fill(accent).frame(width: proxy.size.width * f) }
                }
            }
            .frame(height: 14)
            HStack {
                Text(verbatim: "0").font(StepUpFont.sans(15, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
                Spacer()
                Text(L("rv3_goal_km", RunV3Text.kmShort(goal.goal))).font(StepUpFont.sans(15, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .padding(.top, 30)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(StepUpFont.number(46)).foregroundStyle(StepUpColors.label)
            Text(label).font(StepUpFont.sans(15, .regular)).foregroundStyle(StepUpColors.secondaryLabel)
        }
    }
}
