import Observation
import SwiftUI

// 지갑(안드로이드 `WalletScreen` · `WalletContent` 3판 — docs/redesign/profile-2026-12-01 04): 파란 빗금 잔액 카드(가진 · 모은 · 쓴 SUP, "SUP 안내 ›") →
// 지갑 주소 연결 줄(스토어 판 — 연결 · 연결됨만) → 이용 내역(전체 · 적립 · 사용, 최근순, 줄을 누르면 그 줄의 상세).
// 숫자는 서버 원장(`sup_ledger`) 그대로다. 읽기 전에는 0 을 보이지 않는다.

/// 지갑 값(서버 원장 · 연결 상태)
@MainActor
@Observable
final class WalletModel {
    enum Load: Equatable { case loading, ready([WalletEntry]), failed }

    var load: Load = .loading
    var web3: WalletWeb3State = .checking
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 `gift_on_link`, 연결 전에만)
    var linkGift = 0
    /// 읽은 줄은 그대로 두고 새로 읽기만 실패했다(안드로이드 `stale`)
    var stale = false

    func reload(service: SupabaseService) async {
        await refreshWeb3(service: service)
        let fetched = await fetch(service: service)
        if let fetched {
            load = .ready(fetched)
            stale = false
        } else if case .ready = load {
            stale = true
        } else {
            load = .failed
        }
    }

    func refreshWeb3(service: SupabaseService) async {
        guard service.currentUserID != nil else {
            web3 = .signedOut
            return
        }
        if web3 != .linked, web3 != .notLinked { web3 = .checking }
        let read = await WalletLinkAPI(service: service).status()
        linkGift = read.gift
        switch read.linked {
        case .linked: web3 = .linked
        case .notLinked: web3 = .notLinked
        case .signIn: web3 = .signedOut
        case .offline: web3 = .unknown
        }
    }

    /// 원장 전부(번호 순 1,000 줄씩, 최대 10쪽) — 다 못 받았으면 잔고와의 차이를 한 줄로(안드로이드 `EconomySync`)
    private func fetch(service: SupabaseService) async -> [WalletEntry]? {
        var all: [LedgerEntry] = []
        var after: Int64 = 0
        var complete = false
        for _ in 0..<10 {
            let page: [LedgerEntry]? = try? await service.send { client in
                try await client.from("sup_ledger").select("id,kind,amount,description,occurred_at")
                    .gt("id", value: Int(after)).order("id", ascending: true).limit(1000).execute().value
            }
            guard let page else { return nil }
            all += page
            guard page.count == 1000, let last = page.last else {
                complete = true
                break
            }
            after = last.id
        }
        let balance = complete ? nil : await AccountAPI(service: service).balance()
        return WalletLedger.mirror(all, balance: balance, complete: complete)
    }
}

struct WalletView: View {
    @Environment(AppModel.self) private var model
    @State private var wallet = WalletModel()
    @State private var filter: WalletFilter = .all
    @State private var shown = WalletLedger.page
    @State private var connectOpen = false

    var body: some View {
        WalletContent(
            load: wallet.load, stale: wallet.stale, web3: wallet.web3, linkGift: wallet.linkGift, filter: filter, shown: shown,
            onFilter: { next in
                guard next != filter else { return }
                filter = next
                shown = WalletLedger.page
            },
            onMore: { shown += WalletLedger.page },
            onReload: { Task { await wallet.reload(service: model.service) } },
            onRetryWeb3: { Task { await wallet.refreshWeb3(service: model.service) } },
            onConnect: { connectOpen = true }
        )
        .task { await wallet.reload(service: model.service) }
        .sheet(isPresented: $connectOpen, onDismiss: { Task { await wallet.refreshWeb3(service: model.service) } }) {
            WalletConnectSheet(gift: wallet.linkGift).presentationDetents([.large])
        }
    }
}

