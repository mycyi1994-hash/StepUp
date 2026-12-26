import SwiftUI
import UIKit

/// 채팅에만 있는 색(안드로이드 `ChatInk` — 밝게 · 어둡게 한 쌍)
enum ChatInk {
    static let incoming = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF151C2D)
    static let incomingText = StepUpColors.pair(light: 0xFF000000, dark: 0xFFFFFFFF)
    static let outgoing = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF2F6BFF)
    static let gone = StepUpColors.pair(light: 0xFFE9E9EE, dark: 0xFF0E1424)
    static let pinned = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let badge = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF202736)
    static let badgeText = StepUpColors.pair(light: 0xFF1F5EFF, dark: 0xFF6E9BFF)
    static let composer = StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)
    static let sendOff = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF202736)
    static let sendOffIcon = StepUpColors.pair(light: 0xFF9C9CA2, dark: 0xFF6E7586)
    static let reply = StepUpColors.pair(light: 0xFFEFEFF4, dark: 0xFF151C2D)
    static let face = StepUpColors.pair(light: 0xFFE3E3E8, dark: 0xFF202736)
    static let ownerFaceText = StepUpColors.pair(light: 0xFF3C3C43, dark: 0xFFE2E8F5)
    static let memberFaceText = StepUpColors.pair(light: 0xFF848489, dark: 0xFF969CAA)
    static let highlight = StepUpColors.pair(light: 0x221F5EFF, dark: 0x2E2F6BFF)
    static let info = RunTone.cobaltText
}

enum ChatRoomSheet: Identifiable {
    case menu(ChatMessageRow), delete(ChatMessageRow), hide(ChatMessageRow), report(ChatMessageRow), reported, attach

    var id: String {
        switch self {
        case .menu(let m): return "menu\(m.id)"
        case .delete(let m): return "delete\(m.id)"
        case .hide(let m): return "hide\(m.id)"
        case .report(let m): return "report\(m.id)"
        case .reported: return "reported"
        case .attach: return "attach"
        }
    }
}

