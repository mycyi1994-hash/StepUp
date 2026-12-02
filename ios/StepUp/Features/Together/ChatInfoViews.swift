import SwiftUI

/// 줄 하나(안드로이드 `BlueRow`) — 이름 · 오른쪽 값 · 꺾쇠
private struct ChatInfoRow: View {
    let title: String
    var value: String?
    var sub: String?
    var warn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).runText(17, .bold).foregroundStyle(warn ? RunTone.dangerText : RunTone.text)
                        if let sub { Text(sub).runText(14, .medium).foregroundStyle(RunTone.label) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let value { Text(value).runText(15, .semibold).foregroundStyle(RunTone.label) }
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
                }
                .frame(minHeight: 60)
                Rectangle().fill(RunTone.divider).frame(height: 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 채팅방 정보(안드로이드 `ChatInfoScreen`) — 크루 카드 · 공지 · 크루원 · 채팅 알림 · 대화 검색 · 크루 상세, 크루원은 나가기
struct ChatInfoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let meta: ChatMetaRow?
    let onSearchPick: (Int64) -> Void
    let onNotify: (Bool) -> Void

    @State private var notifySheet = false
    @State private var notifyChoice = true
    @State private var notifyBusy = false
    @State private var notifyError = false
    @State private var notifyNow: Bool?
    @State private var leaving = false
    @State private var showNotices = false
    @State private var showSearch = false

    var body: some View {
        let owner = meta?.isOwner ?? false
        let name = meta?.name ?? feed.crew(crewId)?.name ?? ""
        let count = meta?.memberCount ?? 0
        let notify = notifyNow ?? meta?.notify ?? true
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_info_bar"), onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 18) {
                        CrewEmblem(monogram: name, color: CrewV3.emblem(CrewMakeRules.bg(meta?.imageBg, id: crewId)), size: 84)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name).runText(26, .extraBold, height: 1.25).foregroundStyle(RunTone.text).lineLimit(2)
                            Text(L("chat_info_sub", count, L(owner ? "chat_role_owner" : "chat_role_member"))).runText(15, .bold)
                                .foregroundStyle(RunTone.label)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.panel))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(RunTone.panelEdge, lineWidth: 1))
                    .padding(.top, 12)
                    Spacer().frame(height: 16)
                    ChatInfoRow(title: L("chat_info_notices"), value: L("chat_info_notice_count", meta?.noticeCount ?? 0)) { showNotices = true }
                    NavigationLink(value: owner ? TogetherRoute.manage(crewId) : TogetherRoute.crewRooms(crewId)) {
                        rowLabel(L("chat_info_members"), value: L("chat_info_member_count", count))
                    }
                    .buttonStyle(.plain)
                    ChatInfoRow(title: L("chat_info_notify"), value: L(notify ? "chat_notify_on" : "chat_notify_off")) {
                        notifyChoice = notify
                        notifyError = false
                        notifySheet = true
                    }
                    ChatInfoRow(title: L("chat_info_search")) { showSearch = true }
                    NavigationLink(value: TogetherRoute.crewInfo(crewId)) { rowLabel(L("chat_info_crew"), value: nil) }
                        .buttonStyle(.plain)
                    if owner {
                        Text(L("chat_info_owner_section")).runText(14, .bold).foregroundStyle(ChatInk.info).padding(.top, 40).padding(.bottom, 4)
                        NavigationLink(value: TogetherRoute.manage(crewId)) { rowLabel(L("chat_info_manage_members"), value: nil) }
                            .buttonStyle(.plain)
                    } else {
                        Spacer().frame(height: 48)
                        ChatInfoRow(title: L("crew_menu_leave"), sub: L("chat_info_leave_sub"), warn: true) { leaving = true }
                    }
                    Spacer().frame(height: 40)
                }
                .padding(.horizontal, 20)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showNotices) { ChatNoticesView(crewId: crewId, crewName: name) }
        .navigationDestination(isPresented: $showSearch) {
            ChatSearchView(crewId: crewId, meta: meta) { id in onSearchPick(id) }
        }
        .sheet(isPresented: $notifySheet) {
            StorySheet(title: L("chat_notify_title"), dismissible: !notifyBusy, onDismiss: { notifySheet = false }) {
                VStack(spacing: 8) {
                    ChatSheetRow(title: L("chat_notify_on_row"), selected: notifyChoice) { notifyChoice = true }
                    ChatSheetRow(title: L("chat_notify_off_row"), selected: !notifyChoice) { notifyChoice = false }
                }
                .padding(.top, 16)
                Text(L("chat_notify_note")).runText(15, .medium, height: 1.5).foregroundStyle(RunTone.label).padding(.top, 14)
                if notifyError {
                    Text(L("chat_notify_error")).runText(14, .semibold).foregroundStyle(RunTone.dangerText).padding(.top, 8)
                }
                StoryButton(title: L("chat_notify_apply"), busy: notifyBusy) { applyNotify() }.padding(.top, 22)
            }
        }
        .sheet(isPresented: $leaving) {
            ChatConfirmSheet(title: L("crew_leave_title", name), message: L("crew_leave_body"), confirm: L("crew_menu_leave"),
                             busy: false, error: nil, onDismiss: { leaving = false }) {
                leaving = false
                if let crew = feed.crew(crewId) {
                    Task { if await feed.leave(crew) { dismiss() } }
                }
            }
        }
    }

    private func rowLabel(_ title: String, value: String?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title).runText(17, .bold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                if let value { Text(value).runText(15, .semibold).foregroundStyle(RunTone.label) }
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
            }
            .frame(minHeight: 60)
            Rectangle().fill(RunTone.divider).frame(height: 0.5)
        }
        .contentShape(Rectangle())
    }

    private func applyNotify() {
        let wanted = notifyChoice
        notifyBusy = true
        notifyError = false
        Task {
            do {
                let on = try await model.together.server.chatNotifySet(crewId, on: wanted)
                notifyNow = on
                onNotify(on)
                notifyBusy = false
                notifySheet = false
            } catch {
                notifyBusy = false
                notifyError = true
            }
        }
    }
}

