import Foundation
import Observation
import AudioToolbox
import UIKit
import UserNotifications

/// 지금 들어가 있는 대기실(크루 · 번개) 하나 — 안드로이드 `CrewRepository.party` + `PartyRunStartHost` + `CrewRunRepository` 의 iOS 판.
///
/// - 대기실: 2초마다 `party_state`. 서버가 출발시키면(카운트다운 · 진행자 출발 · 저절로 출발) 출발 시각에 이 폰의 러닝을 모임 표시와 함께 켠다.
///   앱이 앞에 있을 때만 켠다(뒤에서는 위치를 새로 켤 수 없다) — 출발한 지 2분이 넘었으면 그 방에서 나오고 달리지 않은 크루 러닝을 돌려받는다.
/// - 달리는 중: 5초마다 위치(`party_ping` — 서버가 곁에 있던 사람을 센다)와 크루 러닝이면 `crew_run_beat`(공용 체력).
/// - 끝나면: 크루면 ENDED 를 알리고, 진행자면 방을 닫고(`party_finish`) 아니면 나온다. 크루 결과는 서버가 확정할 때까지 다시 묻는다.
@MainActor
@Observable
final class PartyStore {
    enum Phase: Equatable {
        case idle
        case lobby
        case running
        case finished
    }

    private(set) var phase: Phase = .idle
    private(set) var kind: RunGroupTag.Kind = .flash
    private(set) var partyId: Int64?
    private(set) var crewId = ""
    private(set) var flashPostId: Int64 = 0
    /// 내가 연 번개 — 대기실의 "나가기"가 참여를 취소하지 않는다(글은 남고 번개 취소는 글의 ⋯)
    private(set) var flashMine = false
    private(set) var title = ""
    private(set) var state: PartyStateRow?
    /// 서버 시각 − 폰 시각
    private(set) var offset: Int64 = 0
    /// 한 줄 알림(안드로이드 문자열 키)
    var noticeKey: String?
    private(set) var offline = false
    private(set) var busy = false
    /// 끝낸 크루 러닝의 서버 결과 — 확정 전에는 금액을 보이지 않는다
    private(set) var crewResult: CrewRunResultRow?
    private(set) var resultPending = false
    /// 러닝 탭으로 넘어가 달라는 신호(늘어날 때마다) — 러닝 화면은 러닝 탭이 덮는다
    private(set) var runTabRequest = 0
    /// 1초마다 — 카운트다운 다시 그리기
    private(set) var now: Int64 = RunController.nowMs()
    /// 출발 연출(3 · 2 · 1 · StepUP!)이 시작하는 폰 시각 — 끝나는 때가 서버 출발 시각(안드로이드 `CrewLaunchOverlay`)
    var launchOverlayFrom: Int64?
    /// 크루 대기실에서 고른 신발(서버 `party_pick_shoe` — party_state 는 돌려주지 않아 이 폰이 기억한다). nil 이면 신은 신발
    private(set) var pickedShoeId: Int64?
    private(set) var pickedShoeName: String?
    /// 서버가 혼자 남은 내 크루 러닝을 끝내는 폰 시각 — 그때까지 알림 · 진동, 지나면 멈춘다
    private(set) var aloneUntil: Int64?
    /// 크루 방의 끝 화면(놓친 출발 · 진행자가 취소) — 함께 뛰기 탭이 덮어 보인다(LobbyMeetV3)
    var terminal: CrewTerminalV3?
    /// 진행자가 바뀐 때(앞 진행자 이름, 새 진행자 이름) — 대기실 위 몇 초
    var handover: HostHandoverV3?
    /// 달리는 동안 내 위치 · 거리를 같이 뛰는 사람에게 보인다(0037) — 기본 끔, 고른 값은 다음 방에서도(안드로이드 `partyShareLocation`)
    private(set) var myShare = UserDefaults.standard.bool(forKey: PartyStore.shareKey)
    /// 서버에 아직 닿지 않은 위치 공유 선택 — 물을 때마다 다시 보낸다(한 번 실패한 끄기가 서버의 "켬"으로 남지 않게)
    @ObservationIgnored private var pendingShare: Bool?
    nonisolated static let shareKey = "party_share_location"