/// 크루 채팅 방(안드로이드 `ChatRoomScreen`) — 머리(크루 · 크루원 수 · ⋯ 정보) · 고정 공지 · 대화 · 아래 입력(+ 기록 보내기 · 답장).
/// 방은 4초마다 `crew_chat_sync` 로 따라오고, 위 끝에 가까워지면 이전 대화를 더 읽는다. 길게 누르면 메시지 메뉴.
struct CrewChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String

    @State private var messages: [ChatMessageRow] = []
    @State private var meta: ChatMetaRow?
    @State private var lastRev: Int64?
    @State private var loaded = false
    @State private var failed = false
    @State private var online = true
    @State private var ended = false
    @State private var draft = ""
    /// 보내는 글의 요청 번호 — 답을 잃고 다시 보내도 메시지는 하나
    @State private var clientId = UUID().uuidString
    @State private var sending = false
    @State private var replyTo: ChatMessageRow?
    @State private var sheet: ChatRoomSheet?
    @State private var busy = false
    @State private var sheetError = false
    @State private var reportReason: ChatReportReason?
    @State private var picking = false
    @State private var images: [Int64: UIImage] = [:]
    @State private var readSeq: Int64 = 0
    @State private var olderLoading = false
    @State private var olderDone = false
    @State private var toast: String?
    @State private var highlight: Int64?
    @State private var showInfo = false
    @State private var openNotice: ChatNoticeRow?
    /// 이 폰에서 보내는 중 · 못 보낸 메시지(서버가 받기 전)
    @State private var outbox: [ChatOutgoing] = []
    @State private var editNotice: ChatNoticeEditTarget?
    @State private var openMember: ChatMemberTarget?
    @State private var openPhoto: ChatPhotoTarget?
    @State private var pushRoute: ChatRouteBox?

    private var server: TogetherServer { model.together.server }
    private var me: String { server.currentUserID?.lowercased() ?? "" }

    var body: some View {
        Group {
            if ended {
                VStack(spacing: 8) {
                    Text(L("chat_ended_title")).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                    Text(L("chat_ended_body")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
                .padding(StepUpMetrics.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                CrewChatRoomContent(
                    crewName: meta?.name ?? feed.crew(crewId)?.name, crewBg: meta?.imageBg ?? feed.crew(crewId)?.imageBg,
                    crewHasImage: meta?.hasImage ?? false, crewImageVer: meta?.imageVer ?? 0,
                    memberCount: meta?.memberCount ?? feed.crew(crewId)?.memberCount,
                    meta: meta, messages: messages, me: me, loaded: loaded, failed: failed, online: online,
                    olderLoading: olderLoading, highlight: highlight, images: images, toast: toast,
                    draft: $draft, replyTo: replyTo, sending: sending,
                    onBack: { dismiss() }, onInfo: { showInfo = true },
                    onNotice: { openNotice = meta?.pinned },
                    onRetry: { Task { await sync() } },
                    onLongPress: { sheet = .menu($0) },
                    onReplyJump: { id in reveal(id) },
                    onNeedImage: { id in Task { await loadImage(id) } },
                    onTop: { Task { await loadOlder() } },
                    onSeen: { seq in Task { await markRead(seq) } },
                    onSend: { Task { await sendText() } },
                    onAttach: { picking = true },
                    onCancelReply: { replyTo = nil },
                    outbox: outbox,
                    onFace: { id in openMember = ChatMemberTarget(userId: id) },
                    onPhoto: { message in openPhoto = ChatPhotoTarget(id: message.id) },
                    onManageNotice: { if let pinned = meta?.pinned { editNotice = ChatNoticeEditTarget(notice: pinned, seed: nil) } },
                    onResend: { id in Task { await resend(id) } },
                    onDiscard: { id in outbox.removeAll { $0.clientId == id } },
                    onRecruit: { path(.manage(crewId)) })
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet, onDismiss: { sheetError = false; reportReason = nil }) { which in sheetBody(which) }
        .sheet(isPresented: $picking) {
            ChatRecordPicker { image in await sendImage(image) }
        }
        .navigationDestination(isPresented: $showInfo) {
            ChatInfoView(feed: feed, crewId: crewId, meta: meta, onSearchPick: { id in showInfo = false; reveal(id) },
                         onNotify: { on in if let m = meta { meta = m.with(notify: on) } })
        }
        .navigationDestination(item: $openNotice) { notice in
            ChatNoticeDetailView(notice: notice, crewName: meta?.name ?? "", ownerId: meta?.ownerId, isOwner: meta?.isOwner ?? false,
                                 onEdit: { editNotice = ChatNoticeEditTarget(notice: $0, seed: nil) },
                                 onMeeting: { openNotice = nil; path(.crew(crewId)) },
                                 onRoom: { openNotice = nil })
        }
        .navigationDestination(item: $editNotice) { target in
            ChatNoticeEditView(crewId: crewId, notice: target.notice, seedBody: target.seed) {
                editNotice = nil
                openNotice = nil
                Task { await sync() }
            }
        }
        .navigationDestination(item: $openMember) { target in
            ChatMemberView(feed: feed, crewId: crewId, userId: target.userId, crewName: meta?.name ?? "", isOwner: meta?.isOwner ?? false)
        }
        .navigationDestination(item: $pushRoute) { box in
            switch box.route {
            case .manage(let id): CrewManageView(feed: feed, crewId: id)
            default: CrewHomeView(feed: feed, crewId: crewId)
            }
        }
        .navigationDestination(item: $openPhoto) { target in
            if let message = messages.first(where: { $0.id == target.id }) {
                ChatPhotoViewerView(message: message, cached: images[message.id])
            }
        }
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(2.4))
            toast = nil
        }
        .task {
            // 화면이 떠 있는 동안만 따라온다
            while !Task.isCancelled {
                await sync()
                if ended { return }
                try? await Task.sleep(for: .milliseconds(Int(ChatRules.pollMs)))
            }
        }
    }

    // MARK: - 시트

    @ViewBuilder private func sheetBody(_ which: ChatRoomSheet) -> some View {
        let owner = meta?.isOwner ?? false
        switch which {
        case .menu(let message):
            let mine = message.authorId?.lowercased() == me
            let body = (message.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            StorySheet(title: L(mine ? "chat_menu_mine_title" : (owner ? "chat_menu_owner_title" : "chat_menu_title")), onDismiss: { sheet = nil }) {
                ChatSheetRow(title: L("chat_menu_reply")) { replyTo = message; sheet = nil }
                if !body.isEmpty {
                    ChatSheetRow(title: L("chat_menu_copy")) {
                        UIPasteboard.general.string = body
                        sheet = nil
                        toast = L("chat_copied")
                    }
                }
                if mine {
                    if message.canDelete ?? false { ChatSheetRow(title: L("chat_menu_delete"), warn: true) { sheet = .delete(message) } }
                } else {
                    if owner {
                        if !body.isEmpty {
                            ChatSheetRow(title: L("chat_menu_notice")) {
                                sheet = nil
                                editNotice = ChatNoticeEditTarget(notice: nil, seed: body)
                            }
                        }
                        ChatSheetRow(title: L("chat_menu_hide"), warn: true) { sheet = .hide(message) }
                    }
                    ChatSheetRow(title: L("chat_menu_report")) { sheet = .report(message) }
                }
                Spacer().frame(height: 20)
            }
        case .delete(let message):
            ChatConfirmSheet(title: L("chat_delete_title"), message: L("chat_delete_body"), confirm: L("chat_delete_confirm"),
                             busy: busy, error: sheetError ? L("chat_action_error") : nil, onDismiss: { sheet = nil }) {
                Task { await change(message) { try await server.chatDelete(message.id) } }
            }
        case .hide(let message):
            ChatConfirmSheet(title: L("chat_hide_title"), message: L("chat_hide_body"), confirm: L("chat_hide_confirm"),
                             busy: busy, error: sheetError ? L("chat_action_error") : nil, onDismiss: { sheet = nil }) {
                Task { await change(message) { try await server.chatHide(message.id) } }
            }
        case .report(let message):
            StorySheet(title: L("chat_report_title"), dismissible: !busy, onDismiss: { sheet = nil }) {
                VStack(spacing: 8) {
                    ForEach(ChatReportReason.allCases, id: \.self) { reason in
                        ChatSheetRow(title: L(reason.labelKey), selected: reportReason == reason) { if !busy { reportReason = reason } }
                    }
                }
                .padding(.top, 16)
                if sheetError {
                    Text(L("chat_report_error")).chatText(14, .semibold, height: 1.5).foregroundStyle(RunTone.dangerText).padding(.top, 12)
                }
                StoryButton(title: L("chat_report_send"), enabled: reportReason != nil, busy: busy) {
                    Task { await report(message) }
                }
                .padding(.top, 22)
            }
        case .reported:
            StorySheet(title: L("chat_report_sent_title"), centered: true, onDismiss: { sheet = nil }) {
                Text(L("chat_report_sent_body")).chatText(16, .medium, height: 1.5).foregroundStyle(RunTone.label)
                    .multilineTextAlignment(.center).padding(.top, 8)
                StoryButton(title: L("story_ok")) { sheet = nil }.padding(.top, 22)
            }
        case .attach:
            EmptyView()
        }
    }

    // MARK: - 서버

    private func sync() async {
        do {
            let row = try await server.chatSync(crewId, sinceRev: lastRev)
            let reset = row.reset ?? (lastRev == nil)
            messages = ChatRules.merge(messages, row.messages ?? [], reset: reset)
            if let rev = row.lastRev { lastRev = rev }
            if let room = row.room { meta = room }
            loaded = true
            failed = false
            online = true
        } catch let failure as TogetherServer.Failure where failure.rejected && failure.message.contains("chat_not_member") {
            ended = true
        } catch {
            if loaded { online = false } else { failed = true }
        }
    }

    /// 읽음 — 화면에 보인 가장 늦은 메시지까지
    private func markRead(_ seq: Int64) async {
        guard seq > readSeq else { return }
        readSeq = seq
        try? await server.chatRead(crewId, seq: seq)
    }

    /// 이전 대화 — 위 끝에 가까워지면
    private func loadOlder() async {
        guard loaded, !olderLoading, !olderDone, let first = messages.first?.seq, first > 1 else { return }
        olderLoading = true
        defer { olderLoading = false }
        if let older = try? await server.chatHistory(crewId, beforeSeq: first, limit: ChatRoomRules.historyPage) {
            if older.isEmpty { olderDone = true }
            messages = ChatRules.merge(messages, older, reset: false)
        }
    }

    /// 답장 원문 · 검색 결과로 옮겨 잠깐 강조 — 지금 목록에 없으면 이전 대화를 더 읽는다
    private func reveal(_ id: Int64) {
        Task {
            var tries = 0
            while !messages.contains(where: { $0.id == id }) && tries < 6 && !olderDone {
                await loadOlder()
                tries += 1
            }
            if messages.contains(where: { $0.id == id }) {
                highlight = id
                try? await Task.sleep(for: .seconds(2))
                if highlight == id { highlight = nil }
            } else {
                toast = L("chat_search_gone")
            }
        }
    }

    private func sendText() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ChatRoomRules.sendable(text), !sending else { return }
        let item = ChatOutgoing(clientId: clientId, body: text, reply: replyTo, createdMs: RunController.nowMs())
        outbox.append(item)
        draft = ""
        replyTo = nil
        clientId = UUID().uuidString
        await deliver(item.clientId)
    }

    /// 못 보낸 메시지 다시 보내기 — 같은 요청 번호라 서버에 둘이 되지 않는다
    private func resend(_ id: String) async {
        guard let index = outbox.firstIndex(where: { $0.clientId == id }) else { return }
        outbox[index].failed = false
        await deliver(id)
    }

    private func deliver(_ id: String) async {
        guard let item = outbox.first(where: { $0.clientId == id }) else { return }
        do {
            let row = try await server.chatSend(crewId, clientId: item.clientId, body: item.body, replyTo: item.reply?.id, image: nil)
            outbox.removeAll { $0.clientId == id }
            messages = ChatRules.merge(messages, [row], reset: false)
        } catch {
            if let index = outbox.firstIndex(where: { $0.clientId == id }) { outbox[index].failed = true }
        }
    }

    /// 함께 뛰기 길로(크루 관리 · 크루 달리기)
    private func path(_ route: TogetherRoute) {
        pushRoute = ChatRouteBox(route: route)
    }

    /// 지우기 · 숨기기 — 서버가 돌려준 줄로 바꾼다
    private func change(_ message: ChatMessageRow, _ work: () async throws -> ChatMessageRow) async {
        busy = true
        sheetError = false
        do {
            let row = try await work()
            messages = ChatRules.merge(messages, [row], reset: false)
            busy = false
            sheet = nil
        } catch {
            busy = false
            sheetError = true
        }
    }

    private func report(_ message: ChatMessageRow) async {
        guard let reason = reportReason else { return }
        busy = true
        sheetError = false
        do {
            try await server.chatReport(message.id, reason: reason.rawValue)
            busy = false
            sheet = .reported
        } catch {
            busy = false
            sheetError = true
        }
    }

    /// 기록 카드 보내기 — 됐으면 true(고르는 창이 닫힌다)
    private func sendImage(_ image: UIImage) async -> Bool {
        guard let data = ChatPhotoEncoder.base64(image) else {
            toast = L("share_card_failed")
            return false
        }
        sending = true
        defer { sending = false }
        do {
            let row = try await server.chatSend(crewId, clientId: UUID().uuidString, body: "", replyTo: replyTo?.id, image: data)
            images[row.id] = image
            messages = ChatRules.merge(messages, [row], reset: false)
            replyTo = nil
            return true
        } catch {
            toast = L("chat_photo_error_title")
            return false
        }
    }

    private func loadImage(_ id: Int64) async {
        guard images[id] == nil,
              let text = try? await server.chatImage(id),
              let data = Data(base64Encoded: text), let image = UIImage(data: data) else { return }
        images[id] = image
    }
}

/// 채팅에서 여는 다른 화면(item 으로 열려고 Hashable)
struct ChatNoticeEditTarget: Hashable {
    let notice: ChatNoticeRow?
    let seed: String?
}

struct ChatPhotoTarget: Hashable {
    let id: Int64
}

struct ChatMemberTarget: Hashable {
    let userId: String
}

struct ChatRouteBox: Hashable {
    let route: TogetherRoute
}

/// 이 폰에서 보내는 중 · 못 보낸 메시지(안드로이드 `ChatDelivery.SENDING · FAILED`)
struct ChatOutgoing: Equatable {
    let clientId: String
    let body: String
    let reply: ChatMessageRow?
    let createdMs: Int64
    var failed = false
}

extension ChatMetaRow {
    func with(notify: Bool) -> ChatMetaRow {
        ChatMetaRow(crewId: crewId, name: name, imageBg: imageBg, hasImage: hasImage, imageVer: imageVer, ownerId: ownerId, role: role, memberCount: memberCount,
                    notify: notify, noticeCount: noticeCount, pinned: pinned, reads: reads)
    }
}

/// 채팅 방 그림(서버 없이 — 캡처에도 쓴다)
struct CrewChatRoomContent: View {
    let crewName: String?
    let crewBg: Int?
    var crewHasImage = false
    var crewImageVer = 0
    let memberCount: Int?
    let meta: ChatMetaRow?
    let messages: [ChatMessageRow]
    let me: String
    let loaded: Bool
    let failed: Bool
    var online = true
    var olderLoading = false
    var highlight: Int64?
    var images: [Int64: UIImage] = [:]
    var toast: String?
    @Binding var draft: String
    var replyTo: ChatMessageRow?
    var sending = false
    var onBack: () -> Void = {}
    var onInfo: () -> Void = {}
    var onNotice: () -> Void = {}
    var onRetry: () -> Void = {}
    var onLongPress: (ChatMessageRow) -> Void = { _ in }
    var onReplyJump: (Int64) -> Void = { _ in }
    var onNeedImage: (Int64) -> Void = { _ in }
    var onTop: () -> Void = {}
    var onSeen: (Int64) -> Void = { _ in }
    var onSend: () -> Void = {}
    var onAttach: () -> Void = {}
    var onCancelReply: () -> Void = {}
    var outbox: [ChatOutgoing] = []
    var onFace: (String) -> Void = { _ in }
    var onPhoto: (ChatMessageRow) -> Void = { _ in }
    var onManageNotice: () -> Void = {}
    var onResend: (String) -> Void = { _ in }
    var onDiscard: (String) -> Void = { _ in }
    var onRecruit: () -> Void = {}
    @State private var atBottom = true
    @State private var seenSeq: Int64 = 0
    @State private var jump = 0

    /// 30 혼자 있는 새 크루 — 크루원이 나 혼자이고 사람이 쓴 메시지가 없다
    private var solo: Bool {
        guard let meta else { return false }
        return (meta.memberCount ?? 0) <= 1 && !messages.contains { !$0.isEvent } && outbox.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            if solo {
                ChatSoloHeader(name: crewName ?? "", memberCount: memberCount, onBack: onBack, onInfo: onInfo)
            } else {
                ChatRoomHeader(name: crewName, bg: crewBg, crewId: meta?.crewId ?? "", hasImage: crewHasImage, imageVer: crewImageVer,
                               memberCount: memberCount, onBack: onBack, onInfo: onInfo)
            }
            ZStack(alignment: .bottom) {
                if failed && !loaded {
                    VStack(spacing: 10) {
                        Text(L("chat_error_title")).chatText(19, .extraBold).foregroundStyle(RunTone.text)
                        Text(L("chat_error_body")).chatText(15, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                        StoryButton(title: L("chat_error_retry"), style: .secondary, action: onRetry).frame(maxWidth: 240).padding(.top, 8)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !loaded {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        if let pinned = meta?.pinned {
                            ChatPinnedNotice(title: pinned.title ?? "", owner: meta?.isOwner ?? false, onOpen: onNotice, onManage: onManageNotice)
                                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
                        }
                        if !online { ChatReconnectBanner().padding(.horizontal, 16).padding(.top, 8) }
                        if solo {
                            ChatSoloIntro(crewId: meta?.crewId ?? "", name: crewName ?? "", bg: CrewMakeRules.bg(crewBg, id: meta?.crewId ?? ""),
                                          owner: meta?.isOwner ?? false, onRecruit: onRecruit)
                        } else {
                            messageList
                        }
                    }
                }
                if let toast {
                    Text(toast).chatText(15, .semibold).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 12)
                }
            }
            .frame(maxHeight: .infinity)
            ChatComposer(text: $draft, active: loaded && online && !sending, offline: !online || (failed && !loaded),
                         replyTo: replyTo, onSend: onSend, onAttach: onAttach, onCancelReply: onCancelReply)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier(meta?.isOwner == true ? "chat-room-owner" : "chat-room")
    }

    private var messageList: some View {
        let items = ChatRoomRules.timeline(messages, meta: meta, me: me, dayText: ChatRoomText.day)
        return GeometryReader { proxy in
            let maxBubble = min(420, max(180, proxy.size.width * 0.68))
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if olderLoading { ProgressView().padding(.vertical, 14) }
                        Color.clear.frame(height: 1).onAppear(perform: onTop)
                        ForEach(items) { item in
                            row(item, maxBubble: maxBubble).id(item.id)
                        }
                        ForEach(outbox, id: \.clientId) { item in
                            ChatOutgoingRow(item: item, maxBubble: maxBubble, onResend: { onResend(item.clientId) },
                                            onDiscard: { onDiscard(item.clientId) })
                                .id("out-\(item.clientId)")
                        }
                        Color.clear.frame(height: 1).id("bottom")
                            .onAppear { atBottom = true; seenSeq = messages.last?.seq ?? 0 }
                            .onDisappear { atBottom = false }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 10)
                }
                .defaultScrollAnchor(.bottom)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 28 / max(28, proxy.size.height))],
                                     startPoint: .top, endPoint: .bottom))
                .onChange(of: messages.last?.id) { _, _ in
                    // 맨 아래를 보고 있거나 내가 보낸 것이면 따라 내려가고, 이전 대화를 보는 중이면 자리를 둔다
                    let mineLast = messages.last.map { $0.authorId?.lowercased() == me } ?? false
                    if atBottom || mineLast { withAnimation { reader.scrollTo("bottom", anchor: .bottom) } }
                }
                .onChange(of: outbox.count) { _, _ in withAnimation { reader.scrollTo("bottom", anchor: .bottom) } }
                .onChange(of: jump) { _, _ in withAnimation { reader.scrollTo("bottom", anchor: .bottom) } }
                .overlay(alignment: .bottom) {
                    let unseen = atBottom ? 0 : messages.filter { $0.seq > seenSeq && $0.authorId?.lowercased() != me && !$0.isEvent }.count
                    if unseen > 0 {
                        ChatNewMessagesButton(count: unseen) { jump += 1 }.padding(.bottom, 12)
                    }
                }
                .onChange(of: highlight) { _, id in
                    if let id { withAnimation { reader.scrollTo("m-\(id)", anchor: .center) } }
                }
            }
        }
    }

    @ViewBuilder private func row(_ item: ChatItem, maxBubble: CGFloat) -> some View {
        switch item {
        case .day(let text, _):
            Text(text).chatText(13, .medium).foregroundStyle(RunTone.label).frame(maxWidth: .infinity)
                .padding(.top, 16).padding(.bottom, 8)
        case .line(let message):
            if let line = ChatRules.eventLine(message) {
                Text(line).chatText(13.5, .medium).foregroundStyle(message.event == "NOTICE_CREATED" ? ChatInk.info : RunTone.label)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    .padding(.horizontal, 24).padding(.vertical, 16)
            }
        case .bubble(let message, let mine, let header, let time, let owner, let unread):
            ChatBubbleRow(message: message, mine: mine, header: header, time: time, owner: owner, unread: unread,
                          highlight: highlight == message.id, maxBubble: maxBubble, image: images[message.id],
                          onLongPress: { onLongPress(message) }, onReply: onReplyJump, onNeedImage: { onNeedImage(message.id) },
                          onFace: { if let id = message.authorId, message.authorDeleted != true { onFace(id) } },
                          onPhoto: { onPhoto(message) })
                .onAppear { onSeen(message.seq) }
        }
    }
}