/// 지갑 그림 — 상태 없음(화면 캡처가 바로 그린다)
struct WalletContent: View {
    let load: WalletModel.Load
    var stale = false
    let web3: WalletWeb3State
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 연결 전 줄에만)
    var linkGift = 0
    var filter: WalletFilter = .all
    var shown = WalletLedger.page
    var onFilter: (WalletFilter) -> Void = { _ in }
    var onMore: () -> Void = {}
    var onReload: () -> Void = {}
    var onRetryWeb3: () -> Void = {}
    var onConnect: () -> Void = {}
    /// 일시를 보이는 시간대(캡처는 안드로이드 장면과 같은 서울)
    var zone: TimeZone = .current

    @State private var infoOpen = false
    @State private var linkedOpen = false
    @State private var opened: WalletEntry?

    var body: some View {
        VStack(spacing: 0) {
            WalletHeader(title: L("wl_title"))
            if load == .failed {
                WalletStateBlock(systemImage: "arrow.clockwise", title: L("wl_failed_title"), message: L("wl_failed_body"),
                                 action: L("wl_reload"), primary: true, compact: false, onAction: onReload)
                    .padding(.horizontal, V3.gutter)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) { list }
                        .padding(.horizontal, V3.gutter)
                        .padding(.top, 4)
                        .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $opened) { entry in WalletEntrySheet(entry: entry).presentationDetents([.medium]) }
        .sheet(isPresented: $infoOpen) { WalletInfoSheet().presentationDetents([.medium]) }
        .sheet(isPresented: $linkedOpen) { WalletLinkedSheet().presentationDetents([.medium]) }
    }

    private var entries: [WalletEntry]? {
        if case .ready(let rows) = load { return rows }
        return nil
    }

    @ViewBuilder private var list: some View {
        WalletBalanceCard(totals: entries.map(WalletLedger.totals), onInfo: { infoOpen = true }).padding(.top, 8)
        WalletWeb3Row(state: web3, gift: linkGift, onTap: {
            switch web3 {
            case .notLinked: onConnect()
            case .linked: linkedOpen = true
            default: break
            }
        }, onRetry: onRetryWeb3)
        .padding(.top, 14)
        WalletHistoryHead(filter: filter, onFilter: onFilter).padding(.top, 24).padding(.bottom, 6)
        if let entries {
            if stale {
                Text(L("wl_stale")).runText(13, .regular).foregroundStyle(WalletInk.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(WalletInk.surface)).padding(.top, 12)
            }
            rows(WalletLedger.filtered(entries, filter))
        } else {
            WalletHistorySkeleton()
        }
    }

    @ViewBuilder private func rows(_ all: [WalletEntry]) -> some View {
        if all.isEmpty {
            emptyState
        } else {
            let visible = Array(all.prefix(shown))
            let more = all.count > visible.count
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, entry in
                WalletLedgerRow(entry: entry, first: index == 0, last: index == visible.count - 1 && !more, zone: zone) { opened = entry }
            }
            if more {
                Color.clear.frame(height: 24).onAppear(perform: onMore)
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch filter {
        case .all:
            WalletStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_empty_title"), message: L("wl_empty_body"),
                             action: nil, primary: false, compact: true, onAction: {})
        case .earned:
            WalletStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_no_earned_title"), message: L("wl_no_earned_body"),
                             action: L("wl_show_all"), primary: false, compact: true, onAction: { onFilter(.all) })
        case .spent:
            WalletStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_no_spent_title"), message: L("wl_no_spent_body"),
                             action: L("wl_show_all"), primary: false, compact: true, onAction: { onFilter(.all) })
        }
    }
}

// MARK: - 색(안드로이드 `settingsPalette()`)

enum WalletInk {
    static let text = StepUpColors.label
    static let secondary = StepUpColors.pair(light: 0xFF848489, dark: 0xFF969CAA)
    static let accent = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let divider = StepUpColors.pair(light: 0x293C3C43, dark: 0x17FFFFFF)
    static let surface = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let skeleton = StepUpColors.pair(light: 0xFFE9E9EE, dark: 0xFF151C2D)
    /// 거르개 — 고른 것 · 글, 안 고른 것
    static let chipOn = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFFF2F4FC)
    static let chipOnText = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF081223)
    static let chipOff = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF152235)
}

