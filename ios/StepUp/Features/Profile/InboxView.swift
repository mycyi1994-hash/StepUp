import SwiftUI

// 알림 · 공지(안드로이드 `NotificationsScreen` · `NoticeDetailScreen` · `AnnouncementRepository`) — 내 정보 탭 아래 화면.
// 내 알림은 이 폰의 알림함([InboxStore]), 공지는 서버 표 `announcements`(익명으로 읽기 — 0043). 공지 사본은 이 폰에 둔다.

/// 공지 한 줄(안드로이드 `Announcement`)
struct Announcement: Codable, Hashable, Identifiable, Sendable {
    enum Action: String, Codable, Hashable, Sendable { case DRAW, RUN_HISTORY, NOTIFICATION_SETTINGS, PRIVACY_SETTINGS }

    let id: Int64
    let titles: [String: String]
    let bodies: [String: String]
    let publishedAt: Int64
    let action: Action?

    func title(_ language: String) -> String { Self.pick(titles, language) }
    func body(_ language: String) -> String { Self.pick(bodies, language) }

    /// 지금 언어 → 한국어 → 영어 → 남은 아무 글(안드로이드 `pickText`)
    static func pick(_ texts: [String: String], _ language: String) -> String {
        let wanted: String = language.lowercased()
        if let exact: String = texts[wanted] { return exact }
        for (key, value) in texts {
            let base: String = key.lowercased().components(separatedBy: "-").first ?? ""
            if base == wanted { return value }
        }
        if let ko: String = texts["ko"] { return ko }
        if let en: String = texts["en"] { return en }
        return texts.values.first ?? ""
    }

    /// 서버 줄 → 공지(제목이 없거나 시각을 못 읽으면 nil)
    static func of(_ row: [String: Any]) -> Announcement? {
        guard let id = (row["id"] as? NSNumber)?.int64Value,
              let at = (row["published_at"] as? String).flatMap(AccountTime.parse) else { return nil }
        func texts(_ any: Any?) -> [String: String] {
            let raw: [String: Any] = (any as? [String: Any]) ?? [:]
            var out: [String: String] = [:]
            for (key, value) in raw {
                guard let text = value as? String else { continue }
                let trimmed: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { out[key] = trimmed }
            }
            return out
        }
        let titles = texts(row["title"])
        guard !titles.isEmpty else { return nil }
        return Announcement(id: id, titles: titles, bodies: texts(row["body"]), publishedAt: Int64(at.timeIntervalSince1970 * 1000),
                            action: (row["action"] as? String).flatMap(Action.init(rawValue:)))
    }

    /// 본문 덩어리 — "## " 줄은 소제목, "---" 는 구분선, 나머지는 문단(안드로이드 `noticeBlocks`)
    enum Block: Equatable { case heading(String), paragraph([String]), rule }

    static func blocks(_ body: String) -> [Block] {
        var out: [Block] = []
        var lines: [String] = []
        func flush() { if !lines.isEmpty { out.append(.paragraph(lines)); lines = [] } }
        for raw in body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush() } else if line == "---" { flush(); out.append(.rule) } else if line.hasPrefix("## ") {
                flush()
                let text = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty { out.append(.heading(text)) }
            } else { lines.append(line) }
        }
        flush()
        return out
    }
}

/// 공지 목록 — 사본을 먼저 보이고 서버에서 새로 받는다. items nil = 한 번도 받지 못함
@MainActor
@Observable
final class NoticeBoard {
    static let shared = NoticeBoard()

    var items: [Announcement]?
    var loading = false
    var refreshFailed = false

    @ObservationIgnored private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("notices.json")

    init() {
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Announcement].self, from: data) {
            items = saved
        }
    }

    func refresh(service: SupabaseService) async {
        loading = true
        defer { loading = false }
        do {
            let data: Data = try await service.send { client in
                try await client.from("announcements").select("id,title,body,published_at,action")
                    .order("published_at", ascending: false).order("id", ascending: false).limit(50).execute().data
            }
            let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
            let next = rows.compactMap(Announcement.of)
            items = next
            refreshFailed = false
            if let file, let encoded = try? JSONEncoder().encode(next) { try? encoded.write(to: file, options: .atomic) }
        } catch {
            refreshFailed = true
        }
    }
}