/// 크루 공지 목록(안드로이드 `ChatNoticesScreen`) — 고정 공지가 먼저
struct ChatNoticesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let crewName: String

    @State private var notices: [ChatNoticeRow]?
    @State private var failed = false
    @State private var open: ChatNoticeRow?

    var body: some View {
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_notices_bar"), onBack: { dismiss() })
            if let notices {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("chat_notices_heading", crewName)).runText(30, .extraBold, height: 1.25).foregroundStyle(RunTone.text)
                            .padding(.top, 8).padding(.bottom, 16)
                        if notices.isEmpty {
                            Text(L("chat_notices_empty")).runText(16, .medium).foregroundStyle(RunTone.label)
                        }
                        ForEach(notices) { notice in
                            Button { open = notice } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    if notice.pinned ?? false {
                                        Text(L("chat_notices_pinned")).runText(13, .bold).foregroundStyle(ChatInk.info)
                                    }
                                    Text(notice.title ?? "").runText(18, .bold).foregroundStyle(RunTone.text).lineLimit(2)
                                    Text(ChatNoticeText.meta(notice)).runText(14, .medium).foregroundStyle(RunTone.label)
                                }
                                .padding(.vertical, 14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .bottom) { Rectangle().fill(RunTone.divider).frame(height: 0.5) }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            } else if failed {
                VStack(spacing: 10) {
                    Text(L("chat_notices_error")).runText(19, .extraBold).foregroundStyle(RunTone.text)
                    Text(L("chat_error_body")).runText(15, .medium).foregroundStyle(RunTone.label)
                    StoryButton(title: L("chat_error_retry"), style: .secondary) { Task { await load() } }.frame(maxWidth: 240)
                }
                .frame(maxHeight: .infinity)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $open) { notice in ChatNoticeDetailView(notice: notice, crewName: crewName) }
        .task { await load() }
    }

    private func load() async {
        failed = false
        do {
            let rows = try await model.together.server.chatNotices(crewId)
            notices = rows.sorted { ($0.pinned ?? false) && !($1.pinned ?? false) }
        } catch {
            if notices == nil { failed = true }
        }
    }
}