// MARK: - 부품

/// "← 지갑" — 높이 56, 뒤로 48, 제목 20 ExtraBold(안드로이드 `SecondaryHeader`)
private struct WalletHeader: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 0) {
            Button { dismiss() } label: {
                Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(StepUpColors.label).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("cd_back"))
            Text(title).runText(20, .extraBold).foregroundStyle(StepUpColors.label).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: 48, height: 48)
        }
        .frame(minHeight: 56)
        .padding(.horizontal, V3.gutter)
    }
}

/// 잔액 카드 — 파란 빗금 · "가진 SUP" · 큰 숫자 SUP · 아래 모은 SUP · 쓴 SUP, 오른쪽 위 "SUP 안내 ›". 읽기 전에는 자리만
struct WalletBalanceCard: View {
    let totals: WalletTotals?
    var onInfo: () -> Void = {}

    var body: some View {
        StripedBlueCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(L("pv3_wallet_have")).runText(16, .semibold).foregroundStyle(V3.stripeLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: onInfo) {
                        HStack(spacing: 0) {
                            Text(L("v12_sup_info")).runText(13, .semibold).foregroundStyle(.white)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 16, height: 16)
                        }
                        .padding(4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wl-sup-info")
                }
                balanceLine
                HStack(spacing: 24) {
                    total(L("pv3_wallet_earned"), totals.map { WalletLedger.amountText($0.earned, signed: false) })
                    total(L("pv3_wallet_spent"), totals.map { WalletLedger.amountText($0.spent, signed: false) })
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
        }
        .accessibilityIdentifier("wl-balance-card")
    }

    @ViewBuilder private var balanceLine: some View {
        if let totals {
            let text = WalletLedger.amountText(totals.balance, signed: false)
            let size: CGFloat = text.count > 10 ? 44 : (text.count > 7 ? 54 : 64)
            V3Number(value: text, unit: L("wl_unit"), color: .white, unitColor: .white, size: size, unitSize: 24)
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
        } else {
            RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.2)).frame(width: 170, height: 52).padding(.top, 12)
        }
    }

    private func total(_ label: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).runText(16, .semibold).foregroundStyle(V3.stripeLabel)
            if let value {
                Text(value).numberText(22).foregroundStyle(.white).lineLimit(1)
            } else {
                RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.2)).frame(width: 64, height: 14)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 지갑 주소 연결 줄 — 연결 전이면 지갑 고르기, 연결됐으면 연결 안내. 읽지 못했으면 아래 "다시 확인"
struct WalletWeb3Row: View {
    let state: WalletWeb3State
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값) — 있으면 연결 전 줄이 그것을 말한다
    var gift = 0
    var onTap: () -> Void = {}
    var onRetry: () -> Void = {}

    private var clickable: Bool { state == .notLinked || state == .linked }

    private var stateText: String {
        switch state {
        case .checking: return L("wl_web3_checking")
        case .signedOut: return L("wl_web3_signed_out")
        case .notLinked: return gift > 0 ? L("wl_web3_unlinked", gift) : L("wl_web3_unlinked_plain")
        case .linked: return L("wl_web3_linked")
        case .unknown: return L("wl_web3_unknown")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onTap) { row }
                .buttonStyle(.plain)
                .allowsHitTesting(clickable)
                .accessibilityIdentifier("wl-web3")
            if state == .unknown {
                Button(action: onRetry) {
                    Text(L("wl_web3_retry")).runText(15, .semibold).foregroundStyle(WalletInk.accent)
                        .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 62)
                .accessibilityIdentifier("wl-web3-retry")
            }
        }
        .frame(maxWidth: .infinity)
        .v3Box()
    }

    private var row: some View {
        HStack(spacing: 0) {
            Image(systemName: "wallet.bifold").font(.system(size: 22, weight: .regular)).foregroundStyle(WalletInk.accent)
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("wl_web3")).runText(17, .semibold).foregroundStyle(WalletInk.text)
                HStack(spacing: 6) {
                    if state == .linked {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(WalletInk.accent)
                    }
                    Text(stateText).runText(14, .regular).foregroundStyle(state == .linked ? WalletInk.accent : WalletInk.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 18)
            // 연결할 수 있는 지갑 로고 셋(겹쳐서)
            ZStack(alignment: .leading) {
                ForEach(Array(WalletApp.allCases.enumerated()), id: \.offset) { index, app in
                    WalletLogo(app: app, size: 22).padding(.leading, CGFloat(index * 15))
                }
            }
            .frame(width: 52, height: 22, alignment: .leading)
            .padding(.trailing, 6)
            if clickable {
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(WalletInk.secondary)
                    .frame(width: 24, height: 24)
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 84)
        .contentShape(Rectangle())
    }
}

