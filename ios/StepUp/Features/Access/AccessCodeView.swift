import SwiftUI

/// 접속 코드가 필요한 사람의 화면 — 로그인 화면 위 가운데 창(안드로이드 `AccessCodeModal`).
/// X 는 창만 닫는다(앱에 들이지 않는다). 그 뒤 로그인 화면의 구글 버튼 · Apple 로그인이 창을 다시 연다.
/// 창 밖을 눌러서는 닫히지 않는다.
struct AccessCodeHost: View {
    @State private var open = true

    var body: some View {
        ZStack {
            LoginView(onReopenAccess: { open = true })
                .accessibilityHidden(open)
            if open {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .transition(.opacity)
                AccessCodeView(onClose: { open = false })
                    .padding(.horizontal, 20)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: open)
    }
}

/// 접속 코드 입력(서버 0079) — 창 하나
struct AccessCodeView: View {
    @Environment(AppModel.self) private var model

    var onClose: () -> Void = {}

    @State private var code = ""
    @State private var busy = false
    @State private var errorKey: String?
    @FocusState private var focused: Bool

    private var status: AccessStatus { model.access.state ?? AccessStatus() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Text(L(status.mode == "OPEN_BETA" ? "access_title_open_beta" : "access_title_closed_beta"))
                    .stepUpText(StepUpType.section)
                    .foregroundStyle(StepUpColors.label)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(L("common_close"))
                .accessibilityIdentifier("access-close")
                .padding(.top, -10)
                .padding(.trailing, -10)
            }
            Text(L(status.revoked ? "access_body_revoked" : (status.mode == "OPEN_BETA" ? "access_body_open_beta" : "access_body_closed_beta")))
                .stepUpText(StepUpType.body)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            TextField(L("access_code_label"), text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.go)
                .onSubmit { if AccessCodeText.ready(code) { Task { await redeem() } } }
                .stepUpText(StepUpType.rowTitle)
                .padding(.horizontal, 16)
                .frame(height: StepUpMetrics.buttonHeight)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
                .disabled(status.revoked)
                .accessibilityIdentifier("access-code-field")
                .onChange(of: code) { _, new in
                    let picked = AccessCodeText.pasted(new)
                    if picked != new { code = picked }
                }

            if let errorKey {
                Text(L(errorKey)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live)
            }

            PrimaryButton(
                title: L("access_enter"),
                state: busy ? .loading : (!AccessCodeText.ready(code) || status.revoked ? .disabled : .idle),
                arrow: false
            ) {
                Task { await redeem() }
            }
            .accessibilityIdentifier("access-enter")
            if model.access.failed {
                Button(L("access_check_again")) { Task { await model.refreshAccess() } }
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            Button(L("access_other_account")) {
                Task {
                    await PushManager.shared.unregister(service: model.service)
                    await AccountSession.forgetOnPhone(model: model)
                }
            }
            .stepUpText(StepUpType.smallButton)
            .foregroundStyle(StepUpColors.secondaryLabel)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.elevated))
        .accessibilityAddTraits(.isModal)
    }

    private func redeem() async {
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
