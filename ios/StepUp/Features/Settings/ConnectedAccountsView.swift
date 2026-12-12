import AuthenticationServices
import SwiftUI

/// 연결된 계정(안드로이드 `ConnectedAccountsScreen` · `ConnectedAccountsContent`) — 소셜 계정 카드(읽기만 · 연결됨 칩),
/// 아래 로그아웃(파란 테두리) · 빨간 글 계정 삭제(로그인한 사람에게만). 확인은 시트로.
///
/// - 로그아웃: 이 폰의 로그인 · 사본만 지운다. 달리는 중이면 러닝을 끝내 저장하고(잠깐 올려 보고) 나간다.
/// - 계정 삭제(`account_delete`, 5.1.1(v)): 서버가 지웠다고 답한 뒤에만 이 폰을 정리한다. 응답을 잃으면 "모름" — 다시 보내지 않고 문의로.
///   Apple 로 로그인한 계정이면 Apple 재인증으로 authorizationCode 를 받아 `apple-revoke` 로 토큰을 취소하고(실패해도 이어 간다) 지운다.
struct ConnectedAccountsView: View {
    @Environment(AppModel.self) private var model

    @State private var step: ConnectedAccountsContent.DeleteStep = .closed
    @State private var logoutOpen = false
    @State private var loggingOut = false
    @State private var contactOpen = false
    @State private var wallet: WalletAddressState = .checking
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 `gift_on_link`, 연결 전에만)
    @State private var walletGift = 0
    @State private var walletOpen = false
    @State private var walletReads = 0
    @Environment(\.scenePhase) private var scenePhase

    private var api: AccountAPI { AccountAPI(service: model.service) }

    var body: some View {
        ConnectedAccountsContent(
            signedIn: model.service.currentUserID != nil,
            apple: api.signedInWithApple,
            account: api.email,
            onAskLogout: { logoutOpen = true },
            onAskDelete: { step = .confirm },
            wallet: wallet,
            walletGift: walletGift,
            onConnectWallet: { walletOpen = true }
        )
        // 지갑 주소 연결(안드로이드 `WALLET_LINK` — 스토어 판도) — 서버가 아는 연결만. 지갑 앱에서 돌아오면 다시 읽는다
        .task(id: walletReads) { await readWallet() }
        .onChange(of: scenePhase) { _, now in if now == .active, wallet != .checking { walletReads += 1 } }
        .sheet(isPresented: $walletOpen, onDismiss: { walletReads += 1 }) {
            WalletAddressSheet(gift: walletGift).presentationDetents([.large])
        }
        .sheet(isPresented: $logoutOpen) {
            LogoutSheet(busy: loggingOut, onLogout: { Task { await logout() } }, onCancel: { logoutOpen = false })
                .presentationDetents([.medium])
                .interactiveDismissDisabled(loggingOut)
        }
        .sheet(isPresented: Binding(get: { step == .confirm || step == .deleting || step == .failed },
                                    set: { if !$0, step != .deleting { step = .closed } })) {
            DeleteAccountSheet(step: step, onDelete: { Task { await delete() } }, onCancel: { step = .closed })
                .presentationDetents([.large])
                .interactiveDismissDisabled(step == .deleting)
        }
        .sheet(isPresented: Binding(get: { step == .unknown }, set: { if !$0 { step = .closed } })) {
            DeleteUnknownSheet(onContact: { step = .closed; contactOpen = true }, onClose: { step = .closed })
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $contactOpen) { ContactSheet().presentationDetents([.medium]) }
    }

    private func readWallet() async {
        guard model.service.currentUserID != nil else {
            wallet = .signedOut
            return
        }
        let read = await WalletAddressAPI(service: model.service).status()
        walletGift = read.gift
        switch read.linked {
        case .linked: wallet = .linked
        case .notLinked: wallet = .notLinked
        case .signIn: wallet = .signedOut
        // 읽지 못했다 — 연결 안 됨으로 단정하지 않는다
        case .offline: wallet = .unknown
        }
    }

    private func logout() async {
        loggingOut = true
        defer { loggingOut = false }
        await AccountSession.endRun(model: model)
        await PushManager.shared.unregister(service: model.service)
        await AccountSession.forgetOnPhone(model: model)
    }

    private func delete() async {
        let apple = api.signedInWithApple
        step = .deleting
        if apple {
            // Apple 재인증 — 닫으면 지우지 않는다(다시 누를 수 있다)
            guard let code = await AppleReauth.authorizationCode() else {
                step = .confirm
                return
            }
            _ = await api.revokeApple(authorizationCode: code)
        }
        // 달리는 중이면 먼저 끝낸다(지울 계정이라 올리지 않는다)
        await AccountSession.endRun(model: model, upload: false)
        switch await api.deleteAccount() {
        case .deleted:
            await PushManager.shared.unregister(service: model.service)
            await AccountSession.forgetOnPhone(model: model)
        case .notDeleted:
            step = .failed
        case .unknown:
            step = .unknown
        }
    }
}