/// 이용 내역 제목 · 최근순 · 거르개(전체 · 적립 · 사용)
private struct WalletHistoryHead: View {
    let filter: WalletFilter
    let onFilter: (WalletFilter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(L("wl_history")).runText(23, .extraBold).foregroundStyle(WalletInk.text)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Text(L("wl_recent_first")).runText(13, .regular).foregroundStyle(WalletInk.secondary)
            }
            HStack(spacing: 10) {
                ForEach(WalletFilter.allCases, id: \.self) { value in chip(value) }
            }
            .padding(.top, 10)
        }
    }

    private func chip(_ value: WalletFilter) -> some View {
        let on = value == filter
        return Button { onFilter(value) } label: {
            Text(L(value.labelKey)).runText(15, .semibold).foregroundStyle(on ? WalletInk.chipOnText : WalletInk.text.opacity(0.85))
                .padding(.horizontal, 20).padding(.vertical, 8)
                .frame(minWidth: 76)
                .background(RoundedRectangle(cornerRadius: 18).fill(on ? WalletInk.chipOn : WalletInk.chipOff))
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("wl-filter-\(value.labelKey)")
    }
}

/// 원장 한 줄 — 종류(18 Bold) · 일시(15) · 금액(24, 적립은 파랑). 줄들이 한 카드로 이어진다
struct WalletLedgerRow: View {
    let entry: WalletEntry
    var first = false
    var last = false
    var zone: TimeZone = .current
    var onTap: () -> Void = {}

    var body: some View {
        let radius: CGFloat = 24
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? radius : 0, bottomLeadingRadius: last ? radius : 0,
                                           bottomTrailingRadius: last ? radius : 0, topTrailingRadius: first ? radius : 0)
        Button(action: onTap) {
            VStack(spacing: 0) {
                if !first { Rectangle().fill(V3.divider).frame(height: 1).padding(.horizontal, 20) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L(WalletLedger.labelKey(entry.type))).runText(18, .bold, height: 1.3).foregroundStyle(WalletInk.text)
                        Text(WalletLedger.dateText(entry.timestamp, zone: zone)).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(WalletLedger.amountText(entry.amount, signed: true)).numberText(24)
                        .foregroundStyle(entry.amount > 0 ? StepUpColors.accentText : WalletInk.text).lineLimit(1)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(minHeight: 84)
            }
            .background(shape.fill(V3.face))
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .padding(.top, first ? 6 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("wl_row_cd", L(WalletLedger.labelKey(entry.type)), WalletLedger.dateText(entry.timestamp),
                              "\(L(WalletLedger.kindKey(entry.amount))) \(WalletLedger.amountText(abs(entry.amount), signed: false))"))
        .accessibilityAddTraits(.isButton)
    }
}