/// 알림 화면 — 겉(값 · 동작)
struct InboxView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: InboxContent.Tab = .inbox
    @State private var sheet: InboxItem?
    @State private var notice: Announcement?
    @State private var openSettings = false
    var onOpenSettings: () -> Void = {}

    var body: some View {
        InboxContent(
            tab: tab, items: InboxStore.shared.items, unread: InboxStore.shared.unread,
            notices: NoticeBoard.shared.items, noticesLoading: NoticeBoard.shared.loading, noticesFailed: NoticeBoard.shared.refreshFailed,
            onTab: { tab = $0 },
            onOpen: { item in InboxStore.shared.markRead(item.id); open(item) },
            onMarkAllRead: { InboxStore.shared.markAllRead(upTo: InboxStore.shared.items.map(\.id).max()) },
            onOpenSettings: onOpenSettings,
            onOpenNotice: { notice = $0 },
            onRetryNotices: { Task { await NoticeBoard.shared.refresh(service: model.service) } }
        )
        .task { await NoticeBoard.shared.refresh(service: model.service) }
        .sheet(item: $sheet) { item in
            InboxGeneralSheet(item: item).presentationDetents([.medium])
        }
        .navigationDestination(item: $notice) { NoticeDetailContent(notice: $0) }
    }

    /// 누른 알림 — 댓글은 그 글, 그 밖은 내용 시트(안드로이드 `GeneralSheet`)
    private func open(_ item: InboxItem) {
        if item.type == InboxType.commentReply, let id = Int64(item.argExtra) {
            LinkRouter.shared.open(.post(id))
        } else {
            sheet = item
        }
    }
}

/// 알림 화면 그림(안드로이드 `NotificationsContent`) — "← 알림"(모두 읽음) · 내 알림 / 공지 알약 · 목록
struct InboxContent: View {
    enum Tab { case inbox, notices }