/// 상태 없는 그림(화면 캡처가 바로 그린다)
struct ConnectedAccountsContent: View {
    enum DeleteStep: Equatable { case closed, confirm, deleting, failed, unknown }

    let signedIn: Bool?
    var apple = false
    var account: String?
    var onAskLogout: () -> Void = {}
    var onAskDelete: () -> Void = {}
    /// 지갑 주소 연결 줄 — nil 이면 두지 않는다
    var wallet: WalletAddressState?
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값)
    var walletGift = 0
    var onConnectWallet: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            BluePageHeaderBack(title: L("set_connected"))
            ScrollView {
                VStack(spacing: 14) {
                    // 소셜 계정은 읽기 전용 — 이 휴대폰의 로그인 상태만
                    HStack(spacing: 16) {
                        if apple { AppleMark() } else { GoogleMark() }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(signedIn == true && account != nil ? (apple ? "Apple" : "Google") : L("set_social_account"))
                                .runText(20, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                            if signedIn == true, let account {
                                Text(account).runText(15, .medium).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        switch signedIn {
                        case true?: V3Chip(text: L("set_account_linked"), tint: .green)
                        case nil: V3Chip(text: L("set_checking"), tint: .gray)
                        case false?: V3Chip(text: L("set_not_connected"), tint: .amber)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .frame(minHeight: 96)
                    .v3Box()
                    .accessibilityElement(children: .combine)
                    if let wallet { ConnectedWalletCard(state: wallet, gift: walletGift, onConnect: onConnectWallet) }
                }
                .padding(.top, 8)
            }
            if signedIn == true {
                VStack(spacing: 0) {
                    V3OutlinedButton(text: L("set_logout"), action: onAskLogout).accessibilityIdentifier("connected-logout")
                    Button(action: onAskDelete) {
                        Text(L("set_delete_account")).runText(17, .bold).foregroundStyle(V3.danger)
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    .accessibilityIdentifier("connected-delete")
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, V3.gutter)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 지갑 주소 카드(안드로이드 `AccountCard` — 주황 칸 56 · 이름 20 Bold · 상태 한 줄 또는 연결됨 칩).
/// 연결 전이거나 서버에서 읽지 못했으면 누르면 지갑 고르기(탭만으로 연결됨을 보이지 않는다)
private struct ConnectedWalletCard: View {
    let state: WalletAddressState
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값) — 있으면 연결 전 줄이 그것을 말한다
    var gift = 0
    let onConnect: () -> Void

    private var canConnect: Bool { state == .notLinked || state == .unknown }

    private var subtitle: String? {
        switch state {
        case .linked: return nil
        case .checking: return L("set_checking")
        case .notLinked: return gift > 0 ? L("wl_address_unlinked", gift) : L("set_wallet_link")
        case .unknown: return L("set_wallet_unknown")
        case .signedOut: return L("set_not_connected")
        }
    }

    var body: some View {
        // 누를 수 없을 때도 흐리게 하지 않는다(안드로이드는 누름만 없다)
        Button(action: { if canConnect { onConnect() } }) {
            HStack(spacing: 16) {
                V3IconTile(systemImage: "wallet.bifold", tint: .amber, size: 56)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("set_wallet_address")).runText(20, .bold).foregroundStyle(StepUpColors.label).lineLimit(1)
                    if let subtitle {
                        Text(subtitle).runText(15, .medium).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if state == .linked { V3Chip(text: L("set_account_linked"), tint: .green) }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(minHeight: 96)
            .v3Box()
            .contentShape(RoundedRectangle(cornerRadius: V3.radius))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(canConnect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("connected-wallet")
    }
}

/// 뒤로 가기가 붙은 머리(BluePage 를 쓰지 않는 화면용)
struct BluePageHeaderBack: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        BluePageHeader(title: title, onBack: { dismiss() })
    }
}

/// 구글 표시 — 56 흰 원 · 옅은 둘레 · 파란 "G"(26 ExtraBold)
private struct GoogleMark: View {
    var body: some View {
        Text("G").runText(26, .extraBold).foregroundStyle(Color(red: 0x42 / 255, green: 0x85 / 255, blue: 0xF4 / 255))
            .frame(width: 56, height: 56)
            .background(Circle().fill(Color.white))
            .overlay(Circle().stroke(Color(red: 0xE3 / 255, green: 0xE6 / 255, blue: 0xEC / 255), lineWidth: 1))
    }
}

/// Apple 표시 — iOS 만(안드로이드에는 Apple 로그인이 없다). 구글 표시와 같은 틀
private struct AppleMark: View {
    var body: some View {
        Image(systemName: "apple.logo").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(Circle().fill(Color.black))
            .overlay(Circle().stroke(Color(red: 0xE3 / 255, green: 0xE6 / 255, blue: 0xEC / 255), lineWidth: 1))
    }
}

/// 빨간 주 버튼(안드로이드 `RunButton(kind = Danger)`)
struct DangerButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).stepUpText(StepUpType.button).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                .background(Capsule().fill(RunTone.dangerText))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }
}

/// 로그아웃 확인 — 취소 · 로그아웃 나란히
private struct LogoutSheet: View {
    let busy: Bool
    let onLogout: () -> Void
    let onCancel: () -> Void

    var body: some View {
        StepUpSheet(title: L("set_logout_title")) {
            Text(L("set_logout_body")).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.label)
        } actions: {
            HStack(spacing: 12) {
                SecondaryButton(title: L("set_cancel"), action: onCancel)
                PrimaryButton(title: L("set_logout"), state: busy ? .loading : .idle, arrow: false, action: onLogout)
                    .accessibilityIdentifier("logout-confirm")
            }
        }
    }
}

/// 계정 삭제 확인 · 처리 중 · 실패 — 지워지는 것 · 크루장 · 크루 채팅 · 되돌릴 수 없음 · 이 폰의 기록
private struct DeleteAccountSheet: View {
    let step: ConnectedAccountsContent.DeleteStep
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        StepUpSheet(title: L("set_delete_title")) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("set_delete_heading")).runText(18, .bold).foregroundStyle(RunTone.label)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(["set_delete_item_runs", "set_delete_item_sup", "set_delete_item_places"], id: \.self) {
                        Text(L($0)).runText(17, .medium).foregroundStyle(RunTone.text)
                    }
                }
                Text(L("set_delete_crew_leader")).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.label)
                Text(L("set_delete_crew_chat")).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.label)
                Rectangle().fill(RunTone.divider).frame(height: 1)
                Text(L("set_delete_cannot_undo")).runText(17, .bold).foregroundStyle(RunTone.dangerText)
                Text(L("set_delete_phone_note")).runText(15, .medium, height: 1.45).foregroundStyle(RunTone.text.opacity(0.9))
                if step == .failed {
                    Text(L("set_delete_failed")).runText(16, .bold, height: 1.45).foregroundStyle(RunTone.dangerText).padding(.top, 6)
                }
            }
        } actions: {
            if step == .deleting {
                PrimaryButton(title: L("set_deleting"), state: .loading, arrow: false) {}
            } else {
                HStack(spacing: 12) {
                    SecondaryButton(title: L("set_cancel"), action: onCancel)
                    DangerButton(title: L("set_delete_action"), action: onDelete).accessibilityIdentifier("delete-confirm")
                }
            }
        }
    }
}