/// 안내 한 덩어리 — 그림 · 제목 · 한 줄 · (있으면) 버튼 하나
private struct WalletStateBlock: View {
    let systemImage: String
    let title: String
    let message: String
    let action: String?
    let primary: Bool
    let compact: Bool
    let onAction: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if compact {
                Image(systemName: systemImage).font(.system(size: 28)).foregroundStyle(WalletInk.accent).frame(width: 32, height: 32)
            } else {
                Image(systemName: systemImage).font(.system(size: 26)).foregroundStyle(WalletInk.accent)
                    .frame(width: 70, height: 70).background(RoundedRectangle(cornerRadius: 20).fill(WalletInk.surface))
            }
            Text(title).runText(19, .semibold).foregroundStyle(WalletInk.text).multilineTextAlignment(.center).padding(.top, 18)
            Text(message).runText(14, .regular, height: 1.45).foregroundStyle(WalletInk.secondary).multilineTextAlignment(.center)
                .padding(.top, 8)
            if let action {
                Group {
                    if primary {
                        PrimaryButton(title: action, arrow: false, action: onAction)
                    } else {
                        V3OutlinedButton(text: action, action: onAction)
                    }
                }
                .frame(maxWidth: compact ? 260 : .infinity)
                .padding(.top, 22)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, compact ? 34 : 140)
        .padding(.bottom, 16)
    }
}

/// 읽는 중 — 줄 자리만
private struct WalletHistorySkeleton: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 11).fill(WalletInk.skeleton).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 10) {
                        RoundedRectangle(cornerRadius: 6).fill(WalletInk.skeleton).frame(width: 140, height: 12)
                        RoundedRectangle(cornerRadius: 4).fill(WalletInk.skeleton.opacity(0.7)).frame(width: 90, height: 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    RoundedRectangle(cornerRadius: 6).fill(WalletInk.skeleton).frame(width: 80, height: 16)
                }
                .padding(.vertical, 18)
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - 시트

/// 내역 상세 — 그 원장 줄에 있는 것만(종류 · 금액 · 구분 · 일시 · 내용)
struct WalletEntrySheet: View {
    let entry: WalletEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_detail_title")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L(WalletLedger.labelKey(entry.type))).runText(17, .semibold).foregroundStyle(WalletInk.text)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(WalletLedger.amountText(entry.amount, signed: true)).font(StepUpFont.sans(52, .semibold))
                        .foregroundStyle(entry.amount > 0 ? WalletInk.accent : WalletInk.text).lineLimit(1).minimumScaleFactor(0.5)
                    Text(L("wl_unit")).runText(20, .semibold).foregroundStyle(WalletInk.secondary)
                }
                Rectangle().fill(WalletInk.divider).frame(height: 1)
                line(L("wl_detail_kind"), L(WalletLedger.kindKey(entry.amount)), bold: true)
                line(L("wl_detail_time"), WalletLedger.dateText(entry.timestamp, full: true))
                if !entry.description.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(L("wl_detail_note")).runText(15, .regular).foregroundStyle(WalletInk.secondary)
                    Text(entry.description).runText(16, .regular, height: 1.45).foregroundStyle(WalletInk.text)
                }
            }
        } actions: {
            PrimaryButton(title: L("wl_ok"), arrow: false) { dismiss() }
        }
    }

    private func line(_ label: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(label).runText(15, .regular).foregroundStyle(WalletInk.secondary)
            Spacer()
            Text(value).runText(16, bold ? .semibold : .regular).foregroundStyle(WalletInk.text)
        }
        .frame(minHeight: 36)
    }
}

/// SUP 안내 — 스토어 판은 상급 뽑기 줄이 없다
struct WalletInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_info_title")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("wl_info_head")).runText(17, .semibold).foregroundStyle(WalletInk.text)
                Text(L("wl_info_body")).runText(15, .regular).foregroundStyle(WalletInk.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            PrimaryButton(title: L("wl_ok"), arrow: false) { dismiss() }
        }
    }
}

/// 연결됨 — 지갑 주소 연결만 하는 판. 뽑기 · 지갑 페이지(출금) 길 없이 연결됐다는 것만
struct WalletLinkedSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_linked_title")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(WalletInk.accent)
                        .frame(width: 42, height: 42).background(Circle().fill(WalletInk.surface))
                    Text(L("wl_linked_head")).runText(18, .semibold).foregroundStyle(WalletInk.text)
                }
                Text(L("wl_linked_plain_body")).runText(15, .regular).foregroundStyle(WalletInk.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            PrimaryButton(title: L("common_close"), arrow: false) { dismiss() }
        }
    }
}