enum ChatRoomText {
    /// 날짜 줄 "9월 28일 월요일"
    static func day(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L("chat_day_pattern")
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// "19:05"
    static func time(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    static func author(_ name: String?, deleted: Bool?) -> String {
        if deleted ?? false { return L("chat_author_deleted") }
        let clean = (name ?? "").trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? L("chat_unknown_name") : clean
    }

    static func reply(_ reply: ChatReplyRow) -> String {
        switch reply.state ?? "VISIBLE" {
        case "DELETED": return L("chat_deleted")
        case "HIDDEN": return L("chat_hidden")
        default:
            if reply.kind == "IMAGE" && (reply.body ?? "").trimmingCharacters(in: .whitespaces).isEmpty { return L("chat_photo") }
            return ChatRoomRules.oneLine(reply.body ?? "")
        }
    }
}

/// 머리 — 뒤로 · 크루 이미지 · 이름 · "크루원 25명" · ⋯
private struct ChatRoomHeader: View {
    let name: String?
    let bg: Int?
    let crewId: String
    var hasImage = false
    var imageVer = 0
    let memberCount: Int?
    let onBack: () -> Void
    let onInfo: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            if let name {
                Button(action: onInfo) {
                    HStack(spacing: 14) {
                        ChatCrewImage(crewId: crewId, name: name, bg: CrewMakeRules.bg(bg, id: crewId), hasImage: hasImage, imageVer: imageVer,
                                      size: 56, radius: 13)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name).chatText(22, .extraBold, height: 1.25).foregroundStyle(RunTone.text).lineLimit(1)
                            if let memberCount {
                                Text(L("chat_members_count", memberCount)).chatText(15, .medium, height: 1.3).foregroundStyle(RunTone.label).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(4)
                    .frame(minHeight: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text(L("chat_ended_bar")).chatText(20, .extraBold, height: 1.25).foregroundStyle(RunTone.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: onInfo) {
                Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(RunTone.text).frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("chat_info_bar"))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(minHeight: 72)
    }
}

/// 고정 공지 — 누르면 공지
private struct ChatPinnedNotice: View {
    let title: String
    var owner = false
    let onOpen: () -> Void
    var onManage: () -> Void = {}

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        HStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    Image(systemName: "megaphone").font(.system(size: 24)).foregroundStyle(ChatInk.info).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("chat_notice_label")).chatText(13, .bold, height: 1.2).foregroundStyle(ChatInk.info)
                        Text(title).chatText(16, .bold, height: 1.3).foregroundStyle(RunTone.text).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !owner { Image(systemName: "chevron.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(ChatInk.info) }
                }
                .padding(.leading, 16).padding(.trailing, owner ? 4 : 12).padding(.vertical, 10)
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("chat-pinned-open")
            if owner {
                Button(action: onManage) {
                    HStack(spacing: 6) {
                        Text(L("chat_notice_manage")).chatText(15, .bold).foregroundStyle(ChatInk.info)
                        Image(systemName: "chevron.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(ChatInk.info)
                    }
                    .padding(.leading, 8).padding(.trailing, 12)
                    .frame(minHeight: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(shape.fill(ChatInk.pinned))
        .overlay(shape.stroke(RunTone.cobalt, lineWidth: 1.5))
        .accessibilityIdentifier("chat-pinned")
    }
}

/// 30 머리 — 크루 이름 · 크루원 수 · 오른쪽 "정보"
private struct ChatSoloHeader: View {
    let name: String
    let memberCount: Int?
    let onBack: () -> Void
    let onInfo: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text).frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            VStack(alignment: .leading, spacing: 0) {
                Text(name).chatText(20, .extraBold, height: 1.25).foregroundStyle(RunTone.text).lineLimit(1)
                if let memberCount {
                    Text(L("chat_members_count", memberCount)).chatText(14, .medium).foregroundStyle(RunTone.label)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onInfo) {
                Text(L("chat_solo_info")).chatText(16, .bold).foregroundStyle(ChatInk.info).frame(width: 60, height: 48)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 56)
    }
}

/// 이 폰에서 보내는 중 · 못 보낸 내 메시지 — 옅은 파랑, 실패면 "전송 실패" · 재전송 · 지우기
private struct ChatOutgoingRow: View {
    let item: ChatOutgoing
    let maxBubble: CGFloat
    let onResend: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(item.body).chatText(16, .medium, height: 1.5).foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.pair(light: 0xFF5B8CFF, dark: 0xFF6E9BFF)))
                .frame(maxWidth: maxBubble, alignment: .trailing)
            if item.failed {
                HStack(spacing: 8) {
                    Text(L("chat_send_failed")).chatText(13, .bold).foregroundStyle(RunTone.dangerText)
                    action(L("chat_retry"), "arrow.clockwise", onResend)
                    action(L("chat_discard"), "xmark", onDiscard)
                }
                .padding(.top, 6)
            } else {
                ProgressView().controlSize(.mini).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).chatText(13, .bold)
            }
            .foregroundStyle(ChatInk.info)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(Capsule().fill(StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF0E1424)))
            .overlay(Capsule().stroke(ChatInk.info, lineWidth: 1))
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

/// 다시 연결하는 중 — 쓰던 글은 남아 있다
private struct ChatReconnectBanner: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        HStack(spacing: 14) {
            ProgressView()
            VStack(alignment: .leading, spacing: 0) {
                Text(L("chat_blue_reconnecting_title")).chatText(15, .bold, height: 1.3).foregroundStyle(RunTone.text)
                Text(L("chat_blue_reconnecting_body")).chatText(14, .medium, height: 1.3).foregroundStyle(ChatInk.info)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 64)
        .background(shape.fill(ChatInk.pinned))
        .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
    }
}

/// 말풍선 한 개 — 남의 메시지는 왼쪽(첫 글자 · 이름 · 크루장), 내 메시지는 오른쪽(읽지 않은 수 · 시각)
private struct ChatBubbleRow: View {
    let message: ChatMessageRow
    let mine: Bool
    let header: Bool
    let time: Bool
    let owner: Bool
    let unread: Int?
    let highlight: Bool
    let maxBubble: CGFloat
    let image: UIImage?
    let onLongPress: () -> Void
    let onReply: (Int64) -> Void
    let onNeedImage: () -> Void
    var onFace: () -> Void = {}
    var onPhoto: () -> Void = {}

    var body: some View {
        Group {
            if mine { mineRow } else { otherRow }
        }
        .padding(.horizontal, 16)
        .padding(.top, header ? 12 : 4)
        .padding(.bottom, time ? 8 : 2)
        .background(highlight ? ChatInk.highlight : Color.clear)
    }

    private var otherRow: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack {
                if header {
                    Button(action: onFace) {
                        ChatFaceCircle(name: message.authorDeleted == true ? nil : message.authorName, owner: owner, size: 40)
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -4)
                    .accessibilityLabel(ChatRoomText.author(message.authorName, deleted: message.authorDeleted))
                }
            }
            .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                if header {
                    HStack(spacing: 8) {
                        Text(ChatRoomText.author(message.authorName, deleted: message.authorDeleted)).chatText(15, .bold, height: 1.25)
                            .foregroundStyle(RunTone.text).lineLimit(1)
                        if owner { ChatOwnerBadge() }
                    }
                    .padding(.bottom, 6)
                }
                bubble
                if time { Text(ChatRoomText.time(message.createdMs)).chatText(13, .medium).foregroundStyle(RunTone.label).padding(.top, 4) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var mineRow: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if header {
                HStack(spacing: 8) {
                    Text(L("chat_me")).chatText(13, .medium).foregroundStyle(RunTone.label)
                    if owner { ChatOwnerBadge() }
                }
                .padding(.bottom, 6)
            }
            bubble
            if time {
                HStack(spacing: 14) {
                    if let unread { Text("\(unread)").chatText(13, .bold).foregroundStyle(ChatInk.info) }
                    Text(ChatRoomText.time(message.createdMs)).chatText(13, .medium).foregroundStyle(RunTone.label)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var gone: Bool { !message.visible }

    @ViewBuilder private var bubble: some View {
        let face: Color = gone ? ChatInk.gone : (mine ? ChatInk.outgoing : ChatInk.incoming)
        let ink: Color = gone ? RunTone.label : (mine ? .white : ChatInk.incomingText)
        let text: String? = ChatRules.stateKey(message).map { L($0) } ?? ((message.body ?? "").isEmpty ? nil : message.body)
        VStack(alignment: mine ? .trailing : .leading, spacing: 6) {
            if message.isImage && !gone {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 16).fill(RunTone.track)
                            .aspectRatio(4.0 / 5.0, contentMode: .fit)
                            .overlay(ProgressView())
                            .onAppear(perform: onNeedImage)
                    }
                }
                .frame(width: min(maxBubble, 220))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture(perform: onPhoto)
                .accessibilityLabel(L("chat_photo"))
                .accessibilityAddTraits(.isButton)
            }
            if !(message.isImage && !gone && text == nil) {
                VStack(alignment: .leading, spacing: 0) {
                    if let reply = message.reply, !gone {
                        Button { onReply(reply.id) } label: {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 1).fill(mine ? Color.white.opacity(0.5) : ChatInk.info).frame(width: 2, height: 28)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(L("chat_reply_to", ChatRoomText.author(reply.authorName, deleted: reply.authorDeleted)))
                                        .chatText(12.5, .bold, height: 1.3).foregroundStyle(mine ? Color.white : ChatInk.info).lineLimit(1)
                                    Text(ChatRoomText.reply(reply)).chatText(13, .medium, height: 1.3).foregroundStyle(ink.opacity(0.75)).lineLimit(1)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 7)
                    }
                    Text(text ?? "").chatText(16, .medium, height: 1.5).foregroundStyle(ink)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18).fill(face))
            }
        }
        .frame(maxWidth: maxBubble, alignment: mine ? .trailing : .leading)
        .contentShape(Rectangle())
        .onLongPressGesture(perform: onLongPress)
        .accessibilityAction(named: Text(L("chat_menu_title")), onLongPress)
    }
}

/// 크루장 라벨
private struct ChatOwnerBadge: View {
    var body: some View {
        Text(L("chat_owner_badge")).chatText(12, .bold, height: 1.2).foregroundStyle(ChatInk.badgeText).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .frame(minWidth: 44, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(ChatInk.badge))
    }
}

/// 아래 입력 — + 기록 보내기 · 글 · ↑ 보내기, 답장 중이면 그 위에 원문 줄
private struct ChatComposer: View {
    @Binding var text: String
    let active: Bool
    let offline: Bool
    let replyTo: ChatMessageRow?
    let onSend: () -> Void
    let onAttach: () -> Void
    let onCancelReply: () -> Void

