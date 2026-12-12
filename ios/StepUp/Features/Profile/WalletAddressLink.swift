import SwiftUI
import UIKit

// 지갑 주소 연결(안드로이드 `domain/WalletApps.kt` · `ui/screens/rewards/WalletConnectSheet.kt`) — 스토어 판 범위(`WALLET_LINK`)만:
// 지갑 앱을 고르면 서버에서 10분짜리 일회용 확인 번호를 받아 연결 페이지(wallet.html?l=계정.번호)를 그 지갑 앱 안 브라우저로 연다 → 서명 한 번.
// 앱으로 돌아오면 서버(`draw_status_v2` 의 wallet_linked)에 다시 물어 붙은 것을 본 뒤에만 "연결했어요". 이 앱에는 주소 연결만 있다 — 꺼내기 · 넣기 화면은 없다. 처음 연결하면 서버가 선물 상급 뽑기를 준다(0137).

/// 지갑 주소 줄의 상태 — 서버가 아는 연결만(읽지 못했으면 `unknown`, 연결 안 됨으로 단정하지 않는다)
enum WalletAddressState: Equatable, Sendable {
    case checking, signedOut, notLinked, linked, unknown
}

/// 지갑 앱(안드로이드 `WalletApp` — 둘만: 앱 안 브라우저로 바로 여는 공식 링크가 있는 지갑. Rabby 는 2026-12-10 뺐다 — 링크를 복사해 붙여 넣어야 했다)
enum WalletApp: String, CaseIterable, Sendable {
    case metamask, okx

    var nameKey: String {
        switch self {
        case .metamask: return "wc_metamask"
        case .okx: return "wc_okx"
        }
    }

    var logo: String { "wallet_logo_\(rawValue)" }

    /// 연결 페이지를 이 지갑의 앱 안 브라우저로 여는 주소(꼴이 맞지 않으면 nil)
    func openURL(_ page: String) -> URL? {
        switch self {
        case .metamask:
            // MetaMask 공식 — https://link.metamask.io/dapp/{주소(https:// 뺀)}
            let bare = page.hasPrefix("https://") ? String(page.dropFirst("https://".count)) : page
            return URL(string: "https://link.metamask.io/dapp/" + bare)
        case .okx:
            // OKX — okx://wallet/dapp/url?dappUrl={주소, 인코딩}
            return URL(string: "okx://wallet/dapp/url?dappUrl=" + WalletAddressRequest.formEncode(page))
        }
    }

    /// 앱이 없을 때 — App Store 검색(안드로이드는 플레이 스토어의 그 앱)
    var storeURL: URL? {
        let term = L(nameKey).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "itms-apps://apps.apple.com/search?term=\(term)")
    }
}

/// 서버가 준 지갑 연결 문장에서 꺼낸 계정 번호 · 확인 번호(안드로이드 `WalletAddressRequest`)
struct WalletAddressRequest: Equatable, Sendable {
    let user: String
    let nonce: String

    /// 웹 지갑 페이지(안드로이드 `WALLET_LINK_URL` 기본값과 같다 — 공개 주소)
    static let pageBase = "https://stepupcrew.com/wallet.html"

    /// 연결 페이지 주소 — 꼴이 맞지 않으면 nil
    func pageURL(_ base: String = WalletAddressRequest.pageBase) -> String? {
        var page = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = page.firstIndex(of: "#") { page = String(page[..<hash]) }
        if let query = page.firstIndex(of: "?") { page = String(page[..<query]) }
        guard page.hasPrefix("https://") else { return nil }
        return "\(page)?l=\(user).\(nonce)"
    }

