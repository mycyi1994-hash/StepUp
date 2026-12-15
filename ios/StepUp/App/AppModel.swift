import Foundation
import Observation
import Supabase

/// 앱 전체 상태 — 로그인 · 접속 코드 문 · 강제 업데이트를 모아 첫 화면 갈래([RootStage])를 정한다.
@MainActor
@Observable
final class AppModel {
    let service: SupabaseService
    let access: AccessGateStore
    /// 혼자 러닝 — 달리는 동안은 업데이트 화면이 러닝을 가리지 않는다
    let run: RunController
    /// 신발 · 뽑기 · 아이템(Features/Shoes · Items) — 서버 값의 사본
    let shoes: ShoesStore
    let draws: DrawStore
    let items: ItemsStore
    /// 함께 뛰기 — 지금 들어가 있는 대기실 · 모임 러닝(탭을 오가도 남는다)
    let together: PartyStore

    private(set) var signedIn = false
    private(set) var sessionChecked = false
    private(set) var accessWaitOver = false
    /// 러닝 중 · 저장 중 — 러닝을 만들면 채운다(그동안은 업데이트 화면이 러닝을 가리지 않는다)
    var runBusy = false

    @ObservationIgnored private var started = false
    @ObservationIgnored private var waitTask: Task<Void, Never>?

    // 기본값을 인자에 두면 메인 액터 밖에서 만들어져(Swift 6 격리 오류) 본문에서 만든다
    init(service: SupabaseService? = nil, access: AccessGateStore? = nil) {
        let service = service ?? SupabaseService()
        self.service = service
        self.access = access ?? AccessGateStore()
        run = RunController(service: service)
        together = PartyStore(server: TogetherServer(service: service), run: run)
        let economyAPI = EconomyAPI(service: service)
        let shoesStore = ShoesStore(api: economyAPI)
        shoes = shoesStore
        draws = DrawStore(api: economyAPI, shoes: shoesStore)
        items = ItemsStore(server: economyAPI, file: RunItemBindingFile.standard())
        // 바로 쓰는 아이템이 신발 내구도 · 에너지를 바꿨다
        items.onChanged = { [weak shoesStore] in await shoesStore?.refresh() }
        // 러닝: 출발 전에 고른 아이템을 시작 시각에 묶고, 올리기 전에 서버에 붙인다
        run.items = items
        // 출발 전 신발 바꾸기 · 능력치 5판 신발의 수명 셈
        run.shoes = shoesStore
        service.onAccessRequired = { [weak self] in
            guard let self else { return }
            self.access.serverBlocked(service: self.service, signedIn: self.signedIn)
        }
    }

    var stage: RootStage {
        RootStage.resolve(.init(
            sessionChecked: sessionChecked,
            updateRequired: service.updateRequired,
            runBusy: runBusy || run.isRecording,
            signedIn: signedIn,
            access: access.state,
            accessChecked: access.checked,
            accessFailed: access.failed,
            accessWaitOver: accessWaitOver
        ))
    }

    /// 앱이 뜰 때 한 번 — 저장된 로그인을 읽고, 로그인이 바뀔 때마다 접속 상태를 다시 묻는다
    func start() async {
        guard !started else { return }
        started = true
        guard let client = service.client else {
            sessionChecked = true
            await refreshAccess()
            return
        }
        for await (event, session) in client.auth.authStateChanges {
            let was = signedIn
            signedIn = session != nil && event != .signedOut
            if event == .initialSession || event == .signedIn || event == .signedOut || was != signedIn {
                sessionChecked = true
                if was && !signedIn {
                    access.forget()
                    forgetEconomyOnPhone()
                }
                // 다음 로그인 소식을 막지 않게 따로 묻는다
                Task { await self.refreshAccess() }
            }
        }
    }

    /// 앱으로 돌아올 때 · 코드를 넣은 뒤 · "다시 확인"
    func refreshAccess() async {
        startAccessWait()
        await access.refresh(service: service, signedIn: signedIn)
    }

    func signOut() async {
        await service.signOut()
        access.forget()
        forgetEconomyOnPhone()
    }

    /// 첫 답을 8초 넘게 못 받으면 더 기다리지 않는다 — 불러오는 중에 갇히지 않게
    private func startAccessWait() {
        guard !access.checked else { return }
        waitTask?.cancel()
        accessWaitOver = false
        waitTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.accessWaitOver = true
        }
    }
}
