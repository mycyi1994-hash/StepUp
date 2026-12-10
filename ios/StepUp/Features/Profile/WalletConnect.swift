import SwiftUI
import UIKit
import UniformTypeIdentifiers

// 지갑 주소 연결(안드로이드 `domain/WalletApps.kt` · `ui/screens/rewards/WalletConnectSheet.kt`) — 스토어 판 범위(`WALLET_LINK`)만:
// 지갑 앱을 고르면 서버에서 10분짜리 일회용 확인 번호를 받아 연결 페이지(wallet.html?l=계정.번호)를 그 지갑 앱 안 브라우저로 연다 → 서명 한 번.
// 앱으로 돌아오면 서버(`draw_status_v2` 의 wallet_linked)에 다시 물어 붙은 것을 본 뒤에만 "연결했어요". 출금 · 체인 · 뽑기 혜택은 없다.

/// 지갑 앱(안드로이드 `WalletApp` — 스토어 판은 준비된 셋만: GIWA "준비 중"은 블록체인 판에만)
enum WalletApp: String, CaseIterable, Sendable {
    case metamask, okx, rabby

    var nameKey: String {
        switch self {
        case .metamask: return "wc_metamask"
        case .okx: return "wc_okx"
        case .rabby: return "wc_rabby"
        }
    }

    var logo: String { "wallet_logo_\(rawValue)" }

    /// 연결 페이지를 이 지갑의 앱 안 브라우저로 여는 주소. nil 이면 링크를 복사해 붙여 넣는 길(Rabby)
    func openURL(_ page: String) -> URL? {
        switch self {
        case .metamask:
            // MetaMask 공식 — https://link.metamask.io/dapp/{주소(https:// 뺀)}
            let bare = page.hasPrefix("https://") ? String(page.dropFirst("https://".count)) : page
            return URL(string: "https://link.metamask.io/dapp/" + bare)
        case .okx:
            // OKX — okx://wallet/dapp/url?dappUrl={주소, 인코딩}
            return URL(string: "okx://wallet/dapp/url?dappUrl=" + WalletLinkRequest.formEncode(page))
        case .rabby:
            return nil
        }
    }

    /// 앱이 없을 때 — App Store 검색(안드로이드는 플레이 스토어의 그 앱)
    var storeURL: URL? {
        let term = L(nameKey).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "itms-apps://apps.apple.com/search?term=\(term)")
    }

    /// Rabby 앱을 여는 주소(앱 안 브라우저로 바로 여는 공개 링크가 없다 — 앱만 연다)
    static let rabbyApp = URL(string: "rabby://")
}

/// 서버가 준 지갑 연결 문장에서 꺼낸 계정 번호 · 확인 번호(안드로이드 `WalletLinkRequest`)
struct WalletLinkRequest: Equatable, Sendable {
    let user: String
    let nonce: String

    /// 웹 지갑 페이지(안드로이드 `WALLET_LINK_URL` 기본값과 같다 — 공개 주소)
    static let pageBase = "https://stepupcrew.com/wallet.html"

    /// 연결 페이지 주소 — 꼴이 맞지 않으면 nil
    func pageURL(_ base: String = WalletLinkRequest.pageBase) -> String? {
        var page = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = page.firstIndex(of: "#") { page = String(page[..<hash]) }
        if let query = page.firstIndex(of: "?") { page = String(page[..<query]) }
        guard page.hasPrefix("https://") else { return nil }
        return "\(page)?l=\(user).\(nonce)"
    }