    /// 서버 economy.wallet_link_message 문장에서 읽는다
    static func parse(_ message: String) -> WalletAddressRequest? {
        guard let user = first(#"계정: ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"#, in: message),
              let nonce = first(#"확인 번호: ([0-9a-f]{32})"#, in: message) else { return nil }
        return WalletAddressRequest(user: user, nonce: nonce)
    }

    private static func first(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    /// 자바 `URLEncoder.encode(…, "UTF-8")` 와 같게(공백은 +, 영숫자 · `.-*_` 만 그대로)
    static func formEncode(_ text: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: ".-*_ ")
        let escaped = text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
        return escaped.replacingOccurrences(of: " ", with: "+")
    }
}

/// 붙은 지갑 주소를 줄여 보인다(`0x1234…abcd`) — 지갑 주소 꼴(0x + 16진 40자)이 아니면 nil
func shortWalletAddress(_ address: String?) -> String? {
    guard let value = address?.trimmingCharacters(in: .whitespacesAndNewlines), value.count == 42, value.hasPrefix("0x"),
          value.dropFirst(2).allSatisfy(\.isHexDigit) else { return nil }
    return String(value.prefix(6)) + "…" + String(value.suffix(4))
}

// MARK: - 서버

@MainActor
struct WalletAddressAPI {
    let service: SupabaseService

    enum Challenge: Equatable { case message(String), signIn, needsMfa, failed, offline }
    enum Linked: Equatable { case linked, notLinked, signIn, offline }

    /// 지갑 연결 문장(0025 · 0067) — 처음 연결은 2단계 인증이 필요 없다
    func challenge() async -> Challenge {
        switch await service.rpcRaw("wallet_link_challenge", body: Data("{}".utf8)) {
        case .ok(let data):
            if let text = try? JSONDecoder().decode(String.self, from: data) { return .message(text) }
            return .failed
        case .signInRequired: return .signIn
        case .rejected(let reason): return reason.contains("2단계") ? .needsMfa : .failed
        case .retry: return .offline
        }
    }

    /// 서버가 아는 연결(`draw_status_v2` 의 wallet_linked)
    func linked() async -> Linked { await status().linked }

    /// 연결과 첫 연결 선물(`draw_status_v2` 의 wallet_linked · gift_on_link — 처음 연결하면 받을 선물 상급 뽑기 수, 연결한 적이 있으면 0)
    func status() async -> (linked: Linked, gift: Int) {
        switch await EconomyAPI(service: service).drawStatus() {
        case .ok(let status):
            if status.walletLinked { return (linked: Linked.linked, gift: 0) }
            return (linked: Linked.notLinked, gift: max(0, status.giftOnLink))
        case .signInRequired: return (linked: Linked.signIn, gift: 0)
        default: return (linked: Linked.offline, gift: 0)
        }
    }

    /// 연결 여부와 첫 연결 선물이 들어가는 칸의 수(`gift_left` + `reward_left` — 안드로이드 `DrawStatus.linkGiftCount`, 못 읽으면 nil).
    /// 연결 전 · 뒤의 수 차이가 서버가 실제로 넣어 준 선물이다
    func snapshot() async -> (linked: Linked, giftCount: Int?) {
        switch await EconomyAPI(service: service).drawStatus() {
        case .ok(let status):
            return (linked: status.walletLinked ? .linked : .notLinked, giftCount: max(0, status.giftLeft) + max(0, status.rewardLeft))
        case .signInRequired: return (linked: .signIn, giftCount: nil)
        default: return (linked: .offline, giftCount: nil)
        }
    }

    /// 붙은 주소(`my_wallet`) — 서버가 준 것만
    func address() async -> String? {
        guard case .ok(let data) = await service.rpcRaw("my_wallet", body: Data("{}".utf8)) else { return nil }
        return JSONObject.rows(data)?.first?.string("address")
    }
}

// MARK: - 지갑 고르기 창

/// 지갑 고르기 창의 단계(안드로이드 `WalletPickPhase`)
enum WalletPickPhase: Equatable { case pick, busy, opened, checking, notYet, linked, signIn, offline, needsMfa, failed }

struct WalletAddressSheet: View {
    var onLinked: () -> Void = {}
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 0 이면 그 줄을 두지 않는다)
    var gift: Int = 0
    /// 연결 완료의 "상급 뽑기 하러 가기" — 창을 닫은 뒤 부른다. 기본은 신발 › 뽑기 › 상급으로(뽑기 탭에서 열면 그 탭의 상급 칸)
    var onOpenDraw: () -> Void = { LinkRouter.shared.open(.drawPremium) }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase: WalletPickPhase = .pick
    @State private var picked: WalletApp?
    @State private var linkedAddress: String?
    @State private var leftApp = false
    /// 연결 전 선물 칸의 수(서버 값) — 연결 뒤 늘어난 만큼이 받은 선물
    @State private var giftBefore: Int?
    @State private var received = 0

    private var api: WalletAddressAPI { WalletAddressAPI(service: model.service) }

    var body: some View {
        WalletAddressContent(
            phase: phase, picked: picked, linkedAddress: linkedAddress, gift: gift, received: received,
            onPick: { app in Task { await start(app) } },
            onCheck: { Task { await check() } },
            onOther: { phase = .pick },
            onDone: { dismiss() },
            onDraw: {
                dismiss()
                onOpenDraw()
            }
        )
        .task {
            let now = await api.snapshot()
            if now.linked == .notLinked { giftBefore = now.giftCount }
        }
        // 지갑 앱에 갔다가 돌아오면 서버에 묻는다 — 지갑 앱을 열자마자는 묻지 않는다
        .onChange(of: scenePhase) { _, now in
            switch now {
            case .background, .inactive:
                if phase == .opened { leftApp = true }
            case .active:
                if leftApp {
                    leftApp = false
                    Task { await check() }
                }
            @unknown default: break
            }
        }
    }

    private func check() async {
        phase = .checking
        let now = await api.snapshot()
        switch now.linked {
        case .linked:
            // 받은 선물은 서버의 수가 실제로 늘어난 만큼만(연결 전 수를 못 읽었으면 보이지 않는다)
            if let before = giftBefore, let after = now.giftCount { received = max(0, after - before) }
            linkedAddress = shortWalletAddress(await api.address())
            phase = .linked
            onLinked()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .notLinked: phase = .notYet
        case .signIn: phase = .signIn
        case .offline: phase = .offline
        }
    }

    private func start(_ app: WalletApp) async {
        picked = app
        phase = .busy
        switch await api.challenge() {
        case .message(let text):
            guard let page = WalletAddressRequest.parse(text)?.pageURL() else {
                phase = .failed
                return
            }
            phase = await open(app, page: page)
        case .signIn: phase = .signIn
        case .needsMfa: phase = .needsMfa
        case .failed: phase = .failed
        case .offline: phase = .offline
        }
    }

    /// 지갑 앱을 연다 — 앱 안 브라우저로 바로 여는 링크로(MetaMask 는 그 앱이 있을 때만 — 유니버설 링크). 앱이 없으면 App Store
    private func open(_ app: WalletApp, page: String) async -> WalletPickPhase {
        let application = UIApplication.shared
        func store() async -> WalletPickPhase {
            if let url = app.storeURL { _ = await application.open(url) }
            return .pick
        }
        guard let direct = app.openURL(page) else { return await store() }
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] = app == .metamask ? [.universalLinksOnly: true] : [:]
        return await application.open(direct, options: options) ? .opened : await store()
    }
}

