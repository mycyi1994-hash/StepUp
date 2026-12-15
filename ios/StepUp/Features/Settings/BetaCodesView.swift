import SwiftUI

/// 베타 초대 코드(안드로이드 `BetaCodesScreen` · `BetaCodesContent`) — 파란 빗금 카드(이번 주에 만들 수 있어요 N개 · 다시 만들 수 있는 때),
/// 만든 코드(보내기 · 썼어요 · 기한 지남 · 닫힘), 아래 코드 만들기. 한도 · 기한은 모두 서버(0134)
struct BetaCodesView: View {
    @Environment(AppModel.self) private var model

    @State private var status: BetaCodeStatus?
    @State private var codes: [BetaCodeRow]?
    @State private var failed = false
    @State private var busy = false
    @State private var message: String?

    private var api: AccountAPI { AccountAPI(service: model.service) }

    var body: some View {
        BetaCodesContent(status: status, codes: codes, failed: failed, busy: busy, message: message,
                         appLink: "https://\(AppLink.host)", onMake: { Task { await make() } })
            .task { await load() }
            .refreshable { await load() }
    }

    private func load() async {
        async let s = api.betaCodeStatus()
        async let c = api.myBetaCodes()
        let (statusRead, codesRead) = await (s, c)
        if let statusRead { status = statusRead }
        if let codesRead { codes = codesRead }
        failed = codesRead == nil && codes == nil
    }

    private func make() async {
        busy = true
        message = nil
        defer { busy = false }
        switch await api.issueBetaCode() {
        case .made: break
        case .refused(let why, _): message = L(why.textKey)
        case .failed: message = L("access_error_network")
        }
        await load()
    }
}

/// 상태 없는 그림(화면 캡처가 바로 그린다)
struct BetaCodesContent: View {
    let status: BetaCodeStatus?
    let codes: [BetaCodeRow]?
    let failed: Bool
    let busy: Bool
    let message: String?
    var appLink = "https://stepupcrew.com"
    var onMake: () -> Void = {}

    private var left: Int { status?.codesLeft ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            BluePageHeaderBack(title: L("beta_codes_title")).padding(.horizontal, V3.gutter)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    StripedBlueCard {
                        VStack(alignment: .leading, spacing: 0) {
                            if let s = status, s.canIssue {
                                Text(L("pv3_bc_week")).runText(16, .semibold).foregroundStyle(V3.stripeLabel)
                                V3Number(value: "\(left)", unit: L("pv3_unit_count"), color: .white, unitColor: .white, size: 64, unitSize: 22)
                                if left <= 0, let next = s.nextAt {
                                    Text(L("pv3_bc_next", Self.format(next, L("beta_codes_next_format")))).runText(15, .semibold)
                                        .foregroundStyle(V3.stripeLabel).padding(.top, 6)
                                }
                            } else {
                                Text(L("beta_codes_not_allowed")).runText(17, .bold).foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 22)
                    }
                    if let message {
                        Text(message).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.live).padding(.top, 10)
                    }
                    Text(L("pv3_bc_made")).font(StepUpFont.sans(21, .extraBold)).tracking(21 * -0.04).foregroundStyle(StepUpColors.label)
                        .padding(.top, 22).padding(.bottom, 10).padding(.leading, 4)
                    if failed {
                        Text(L("beta_codes_failed")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                    } else if let codes {
                        if codes.isEmpty {
                            Text(L("beta_codes_empty")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                        } else {
                            V3Group {
                                ForEach(Array(codes.enumerated()), id: \.element.id) { index, row in
                                    if index > 0 { V3Divider() }
                                    CodeRow(row: row, appLink: appLink)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, V3.gutter)
                .padding(.vertical, 8)
            }
            PrimaryButton(
                title: L("beta_codes_make"),
                state: busy ? .loading : (status?.canIssue != true || left <= 0 ? .disabled : .idle),
                action: onMake
            )
            .padding(.horizontal, V3.gutter)
            .padding(.vertical, 16)
            .accessibilityIdentifier("beta-codes-make")
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    /// 안드로이드 DateTimeFormatter 무늬(M월 d일 HH:mm)를 그대로
    static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

/// 코드 한 줄 — 코드(24 · 자간 0.06em) · 만든 날(15), 쓸 수 있으면 "보내기" 칩, 아니면 상태 글
private struct CodeRow: View {
    let row: BetaCodeRow
    let appLink: String

    var body: some View {
        let open = row.status == "OPEN"
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.code).numberText(24).tracking(24 * 0.06)
                    .foregroundStyle(open ? StepUpColors.label : StepUpColors.secondaryLabel).lineLimit(1)
                if let created = row.createdAt {
                    Text(BetaCodesContent.format(created, L("beta_codes_date"))).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let key = row.statusKey {
                Text(L(key)).runText(16, .semibold).foregroundStyle(StepUpColors.tertiaryLabel)
            } else {
                ShareLink(item: L("beta_code_share_text", row.code, appLink)) {
                    Text(L("pv3_bc_send")).runText(16, .bold).foregroundStyle(V3Tint.blue.tint)
                        .padding(.horizontal, 18).frame(minHeight: 44)
                        .background(Capsule().fill(V3Tint.blue.face))
                }
            }
        }
        .padding(.leading, 20).padding(.trailing, 16).padding(.vertical, 14)
        .frame(minHeight: 84)
    }
}
