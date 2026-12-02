import StoreKit
import SwiftUI
import UIKit

/// 러닝 탭 — 러닝 홈 → 러닝 시작 메뉴 → 출발 전 신발 확인 → 출발(기록 시작) → 3 · 2 · 1 연출 → 달리는 중 → 결과.
/// 달리는 동안 · 결과는 전체 화면으로 덮는다. 내 기록 · 러닝 상세는 메뉴 아래.
struct RunTabView: View {
    enum Route: Hashable {
        case menu
        case history
        case ranking
        case leaderboard
        case stats(Date)
        case detail(Int64)
        case analytics
        case historyMap
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var path: [Route] = []
    @State private var checking = false
    @State private var startAfterCheck = false
    /// 혼자 러닝 권한 안내(안드로이드 `RunPermissionFlow(minimal = true)`) — 지금 보이는 카드
    @State private var permSheet: RunPermissionSheet?
    @State private var asker = RunPermissionAsker()

    private var run: RunController { model.run }

    var body: some View {
        NavigationStack(path: $path) {
            RunHomeView(onStart: {
                if run.isRecording { return }
                path.append(.menu)
            })
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: Binding(
                get: { noticeShown },
                set: { shown in if !shown { run.home.consumeNotice() } }
            )) {
                if let notice = run.home.levelNotice {
                    RunnerLevelNoticeSheet(notice: notice) { run.home.consumeNotice() }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .menu:
                    RunStartMenuView(onSolo: { askPermissions() }, onRecords: { path.append(.history) }, onRanking: { path.append(.ranking) })
                case .history:
                    RunRecordsView(onBack: { if !path.isEmpty { path.removeLast() } }, onOpen: { path.append(.detail($0)) },
                                   onStart: { path = []; checking = true },
                                   onStats: { path.append(.stats($0)) })
                case .stats(let month):
                    RunStatsView(start: month, onBack: { if !path.isEmpty { path.removeLast() } },
                                 onOpenRun: { path.append(.detail($0)) }, onStart: { path = []; checking = true },
                                 onOpenStepStats: { path.append(.analytics) })
                case .analytics:
                    RunAnalyticsView(onBack: { if !path.isEmpty { path.removeLast() } }, onOpenHistoryMap: { path.append(.historyMap) })
                case .historyMap:
                    RunHistoryMapView(onBack: { if !path.isEmpty { path.removeLast() } })
                case .ranking:
                    RunCrewRankView(onBack: { if !path.isEmpty { path.removeLast() } }, onPersonal: { path.append(.leaderboard) })
                case .leaderboard:
                    RunLeaderboardView(onBack: { if !path.isEmpty { path.removeLast() } })
                case .detail(let startedAt):
                    RunDetailView(startedAt: startedAt)
                }
            }
        }
        .overlay {
            if let sheet = permSheet {
                RunPermissionCard(sheet: sheet, onPrimary: { permPrimary(sheet) }, onSecondary: { permSecondary(sheet) },
                                  onDismiss: { permSheet = nil })
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $checking, onDismiss: {
            guard startAfterCheck else { return }
            startAfterCheck = false
            Task {
                await run.start()
                // 시작했으면 메뉴를 걷는다(끝나면 러닝 홈으로 돌아온다). 못 했으면 홈의 까닭 카드가 보이게
                path = []
            }
        }) {
            RunShoeCheckSheet(onGo: {
                startAfterCheck = true
                checking = false
            })
            .environment(model)
        }
        .fullScreenCover(isPresented: Binding(
            get: { run.isRecording || run.result != nil },
            set: { shown in if !shown { run.dismissResult() } }
        )) {
            RunSessionView()
                .environment(model)
        }
        .alert(
            L("lite_run_recovery_title"),
            isPresented: Binding(
                get: { run.recovery != nil && !run.isRecording },
                set: { _ in }
            )
        ) {
            Button(L("lite_run_recovery_resume")) { run.resumeRecovered() }
            Button(L("lite_run_recovery_finish"), role: .cancel) { run.finishRecovered() }
        } message: {
            Text(L("lite_run_recovery_body"))
        }
        .task {
            // 안드로이드 홈 — 연 직후가 아니게 4초 뒤
            Task {
                try? await Task.sleep(for: .seconds(4))
                askReviewOnHome()
            }
            await run.refreshHome()
        }
        // 링크(내 정보의 최근 러닝 · 푸시 run) — 내 기록은 기록 목록으로
        .onAppear { openLink(LinkRouter.shared.pending) }
        .onChange(of: LinkRouter.shared.pending) { _, link in openLink(link) }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await run.refreshHome() }
                // 설정에서 돌아오면 OS 를 다시 읽는다
                if permSheet != nil { Task { await permAdvance() } }
            case .background: RunBackgroundTasks.schedule()
            default: break
            }
        }
    }
}

