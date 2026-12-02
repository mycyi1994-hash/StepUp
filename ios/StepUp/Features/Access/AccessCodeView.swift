import SwiftUI

/// 접속 코드 입력(서버 0079) — 막힌 사람만 본다(안드로이드 `AccessCodeScreen` 의 뼈대. 모달 모양은 나중에 시안대로).
struct AccessCodeView: View {
    @Environment(AppModel.self) private var model

    @State private var code = ""
    @State private var busy = false
    @State private var errorKey: String?

    private var status: AccessStatus { model.access.state ?? AccessStatus() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Text(L(status.mode == "OPEN_BETA" ? "access_title_open_beta" : "access_title_closed_beta"))
                .stepUpText(StepUpType.largeTitle)
                .foregroundStyle(StepUpColors.label)
            Text(L(status.revoked ? "access_body_revoked" : (status.mode == "OPEN_BETA" ? "access_body_open_beta" : "access_body_closed_beta")))
                .stepUpText(StepUpType.body)
                .foregroundStyle(StepUpColors.secondaryLabel)

            TextField(L("access_code_label"), text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .stepUpText(StepUpType.rowTitle)
                .padding(.horizontal, 16)
                .frame(height: StepUpMetrics.buttonHeight)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
                .disabled(status.revoked)
                .onChange(of: code) { _, new in
                    let picked = AccessCodeText.pasted(new)
                    if picked != new { code = picked }
                }

            if let errorKey {
                Text(L(errorKey)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live)
            }
            if model.access.failed {
                Button(L("access_check_again")) { Task { await model.refreshAccess() } }
                    .stepUpText(StepUpType.smallButton)
                    .foregroundStyle(StepUpColors.accentText)
            }
            Spacer()

            PrimaryButton(
                title: L("access_enter"),
                state: busy ? .loading : (!AccessCodeText.ready(code) || status.revoked ? .disabled : .idle),
                arrow: false
            ) {
                Task { await redeem() }
            }
            Button(L("access_other_account")) { Task { await model.signOut() } }
                .stepUpText(StepUpType.smallButton)
                .foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, StepUpMetrics.titleGutter)
        .padding(.bottom, 24)
        .background(StepUpColors.background.ignoresSafeArea())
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
