import AuthenticationServices
import SwiftUI

/// 연결된 계정(안드로이드 `ConnectedAccountsScreen` — 시안 13): 로그인한 계정 카드, 아래 로그아웃(테두리 버튼) · 빨간 글 계정 삭제.
///
/// - 로그아웃: 이 폰의 로그인 · 사본만 지운다(서버 기록은 그대로 — 같은 계정으로 다시 들어오면 돌아온다).
///   달리는 중이면 안드로이드처럼 러닝을 끝내 저장하고(잠깐 올려 보고, 못 올린 것은 그 계정으로 다시 들어올 때 올린다) 나간다.
/// - 계정 삭제(`account_delete`, 5.1.1(v)): 서버가 지웠다고 답한 뒤에만 이 폰을 정리한다. 응답을 잃으면 "모름" — 다시 보내지 않고 문의로.
///   Apple 로 로그인한 계정이면 확인 뒤 Apple 재인증으로 authorizationCode 를 받아 `apple-revoke` 로 토큰을 취소하고(실패해도 이어 간다) 지운다.
struct ConnectedAccountsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    enum DeleteStep: Equatable { case closed, confirm, deleting, failed, unknown }

    @State private var askLogout = false
    @State private var loggingOut = false
    @State private var step: DeleteStep = .closed

    private var api: AccountAPI { AccountAPI(service: model.service) }

    var body: some View {
        SettingsPage(title: L("set_connected")) {
            accountCard
            VStack(spacing: 14) {
                Button {
                    askLogout = true
                } label: {
                    Text(L("set_logout"))
                        .stepUpText(StepUpType.button)
                        .foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .overlay(Capsule().stroke(StepUpColors.separator, lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScale())
                .disabled(loggingOut || step == .deleting)
                .accessibilityIdentifier("settings-logout")

                Button {
                    step = .confirm
                } label: {
                    Text(step == .deleting ? L("set_deleting") : L("set_delete_account"))
                        .stepUpText(StepUpType.rowTitle)
                        .foregroundStyle(StepUpColors.live)
                        .frame(minHeight: 44)
                }
                .disabled(step == .deleting || loggingOut)
                .accessibilityIdentifier("settings-delete-account")

                if step == .failed { SettingsNote(text: L("set_delete_failed"), isError: true) }
            }
            .padding(.top, 8)
        }
        .confirmationDialog(L("set_logout_title"), isPresented: $askLogout, titleVisibility: .visible) {
            Button(L("set_logout"), role: .destructive) { Task { await logout() } }
            Button(L("set_cancel"), role: .cancel) {}
        } message: {
            Text(L("set_logout_body"))
        }
        .sheet(isPresented: Binding(get: { step == .confirm }, set: { if !$0, step == .confirm { step = .closed } })) {
            DeleteConfirmSheet { Task { await delete() } } onCancel: { step = .closed }
                .presentationDetents([.large])
        }
        .alert(L("set_delete_unknown_title"), isPresented: Binding(get: { step == .unknown }, set: { if !$0 { step = .closed } })) {
            Button(L("set_contact_mail")) { if let url = SettingsView.mailURL { openURL(url) } }
            Button(L("set_close"), role: .cancel) {}
        } message: {
            Text(L("set_delete_unknown_heading") + "\n" + L("set_delete_unknown_body"))
        }
    }

    private var accountCard: some View {
        let apple = api.signedInWithApple
        return HStack(spacing: 16) {
            ZStack {
                Circle().fill(apple ? Color.black : Color.white)
                if apple {
                    Image(systemName: "apple.logo").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
                } else {
                    Text("G").font(.system(size: 26, weight: .heavy)).foregroundStyle(Color(red: 0x42 / 255, green: 0x85 / 255, blue: 0xF4 / 255))
                }
            }
            .frame(width: 56, height: 56)
            .overlay(Circle().stroke(Color(white: 0.9), lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(apple ? "Apple" : "Google").stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                Text(api.email ?? L("pv3_google_signed_in"))
                    .stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(2)
            }
            Spacer()
            Text(L("set_connected"))
                .stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.success)
        }
        .padding(18)
        .frame(minHeight: 96)
        .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.card))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(StepUpColors.rim, lineWidth: 1))
        .accessibilityElement(children: .combine)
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
                step = .closed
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

/// 이 폰에서 계정을 잊는다 — 로그아웃 · 계정 삭제(서버가 지운 뒤) 둘 다(안드로이드 `forgetAccountOnPhone`).
/// 서버 기록은 건드리지 않는다. 로그인 표시는 맨 마지막에 지운다(그 순간 첫 화면이 로그인으로 바뀐다)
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
        LinkRouter.shared.forget()
        GoogleSignInFlow.signOut()
        await model.signOut()
    }
}

/// 계정 삭제 확인(시안 13 아래 · 안드로이드 `DeleteConfirmSheet`) — 지워지는 것 · 되돌릴 수 없음 · 크루장 · 이 폰의 기록
private struct DeleteConfirmSheet: View {
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("set_delete_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label).padding(.top, 24)
            Text(L("set_delete_heading")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(["set_delete_item_runs", "set_delete_item_sup", "set_delete_item_places"], id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(StepUpColors.tertiaryLabel).frame(width: 5, height: 5)
                        Text(L(key)).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                    }
                }
            }
            Text(L("set_delete_crew_leader")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            Text(L("set_delete_phone_note")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            Text(L("set_delete_cannot_undo")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.live)
            Spacer()
            Button(action: onDelete) {
                Text(L("set_delete_action"))
                    .stepUpText(StepUpType.button)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                    .background(Capsule().fill(StepUpColors.live))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("settings-delete-confirm")
            Button(action: onCancel) {
                Text(L("set_cancel")).stepUpText(StepUpType.button).foregroundStyle(StepUpColors.label)
                    .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
            }
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 16)
        .background(StepUpColors.elevated.ignoresSafeArea())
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