extension RunTabView {
    /// 혼자 러닝 줄 → 권한 안내(빠진 것이 없으면 바로 출발 전 신발 확인)
    private func askPermissions() {
        Task { await permAdvance() }
    }

    private func permAdvance() async {
        if let next = await asker.next() {
            permSheet = next
        } else {
            permSheet = nil
            checking = true
        }
    }

    private func permPrimary(_ sheet: RunPermissionSheet) {
        Task {
            switch sheet {
            case .activityRationale: await asker.requestMotion()
            case .locationRationale: await asker.requestLocation()
            case .notificationRationale: await asker.requestNotifications()
            case .activitySettings, .approximateLocation, .withoutLocation:
                // 설정에서 켜고 돌아오면 다시 읽는다
                asker.openSettings()
                return
            }
            await permAdvance()
        }
    }

    private func permSecondary(_ sheet: RunPermissionSheet) {
        switch sheet {
        case .notificationRationale:
            // 나중에 — 묻지 않고 러닝으로. 이 선택을 매번 다시 묻지 않는다
            asker.markNotificationChosen()
            Task { await permAdvance() }
        case .activitySettings:
            permSheet = nil
            path = []
        default:
            permSheet = nil
        }
    }

    /// 레벨업 · 처음 본 요약은 탭 첫 화면에서만 · 러닝 중 · 결과 · 출발 점검 중이 아닐 때
    private var noticeShown: Bool {
        run.home.levelNotice != nil && path.isEmpty && !run.isRecording && run.result == nil && !checking && run.recovery == nil
    }

    /// 러닝 홈 리뷰 요청(내 정보 묶음의 `ReviewRequest` — 7일 · 서로 다른 3일 · 30일에 한 번, 러닝 중 · 레벨 알림이 뜰 판이면 건너뜀)
    private func askReviewOnHome() {
        guard path.isEmpty, run.home.levelNotice == nil, run.result == nil,
              ReviewRequest.shouldAskOnHome(running: run.isRecording) else { return }
        ReviewRequest.markShown()
        requestReview()
    }

    private func openLink(_ link: AppLink?) {
        switch link {
        case .records:
            LinkRouter.shared.consume()
            path = [.history]
        case .record(let startedAt):
            LinkRouter.shared.consume()
            path = [.history, .detail(startedAt)]
        case .run:
            LinkRouter.shared.consume()
            path = []
        default:
            break
        }
    }
}

/// 달리는 중이면 러닝 화면(처음 몇 초는 3 · 2 · 1 연출을 위에), 끝났으면 결과
struct RunSessionView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let engine = model.run.engine {
                ZStack {
                    RunningView(engine: engine, now: model.run.now)
                        // 크루 · 번개 러닝은 지도 위 알약을 함께 뛰기 묶음이 덮는다(안드로이드 R1 · R2 — 겹 하나)
                        .overlay(alignment: .topLeading) { TogetherRunningBandV3() }
                    if let countdown = model.run.countdownFor, countdown == engine.startedAt {
                        RunCountdownOverlay(startedAt: countdown) {
                            if model.run.countdownFor == countdown { model.run.countdownFor = nil }
                        }
                        .transition(.opacity)
                    }
                }
            } else if let result = model.run.result {
                // 크루 · 번개 러닝은 함께 뛰기 묶음의 결과(안드로이드 RunV3Result 의 Crew · Flash 갈래)
                // 코스 러닝 · 코스 녹화 러닝은 예전 결과 화면(안드로이드 `RunResultContent`)
                if result.group != nil {
                    TogetherRunResultView(run: result)
                } else if result.classicRun == true {
                    RunClassicResultView(run: result)
                } else {
                    RunResultView(run: result)
                }
            } else {
                Color.clear
            }
        }
        .background(StepUpColors.background.ignoresSafeArea())
    }
}