/// 삭제 결과 모름 — 단정하지 않고 같은 요청을 다시 보내지 않는다
private struct DeleteUnknownSheet: View {
    let onContact: () -> Void
    let onClose: () -> Void

    var body: some View {
        StepUpSheet(title: L("set_delete_unknown_title")) {
            VStack(spacing: 14) {
                Text(L("set_delete_unknown_heading")).runText(16, .semibold).foregroundStyle(RunTone.label)
                Text(L("set_delete_unknown_body")).runText(16, .medium, height: 1.55).foregroundStyle(RunTone.label)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        } actions: {
            VStack(spacing: 10) {
                PrimaryButton(title: L("set_contact_options"), arrow: false, action: onContact)
                SecondaryButton(title: L("set_close"), action: onClose)
            }
        }
    }
}

@MainActor
enum AccountSession {
    /// 로그아웃 · 계정 삭제 전 — 달리는 러닝을 끝내 저장하고, 대기실이면 나온다.
    /// [upload] 면 쌓인 러닝을 5초까지 올려 본다(못 올리면 그 계정으로 다시 로그인할 때 올린다 — 러닝 줄에 계정이 적혀 있다)
    static func endRun(model: AppModel, upload: Bool = true) async {
        if model.run.isRecording { model.run.stop() }
        model.run.dismissResult()
        await model.together.leave()
        guard upload else { return }
        let work = Task { await model.run.uploadPending() }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(5))
            work.cancel()
        }
        await work.value
        timeout.cancel()
    }

    static func forgetOnPhone(model: AppModel) async {
        AccountPrefs.forgetAccount()
        InboxStore.shared.forget()
        LinkRouter.shared.forget()
        GoogleSignInFlow.signOut()
        await model.signOut()
    }
}

/// Apple 재인증 — 계정 삭제 때 Apple 토큰 취소에 쓸 authorizationCode 를 받는다(5분 안에 한 번만 쓸 수 있는 값 — 받자마자 서버로)
@MainActor
final class AppleReauth: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<String?, Never>?
    private static var current: AppleReauth?

    /// 닫았거나 실패하면 nil
    static func authorizationCode() async -> String? {
        let reauth = AppleReauth()
        current = reauth
        defer { current = nil }
        return await withCheckedContinuation { continuation in
            reauth.continuation = continuation
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = []
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = reauth
            controller.presentationContextProvider = reauth
            controller.performRequests()
        }
    }

    private func finish(_ code: String?) {
        continuation?.resume(returning: code)
        continuation = nil
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode
            .flatMap { String(data: $0, encoding: .utf8) }
        MainActor.assumeIsolated { finish(code) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated { finish(nil) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.stepUpTopViewController?.view.window ?? ASPresentationAnchor()
        }
    }
}