/// 창의 몸 — 상태 없음(화면 캡처가 바로 그린다). 안드로이드 `RunSheet` 안의 단계별 글 · 버튼
struct WalletAddressContent: View {
    let phase: WalletPickPhase
    var picked: WalletApp?
    var linkedAddress: String?
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 0 이면 그 줄을 두지 않는다)
    var gift: Int = 0
    /// 연결하며 실제로 받은 상급 뽑기 수(서버의 수가 늘어난 만큼 — 0 이면 선물 칸 · "하러 가기"가 없다)
    var received: Int = 0
    var onPick: (WalletApp) -> Void = { _ in }
    var onCheck: () -> Void = {}
    var onOther: () -> Void = {}
    var onDone: () -> Void = {}
    var onDraw: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(StepUpColors.handle).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.bottom, 24)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(StepUpColors.elevated.ignoresSafeArea())
    }

    @ViewBuilder private var content: some View {
        let name = picked.map { L($0.nameKey) } ?? ""
        switch phase {
        case .pick, .busy:
            title(L("wc_title"))
            if gift > 0 { bodyText(L("wl_address_unlinked", gift)).accessibilityIdentifier("wallet-address-gift") }
            WalletTileGrid(busy: phase == .busy ? picked : nil, enabled: phase == .pick, onPick: onPick).padding(.top, 16)
            Color.clear.frame(height: 8)
        case .opened, .checking, .notYet:
            title(L("wc_waiting_title", name))
            bodyText(L(phase == .notYet ? "wc_not_yet_body" : "wc_waiting_body", name))
            PrimaryButton(title: L("wc_check"), state: phase == .checking ? .loading : .idle, arrow: false, action: onCheck)
                .padding(.top, 16)
                .accessibilityIdentifier("wallet-address-check")
            V3OutlinedButton(text: L("wc_other_wallet"), action: onOther).padding(.top, 10)
        case .linked:
            WalletAddressDone(app: picked, address: linkedAddress, received: received, onDraw: received > 0 ? onDraw : nil, onDone: onDone)
        case .signIn, .offline, .needsMfa, .failed:
            title(L("wc_error_title"))
            bodyText(L(errorKey))
            PrimaryButton(title: L("wc_back"), arrow: false, action: onOther).padding(.top, 16)
        }
    }

    private var errorKey: String {
        switch phase {
        case .signIn: return "wc_error_sign_in"
        case .offline: return "wc_error_offline"
        case .needsMfa: return "wc_error_mfa"
        default: return "wc_error_failed"
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).runText(24, .extraBold, height: 1.25).foregroundStyle(RunTone.text)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text).runText(16, .medium, height: 1.5).foregroundStyle(RunTone.label)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
    }
}