    var body: some View {
        let canSend = active && ChatRoomRules.sendable(text)
        VStack(spacing: 0) {
            Rectangle().fill(RunTone.cobalt.opacity(0.7)).frame(height: 1).padding(.horizontal, 16)
            if let replyTo { replyBar(replyTo) }
            HStack(alignment: .bottom, spacing: 0) {
                Button(action: onAttach) {
                    Image(systemName: "plus").font(.system(size: 26, weight: .medium))
                        .foregroundStyle(active ? ChatInk.info : RunTone.label.opacity(0.45)).frame(width: 48, height: 48)
                }
                .disabled(!active)
                .accessibilityLabel(L("chat_attach"))
                Spacer().frame(width: 6)
                ZStack(alignment: .leading) {
                    if text.isEmpty {
                        Text(L(offline ? "chat_input_offline_hint" : "chat_input_hint")).chatText(16, .medium, height: 1.4)
                            .foregroundStyle(RunTone.label).lineLimit(1)
                    }
                    TextField("", text: $text, axis: .vertical)
                        .lineLimit(1...5)
                        .chatText(16, .medium, height: 1.4)
                        .foregroundStyle(RunTone.text)
                        .tint(ChatInk.info)
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 26).fill(ChatInk.composer))
                Spacer().frame(width: 10)
                Button(action: onSend) {
                    Circle().fill(canSend ? ChatInk.outgoing : ChatInk.sendOff).frame(width: 52, height: 52)
                        .overlay(Image(systemName: "arrow.up").font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(canSend ? Color.white : ChatInk.sendOffIcon))
                }
                .disabled(!canSend)
                .accessibilityLabel(L("chat_send"))
            }
            .padding(.leading, 6).padding(.trailing, 16).padding(.vertical, 10)
        }
    }

