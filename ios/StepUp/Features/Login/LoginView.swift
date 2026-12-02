import AuthenticationServices
import SwiftUI

/// 로그인 — 구글(안드로이드와 같은 계정) + Apple 로 로그인(App Store 심사 지침 4.8).
/// 접속 코드 · 첫 설정은 로그인 뒤 [RootView] 가 정한다.
struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    @State private var busy = false
    @State private var failed = false
    @State private var appleNonce = Nonce.make()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Text(L("onb_login_headline"))
                .stepUpText(StepUpType.largeTitle)
                .foregroundStyle(StepUpColors.label)
            Text(L("onb_login_subtitle"))
                .stepUpText(StepUpType.body)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .padding(.top, 12)
            Spacer()

            if failed {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("onb_login_failed_title")).stepUpText(StepUpType.rowTitle)
                    Text(L("onb_login_failed_body")).stepUpText(StepUpType.caption)
                }
                .foregroundStyle(StepUpColors.live)
                .padding(.bottom, 16)
            }

            VStack(spacing: 12) {
                PrimaryButton(
                    title: busy ? L("login_google_progress") : L("login_google"),
                    state: busy ? .loading : (model.service.config.googleConfigured ? .idle : .disabled),
                    arrow: false
                ) {
                    Task { await signInWithGoogle() }
                }

                SignInWithAppleButton(.continue) { request in
                    appleNonce = Nonce.make()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = appleNonce.hashed
                } onCompletion: { result in
                    Task { await finishApple(result) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: StepUpMetrics.buttonHeight)
                .clipShape(Capsule())
                .disabled(busy)
            }
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StepUpColors.background.ignoresSafeArea())
    }

    private func signInWithGoogle() async {
        busy = true
        failed = false
        defer { busy = false }
        let nonce = Nonce.make()
        do {
            let tokens = try await GoogleSignInFlow.signIn(nonce: nonce)
            try await model.service.signInWithGoogle(idToken: tokens.idToken, accessToken: tokens.accessToken, nonce: nonce.raw)
        } catch GoogleSignInFlow.FlowError.cancelled {
            // 사람이 닫았다
        } catch {
            failed = true
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let data = credential.identityToken,
                let idToken = String(data: data, encoding: .utf8)
            else {
                failed = true
                return
            }
            busy = true
            failed = false
            defer { busy = false }
            do {
                try await model.service.signInWithApple(idToken: idToken, nonce: appleNonce.raw)
            } catch {
                failed = true
            }
        case .failure(let error):
            // 사람이 닫았으면 조용히
            if (error as? ASAuthorizationError)?.code != .canceled { failed = true }
        }
    }
}
