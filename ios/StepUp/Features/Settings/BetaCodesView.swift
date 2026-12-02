import SwiftUI

/// 베타 초대 코드(안드로이드 `BetaCodesScreen` — 시안 17): "이번 주에 만들 수 있어요 N개"(0 이면 다시 만들 수 있는 때), 만든 코드(보내기 · 썼어요 ·
/// 기한 지남 · 닫힘), 코드 만들기. 한도 · 기한은 모두 서버(0134 — 굴러가는 7일에 하나)
struct BetaCodesView: View {
    @Environment(AppModel.self) private var model

    @State private var status: BetaCodeStatus?
    @State private var codes: [BetaCodeRow]?
    @State private var loadFailed = false
    @State private var making = false
    @State private var refusal: String?

    private var api: AccountAPI { AccountAPI(service: model.service) }

    var body: some View {
        SettingsPage(title: L("beta_codes_title")) {
            leftCard
            if let refusal { SettingsNote(text: refusal, isError: true) }
            Text(L("pv3_bc_made")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            if loadFailed {
                SettingsNote(text: L("beta_codes_failed"), isError: true)
            } else if let codes {
                if codes.isEmpty {
                    SettingsNote(text: L("beta_codes_empty"))
                } else {
                    SettingsGroup {
                        ForEach(Array(codes.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { SettingsDivider(inset: 18) }
                            CodeRow(row: row, appLink: appLink)
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(
                title: L("beta_codes_make"),
                state: making ? .loading : ((status?.canIssue ?? false) && (status?.codesLeft ?? 0) > 0 ? .idle : .disabled),
                arrow: false
            ) {
                Task { await make() }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 12)
            .accessibilityIdentifier("beta-codes-make")
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var leftCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("pv3_bc_week")).font(StepUpFont.sans(16, .semibold)).foregroundStyle(.white.opacity(0.85))
            NumberWithUnit(value: status.map { "\($0.canIssue ? $0.codesLeft : 0)" } ?? "—", unit: L("pv3_unit_count"), size: 48, color: .white)
            if let status, status.codesLeft == 0, let next = status.nextAt {
                Text(L("pv3_bc_next", Self.whenText(next))).font(StepUpFont.sans(15, .semibold)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 28).fill(StepUpColors.primary))
        .accessibilityElement(children: .combine)
    }

    /// 코드를 받은 사람이 앱을 받을 곳 — App Store 번호가 있으면 그 주소, 없으면 홈페이지
    private var appLink: String {
        model.service.config.appStoreURL?.absoluteString ?? "https://\(AppLink.host)"
    }

    static func whenText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("MMMdHHmm")
        return formatter.string(from: date)
    }

    private func load() async {
        async let s = api.betaCodeStatus()
        async let c = api.myBetaCodes()
        let (statusRead, codesRead) = await (s, c)
        if let statusRead { status = statusRead }
        codes = codesRead ?? codes
        loadFailed = codesRead == nil && codes == nil
    }

    private func make() async {
        making = true
        refusal = nil
        defer { making = false }
        switch await api.issueBetaCode() {
        case .made:
            break
        case .refused(let why, let next):
            refusal = L(why.textKey) + (next.map { " " + L("pv3_bc_next", Self.whenText($0)) } ?? "")
        case .failed:
            refusal = L("access_error_network")
        }
        await load()
    }
}

private struct CodeRow: View {
    let row: BetaCodeRow
    let appLink: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.code).font(StepUpFont.number(24)).foregroundStyle(StepUpColors.label).textSelection(.enabled)
                if row.statusKey == nil, let expires = row.expiresAt {
                    Text(L("beta_code_open", BetaCodesView.whenText(expires)))
                        .stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            Spacer()
            if let key = row.statusKey {
                Text(L(key)).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.tertiaryLabel)
            } else {
                ShareLink(item: L("beta_code_share_text", row.code, appLink)) {
                    Text(L("pv3_bc_send"))
                        .stepUpText(StepUpType.smallButton)
                        .foregroundStyle(StepUpColors.onPrimary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(StepUpColors.primary))
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: StepUpMetrics.rowMinHeight)
    }
}
