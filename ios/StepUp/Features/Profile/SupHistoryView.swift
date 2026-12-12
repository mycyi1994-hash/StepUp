import Observation
import SwiftUI

// SUP 내역(안드로이드 `WalletScreen` · `WalletContent` 3판 — docs/redesign/profile-2026-12-01 04): 파란 빗금 잔액 카드(가진 · 모은 · 쓴 SUP, "SUP 안내 ›") →
// 지갑 주소 연결 줄(스토어 판 — 연결 · 연결됨만) → 이용 내역(전체 · 적립 · 사용, 최근순, 줄을 누르면 그 줄의 상세).
// 숫자는 서버 원장(`sup_ledger`) 그대로다. 읽기 전에는 0 을 보이지 않는다.

/// SUP 내역 값(서버 원장 · 지갑 주소 연결 상태)
@MainActor
@Observable
final class SupHistoryModel {
    enum Load: Equatable { case loading, ready([SupEntry]), failed }

    var load: Load = .loading
    var linkState: WalletAddressState = .checking
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 `gift_on_link`, 연결 전에만)
    var linkGift = 0
    /// 읽은 줄은 그대로 두고 새로 읽기만 실패했다(안드로이드 `stale`)
    var stale = false

    func reload(service: SupabaseService) async {
        await refreshAddress(service: service)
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

    func refreshAddress(service: SupabaseService) async {
        guard service.currentUserID != nil else {
            linkState = .signedOut
            return
        }
        if linkState != .linked, linkState != .notLinked { linkState = .checking }
        let read = await WalletAddressAPI(service: service).status()
        linkGift = read.gift
        switch read.linked {
        case .linked: linkState = .linked
        case .notLinked: linkState = .notLinked
        case .signIn: linkState = .signedOut
        case .offline: linkState = .unknown
        }
    }

    /// 원장 전부(번호 순 1,000 줄씩, 최대 10쪽) — 다 못 받았으면 잔고와의 차이를 한 줄로(안드로이드 `EconomySync`)
    private func fetch(service: SupabaseService) async -> [SupEntry]? {
        var all: [SupRecord] = []
        var after: Int64 = 0
        var complete = false
        for _ in 0..<10 {
            let page: [SupRecord]? = try? await service.send { client in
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
        return SupHistoryRules.mirror(all, balance: balance, complete: complete)
    }
}

struct SupHistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var history = SupHistoryModel()
    @State private var filter: SupFilter = .all
    @State private var shown = SupHistoryRules.page
    @State private var connectOpen = false

    var body: some View {
        SupHistoryContent(
            load: history.load, stale: history.stale, linkState: history.linkState, linkGift: history.linkGift, filter: filter, shown: shown,
            onFilter: { next in
                guard next != filter else { return }
                filter = next
                shown = SupHistoryRules.page
            },
            onMore: { shown += SupHistoryRules.page },
            onReload: { Task { await history.reload(service: model.service) } },
            onRetryAddress: { Task { await history.refreshAddress(service: model.service) } },
            onConnect: { connectOpen = true }
        )
        .task { await history.reload(service: model.service) }
        .sheet(isPresented: $connectOpen, onDismiss: { Task { await history.refreshAddress(service: model.service) } }) {
            WalletAddressSheet(gift: history.linkGift).presentationDetents([.large])
        }
    }
}

/// SUP 내역 그림 — 상태 없음(화면 캡처가 바로 그린다)
struct SupHistoryContent: View {
    let load: SupHistoryModel.Load
    var stale = false
    let linkState: WalletAddressState
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값 — 연결 전 줄에만)
    var linkGift = 0
    var filter: SupFilter = .all
    var shown = SupHistoryRules.page
    var onFilter: (SupFilter) -> Void = { _ in }
    var onMore: () -> Void = {}
    var onReload: () -> Void = {}
    var onRetryAddress: () -> Void = {}
    var onConnect: () -> Void = {}
    /// 일시를 보이는 시간대(캡처는 안드로이드 장면과 같은 서울)
    var zone: TimeZone = .current

    @State private var infoOpen = false
    @State private var linkedOpen = false
    @State private var opened: SupEntry?

    var body: some View {
        VStack(spacing: 0) {
            SupHistoryHeader(title: L("wl_title"))
            if load == .failed {
                SupStateBlock(systemImage: "arrow.clockwise", title: L("wl_failed_title"), message: L("wl_failed_body"),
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
        .sheet(item: $opened) { entry in SupEntrySheet(entry: entry).presentationDetents([.medium]) }
        .sheet(isPresented: $infoOpen) { SupInfoSheet().presentationDetents([.medium]) }
        .sheet(isPresented: $linkedOpen) { WalletAddressLinkedSheet().presentationDetents([.medium]) }
    }

    private var entries: [SupEntry]? {
        if case .ready(let rows) = load { return rows }
        return nil
    }

    @ViewBuilder private var list: some View {
        SupBalanceCard(totals: entries.map(SupHistoryRules.totals), onInfo: { infoOpen = true }).padding(.top, 8)
        WalletAddressRow(state: linkState, gift: linkGift, onTap: {
            switch linkState {
            case .notLinked: onConnect()
            case .linked: linkedOpen = true
            default: break
            }
        }, onRetry: onRetryAddress)
        .padding(.top, 14)
        SupHistoryHead(filter: filter, onFilter: onFilter).padding(.top, 24).padding(.bottom, 6)
        if let entries {
            if stale {
                Text(L("wl_stale")).runText(13, .regular).foregroundStyle(SupInk.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(SupInk.surface)).padding(.top, 12)
            }
            rows(SupHistoryRules.filtered(entries, filter))
        } else {
            SupHistorySkeleton()
        }
    }

    @ViewBuilder private func rows(_ all: [SupEntry]) -> some View {
        if all.isEmpty {
            emptyState
        } else {
            let visible = Array(all.prefix(shown))
            let more = all.count > visible.count
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, entry in
                SupEntryRow(entry: entry, first: index == 0, last: index == visible.count - 1 && !more, zone: zone) { opened = entry }
            }
            if more {
                Color.clear.frame(height: 24).onAppear(perform: onMore)
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch filter {
        case .all:
            SupStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_empty_title"), message: L("wl_empty_body"),
                             action: nil, primary: false, compact: true, onAction: {})
        case .earned:
            SupStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_no_earned_title"), message: L("wl_no_earned_body"),
                             action: L("wl_show_all"), primary: false, compact: true, onAction: { onFilter(.all) })
        case .spent:
            SupStateBlock(systemImage: "list.bullet.rectangle", title: L("wl_no_spent_title"), message: L("wl_no_spent_body"),
                             action: L("wl_show_all"), primary: false, compact: true, onAction: { onFilter(.all) })
        }
    }
}

// MARK: - 색(안드로이드 `settingsPalette()`)

enum SupInk {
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

/// "← SUP 내역" — 높이 56, 뒤로 48, 제목 20 ExtraBold(안드로이드 `SecondaryHeader`)
private struct SupHistoryHeader: View {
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
struct SupBalanceCard: View {
    let totals: SupTotals?
    var onInfo: () -> Void = {}

    var body: some View {
        StripedBlueCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(L("pv3_sup_have")).runText(16, .semibold).foregroundStyle(V3.stripeLabel)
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
                    total(L("pv3_sup_earned"), totals.map { SupHistoryRules.amountText($0.earned, signed: false) })
                    total(L("pv3_sup_spent"), totals.map { SupHistoryRules.amountText($0.spent, signed: false) })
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
            let text = SupHistoryRules.amountText(totals.balance, signed: false)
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
struct WalletAddressRow: View {
    let state: WalletAddressState
    /// 처음 연결하면 받을 선물 상급 뽑기 수(서버 값) — 있으면 연결 전 줄이 그것을 말한다
    var gift = 0
    var onTap: () -> Void = {}
    var onRetry: () -> Void = {}

    private var clickable: Bool { state == .notLinked || state == .linked }

    private var stateText: String {
        switch state {
        case .checking: return L("wl_address_checking")
        case .signedOut: return L("wl_address_signed_out")
        case .notLinked: return gift > 0 ? L("wl_address_unlinked", gift) : L("wl_address_unlinked_plain")
        case .linked: return L("wl_address_linked")
        case .unknown: return L("wl_address_unknown")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onTap) { row }
                .buttonStyle(.plain)
                .allowsHitTesting(clickable)
                .accessibilityIdentifier("wl-address")
            if state == .unknown {
                Button(action: onRetry) {
                    Text(L("wl_address_retry")).runText(15, .semibold).foregroundStyle(SupInk.accent)
                        .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 62)
                .accessibilityIdentifier("wl-address-retry")
            }
        }
        .frame(maxWidth: .infinity)
        .v3Box()
    }

    private var row: some View {
        HStack(spacing: 0) {
            Image(systemName: "wallet.bifold").font(.system(size: 22, weight: .regular)).foregroundStyle(SupInk.accent)
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("wl_address")).runText(17, .semibold).foregroundStyle(SupInk.text)
                HStack(spacing: 6) {
                    if state == .linked {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(SupInk.accent)
                    }
                    Text(stateText).runText(14, .regular).foregroundStyle(state == .linked ? SupInk.accent : SupInk.secondary)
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
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(SupInk.secondary)
                    .frame(width: 24, height: 24)
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 84)
        .contentShape(Rectangle())
    }
}

/// 이용 내역 제목 · 최근순 · 거르개(전체 · 적립 · 사용)
private struct SupHistoryHead: View {
    let filter: SupFilter
    let onFilter: (SupFilter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(L("wl_history")).runText(23, .extraBold).foregroundStyle(SupInk.text)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Text(L("wl_recent_first")).runText(13, .regular).foregroundStyle(SupInk.secondary)
            }
            HStack(spacing: 10) {
                ForEach(SupFilter.allCases, id: \.self) { value in chip(value) }
            }
            .padding(.top, 10)
        }
    }

    private func chip(_ value: SupFilter) -> some View {
        let on = value == filter
        return Button { onFilter(value) } label: {
            Text(L(value.labelKey)).runText(15, .semibold).foregroundStyle(on ? SupInk.chipOnText : SupInk.text.opacity(0.85))
                .padding(.horizontal, 20).padding(.vertical, 8)
                .frame(minWidth: 76)
                .background(RoundedRectangle(cornerRadius: 18).fill(on ? SupInk.chipOn : SupInk.chipOff))
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("wl-filter-\(value.labelKey)")
    }
}

/// 원장 한 줄 — 종류(18 Bold) · 일시(15) · 금액(24, 적립은 파랑). 줄들이 한 카드로 이어진다
struct SupEntryRow: View {
    let entry: SupEntry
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
                        Text(L(SupHistoryRules.labelKey(entry.type))).runText(18, .bold, height: 1.3).foregroundStyle(SupInk.text)
                        Text(SupHistoryRules.dateText(entry.timestamp, zone: zone)).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(SupHistoryRules.amountText(entry.amount, signed: true)).numberText(24)
                        .foregroundStyle(entry.amount > 0 ? StepUpColors.accentText : SupInk.text).lineLimit(1)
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
        .accessibilityLabel(L("wl_row_cd", L(SupHistoryRules.labelKey(entry.type)), SupHistoryRules.dateText(entry.timestamp),
                              "\(L(SupHistoryRules.kindKey(entry.amount))) \(SupHistoryRules.amountText(abs(entry.amount), signed: false))"))
        .accessibilityAddTraits(.isButton)
    }
}

/// 안내 한 덩어리 — 그림 · 제목 · 한 줄 · (있으면) 버튼 하나
private struct SupStateBlock: View {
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
                Image(systemName: systemImage).font(.system(size: 28)).foregroundStyle(SupInk.accent).frame(width: 32, height: 32)
            } else {
                Image(systemName: systemImage).font(.system(size: 26)).foregroundStyle(SupInk.accent)
                    .frame(width: 70, height: 70).background(RoundedRectangle(cornerRadius: 20).fill(SupInk.surface))
            }
            Text(title).runText(19, .semibold).foregroundStyle(SupInk.text).multilineTextAlignment(.center).padding(.top, 18)
            Text(message).runText(14, .regular, height: 1.45).foregroundStyle(SupInk.secondary).multilineTextAlignment(.center)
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
private struct SupHistorySkeleton: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 11).fill(SupInk.skeleton).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 10) {
                        RoundedRectangle(cornerRadius: 6).fill(SupInk.skeleton).frame(width: 140, height: 12)
                        RoundedRectangle(cornerRadius: 4).fill(SupInk.skeleton.opacity(0.7)).frame(width: 90, height: 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    RoundedRectangle(cornerRadius: 6).fill(SupInk.skeleton).frame(width: 80, height: 16)
                }
                .padding(.vertical, 18)
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - 시트

/// 내역 상세 — 그 원장 줄에 있는 것만(종류 · 금액 · 구분 · 일시 · 내용)
struct SupEntrySheet: View {
    let entry: SupEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_detail_title")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L(SupHistoryRules.labelKey(entry.type))).runText(17, .semibold).foregroundStyle(SupInk.text)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(SupHistoryRules.amountText(entry.amount, signed: true)).font(StepUpFont.sans(52, .semibold))
                        .foregroundStyle(entry.amount > 0 ? SupInk.accent : SupInk.text).lineLimit(1).minimumScaleFactor(0.5)
                    Text(L("wl_unit")).runText(20, .semibold).foregroundStyle(SupInk.secondary)
                }
                Rectangle().fill(SupInk.divider).frame(height: 1)
                line(L("wl_detail_kind"), L(SupHistoryRules.kindKey(entry.amount)), bold: true)
                line(L("wl_detail_time"), SupHistoryRules.dateText(entry.timestamp, full: true))
                if !entry.description.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(L("wl_detail_note")).runText(15, .regular).foregroundStyle(SupInk.secondary)
                    Text(entry.description).runText(16, .regular, height: 1.45).foregroundStyle(SupInk.text)
                }
            }
        } actions: {
            PrimaryButton(title: L("wl_ok"), arrow: false) { dismiss() }
        }
    }

    private func line(_ label: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(label).runText(15, .regular).foregroundStyle(SupInk.secondary)
            Spacer()
            Text(value).runText(16, bold ? .semibold : .regular).foregroundStyle(SupInk.text)
        }
        .frame(minHeight: 36)
    }
}

/// SUP 안내 — 스토어 판은 상급 뽑기 줄이 없다
struct SupInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_info_title")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("wl_info_head")).runText(17, .semibold).foregroundStyle(SupInk.text)
                Text(L("wl_info_body")).runText(15, .regular).foregroundStyle(SupInk.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            PrimaryButton(title: L("wl_ok"), arrow: false) { dismiss() }
        }
    }
}

/// 연결됨 — 지갑 주소 연결만 하는 판. 뽑기 · 지갑 페이지(출금) 길 없이 연결됐다는 것만
struct WalletAddressLinkedSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("wl_linked_title")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(SupInk.accent)
                        .frame(width: 42, height: 42).background(Circle().fill(SupInk.surface))
                    Text(L("wl_linked_head")).runText(18, .semibold).foregroundStyle(SupInk.text)
                }
                Text(L("wl_linked_plain_body")).runText(15, .regular).foregroundStyle(SupInk.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            PrimaryButton(title: L("common_close"), arrow: false) { dismiss() }
        }
    }
}
