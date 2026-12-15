import AuthenticationServices
import SwiftUI

/// 로그인 — 구글(안드로이드와 같은 계정) + Apple 로 로그인(App Store 심사 지침 4.8 — iOS 만 다르다).
/// 그림은 [LoginContent](안드로이드 `LoginContent` 한 줄씩), 로그인 흐름은 여기.
///
/// 접속 코드가 필요한 사람은 이 화면 위에 접속 코드 창이 뜬다([AccessCodeHost]). 창을 닫으면 이 화면만 남고,
/// 구글 버튼은 창을 다시 연다([onReopenAccess]).
struct LoginView: View {
    @Environment(AppModel.self) private var model

    var onReopenAccess: (() -> Void)? = nil

    @State private var busy = false
    @State private var notice: LoginContent.Notice?
    @State private var appleNonce = Nonce.make()

    var body: some View {
        LoginContent(
            busy: busy, notice: notice,
            googleEnabled: model.service.config.googleConfigured || onReopenAccess != nil,
            onGoogle: {
                if let onReopenAccess { onReopenAccess() } else { Task { await signInWithGoogle() } }
            },
            onAppleRequest: { request in
                appleNonce = Nonce.make()
                request.requestedScopes = [.fullName, .email]
                request.nonce = appleNonce.hashed
            },
            onAppleDone: { result in Task { await finishApple(result) } }
        )
    }

    static func notice(of error: Error) -> LoginContent.Notice {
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

/// 로그인 그림(안드로이드 `LoginContent`) — 로고(26) → 큰 제목(38 ExtraBold · 줄 1.25) → 한 줄(17) → 아치 강변(위 반원 · 코발트 둘레) →
/// 아치에 걸친 안내 칸(확인 중 · 끊김 · 실패 · 시작 안내, 높이 112 고정) → Google 버튼(흰 면 · 58 · 둥근 18) → Apple 버튼(iOS 만).
/// 아래 동의 문구 · 약관 링크는 없다(안드로이드 2026-10-29).
struct LoginContent: View {
    enum Notice: Equatable { case offline, failed }

    let busy: Bool
    let notice: Notice?
    var googleEnabled = true
    var onGoogle: () -> Void = {}
    var onAppleRequest: (ASAuthorizationAppleIDRequest) -> Void = { _ in }
    var onAppleDone: (Result<ASAuthorization, Error>) -> Void = { _ in }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let archRatio: CGFloat = 238 / 319
    private static let noticeSlot: CGFloat = 112
    private static let noticeOverlap: CGFloat = 36

    var body: some View {
        GeometryReader { geo in
            let arch = archHeight(geo.size.height)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Image("Wordmark").resizable().scaledToFit().frame(height: 26).accessibilityLabel("StepUp").padding(.top, 20)
                    Text(L("onb_login_headline"))
                        .font(StepUpFont.sans(38, .extraBold)).tracking(38 * -0.03).lineSpacing(38 * 0.07)
                        .foregroundStyle(RunTone.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 36)
                    Text(L("onb_login_subtitle")).runText(17, .medium, height: 1.45).foregroundStyle(RunTone.label).padding(.top, 16)
                    ZStack(alignment: .top) {
                        LoginArch(height: arch, width: arch * Self.archRatio)
                        noticeSlot.frame(minHeight: Self.noticeSlot, alignment: .bottom).padding(.top, arch - Self.noticeOverlap)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
                    GoogleButton(busy: busy, enabled: googleEnabled && !busy, action: onGoogle).padding(.top, 14)
                    SignInWithAppleButton(.continue, onRequest: onAppleRequest, onCompletion: onAppleDone)
                        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                        .frame(height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .disabled(busy)
                        .padding(.top, 12)
                        .accessibilityIdentifier("login-apple")
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .padding(.bottom, 18)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(RunTone.screen.ignoresSafeArea())
    }

    /// 아치 높이 — 작은 화면 · 큰 글씨에서 풍경부터 줄인다
    private func archHeight(_ screen: CGFloat) -> CGFloat {
        if typeSize >= .xxLarge { return 150 }
        if screen < 700 { return 170 }
        if screen < 780 { return 220 }
        if screen < 860 { return 270 }
        return 310
    }

    @ViewBuilder private var noticeSlot: some View {
        Group {
            if busy {
                caption(L("onb_login_verifying"))
            } else if let notice {
                VStack(spacing: 6) {
                    Text(L(notice == .offline ? "onb_login_offline_title" : "onb_login_failed_title")).runText(20, .bold, height: 1.3)
                        .foregroundStyle(RunTone.text)
                    Text(L(notice == .offline ? "onb_login_offline_body" : "onb_login_failed_body")).runText(15, .medium, height: 1.5)
                        .foregroundStyle(RunTone.label)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.bottom, 2)
            } else {
                caption(L("onb_login_caption"))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func caption(_ text: String) -> some View {
        Text(text).runText(16, .medium, height: 1.45).foregroundStyle(RunTone.label)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.bottom, 4)
    }
}

/// 아치 강변 — 위가 반원인 창(코발트 → 투명 둘레 1.5), 아래로 바닥색에 녹는다
private struct LoginArch: View {
    let height: CGFloat
    let width: CGFloat

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: width / 2, topTrailingRadius: width / 2)
        ZStack {
            StepUpColors.pair(light: 0xFFEFEFF4, dark: 0xFF151C2D)
            if let image = BundleImage.named("home_banner_blue_night") {
                Image(uiImage: image).resizable().scaledToFill().frame(width: width, height: height).clipped()
            }
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: RunTone.screen.opacity(0.10), location: 0.72),
                                   .init(color: RunTone.screen, location: 1)], startPoint: .top, endPoint: .bottom)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.stroke(LinearGradient(stops: [.init(color: RunTone.cobalt, location: 0), .init(color: RunTone.cobalt.opacity(0.5), location: 0.7),
                                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

/// Google 버튼 — 흰 면 · 공식 G(24) · 시스템 글꼴 16 Medium(Google 규칙), 확인 중이면 옅은 파란 회색 면 · 도는 표시
private struct GoogleButton: View {
    let busy: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if let g = BundleImage.named("google_g") { Image(uiImage: g).resizable().frame(width: 24, height: 24) }
                HStack(spacing: 12) {
                    if busy { ProgressView().tint(Color(red: 7 / 255, green: 0x54 / 255, blue: 1)).frame(width: 20, height: 20) }
                    Text(L(busy ? "login_google_progress" : "login_google")).font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color(red: 0x1F / 255, green: 0x1F / 255, blue: 0x1F / 255))
                }
                .frame(maxWidth: .infinity)
                Color.clear.frame(width: 24, height: 24)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 18).fill(busy ? Color(red: 0xA9 / 255, green: 0xBC / 255, blue: 0xDB / 255) : .white))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(busy ? Color(red: 0x9F / 255, green: 0xB3 / 255, blue: 0xD4 / 255)
                                                                    : Color(red: 0xD7 / 255, green: 0xDE / 255, blue: 0xEA / 255), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("login-google")
    }
}