    /// 서버 economy.wallet_link_message 문장에서 읽는다
    static func parse(_ message: String) -> WalletLinkRequest? {
        guard let user = first(#"계정: ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"#, in: message),
              let nonce = first(#"확인 번호: ([0-9a-f]{32})"#, in: message) else { return nil }
        return WalletLinkRequest(user: user, nonce: nonce)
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
struct WalletLinkAPI {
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

    /// 붙은 주소(`my_wallet`) — 서버가 준 것만
    func address() async -> String? {
        guard case .ok(let data) = await service.rpcRaw("my_wallet", body: Data("{}".utf8)) else { return nil }
        return JSONObject.rows(data)?.first?.string("address")
    }
}

// MARK: - 지갑 고르기 창

/// 지갑 고르기 창의 단계(안드로이드 `WalletPickPhase`)
enum WalletPickPhase: Equatable { case pick, busy, opened, copied, checking, notYet, linked, signIn, offline, needsMfa, failed }

struct WalletConnectSheet: View {
    var onLinked: () -> Void = {}
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 0 이면 그 줄을 두지 않는다)
    var gift: Int = 0
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase: WalletPickPhase = .pick
    @State private var picked: WalletApp?
    @State private var linkedAddress: String?
    @State private var leftApp = false

    private var api: WalletLinkAPI { WalletLinkAPI(service: model.service) }

    var body: some View {
        WalletConnectContent(
            phase: phase, picked: picked, linkedAddress: linkedAddress, gift: gift,
            onPick: { app in Task { await start(app) } },
            onCheck: { Task { await check() } },
            onOther: { phase = .pick },
            onDone: { dismiss() }
        )
        // 지갑 앱에 갔다가 돌아오면 서버에 묻는다 — 지갑 앱을 열자마자는 묻지 않는다
        .onChange(of: scenePhase) { _, now in
            switch now {
            case .background, .inactive:
                if phase == .opened || phase == .copied { leftApp = true }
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
        switch await api.linked() {
        case .linked:
            phase = .linked
            onLinked()
            linkedAddress = shortWalletAddress(await api.address())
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
            guard let page = WalletLinkRequest.parse(text)?.pageURL() else {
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

    /// 지갑 앱을 연다 — 앱 안 브라우저로 바로 여는 링크가 있으면 그것(MetaMask 는 그 앱이 있을 때만 — 유니버설 링크),
    /// 없으면(Rabby) 연결 페이지 주소를 이 폰에만 · 10분 동안 복사하고 앱을 연다. 앱이 없으면 App Store
    private func open(_ app: WalletApp, page: String) async -> WalletPickPhase {
        let application = UIApplication.shared
        func store() async -> WalletPickPhase {
            if let url = app.storeURL { _ = await application.open(url) }
            return .pick
        }
        if let direct = app.openURL(page) {
            let options: [UIApplication.OpenExternalURLOptionsKey: Any] = app == .metamask ? [.universalLinksOnly: true] : [:]
            return await application.open(direct, options: options) ? .opened : await store()
        }
        UIPasteboard.general.setItems([[UTType.plainText.identifier: page]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
        if let url = WalletApp.rabbyApp, await application.open(url) { return .copied }
        return await store()
    }
}

/// 창의 몸 — 상태 없음(화면 캡처가 바로 그린다). 안드로이드 `RunSheet` 안의 단계별 글 · 버튼
struct WalletConnectContent: View {
    let phase: WalletPickPhase
    var picked: WalletApp?
    var linkedAddress: String?
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 0 이면 그 줄을 두지 않는다)
    var gift: Int = 0
    var onPick: (WalletApp) -> Void = { _ in }
    var onCheck: () -> Void = {}
    var onOther: () -> Void = {}
    var onDone: () -> Void = {}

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
            if gift > 0 { bodyText(L("wl_web3_unlinked", gift)).accessibilityIdentifier("wallet-connect-gift") }
            WalletTileGrid(busy: phase == .busy ? picked : nil, enabled: phase == .pick, onPick: onPick).padding(.top, 16)
            Color.clear.frame(height: 8)
        case .opened, .copied, .checking, .notYet:
            title(L("wc_waiting_title", name))
            bodyText(L(phase == .copied ? "wc_copied_body" : (phase == .notYet ? "wc_not_yet_body" : "wc_waiting_body"), name))
            PrimaryButton(title: L("wc_check"), state: phase == .checking ? .loading : .idle, arrow: false, action: onCheck)
                .padding(.top, 16)
                .accessibilityIdentifier("wallet-connect-check")
            V3OutlinedButton(text: L("wc_other_wallet"), action: onOther).padding(.top, 10)
        case .linked:
            title(L("wc_linked_title"))
            bodyText(L("wc_linked_body"))
            if let linkedAddress {
                Text(L("wc_linked_address", linkedAddress)).runText(13, .regular).foregroundStyle(RunTone.label)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
                    .accessibilityIdentifier("wallet-connect-address")
            }
            PrimaryButton(title: L("wc_done"), arrow: false, action: onDone).padding(.top, 16)
                .accessibilityIdentifier("wallet-connect-done")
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
