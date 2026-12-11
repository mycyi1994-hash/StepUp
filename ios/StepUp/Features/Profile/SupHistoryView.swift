import Observation
import SwiftUI

// SUP 내역(docs/redesign/profile-2026-12-01 04): 파란 빗금 잔액 카드(가진 · 모은 · 쓴 SUP, "SUP 안내 ›") →
// 이용 내역(전체 · 적립 · 사용, 최근순, 줄을 누르면 그 줄의 상세).
// 숫자는 서버 원장(`sup_ledger`) 그대로다. 읽기 전에는 0 을 보이지 않는다.

/// SUP 내역 값(서버 원장)
@MainActor
@Observable
final class SupHistoryModel {
    enum Load: Equatable { case loading, ready([SupEntry]), failed }

    var load: Load = .loading
    /// 읽은 줄은 그대로 두고 새로 읽기만 실패했다(안드로이드 `stale`)
    var stale = false

    func reload(service: SupabaseService) async {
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

    /// 원장 전부(번호 순 1,000 줄씩, 최대 10쪽) — 다 못 받았으면 잔고와의 차이를 한 줄로(안드로이드 `EconomySync`)
    private func fetch(service: SupabaseService) async -> [SupEntry]? {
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
        return SupLedger.mirror(all, balance: balance, complete: complete)
    }
}

struct SupHistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var history = SupHistoryModel()
    @State private var filter: SupFilter = .all
    @State private var shown = SupLedger.page

    var body: some View {
        SupHistoryContent(
            load: history.load, stale: history.stale, filter: filter, shown: shown,
            onFilter: { next in
                guard next != filter else { return }
                filter = next
                shown = SupLedger.page
            },
            onMore: { shown += SupLedger.page },
            onReload: { Task { await history.reload(service: model.service) } }
        )
        .task { await history.reload(service: model.service) }
    }
}

/// SUP 내역 그림 — 상태 없음(화면 캡처가 바로 그린다)
struct SupHistoryContent: View {
    let load: SupHistoryModel.Load
    var stale = false
    var filter: SupFilter = .all
    var shown = SupLedger.page
    var onFilter: (SupFilter) -> Void = { _ in }
    var onMore: () -> Void = {}
    var onReload: () -> Void = {}
    /// 일시를 보이는 시간대(캡처는 안드로이드 장면과 같은 서울)
    var zone: TimeZone = .current

    @State private var infoOpen = false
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
    }

    private var entries: [SupEntry]? {
        if case .ready(let rows) = load { return rows }
        return nil
    }

    @ViewBuilder private var list: some View {
        SupBalanceCard(totals: entries.map(SupLedger.totals), onInfo: { infoOpen = true }).padding(.top, 8)
        SupHistoryHead(filter: filter, onFilter: onFilter).padding(.top, 24).padding(.bottom, 6)
        if let entries {
            if stale {
                Text(L("wl_stale")).runText(13, .regular).foregroundStyle(SupInk.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(SupInk.surface)).padding(.top, 12)
            }
            rows(SupLedger.filtered(entries, filter))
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
                SupLedgerRow(entry: entry, first: index == 0, last: index == visible.count - 1 && !more, zone: zone) { opened = entry }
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
                    total(L("pv3_sup_earned"), totals.map { SupLedger.amountText($0.earned, signed: false) })
                    total(L("pv3_sup_spent"), totals.map { SupLedger.amountText($0.spent, signed: false) })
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
            let text = SupLedger.amountText(totals.balance, signed: false)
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
struct SupLedgerRow: View {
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
                        Text(L(SupLedger.labelKey(entry.type))).runText(18, .bold, height: 1.3).foregroundStyle(SupInk.text)
                        Text(SupLedger.dateText(entry.timestamp, zone: zone)).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(SupLedger.amountText(entry.amount, signed: true)).numberText(24)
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
        .accessibilityLabel(L("wl_row_cd", L(SupLedger.labelKey(entry.type)), SupLedger.dateText(entry.timestamp),
                              "\(L(SupLedger.kindKey(entry.amount))) \(SupLedger.amountText(abs(entry.amount), signed: false))"))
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
                Text(L(SupLedger.labelKey(entry.type))).runText(17, .semibold).foregroundStyle(SupInk.text)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(SupLedger.amountText(entry.amount, signed: true)).font(StepUpFont.sans(52, .semibold))
                        .foregroundStyle(entry.amount > 0 ? SupInk.accent : SupInk.text).lineLimit(1).minimumScaleFactor(0.5)
                    Text(L("wl_unit")).runText(20, .semibold).foregroundStyle(SupInk.secondary)
                }
                Rectangle().fill(SupInk.divider).frame(height: 1)
                line(L("wl_detail_kind"), L(SupLedger.kindKey(entry.amount)), bold: true)
                line(L("wl_detail_time"), SupLedger.dateText(entry.timestamp, full: true))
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
