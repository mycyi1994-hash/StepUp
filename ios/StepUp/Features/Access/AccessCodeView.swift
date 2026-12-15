import SwiftUI

/// 접속 코드가 필요한 사람의 화면 — 로그인 화면 위 가운데 창(안드로이드 `AccessCodeModal`). 뒤는 검정 32% 딤.
/// X 는 창만 닫는다(앱에 들이지 않는다). 그 뒤 로그인 화면의 구글 버튼 · Apple 로그인이 창을 다시 연다. 창 밖을 눌러서는 닫히지 않는다.
struct AccessCodeHost: View {
    @State private var open = true

    var body: some View {
        ZStack {
            LoginView(onReopenAccess: { open = true })
                .accessibilityHidden(open)
            if open {
                Color.black.opacity(0.32).ignoresSafeArea()
                AccessCodeView(onClose: { open = false })
            }
        }
    }
}

/// 접속 코드 입력(서버 0079) — 값 · 서버 호출
struct AccessCodeView: View {
    @Environment(AppModel.self) private var model

    var onClose: () -> Void = {}

    @State private var code = ""
    @State private var busy = false
    @State private var errorKey: String?

    var body: some View {
        AccessCodeModalContent(
            status: model.access.state ?? AccessStatus(), code: $code, busy: busy, errorKey: errorKey, failed: model.access.failed,
            onClose: onClose,
            onEnter: { Task { await redeem() } },
            onCheckAgain: { Task { await model.refreshAccess() } },
            onSignOut: {
                Task {
                    await PushManager.shared.unregister(service: model.service)
                    await AccountSession.forgetOnPhone(model: model)
                }
            }
        )
        .onChange(of: code) { _, _ in errorKey = nil }
    }

    private func redeem() async {
        guard !busy else { return }
        busy = true
        errorKey = nil
        defer { busy = false }
        do {
            let result = try await model.service.redeem(code: code.trimmingCharacters(in: .whitespacesAndNewlines))
            if result.ok {
                await model.refreshAccess()
            } else {
                errorKey = AccessRedeemResult.errorKey(result.error)
            }
        } catch {
            errorKey = AccessRedeemResult.errorKey(nil)
        }
    }
}

/// 창 그림 — 폭 최대 440 · 모서리 24 · elevated 면 · 안쪽 20. 제목(section) · X(48) → 본문(body) → 코드 칸 → 오류 → 들어가기 →
/// (다시 확인) → 다른 계정으로 로그인
struct AccessCodeModalContent: View {
    let status: AccessStatus
    @Binding var code: String
    let busy: Bool
    let errorKey: String?
    let failed: Bool
    var onClose: () -> Void = {}
    var onEnter: () -> Void = {}
    var onCheckAgain: () -> Void = {}
    var onSignOut: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                card
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .center)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var card: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(L(status.mode == "OPEN_BETA" ? "access_title_open_beta" : "access_title_closed_beta"))
                        .stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(StepUpColors.secondaryLabel).frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("common_close"))
                    .accessibilityIdentifier("access-close")
                }
                Text(L(status.revoked ? "access_body_revoked" : (status.mode == "OPEN_BETA" ? "access_body_open_beta" : "access_body_closed_beta")))
                    .stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                if !status.revoked {
                    FormField(label: L("access_code_label"), text: $code, placeholder: "XXXX-XXXX", enabled: !busy)
                        .padding(.top, 20)
                        .accessibilityIdentifier("access-code-field")
                        .onChange(of: code) { _, new in
                            let picked = String(AccessCodeText.pasted(new).prefix(40))
                            if picked != new { code = picked }
                        }
                    if let errorKey {
                        Text(L(errorKey)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live).padding(.top, 8)
                            .accessibilityIdentifier("access-error")
                    }
                    PrimaryButton(
                        title: L("access_enter"),
                        state: busy ? .loading : (code.filter { $0.isLetter || $0.isNumber }.count < 6 ? .disabled : .idle),
                        arrow: false,
                        action: onEnter
                    )
                    .padding(.top, 20)
                    .accessibilityIdentifier("access-enter")
                } else {
                    Spacer().frame(height: 20)
                }
                if failed {
                    textButton(L("access_check_again"), action: onCheckAgain).padding(.top, 4)
                }
                textButton(L("access_other_account"), action: onSignOut).padding(.top, failed ? 0 : 4)
            }
            .padding(20)
            .frame(maxWidth: 440)
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.elevated))
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).stepUpText(StepUpType.smallButton).foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

/// 입력 칸(안드로이드 `FormField`) — 위 이름(15 SemiBold), 아래 칸(높이 56 · 모서리 fieldRadius · 채움)
struct FormField: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    var enabled = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).runText(15, .semibold).foregroundStyle(StepUpColors.secondaryLabel)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
                .disabled(!enabled)
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
        }
    }
}