    @ObservationIgnored let server: TogetherServer
    @ObservationIgnored private let run: RunController
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var launchedStartedAt: Int64?
    private(set) var launching = false
    @ObservationIgnored private var flashRequest = UUID().uuidString

    init(server: TogetherServer, run: RunController) {
        self.server = server
        self.run = run
    }

    var inRoom: Bool { phase == .lobby }
    /// 대기실을 덮어 보일 때 — 출발 연출 · 러닝 켜기가 시작되면 걷는다
    var presentsLobby: Bool { phase == .lobby && launchOverlayFrom == nil && !launching && !run.isRecording }
    var untilStartMs: Int64? { state.flatMap { TogetherRules.untilStart($0, localNow: now, offset: offset) } }

    // MARK: - 들어가기

    /// 번개 대기실 — 참가하지 않았으면 먼저 참가(찬 번개면 알림만)
    func openFlash(_ post: PostRow) async {
        guard !busy, phase != .running else { return }
        busy = true
        defer { busy = false }
        do {
            if !post.isJoined && !post.isMine {
                if TogetherRules.isFull(post) {
                    noticeKey = "crew3_room_full"
                    return
                }
                _ = try await server.joinFlash(post.id)
            }
            let id = try await server.partyOpenFlash(postId: post.id)
            enter(kind: .flash, partyId: id, crewId: "", flashPostId: post.id, title: post.title, flashMine: post.isMine)
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// "번개러닝 열기" — 입력 없이 서버가 랜선 번개와 대기실을 만든다(0132). 답을 잃고 다시 눌러도 방은 하나
    func openFlashQuick() async {
        guard !busy, phase != .running else { return }
        busy = true
        defer { busy = false }
        do {
            // 번개 글의 제목 — 이 폰의 언어로 고른 기본 제목(서버가 한국어로 짓지 않게, 안드로이드와 같다)
            let title = TogetherRules.flashTitles().randomElement()
            let opened = try await server.flashOpenQuick(request: flashRequest, title: title)
            flashRequest = UUID().uuidString
            enter(kind: .flash, partyId: opened.partyId, crewId: "", flashPostId: opened.postId, title: title ?? L("tv3_flash_label"), flashMine: true)
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// 크루 대기실에 들어간다(이미 들어가 있으면 그대로)
    func openCrewRoom(crewId: String, crewName: String, partyId: Int64) async {
        guard !busy, phase != .running else { return }
        busy = true
        defer { busy = false }
        do {
            let id = try await server.partyJoin(partyId)
            enter(kind: .crew, partyId: id, crewId: crewId, flashPostId: 0, title: crewName)
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// 크루 대기실을 연다 — 연 사람이 진행자
    func createCrewRoom(crewId: String, crewName: String, remote: Bool, meetPlace: String?, planAt: Int64, capacity: Int, request: String) async -> Bool {
        guard !busy, phase != .running, !run.isRecording else {
            if run.isRecording { noticeKey = "tlf_create_running" }
            return false
        }
        busy = true
        defer { busy = false }
        do {
            let name = remote ? L("crew3_room_remote") : L("crew3_mode_meet")
            let id = try await server.partyCreateV2(crewId: crewId, name: name, remote: remote,
                                                    meetPlace: remote ? nil : meetPlace, planAt: planAt, capacity: capacity, request: request)
            enter(kind: .crew, partyId: id, crewId: crewId, flashPostId: 0, title: crewName)
            return true
        } catch {
            noticeKey = refusal(error)
            return false
        }
    }

    private func enter(kind: RunGroupTag.Kind, partyId: Int64, crewId: String, flashPostId: Int64, title: String, flashMine: Bool = false) {
        if let old = self.partyId, old != partyId, phase == .lobby {
            let server = server
            Task { try? await server.partyLeave(old) }
        }
        self.kind = kind
        self.partyId = partyId
        self.crewId = crewId
        self.flashPostId = flashPostId
        self.flashMine = flashMine
        self.title = title
        state = nil
        offline = false
        crewResult = nil
        resultPending = false
        pickedShoeId = nil
        pickedShoeName = nil
        aloneUntil = nil
        launchOverlayFrom = nil
        // 서버의 방 자리는 끔으로 시작한다 — 이 폰이 고른 값을 처음 물을 때 보낸다
        pendingShare = myShare ? true : nil
        phase = .lobby
        startLoop()
    }

    /// 달리는 동안 내 위치 · 거리를 보일지 — 화면은 바로 바꾸고, 서버가 받을 때까지 물을 때마다 다시 보낸다(안드로이드 `setMyShare`)
    func setMyShare(_ share: Bool) {
        myShare = share
        UserDefaults.standard.set(share, forKey: Self.shareKey)
        guard let id = partyId else { return }
        pendingShare = share
        Task { await sendShare(id) }
    }

    private func sendShare(_ id: Int64) async {
        guard let share = pendingShare, partyId == id else { return }
        do {
            try await server.partyShare(id, share: share)
            if pendingShare == share { pendingShare = nil }
        } catch let failure as TogetherServer.Failure where failure.rejected {
            // 방이 닫혔다 · 나왔다 — 더 보내지 않는다
            if pendingShare == share { pendingShare = nil }
        } catch {}
    }

    // MARK: - 대기실에서

    func setReady(_ ready: Bool) async {
        guard phase == .lobby, let id = partyId else { return }
        do {
            try await server.partyReady(id, ready: ready)
            await refresh()
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// 번개 — 오늘 달릴 거리(3 · 5 · 7 · 10km)
    func setGoal(_ km: Int) async {
        guard phase == .lobby, let id = partyId else { return }
        do {
            try await server.partyGoal(id, km: km)
            await refresh()
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// 진행자 — 준비한 사람들과 출발(만나서 크루 방). 저절로 출발하는 방은 서버가 시각에 출발시킨다
    func hostStart() async {
        guard phase == .lobby, let id = partyId, let state else { return }
        busy = true
        defer { busy = false }
        do {
            try await server.partyStartRev(id, courseRev: state.courseRev ?? 0)
            await refresh()
        } catch {
            noticeKey = refusal(error)
        }
    }

    /// 진행자 — 코스를 바꾸거나(nil 이면 뺀다) 그린 코스를 둔다. 진행자를 뺀 모두의 준비가 풀린다. 됐으면 true
    func setCourse(_ course: RoomCourse?) async -> Bool {
        guard phase == .lobby, let id = partyId, state?.iAmHost == true else { return false }
        do {
            _ = try await server.partySetCourse(id, course: course)
            await refresh()
            return true
        } catch {
            noticeKey = "crew5_course_change_failed"
            return false
        }
    }

    /// 크루 러닝에 신을 신발 — nil 이면 신은 신발로
    func pickShoe(_ sneakerId: Int64?, name: String) async {
        guard phase == .lobby, kind == .crew, let id = partyId else { return }
        do {
            try await server.partyPickShoe(id, sneakerId: sneakerId)
            pickedShoeId = sneakerId
            pickedShoeName = name
        } catch {
            noticeKey = "crew5_shoes_failed"
        }
    }

    /// 앱이 죽었다 되살린 모임 러닝 — 대기실 · 박동(위치 · 공용 체력)을 다시 잇는다
    func adoptRecoveredRun() {
        guard phase == .idle, let group = run.group, let engine = run.engine else { return }
        kind = group.kind
        partyId = group.partyId
        crewId = group.crewId
        flashPostId = group.flashPostId
        title = group.title
        state = nil
        crewResult = nil
        resultPending = false
        aloneUntil = nil
        launchedStartedAt = engine.startedAt
        phase = .running
        startLoop()
    }

    /// 대기실에서 나온다 — 출발 전이라 오늘 크루 러닝은 그대로
    func leave() async {
        guard phase == .lobby, let id = partyId else { return }
        stopLoop()
        phase = .idle
        partyId = nil
        state = nil
        try? await server.partyLeave(id)
    }

    /// 번개러닝 대기실의 "나가기"(안드로이드 2026-12-09 `leaveFlashLater`) — 방에서 나오고 번개 참여도 취소한다.
    /// 화면이 닫혀도 끝까지 보낸다(잃으면 두 번 더 — leave_flash 는 이미 빠졌으면 그대로라 다시 보내도 된다). 내가 연 번개는 글이 남는다
    func exitFlash() async {
        guard phase == .lobby, kind == .flash else { return }
        let post = flashPostId
        let mine = flashMine
        await leave()
        guard post > 0, !mine else { return }
        let server = server
        Task {
            for attempt in 0..<3 {
                do {
                    _ = try await server.leaveFlash(post)
                    return
                } catch let failure as TogetherServer.Failure where !failure.rejected {
                    try? await Task.sleep(nanoseconds: UInt64(2_000_000_000 * (attempt + 1)))
                } catch {
                    return
                }
            }
        }
    }

    /// 결과 카드를 닫는다
    func dismissResult() {
        guard phase == .finished else { return }
        phase = .idle
        partyId = nil
        state = nil
        crewResult = nil
        resultPending = false
    }

    func refresh() async {
        guard phase == .lobby, let id = partyId else { return }
        await pollLobby(id)
    }

    // MARK: - 돌기

    private func startLoop() {
        stopLoop()
        clock = Task { [weak self] in
            while !Task.isCancelled {
                self?.now = RunController.nowMs()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let id = self.partyId else { return }
                let wait: Int64
                switch self.phase {
                case .lobby:
                    await self.pollLobby(id)
                    if self.phase == .lobby, let state = self.state,
                       TogetherRules.shouldLaunch(state, localNow: RunController.nowMs(), offset: self.offset) {
                        await self.launch(id, state)
                    }
                    // 출발 연출을 시작할 때 · 출발 시각이 2초보다 가까우면 그때 맞춰 깬다
                    let localNow = RunController.nowMs()
                    let left = self.state.flatMap { TogetherRules.untilStart($0, localNow: localNow, offset: self.offset) }
                    if self.phase == .lobby, let left, let state = self.state {
                        self.armLaunchOverlay(state, left: left, localNow: localNow)
                    }
                    let target = left.map { $0 > RunCountdownTimeline.revealAt ? $0 - RunCountdownTimeline.revealAt : $0 }
                    wait = min(TogetherRules.lobbyPollMs, max(200, target ?? TogetherRules.lobbyPollMs))
                case .running:
                    await self.whileRunning(id)
                    wait = TogetherRules.runningPollMs
                case .finished, .idle:
                    return
                }
                try? await Task.sleep(for: .milliseconds(Int(wait)))
            }
        }
    }

    private func stopLoop() {
        loop?.cancel()
        loop = nil
        clock?.cancel()
        clock = nil
    }

    private func pollLobby(_ id: Int64) async {
        await sendShare(id)
        do {
            let row = try await server.partyState(id)
            guard partyId == id, phase == .lobby else { return }
            offline = false
            offset = TogetherRules.clockOffset(serverNow: row.serverNow, localNow: RunController.nowMs())
            if let gone = row.gone {
                if gone == "room_closed" { markCancelled(row) }
                close(noticeKey: TogetherRules.refusalKey(gone))
                return
            }
            if row.status == "FINISHED" {
                markCancelled(row)
                close(noticeKey: "crew3_room_gone")
                return
            }
            noteHostChange(before: state, now: row)
            // 출발한 뒤(카운트다운 · 달리는 중) 명단에서 빠진 사람 — 알림함에(안드로이드 partyDepartures)
            if let before = state, before.id == row.id {
                for member in TogetherRules.departures(before: before, now: row) {
                    InboxStore.shared.add(type: InboxType.partyMemberLeft, argText: member.name ?? "")
                }
            }
            state = row
        } catch let failure as TogetherServer.Failure where failure.rejected {
            guard partyId == id else { return }
            close(noticeKey: TogetherRules.refusalKey(failure.message))
        } catch {
            offline = true
        }
    }

    /// 대기실이 닫혔다 · 빠졌다 — 알리고 처음으로
    /// 돌기 안에서도 부른다 — 돌기를 끊지 않고(끊으면 남은 서버 부름이 취소된다) 단계를 바꿔 다음 차례에 멈춘다
    private func close(noticeKey: String) {
        self.noticeKey = noticeKey
        phase = .idle
        partyId = nil
        state = nil
    }

    /// 출발 시각 3.76초 전부터 3 · 2 · 1 · StepUP! 를 앱 맨 위에 — 끝나는 때 러닝이 켜진다(기록은 출발 시각부터)
    private func armLaunchOverlay(_ state: PartyStateRow, left: Int64, localNow: Int64) {
        guard launchOverlayFrom == nil, state.status == "COUNTDOWN", left > 0, left <= RunCountdownTimeline.revealAt,
              !run.isRecording, UIApplication.shared.applicationState == .active else { return }
        launchOverlayFrom = localNow + left - RunCountdownTimeline.revealAt
        runTabRequest += 1
    }

    /// 서버가 출발시켰다 — 이 폰의 러닝을 켠다
    private func launch(_ id: Int64, _ state: PartyStateRow) async {
        let local = RunController.nowMs()
        guard TogetherRules.isFresh(state, localNow: local, offset: offset) else {
            await giveUp(id, blocked: false)
            return
        }
        // 앱이 뒤에 있으면 돌아올 때까지 기다린다(그사이 2분이 넘으면 위에서 정리)
        guard UIApplication.shared.applicationState == .active else { return }
        if let engine = run.engine {
            // 이 모임의 러닝이 이미 돈다(되살린 러닝) — 그대로 잇는다
            if run.group?.partyId == id {
                launchedStartedAt = engine.startedAt
                phase = .running
            } else {
                await giveUp(id, blocked: true)
            }
            return
        }
        // 러닝 화면은 러닝 탭이 덮는다 — 연출로 이미 넘어갔으면 바로, 아니면 대기실을 걷고 넘어간 뒤 켠다
        launching = true
        defer { launching = false }
        if launchOverlayFrom == nil {
            runTabRequest += 1
            try? await Task.sleep(for: .milliseconds(700))
        }
        let tag = RunGroupTag(kind: kind, partyId: id, crewId: kind == .crew ? crewId : "",
                              flashPostId: flashPostId, partySize: max(1, state.people.count), title: title)
        if await run.start(group: tag), let engine = run.engine {
            launchedStartedAt = engine.startedAt
            phase = .running
        } else {
            await giveUp(id, blocked: true)
        }
    }

    /// 함께 출발하지 못했다 — 크루 방이면 달리지 않은 오늘 크루 러닝을 돌려받고, 돌려받았으면(또는 번개면) 나온다
    private func giveUp(_ id: Int64, blocked: Bool) async {
        let missedState = state
        phase = .idle
        partyId = nil
        state = nil
        noticeKey = blocked ? "tlf_start_blocked_toast" : "tlf_missed_toast"
        if kind == .crew, !blocked { terminal = missedTerminal(missedState) }
        if kind == .crew {
            if (try? await server.crewRunRelease(id)) == true { try? await server.partyLeave(id) }
        } else {
            try? await server.partyLeave(id)
        }
    }

    private func whileRunning(_ id: Int64) async {
        guard let engine = run.engine, run.group?.partyId == id else {
            await afterRun(id)
            return
        }
        // 달리는 동안도 명단을 본다 — 출발한 뒤 빠진 사람은 알림함에(안드로이드는 대기실 상태를 계속 받는다)
        if let row = try? await server.partyState(id), row.gone == nil {
            if let before = state, before.id == row.id {
                for member in TogetherRules.departures(before: before, now: row) {
                    InboxStore.shared.add(type: InboxType.partyMemberLeft, argText: member.name ?? "")
                }
            }
            state = row
        }
        // 위치 — 30초 넘게 묵은 점은 보내지 않는다(서버가 옛 점을 지금 위치로 보지 않게)
        let fresh = engine.here != nil && RunController.nowMs() - engine.hereAt < 30_000
        try? await server.partyPing(id, lat: fresh ? engine.here?.lat : nil, lng: fresh ? engine.here?.lng : nil)
        // 위치 공유를 켠 사람만 화면용 거리를 보낸다 — 적립 계산에는 쓰이지 않는다
        await sendShare(id)
        if myShare, !engine.paused { try? await server.partyLive(id, km: engine.liveKm) }
        if kind == .crew {
            if let live = try? await server.crewRunBeat(id, state: TogetherRules.beatState(paused: engine.paused)) {
                let localNow = RunController.nowMs()
                if aloneUntil == nil, let until = TogetherRules.aloneUntil(live, localNow: localNow) {
                    aloneUntil = until
                    alertAlone(secondsLeft: Int((until - localNow + 999) / 1000))
                }
                if TogetherRules.serverEnded(live, localNow: localNow), run.group?.partyId == id {
                    // 함께 달리던 모두가 마쳐 서버가 내 크루 러닝도 끝냈다
                    noticeKey = "crew_alone_ended_title"
                    run.stop()
                }
            }
        }
    }

    /// 혼자 남았다 — 알림(앱이 뒤에 있어도) · 진동 한 번(안드로이드 채널 `crew_run_alert`)
    private func alertAlone(secondsLeft: Int) {
        noticeKey = "crew_alone_notif_title"
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        AudioServicesPlayAlertSound(SystemSoundID(kSystemSoundID_Vibrate))
        let content = UNMutableNotificationContent()
        content.title = L("crew_alone_notif_title")
        content.body = L("crew_alone_notif_body", max(1, secondsLeft))
        content.sound = .default
        let request = UNNotificationRequest(identifier: "crew-run-alone", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func afterRun(_ id: Int64) async {
        let wasHost = state?.iAmHost ?? false
        let started = launchedStartedAt
        aloneUntil = nil
        phase = .finished
        if kind == .crew { _ = try? await server.crewRunBeat(id, state: "ENDED") }
        for attempt in 1...3 {
            do {
                if wasHost { try await server.partyFinish(id) } else { try await server.partyLeave(id) }
                break
            } catch let failure as TogetherServer.Failure where failure.rejected {
                break
            } catch {
                try? await Task.sleep(for: .seconds(attempt * 2))
            }
        }
        guard kind == .crew, let started else { return }
        // 러닝이 올라가 서버가 정산할 때까지 — 5초마다, 3분까지
        resultPending = true
        for _ in 0..<36 {
            guard phase == .finished else { return }
            if let row = try? await server.crewRunResult(startedAt: started) {
                crewResult = row
                if row.settled == true { break }
            }
            try? await Task.sleep(for: .seconds(5))
        }
        resultPending = false
    }

    private func refusal(_ error: Error) -> String {
        if let failure = error as? TogetherServer.Failure {
            return failure.rejected ? TogetherRules.refusalKey(failure.message) : "crew3_open_failed_network"
        }
        return "crew_notice_failed"
    }
}