    private func replyBar(_ message: ChatMessageRow) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        let body = message.kind == "IMAGE" && (message.body ?? "").isEmpty ? L("chat_photo") : ChatRoomRules.oneLine(message.body ?? "")
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(ChatInk.info).frame(width: 3, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("chat_reply_to", ChatRoomText.author(message.authorName, deleted: message.authorDeleted)))
                    .chatText(14, .bold, height: 1.3).foregroundStyle(ChatInk.info).lineLimit(1)
                Text(body).chatText(13.5, .medium, height: 1.3).foregroundStyle(RunTone.text.opacity(0.9)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onCancelReply) {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(ChatInk.info).frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("chat_reply_cancel"))
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 4)
        .frame(minHeight: 52)
        .background(shape.fill(ChatInk.reply))
        .overlay(shape.stroke(ChatInk.info, lineWidth: 1.5))
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }
}

/// 시트 안의 메뉴 한 줄 — 이름, 고르면 "선택됨", 꺾쇠, 아래 선
struct ChatSheetRow: View {
    let title: String
    var warn = false
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(title).chatText(17, .bold).foregroundStyle(warn ? RunTone.dangerText : RunTone.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if selected { Text(L("chat_selected")).chatText(14, .bold).foregroundStyle(ChatInk.info) }
                    Image(systemName: selected ? "checkmark" : "chevron.right").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(selected ? ChatInk.info : RunTone.label)
                }
                .frame(minHeight: 60)
                Rectangle().fill(RunTone.divider).frame(height: 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 되돌릴 수 없는 일 확인 — 취소 · 확인, 실패면 빨간 한 줄
struct ChatConfirmSheet: View {
    let title: String
    let message: String
    let confirm: String
    let busy: Bool
    let error: String?
    let onDismiss: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        StorySheet(title: title, dismissible: !busy, onDismiss: onDismiss) {
            Text(message).chatText(16, .medium, height: 1.5).foregroundStyle(RunTone.label).padding(.top, 8)
            if let error { Text(error).chatText(14, .semibold, height: 1.5).foregroundStyle(RunTone.dangerText).padding(.top, 8) }
            HStack(spacing: 10) {
                StoryButton(title: L("chat_cancel"), style: .secondary, enabled: !busy, action: onDismiss)
                StoryButton(title: confirm, style: .danger, busy: busy, action: onConfirm)
            }
            .padding(.top, 22)
        }
    }
}

/// 채팅 사진 모양 — JPEG base64, 긴 변 1080 부터 줄이며 180,000자 안(안드로이드 `encodePhoto`)
enum ChatPhotoEncoder {
    static func base64(_ image: UIImage) -> String? {
        var side: CGFloat = 1080
        while side >= 480 {
            let longest = max(image.size.width * image.scale, image.size.height * image.scale)
            let scale = min(1, side / max(1, longest))
            let size = CGSize(width: max(1, (image.size.width * image.scale * scale).rounded()),
                              height: max(1, (image.size.height * image.scale * scale).rounded()))
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            format.opaque = true
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            var quality: CGFloat = 0.84
            while quality >= 0.46 {
                if let jpeg = resized.jpegData(compressionQuality: quality) {
                    let text = jpeg.base64EncodedString()
                    if text.count <= ChatRules.photoMaxBase64 { return text }
                }
                quality -= 0.12
            }
            side -= 240
        }
        return nil
    }
}

/// 내 러닝 기록 고르기 → 기록 카드 미리보기 → 보내기(최근 30개)
struct ChatRecordPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onSend: (UIImage) async -> Bool

