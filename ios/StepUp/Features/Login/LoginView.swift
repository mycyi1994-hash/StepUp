import AuthenticationServices
import SwiftUI

/// 로그인 — 구글(안드로이드와 같은 계정) + Apple 로 로그인(App Store 심사 지침 4.8).
/// 모양은 안드로이드 `LoginContent`: 로고 → 큰 제목 → 한 줄 → 버튼 위 안내 칸(확인 중 · 끊김 · 실패) → 버튼.
/// 아래 동의 문구 · 약관 링크는 없다(안드로이드 2026-10-29 — 약관은 설정 › 개인정보와 앱 권한).
///
/// 접속 코드가 필요한 사람은 이 화면 위에 접속 코드 창이 뜬다([AccessCodeHost]). 창을 닫으면 이 화면만 남고,
/// 구글 버튼은 창을 다시 연다([onReopenAccess] — 안드로이드 "X 는 창만 닫고 구글 버튼이 다시 연다").
struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    /// 접속 코드 창을 닫은 채 이 화면을 보는 중 — 구글 버튼이 창을 다시 연다
    var onReopenAccess: (() -> Void)? = nil

    enum Notice: Equatable { case offline, failed }

    @State private var busy = false
    @State private var notice: Notice?
    @State private var appleNonce = Nonce.make()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image("Wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 26)
                    .accessibilityLabel("StepUp")
                    .padding(.top, 20)
                Text(L("onb_login_headline"))
                    .font(StepUpFont.sans(38, .extraBold, relativeTo: .largeTitle))
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 36)
                Text(L("onb_login_subtitle"))
                    .stepUpText(StepUpType.body)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .padding(.top, 16)
                Spacer(minLength: 40)
                noticeSlot
                buttons.padding(.top, 14)
            }
            .padding(.horizontal, StepUpMetrics.titleGutter)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, minHeight: 560, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(StepUpColors.background.ignoresSafeArea())
    }

    /// 버튼 위 안내 칸 — 가장 긴 안내 높이를 늘 잡아 두어 버튼 자리가 움직이지 않는다
    private var noticeSlot: some View {
        VStack(spacing: 6) {
            if busy {
                Text(L("onb_login_verifying")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
            } else if let notice {
                Text(L(notice == .offline ? "onb_login_offline_title" : "onb_login_failed_title"))
                    .stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                Text(L(notice == .offline ? "onb_login_offline_body" : "onb_login_failed_body"))
                    .stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .bottom)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            PrimaryButton(
                title: busy ? L("login_google_progress") : L("login_google"),
                state: busy ? .loading : (model.service.config.googleConfigured || onReopenAccess != nil ? .idle : .disabled),
                arrow: false
            ) {
                if let onReopenAccess { onReopenAccess() } else { Task { await signInWithGoogle() } }
            }
            .accessibilityIdentifier("login-google")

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
            .accessibilityIdentifier("login-apple")
        }
    }

    static func notice(of error: Error) -> Notice {
        (error as? URLError) != nil || (error as NSError).domain == NSURLErrorDomain ? .offline : .failed
    }

    private func signInWithGoogle() async {
        busy = true
        notice = nil
        defer { busy = false }
        let nonce = Nonce.make()
        do {
            let tokens = try await GoogleSignInFlow.signIn(nonce: nonce)
            try await model.service.signInWithGoogle(idToken: tokens.idToken, accessToken: tokens.accessToken, nonce: nonce.raw)
        } catch GoogleSignInFlow.FlowError.cancelled {
            // 사람이 닫았다
        } catch {
            notice = Self.notice(of: error)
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
                notice = .failed
                return
            }
            busy = true
            notice = nil
            defer { busy = false }
            do {
                try await model.service.signInWithApple(idToken: idToken, nonce: appleNonce.raw)
            } catch {
                notice = Self.notice(of: error)
                return
            }
            // Apple 은 이름을 첫 로그인에만 준다 — 받았으면 바로 서버 이름으로(크루 명단 · 대기실이 서버 이름을 본다).
            // 접속 코드 전이라 서버가 막으면 폰에 남겨 두고 내 정보가 다음에 다시 보낸다
            if let name = AppleName.of(credential.fullName) {
                let api = AccountAPI(service: model.service)
                AccountPrefs.nickname = name
                if await api.setName(name) { AccountPrefs.markNicknameSynced(owner: api.owner, name: name) }
            }
            onReopenAccess?()
        case .failure(let error):
            // 사람이 닫았으면 조용히
            if (error as? ASAuthorizationError)?.code != .canceled { notice = .failed }
        }
    }
}