/// 연결 완료(2026-12-10 사용자 "연결 끝난 뒤 알림창이 너무 허접") — 지갑 로고 위 체크 · 제목 · 이름 | 값 카드(지갑 · 주소) ·
/// 받은 선물 칸(서버 수가 늘어난 만큼) · "상급 뽑기 하러 가기"(선물이 있을 때) · 확인
struct WalletAddressDone: View {
    let app: WalletApp?
    let address: String?
    let received: Int
    var onDraw: (() -> Void)?
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            badge
                .scaleEffect(shown ? 1 : 0.6)
                .opacity(shown ? 1 : 0)
                .padding(.top, 8)
            Text(L("wc_done_title")).runText(24, .extraBold, height: 1.25).foregroundStyle(RunTone.text)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 20)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("wallet-address-done-title")
            details.padding(.top, 24)
            if address != nil {
                Text(L("wc_done_check")).runText(13, .regular).foregroundStyle(RunTone.muted)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 10)
            }
            if received > 0 { giftCard.padding(.top, 20) }
            VStack(spacing: 10) {
                if let onDraw {
                    PrimaryButton(title: L("wc_done_to_draw"), arrow: false, action: onDraw)
                        .accessibilityIdentifier("wallet-address-to-draw")
                    V3OutlinedButton(text: L("wc_done"), action: onDone)
                        .accessibilityIdentifier("wallet-address-done")
                } else {
                    PrimaryButton(title: L("wc_done"), arrow: false, action: onDone)
                        .accessibilityIdentifier("wallet-address-done")
                }
            }
            .padding(.top, 28)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { shown = true } }
        }
    }

    /// 지갑 로고(80) 오른쪽 아래 파란 체크
    private var badge: some View {
        ZStack(alignment: .bottomTrailing) {
            if let app {
                WalletLogo(app: app, size: 80)
            } else {
                Circle().fill(StepUpColors.fillSecondary).frame(width: 80, height: 80)
                    .overlay(Image(systemName: "wallet.pass").font(.system(size: 32, weight: .semibold)).foregroundStyle(StepUpColors.primary))
            }
            Circle().fill(StepUpColors.primary).frame(width: 32, height: 32)
                .overlay(Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(StepUpColors.onPrimary))
                .overlay(Circle().stroke(StepUpColors.elevated, lineWidth: 4))
                .offset(x: 8, y: 8)
        }
        .accessibilityHidden(true)
    }

    /// 지갑 · 주소 — 이름 | 값 줄
    @ViewBuilder private var details: some View {
        let rows: [(String, String, Bool)] = [
            app.map { (L("wc_done_wallet"), L($0.nameKey), false) },
            address.map { (L("wc_done_address"), $0, true) },
        ].compactMap { $0 }
        if !rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(RunTone.divider).frame(height: 1) }
                    HStack(spacing: 12) {
                        Text(row.0).runText(15, .medium).foregroundStyle(RunTone.label)
                        Spacer(minLength: 8)
                        Text(row.1)
                            .font(row.2 ? .system(size: 15, weight: .semibold, design: .monospaced) : .system(size: 15, weight: .semibold))
                            .foregroundStyle(RunTone.text).lineLimit(1)
                            .accessibilityIdentifier(row.2 ? "wallet-address-address" : "wallet-address-wallet")
                    }
                    .frame(minHeight: 52)
                }
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.fillSecondary))
        }
    }

    /// 받은 선물 — 보라 점무늬 카드(뽑기 · 지갑 고르기의 첫 연결 카드와 같은 모양)에 상급 상자 · "선물로 받은 상급 뽑기" · +N회(서버 수가 늘어난 만큼)
    private var giftCard: some View {
        HStack(spacing: 14) {
            BoxArt(kind: .premium).frame(width: 84, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("wc_done_gift")).runText(14, .semibold).foregroundStyle(Color.white.opacity(0.85))
                Text(L("dv2_count_plus", received)).runText(28, .extraBold).foregroundStyle(Color.white)
                    .accessibilityIdentifier("wallet-address-gift-received")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 88)
        .background { BoxShopVioletDots() }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .accessibilityElement(children: .combine)
    }
}