    @State private var picked: SavedRun?
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Group {
                if let picked {
                    ScrollView {
                        VStack(spacing: 16) {
                            RunRecordCard(run: picked)
                                .frame(width: 320, height: 400)
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                            Text(L("chat_preview_count")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        .padding(StepUpMetrics.gutter)
                    }
                    .safeAreaInset(edge: .bottom) {
                        PrimaryButton(title: L("chat_preview_send"), state: sending ? .loading : .idle, arrow: false) {
                            send(picked)
                        }
                        .padding(.horizontal, StepUpMetrics.gutter)
                        .padding(.bottom, 8)
                    }
                } else {
                    List {
                        Text(L("chat_attach_note")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        let runs = Array(model.run.myRuns.prefix(30))
                        if runs.isEmpty {
                            Text(L("chat_record_empty")).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                        }
                        ForEach(runs) { run in
                            Button { picked = run } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("chat_record_line", String(format: "%.2f", run.distanceMeters / 1000), RunClockText.text(seconds: run.elapsedSec)))
                                        .stepUpText(StepUpType.rowTitle)
                                        .foregroundStyle(StepUpColors.label)
                                    Text(TogetherTime.dateTime(run.startedAt))
                                        .stepUpText(StepUpType.caption)
                                        .foregroundStyle(StepUpColors.secondaryLabel)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(L(picked == nil ? "chat_attach_title" : "chat_preview_bar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common_cancel")) {
                        if picked != nil { picked = nil } else { dismiss() }
                    }
                }
            }
        }
    }

    private func send(_ run: SavedRun) {
        let renderer = ImageRenderer(content: RunRecordCard(run: run).frame(width: 540, height: 675))
        renderer.scale = 1
        guard let image = renderer.uiImage else { return }
        sending = true
        Task {
            if await onSend(image) { dismiss() }
            sending = false
        }
    }
}

/// 러닝 기록 카드 — 거리 · 시간 · 페이스 · 날짜(서버가 확인하기 전 SUP 금액은 넣지 않는다)
struct RunRecordCard: View {
    let run: SavedRun

    var body: some View {
        let km = run.distanceMeters / 1000
        GeometryReader { geo in
            let unit = geo.size.width / 320
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.16), Color(red: 0.07, green: 0.30, blue: 0.85)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 14 * unit) {
                    Text("StepUP")
                        .font(StepUpFont.sans(22 * unit, .black))
                        .italic()
                        .foregroundStyle(.white)
                    Text(dateText)
                        .font(StepUpFont.sans(13 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(L("share_card_distance"))
                        .font(StepUpFont.sans(13 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(String(format: "%.2f km", km))
                        .font(StepUpFont.number(64 * unit))
                        .foregroundStyle(.white)
                    HStack(spacing: 24 * unit) {
                        stat(L("share_card_time"), RunClockText.text(seconds: run.elapsedSec), unit)
                        stat(L("share_card_pace"), RunPace.text(secPerKm: RunPace.secPerKm(seconds: run.elapsedSec, meters: run.distanceMeters)), unit)
                        stat(L("share_card_steps"), "\(run.countedSteps)", unit)
                    }
                    Text(L("share_card_footer"))
                        .font(StepUpFont.sans(11 * unit, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(24 * unit)
            }
        }
    }

    private var dateText: String { TogetherTime.dateTime(run.startedAt) }

    private func stat(_ title: String, _ value: String, _ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2 * unit) {
            Text(title).font(StepUpFont.sans(11 * unit, .medium)).foregroundStyle(.white.opacity(0.75))
            Text(value).font(StepUpFont.number(22 * unit)).foregroundStyle(.white)
        }
    }
}