    let tab: Tab
    let items: [InboxItem]
    let unread: Int
    let notices: [Announcement]?
    var noticesLoading = false
    var noticesFailed = false
    var now: Int64 = RunController.nowMs()
    var onTab: (Tab) -> Void = { _ in }
    var onOpen: (InboxItem) -> Void = { _ in }
    var onMarkAllRead: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onOpenNotice: (Announcement) -> Void = { _ in }
    var onRetryNotices: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                BluePageHeaderBack(title: L("notif_title"))
                if tab == .inbox && unread > 0 {
                    Button(action: onMarkAllRead) {
                        Text(L("inbox_mark_all_read")).runText(16, .semibold).foregroundStyle(StepUpColors.secondaryLabel).frame(minHeight: 48)
                    }
                    .buttonStyle(.plain)
                }
            }
            tabs
            switch tab {
            case .inbox: inboxPane
            case .notices: noticePane
            }
        }
        .padding(.horizontal, V3.gutter)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    /// 회색 판(모서리 22 · 안 5) 위 흰 알약 두 칸(높이 50 · 모서리 18)
    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach([Tab.inbox, Tab.notices], id: \.self) { item in
                let on = item == tab
                Button { onTab(item) } label: {
                    Text(L(item == .inbox ? "inbox_tab_mine" : "inbox_tab_notices")).runText(18, on ? .bold : .semibold)
                        .foregroundStyle(on ? StepUpColors.label : StepUpColors.secondaryLabel)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 18).fill(on ? StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF152036) : .clear))
                        .contentShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 22).fill(StepUpColors.pair(light: 0xFFE6E8EE, dark: 0xFF172236)))
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    @ViewBuilder private var inboxPane: some View {
        if items.isEmpty {
            PaneState(systemImage: "bell.badge", title: L("inbox_empty_title"), body: L("inbox_empty_body"),
                      actionLabel: L("inbox_open_settings"), onAction: onOpenSettings)
        } else {
            let groups: [InboxTime.Group: [InboxItem]] = Dictionary(grouping: items) { (item: InboxItem) -> InboxTime.Group in
            InboxTime.group(item.timestamp, now: now)
        }
        let order: [InboxTime.Group] = [InboxTime.Group.today, .yesterday, .earlier].filter { groups[$0] != nil }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(order.enumerated()), id: \.element) { index, group in
                        Text(L(group.key)).runText(17, .bold).foregroundStyle(StepUpColors.secondaryLabel)
                            .padding(.leading, 4).padding(.top, index == 0 ? 8 : 18).padding(.bottom, 10)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(groups[group] ?? []) { item in
                            InboxRow(item: item, now: now) { onOpen(item) }
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private var noticePane: some View {
        if notices == nil && noticesFailed && !noticesLoading {
            PaneState(systemImage: "exclamationmark.circle", title: L("notice_load_failed"), body: L("inbox_load_failed_body"),
                      actionLabel: L("set_reload"), onAction: onRetryNotices)
        } else if let notices {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if noticesFailed {
                        NoticeStale(retrying: noticesLoading, onRetry: onRetryNotices)
                    } else {
                        Text(L("notice_header")).runText(16, .semibold).foregroundStyle(RunTone.label).padding(.top, 6).padding(.bottom, 12)
                        Rectangle().fill(RunTone.divider).frame(height: 1)
                    }
                    if notices.isEmpty {
                        PaneState(systemImage: "doc.text", title: L("notice_empty_title"), body: L("notice_empty_body"))
                    }
                    ForEach(notices) { notice in
                        NoticeRow(notice: notice) { onOpenNotice(notice) }
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        } else {
            VStack(alignment: .leading) {
                Text(L("notice_loading")).runText(16, .medium).foregroundStyle(RunTone.label).padding(.top, 18)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 알림 한 줄 — 카드(모서리 24), 색 칸 아이콘(50) · 본문(17) · 시간(15), 읽지 않았으면 옅은 파란 면 · 파란 점(11)
private struct InboxRow: View {
    let item: InboxItem
    let now: Int64
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 0) {
                V3IconTile(systemImage: InboxText.icon(item.type), tint: InboxText.tint(item.type), size: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text(InboxText.message(item)).runText(17, item.read ? .semibold : .bold).foregroundStyle(StepUpColors.label)
                        .multilineTextAlignment(.leading)
                    Text(InboxTime.label(item.timestamp, now: now)).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
                Circle().fill(item.read ? Color.clear : StepUpColors.primary).frame(width: 11, height: 11).padding(.top, 6).padding(.leading, 10)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 24).fill(item.read ? V3.face : StepUpColors.pair(light: 0xFFF4F7FF, dark: 0xFF13203A)))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(V3.edge, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .padding(.bottom, 10)
        .accessibilityValue(item.read ? "" : L("inbox_unread"))
    }
}

/// 공지 한 줄 — 제목(18 Bold) · 게시일(15), 오른쪽 ›
private struct NoticeRow: View {
    let notice: Announcement
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.title(InboxText.language)).runText(18, .bold, height: 1.35).foregroundStyle(StepUpColors.label)
                        .multilineTextAlignment(.leading)
                    Text(InboxTime.notice(notice.publishedAt)).runText(15, .medium).foregroundStyle(StepUpColors.tertiaryLabel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(StepUpColors.tertiaryLabel)
                    .frame(width: 24, height: 24).padding(.leading, 12)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(minHeight: 84)
            .v3Box()
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .padding(.bottom, 10)
    }
}

/// 새로 받기 실패 — 받아 둔 공지는 그대로, "다시"
private struct NoticeStale: View {
    let retrying: Bool
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 26)).foregroundStyle(RunTone.cobaltText).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("notice_stale_title")).runText(17, .bold, height: 1.35).foregroundStyle(RunTone.text)
                Text(L("notice_stale_body")).runText(15, .medium).foregroundStyle(RunTone.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
            Rectangle().fill(RunTone.panelEdge).frame(width: 1, height: 36).padding(.horizontal, 8)
            Button(action: onRetry) {
                Text(L("notice_retry")).runText(17, .bold).foregroundStyle(retrying ? RunTone.muted : RunTone.cyan).frame(minWidth: 64, minHeight: 48)
            }
            .buttonStyle(.plain)
            .disabled(retrying)
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.panel))
        .padding(.top, 4).padding(.bottom, 8)
    }
}

/// 비었을 때 · 못 읽었을 때 — 위 96, 그림(64) · 제목(25 ExtraBold) · 설명(17) · (버튼)
struct PaneState: View {
    let systemImage: String
    let title: String
    let body_: String
    var actionLabel: String?
    var onAction: () -> Void = {}