/// 지갑 칸 2 × 2 — 로고(56) · 이름(17 SemiBold), 모서리 24 · 높이 112 이상. 여는 중이면 오른쪽 위 도는 표시
struct WalletTileGrid: View {
    var apps: [WalletApp] = WalletApp.allCases
    let busy: WalletApp?
    let enabled: Bool
    let onPick: (WalletApp) -> Void

    var body: some View {
        let rows: [[WalletApp]] = stride(from: 0, to: apps.count, by: 2).map { Array(apps[$0..<min($0 + 2, apps.count)]) }
        VStack(spacing: 12) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { app in tile(app) }
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
    }

    private func tile(_ app: WalletApp) -> some View {
        Button { onPick(app) } label: {
            VStack(spacing: 10) {
                WalletLogo(app: app, size: 56)
                Text(L(app.nameKey)).runText(17, .semibold).foregroundStyle(StepUpColors.label).lineLimit(1)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(RoundedRectangle(cornerRadius: 24).fill(StepUpColors.fillSecondary))
            .overlay(alignment: .topTrailing) {
                if busy == app { ProgressView().tint(StepUpColors.primary).frame(width: 20, height: 20).padding(12) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("wallet-option-\(app.rawValue)")
    }
}

/// 지갑 로고 칸 — OKX 는 검은 칸, 나머지는 흰 칸. 모서리 30%
struct WalletLogo: View {
    let app: WalletApp
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3).fill(app == .okx ? Color.black : Color.white)
            if let image = BundleImage.named(app.logo) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(width: app == .okx ? size : size * 0.72, height: app == .okx ? size : size * 0.72)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.3))
        .accessibilityHidden(true)
    }
}