enum ChatNoticeText {
    /// "크루장 준호, 9월 28일"
    static func meta(_ notice: ChatNoticeRow) -> String {
        let author = L("chat_notice_author_owner", ChatRoomText.author(notice.authorName, deleted: notice.authorDeleted))
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L("chat_notice_date_pattern")
        let date = formatter.string(from: Date(timeIntervalSince1970: Double(notice.createdMs) / 1000))
        return L("chat_notice_meta", author, date)
    }
}

/// 공지 한 편(안드로이드 `ChatNoticeScreen`) — 제목 · 글쓴이 · 날짜 · 내용, 아래 "크루 채팅"으로 돌아가기
struct ChatNoticeDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let notice: ChatNoticeRow
    let crewName: String

    var body: some View {
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_notice_bar"), onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(notice.title ?? "").runText(28, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                    Text(ChatNoticeText.meta(notice)).runText(14, .medium).foregroundStyle(RunTone.label).padding(.top, 8)
                    Rectangle().fill(RunTone.divider).frame(height: 0.5).padding(.vertical, 18)
                    Text(notice.body ?? "").runText(17, .medium, height: 1.6).foregroundStyle(RunTone.text).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            StoryButton(title: L("chat_notice_to_chat")) { dismiss() }
                .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 대화 검색(안드로이드 `ChatSearchScreen`) — 결과를 누르면 대화의 그 자리로
struct ChatSearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let meta: ChatMetaRow?
    let onOpen: (Int64) -> Void

    @State private var query = ""
    @State private var results: [ChatMessageRow]?
    @State private var searching = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoryHeader(title: L("chat_search_bar"), onBack: { dismiss() })
            StorySearchField(text: $query, placeholder: L("chat_search_hint"), autoFocus: true)
                .onSubmit { search() }
                .padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if searching {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                    } else if failed {
                        Text(L("chat_search_error")).runText(16, .semibold).foregroundStyle(RunTone.dangerText).padding(.top, 20)
                        StoryButton(title: L("chat_error_retry")) { search() }.padding(.top, 12)
                    } else if let results {
                        if results.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L("chat_search_empty_title")).runText(27, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                                Text(L("chat_search_empty_body")).runText(16, .medium).foregroundStyle(RunTone.label)
                                StoryButton(title: L("chat_search_change"), style: .secondary) { query = "" }.padding(.top, 12)
                            }
                            .padding(.top, 30)
                        } else {
                            Text(L("chat_search_count", results.count)).runText(15, .medium).foregroundStyle(RunTone.label).padding(.vertical, 12)
                            ForEach(results) { message in row(message) }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func row(_ message: ChatMessageRow) -> some View {
        let body = (message.body ?? "").isEmpty ? (message.kind == "IMAGE" ? L("chat_photo") : "") : (message.body ?? "")
        return Button {
            onOpen(message.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(ChatRoomText.author(message.authorName, deleted: message.authorDeleted)).runText(15, .bold).foregroundStyle(RunTone.text)
                    Spacer()
                    Text(L("chat_notice_meta", ChatSearchView.date(message.createdMs), ChatRoomText.time(message.createdMs)))
                        .runText(13, .medium).foregroundStyle(RunTone.label)
                }
                Text(body).runText(16, .medium, height: 1.45).foregroundStyle(RunTone.text).lineLimit(2)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Rectangle().fill(RunTone.divider).frame(height: 0.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    static func date(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !searching else { return }
        searching = true
        failed = false
        Task {
            do {
                results = try await model.together.server.chatSearch(crewId, query: text)
            } catch {
                failed = true
            }
            searching = false
        }
    }
}