    init(systemImage: String, title: String, body: String, actionLabel: String? = nil, onAction: @escaping () -> Void = {}) {
        self.systemImage = systemImage
        self.title = title
        body_ = body
        self.actionLabel = actionLabel
        self.onAction = onAction
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage).font(.system(size: 54, weight: .light)).foregroundStyle(RunTone.label).frame(width: 84, height: 84)
            Text(title).runText(25, .extraBold, height: 1.3).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
            Text(body_).runText(17, .medium, height: 1.5).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
            if let actionLabel {
                PrimaryButton(title: actionLabel, arrow: false, action: onAction).frame(minWidth: 240).fixedSize().padding(.top, 10)
            }
        }
        .padding(.top, 96)
        .padding(.horizontal, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// 알림 내용 시트 — 위 "알림", 큰 본문, 시각, 확인(안드로이드 `GeneralSheet`)
private struct InboxGeneralSheet: View {
    let item: InboxItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StepUpSheet(title: L("notif_title")) {
            VStack(alignment: .leading, spacing: 10) {
                Text(InboxText.message(item)).font(StepUpFont.sans(29, .extraBold)).tracking(29 * -0.02).foregroundStyle(RunTone.text)
                Text(InboxTime.label(item.timestamp, now: RunController.nowMs())).runText(17, .medium, height: 1.5).foregroundStyle(RunTone.label)
            }
        } actions: {
            PrimaryButton(title: L("set_ok"), arrow: false) { dismiss() }
        }
    }
}

/// 공지 상세(안드로이드 `NoticeDetailContent`) — "← 공지" · 작은 이름 · 제목(31) · 날짜 · 줄 · 본문 · (옮겨 가는 버튼)
struct NoticeDetailContent: View {
    let notice: Announcement

    var body: some View {
        VStack(spacing: 0) {
            BluePageHeaderBack(title: L("inbox_tab_notices"))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("notice_kicker")).runText(17, .semibold).foregroundStyle(RunTone.label)
                    Text(notice.title(InboxText.language)).font(StepUpFont.sans(31, .extraBold)).tracking(31 * -0.02)
                        .foregroundStyle(RunTone.text).padding(.top, 8).accessibilityAddTraits(.isHeader)
                    Text(InboxTime.notice(notice.publishedAt)).runText(17, .medium).foregroundStyle(RunTone.label).padding(.top, 12)
                    Rectangle().fill(RunTone.divider).frame(height: 1).padding(.top, 22).padding(.bottom, 4)
                    noticeBody
                }
                .padding(.top, 18)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let action = notice.action {
                PrimaryButton(title: L(Self.actionKey(action)), arrow: false) { Self.go(action) }.padding(.vertical, 12)
            }
        }
        .padding(.horizontal, V3.gutter)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var noticeBody: some View {
        let blocks = Announcement.blocks(notice.body(InboxText.language))
        let ruleAt = blocks.firstIndex(of: .rule) ?? Int.max
        ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
            switch block {
            case .heading(let text):
                Text(text).runText(21, .extraBold, height: 1.35).foregroundStyle(RunTone.text).padding(.top, 26).accessibilityAddTraits(.isHeader)
            case .paragraph(let lines):
                let after = index > ruleAt
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line).runText(after ? 17 : 18, .medium, height: 1.55).foregroundStyle(after ? RunTone.label : RunTone.text)
                    }
                }
                .padding(.top, 14)
            case .rule:
                Rectangle().fill(RunTone.divider).frame(height: 1).padding(.top, 26)
            }
        }
    }

    static func actionKey(_ action: Announcement.Action) -> String {
        switch action {
        case .DRAW: return "notice_action_draw"
        case .RUN_HISTORY: return "notice_action_history"
        case .NOTIFICATION_SETTINGS: return "inbox_open_settings"
        case .PRIVACY_SETTINGS: return "notice_action_privacy"
        }
    }

    /// 정해 둔 앱 안 화면으로 옮겨 갈 뿐(뽑기 · 보상을 실행하지 않는다)
    static func go(_ action: Announcement.Action) {
        switch action {
        case .DRAW: LinkRouter.shared.open(.draw)
        case .RUN_HISTORY: LinkRouter.shared.open(.records)
        case .NOTIFICATION_SETTINGS, .PRIVACY_SETTINGS: LinkRouter.shared.open(.inbox)
        }
    }
}

/// 알림 글 · 아이콘 · 색(안드로이드 `messageFor` · `iconFor` · `tintFor`). 서버 경제라 적립 금액은 보이지 않는다(이벤트 받음만)
enum InboxText {
    static var language: String { Locale.current.language.languageCode?.identifier ?? "ko" }

    static func message(_ item: InboxItem) -> String {
        let amount = String(format: "%.2f", item.argAmount)
        let steps = Int64(item.argText).map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) } ?? item.argText
        switch item.type {
        case InboxType.rewardEarned: return L("notif_reward_earned_plain", steps)
        case InboxType.goalReached: return L("notif_goal_reached_plain", item.argText)
        case InboxType.boostActivated: return L("notif_boost_activated")
        case InboxType.crewJoined: return L("notif_crew_joined", item.argText)
        case InboxType.partyFinished: return L("notif_party_finished_plain", item.argText)
        case InboxType.eventClaimed: return L("notif_event_claimed", item.argText, amount)
        case InboxType.partyMemberLeft: return L("notif_party_member_left", item.argText)
        case InboxType.commentReply: return L("notif_comment_reply", item.argText)
        case InboxType.courseComplete: return L("notif_course_complete_plain", item.argText)
        case InboxType.crewInvite: return L("notif_crew_invite", item.argText)
        case InboxType.partyInvite: return L("notif_party_invite", item.argText)
        case InboxType.eventReward: return item.actioned ? L("notif_event_reward", item.argText, amount) : L("reward_prev_title")
        default: return L("notif_title")
        }
    }

    static func icon(_ type: String) -> String {
        switch type {
        case InboxType.rewardEarned: return "circle.circle"
        case InboxType.goalReached: return "trophy"
        case InboxType.sneakerMinted: return "shoe"
        case InboxType.sneakerUpgraded: return "chart.line.uptrend.xyaxis"
        case InboxType.boostActivated: return "flame"
        case InboxType.crewJoined: return "shield"
        case InboxType.partyFinished: return "medal"
        case InboxType.eventClaimed: return "checkmark.circle"
        case InboxType.partyMemberLeft: return "person.badge.minus"
        case InboxType.crewInvite: return "person.2"
        case InboxType.partyInvite: return "figure.run"
        case InboxType.eventReward: return "gift"
        case InboxType.commentReply: return "bubble.left"
        case InboxType.courseComplete: return "flag"
        default: return "bell"
        }
    }

    static func tint(_ type: String) -> V3Tint {
        switch type {
        case InboxType.crewJoined, InboxType.crewInvite, InboxType.partyInvite, InboxType.partyFinished, InboxType.partyMemberLeft: return .violet
        case InboxType.rewardEarned, InboxType.goalReached, InboxType.eventClaimed, InboxType.eventReward, InboxType.courseComplete: return .green
        case InboxType.commentReply: return .amber
        default: return .blue
        }
    }
}

/// 알림 시각(안드로이드 `dayGroup` · `timeLabel`) — 오늘은 "12분 전", 어제 · 이전은 날짜
enum InboxTime {
    enum Group: Hashable {
        case today, yesterday, earlier
        var key: String {
            switch self {
            case .today: return "inbox_group_today"
            case .yesterday: return "inbox_group_yesterday"
            case .earlier: return "inbox_group_earlier"
            }
        }
    }

    static func group(_ timestamp: Int64, now: Int64, calendar: Calendar = .current) -> Group {
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000))
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(now) / 1000))
        if day >= today { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), day == yesterday { return .yesterday }
        return .earlier
    }

    static func label(_ timestamp: Int64, now: Int64) -> String {
        if group(timestamp, now: now) == .today {
            let elapsed = max(0, now - timestamp)
            if elapsed < 60_000 { return L("time_just_now") }
            if elapsed < 3_600_000 { return L("time_minutes_ago", elapsed / 60_000) }
            return L("time_hours_ago", elapsed / 3_600_000)
        }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000)
        let nowDate = Date(timeIntervalSince1970: TimeInterval(now) / 1000)
        let sameYear: Bool = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: nowDate)
        return format(date, L(sameYear ? "date_month_day" : "date_month_day_year"))
    }

    static func notice(_ at: Int64) -> String { format(Date(timeIntervalSince1970: TimeInterval(at) / 1000), L("date_notice")) }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
