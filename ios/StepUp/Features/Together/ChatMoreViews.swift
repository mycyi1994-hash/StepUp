import SwiftUI
import UIKit

// 크루 채팅의 나머지 화면 — 안드로이드 `ChatNoticeScreens` · `ChatInfoScreens`(07 명함) · `ChatPhotoScreens`(사진 보기) · `ChatRoomScreen`(30 혼자) · `CrewUi.CrewImage`.

/// 크루 대표 이미지(안드로이드 `CrewImage`) — 크루 사진, 없거나 못 받으면 크루 이름이 들어간 기본 이미지(크루가 고른 바탕)
struct ChatCrewImage: View {
    let crewId: String
    let name: String
    let bg: Int
    var hasImage = false
    var imageVer = 0
    let size: CGFloat
    let radius: CGFloat
    @Environment(AppModel.self) private var app
    @State private var photo: UIImage?

    var body: some View {
        ChatCrewImageFace(name: name, bg: bg, photo: photo, size: size, radius: radius)
            .task(id: "\(crewId)#\(imageVer)#\(hasImage)") {
                guard hasImage, !crewId.isEmpty else { photo = nil; return }
                if let hit = ChatCrewPhotoCache.get(crewId, imageVer) { photo = hit; return }
                if let text = try? await app.together.server.crewPhoto(crewId), let data = Data(base64Encoded: text),
                   let image = UIImage(data: data) {
                    ChatCrewPhotoCache.put(crewId, imageVer, image)
                    photo = image
                }
            }
    }
}

@MainActor
enum ChatCrewPhotoCache {
    private static var images: [String: UIImage] = [:]
    static func get(_ id: String, _ ver: Int) -> UIImage? { images["\(id)#\(ver)"] }
    static func put(_ id: String, _ ver: Int, _ image: UIImage) { images["\(id)#\(ver)"] = image }
}

/// 이름 이미지 — 바탕 넷(시안 30), 글자는 옅은 초록빛 흰색, 길면 빈칸에서 두 줄
struct ChatCrewImageFace: View {
    let name: String
    let bg: Int
    let photo: UIImage?
    let size: CGFloat
    let radius: CGFloat

    static let named: [UInt32] = [0xFF263D47, 0xFF403343, 0xFF233C58, 0xFF383E32]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        ZStack {
            tvHex(Self.named[((bg % 4) + 4) % 4])
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                label
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var label: some View {
        let text = Self.nameText(name)
        if text == "·" {
            Circle().fill(tvHex(0xD9E9EEE6)).frame(width: size * 0.12, height: size * 0.12)
        } else {
            let longest = text.split(separator: "\n").map(\.count).max() ?? 0
            let base = size * 0.24
            let scaled: CGFloat = longest <= 4 ? base : (longest <= 6 ? base * 0.82 : base * 0.66)
            Text(text).font(StepUpFont.sans(scaled, .bold)).foregroundStyle(tvHex(0xFFE9EEE6))
                .multilineTextAlignment(.center).lineLimit(2).lineSpacing(scaled * 0.0)
                .padding(.horizontal, size * 0.08)
        }
    }

    /// 안드로이드 `CrewRules.nameImageText` — 넷까지는 그대로, 길면 가운데에 가까운 빈칸에서 두 줄
    static func nameText(_ name: String) -> String {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if label.isEmpty { return "·" }
        let chars = Array(label)
        if chars.count <= 4 { return label }
        let middle = Double(chars.count) / 2
        let spaces = chars.indices.filter { chars[$0] == " " }
        guard let cut = spaces.min(by: { abs(Double($0) - middle) < abs(Double($1) - middle) }) else { return label }
        return String(chars[..<cut]) + "\n" + String(chars[(cut + 1)...])
    }
}

/// 30 혼자 있는 새 크루 — 첫 인사, 크루장에게만 "크루 모집하기"
struct ChatSoloIntro: View {
    let crewId: String
    let name: String
    let bg: Int
    let owner: Bool
    let onRecruit: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ChatCrewImageFace(name: name, bg: bg, photo: nil, size: 92, radius: 20).padding(.top, 48)
                Text(L("chat_solo_title")).chatText(27, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                    .multilineTextAlignment(.center).padding(.top, 28)
                Text(L("chat_solo_body")).chatText(16, .medium, height: 1.6).foregroundStyle(RunTone.label)
                    .multilineTextAlignment(.center).padding(.top, 12)
                if owner {
                    StoryButton(title: L("chat_solo_recruit"), style: .secondary, action: onRecruit)
                        .frame(maxWidth: 260).padding(.top, 32)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
    }
}

/// 21 새 메시지 N개 — 누르면 맨 아래로
struct ChatNewMessagesButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(L("chat_new_messages", count)).chatText(14, .bold).foregroundStyle(ChatInk.badgeText)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(ChatInk.badgeText)
            }
            .padding(.horizontal, 18)
            .frame(minWidth: 170, minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 20).fill(StepUpColors.pair(light: 0xFFFFFFFF, dark: 0xFF202736)))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(ChatInk.info, lineWidth: 1.5))
            .frame(minHeight: 48)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 공지

enum ChatNoticeTime {
    /// 공지 날짜 "9월 28일"
    static func day(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L("chat_notice_date_pattern")
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// "오늘 19:30, 공덕역 2번 출구" — 시각이 없으면 모임 제목 · 장소
    static func meeting(_ meeting: ChatNoticeMeetingRow) -> String {
        let title = meeting.title ?? ""
        let place = (meeting.place ?? "").isEmpty ? title : (meeting.place ?? "")
        guard let at = meeting.meetMs else { return [title, meeting.place ?? ""].filter { !$0.isEmpty }.joined(separator: ", ") }
        let date = Date(timeIntervalSince1970: Double(at) / 1000)
        let calendar = Calendar.current
        let day = calendar.isDateInToday(date) ? L("crewhome_today") : (calendar.isDateInTomorrow(date) ? L("crewhome_tomorrow") : Self.day(at))
        return ["\(day) \(ChatRoomText.time(at))", place].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// 공지 한 편(안드로이드 `ChatNoticeScreen`) — 제목 · 글쓴이(크루장 라벨) · 날짜 시각 · 내용 · 이은 모임, 크루장은 ⋯ 로 고치기
struct ChatNoticeDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let notice: ChatNoticeRow
    let crewName: String
    var ownerId: String?
    var isOwner = false
    var onEdit: ((ChatNoticeRow) -> Void)?
    var onMeeting: (() -> Void)?
    var onRoom: (() -> Void)?

    var body: some View {
        let authorOwner = notice.authorId != nil && notice.authorId?.lowercased() == ownerId?.lowercased()
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_notice_bar"), onBack: { dismiss() }) {
                if isOwner, let onEdit {
                    Button { onEdit(notice) } label: {
                        Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(RunTone.text).frame(width: 48, height: 48)
                    }
                    .accessibilityLabel(L("chat_edit_bar"))
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if notice.meeting != nil {
                        Text(L("chat_notice_meeting_label")).chatText(15, .bold).foregroundStyle(ChatInk.info).padding(.bottom, 10)
                    }
                    Text(notice.title ?? "").chatText(32, .extraBold, height: 1.25).foregroundStyle(RunTone.text)
                    HStack(spacing: 14) {
                        ChatFaceCircle(name: notice.authorDeleted == true ? nil : notice.authorName, owner: authorOwner, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(ChatRoomText.author(notice.authorName, deleted: notice.authorDeleted)).chatText(16, .bold).foregroundStyle(RunTone.text)
                                if authorOwner { ChatOwnerBadgeView() }
                            }
                            Text(L("chat_notice_meta", ChatNoticeTime.day(notice.createdMs), ChatRoomText.time(notice.createdMs)))
                                .chatText(14, .medium).foregroundStyle(RunTone.label)
                        }
                    }
                    .padding(.top, 20)
                    Rectangle().fill(RunTone.divider).frame(height: 0.5).padding(.top, 20)
                    Text(notice.body ?? "").chatText(17, .medium, height: 1.65).foregroundStyle(RunTone.text).textSelection(.enabled).padding(.top, 22)
                    if let meeting = notice.meeting {
                        Button { onMeeting?() } label: {
                            HStack(spacing: 16) {
                                Image(systemName: "calendar").font(.system(size: 26)).foregroundStyle(ChatInk.info)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(ChatNoticeTime.meeting(meeting)).chatText(17, .bold, height: 1.3).foregroundStyle(RunTone.text).lineLimit(2)
                                    Text(L("chat_notice_meeting_cta")).chatText(14, .medium).foregroundStyle(RunTone.label)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").font(.system(size: 18, weight: .semibold)).foregroundStyle(ChatInk.info)
                            }
                            .padding(.horizontal, 20).padding(.vertical, 14)
                            .frame(minHeight: 76)
                            .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.panel))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ChatInk.info, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 32)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 32)
            }
            StoryButton(title: L("chat_notice_to_chat")) { if let onRoom { onRoom() } else { dismiss() } }
                .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 공지 등록 · 수정 초안(쓴 사람 · 방 · 새 공지/수정마다 — 이 폰에만)
struct ChatNoticeDraft: Codable, Equatable {
    var title: String
    var body: String
    var pinned: Bool

    static func key(owner: String, crewId: String, noticeId: Int64?) -> String {
        "chat_notice_draft.\(owner).\(noticeId.map { "\(crewId):edit:\($0)" } ?? "\(crewId):new")"
    }

    static func load(_ key: String) -> ChatNoticeDraft? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ChatNoticeDraft.self, from: data)
    }

    static func save(_ key: String, _ draft: ChatNoticeDraft?) {
        if let draft, let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: key) } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// 10 공지 등록 · 11 수정(안드로이드 `ChatNoticeEditScreen`) — 서버가 받은 뒤에만 돌아간다. 바뀐 채 나가려 하면 초안으로 남길지 묻는다
struct ChatNoticeEditView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let crewId: String
    let notice: ChatNoticeRow?
    var seedBody: String?
    let onDone: () -> Void

    static let titleMax = 60
    static let bodyMax = 2_000

    @State private var title = ""
    @State private var bodyText = ""
    @State private var pinned = true
    @State private var meeting: ChatNoticeMeetingRow?
    @State private var meetingChanged = false
    @State private var initial = ChatNoticeDraft(title: "", body: "", pinned: true)
    @State private var ready = false
    @State private var saving = false
    @State private var failed = false
    @State private var meetingGone = false
    @State private var askDraft = false
    @State private var askDelete = false
    @State private var deleteBusy = false
    @State private var deleteError = false
    @State private var meetings: [ChatNoticeMeetingRow]?
    @State private var meetingsFailed = false
    @State private var picking = false
    @State private var clientKey = UUID().uuidString

    private var edit: Bool { notice != nil }
    private var owner: String { app.together.server.currentUserID ?? "" }
    private var draftKey: String { ChatNoticeDraft.key(owner: owner, crewId: crewId, noticeId: notice?.id) }
    private var current: ChatNoticeDraft { ChatNoticeDraft(title: title, body: bodyText, pinned: pinned) }
    private var formReady: Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...Self.titleMax).contains(t.count) && bodyText.trimmingCharacters(in: .whitespacesAndNewlines).count <= Self.bodyMax
    }
    private var changed: Bool { current != initial || meetingChanged }

    var body: some View {
        VStack(spacing: 0) {
            StoryHeader(title: L(edit ? "chat_edit_bar" : "chat_write_bar"), onBack: back)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    label(L("chat_notice_title_label")).padding(.top, 20)
                    field(L("chat_notice_title_hint"), text: $title, minHeight: 56, axis: .horizontal).padding(.top, 10)
                    label(L("chat_notice_body_label")).padding(.top, 26)
                    field(L("chat_notice_body_hint"), text: $bodyText, minHeight: 220, axis: .vertical).padding(.top, 10)
                    HStack {
                        Text(L("chat_notice_pin")).chatText(17, .bold).foregroundStyle(RunTone.text).frame(maxWidth: .infinity, alignment: .leading)
                        Toggle("", isOn: $pinned).labelsHidden().tint(RunTone.cobalt)
                    }
                    .frame(minHeight: 48)
                    .padding(.top, 26)
                    Text(L("chat_notice_pin_note")).chatText(14, .medium).foregroundStyle(RunTone.label).padding(.top, 4)
                    label(L("chat_notice_meeting")).padding(.top, 26)
                    Button { openMeetings() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "calendar").font(.system(size: 20)).foregroundStyle(ChatInk.info)
                            Text(meeting.map(ChatNoticeTime.meeting) ?? L("chat_notice_meeting_none")).chatText(16, .semibold)
                                .foregroundStyle(meeting == nil ? RunTone.label : RunTone.text).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(RunTone.panel))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(RunTone.panelEdge, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                    Text(L("chat_notice_meeting_note")).chatText(14, .medium).foregroundStyle(RunTone.label).padding(.top, 8)
                    if edit {
                        Button { deleteError = false; askDelete = true } label: {
                            Text(L("chat_notice_delete")).chatText(17, .bold).foregroundStyle(RunTone.dangerText).frame(minHeight: 48)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 28)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            StoryButton(title: L(edit ? "chat_notice_save" : "chat_notice_publish"), enabled: formReady && (!edit || changed),
                        busy: saving && !failed) { save() }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: fill)
        .sheet(isPresented: $failed) {
            StorySheet(title: L("chat_notice_error_title"), centered: true, dismissible: !saving, onDismiss: { failed = false }) {
                Text(L(meetingGone ? "chat_notice_meeting_gone" : "chat_notice_error_body")).chatText(16, .medium, height: 1.55)
                    .foregroundStyle(RunTone.label).multilineTextAlignment(.center).padding(.top, 12)
                StoryButton(title: L("chat_notice_retry"), busy: saving) { save() }.padding(.top, 26)
            }
        }
        .sheet(isPresented: $askDraft) {
            StorySheet(title: L("chat_notice_draft_title"), centered: true, onDismiss: { askDraft = false }) {
                Text(L("chat_notice_draft_body")).chatText(16, .medium, height: 1.55).foregroundStyle(RunTone.label)
                    .multilineTextAlignment(.center).padding(.top, 12)
                HStack(spacing: 12) {
                    StoryButton(title: L("chat_notice_continue"), style: .secondary) { askDraft = false }
                    StoryButton(title: L("chat_notice_keep")) {
                        ChatNoticeDraft.save(draftKey, current)
                        askDraft = false
                        dismiss()
                    }
                }
                .padding(.top, 26)
            }
        }
        .sheet(isPresented: $askDelete) {
            ChatConfirmSheet(title: L("chat_notice_delete_title"), message: L("chat_notice_delete_body"), confirm: L("chat_notice_delete"),
                             busy: deleteBusy, error: deleteError ? L("chat_action_error") : nil, onDismiss: { askDelete = false }) {
                deleteNotice()
            }
        }
        .sheet(isPresented: $picking) { meetingSheet }
    }

    private func label(_ text: String) -> some View {
        Text(text).chatText(15, .bold).foregroundStyle(RunTone.label)
    }

    private func field(_ placeholder: String, text: Binding<String>, minHeight: CGFloat, axis: Axis) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        return ZStack(alignment: .topLeading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder).chatText(17, .medium).foregroundStyle(RunTone.muted).padding(.top, axis == .vertical ? 16 : 0)
            }
            TextField("", text: text, axis: axis)
                .chatText(17, .medium)
                .foregroundStyle(RunTone.text)
                .tint(ChatInk.info)
                .padding(.top, axis == .vertical ? 16 : 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: axis == .vertical ? .topLeading : .leading)
        .background(shape.fill(RunTone.panel))
        .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
    }

    @ViewBuilder private var meetingSheet: some View {
        StorySheet(title: L("chat_notice_meeting_pick"), onDismiss: { picking = false }) {
            if let meetings {
                ChatSheetRow(title: L("chat_notice_meeting_none"), selected: meeting == nil) { pick(nil) }
                ForEach(meetings, id: \.id) { row in
                    let line = [row.title ?? "", ChatNoticeTime.meeting(row)].filter { !$0.isEmpty }
                    ChatSheetRow(title: (line.count == 2 && line[0] == line[1] ? [line[0]] : line).joined(separator: ", "),
                                 selected: meeting?.id == row.id) { pick(row) }
                }
                if meetings.isEmpty {
                    Text(L("chat_notice_meeting_empty")).chatText(15, .medium, height: 1.5).foregroundStyle(RunTone.label).padding(.top, 16)
                }
            } else if meetingsFailed {
                Text(L("chat_notice_meeting_error")).chatText(15, .semibold).foregroundStyle(RunTone.dangerText).padding(.top, 16)
                StoryButton(title: L("chat_error_retry")) { openMeetings() }.padding(.top, 24)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
            Spacer().frame(height: 20)
        }
    }

    private func fill() {
        guard !ready else { return }
        ready = true
        if let saved = ChatNoticeDraft.load(draftKey) {
            title = saved.title
            bodyText = saved.body
            pinned = saved.pinned
        } else if let notice {
            title = notice.title ?? ""
            bodyText = notice.body ?? ""
            pinned = notice.pinned ?? false
        } else if let seedBody {
            bodyText = seedBody
        }
        meeting = notice?.meeting
        initial = notice.map { ChatNoticeDraft(title: $0.title ?? "", body: $0.body ?? "", pinned: $0.pinned ?? false) }
            ?? ChatNoticeDraft(title: "", body: "", pinned: true)
    }

    private func back() {
        if saving { return }
        if changed && !current.title.isEmpty || (changed && !current.body.isEmpty) { askDraft = true } else { dismiss() }
    }

    private func openMeetings() {
        picking = true
        meetingsFailed = false
        meetings = nil
        Task {
            do { meetings = try await app.together.server.crewMeetingsUpcoming(crewId) } catch { meetingsFailed = true }
        }
    }

    private func pick(_ row: ChatNoticeMeetingRow?) {
        if row?.id != meeting?.id { meetingChanged = true }
        meeting = row
        picking = false
    }

    private func save() {
        guard formReady, !saving else { return }
        saving = true
        Task {
            do {
                _ = try await app.together.server.chatNoticeSave(
                    crewId, noticeId: notice?.id, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    body: bodyText.trimmingCharacters(in: .whitespacesAndNewlines), pinned: pinned, clientKey: edit ? nil : clientKey,
                    meetingId: meeting?.id, meetingChange: meetingChanged || (!edit && meeting != nil))
                ChatNoticeDraft.save(draftKey, nil)
                saving = false
                failed = false
                onDone()
            } catch let failure as TogetherServer.Failure {
                saving = false
                meetingGone = failure.message.contains("meeting")
                if meetingGone { meeting = nil; meetingChanged = true }
                failed = true
            } catch {
                saving = false
                meetingGone = false
                failed = true
            }
        }
    }

    private func deleteNotice() {
        guard let notice else { return }
        deleteBusy = true
        deleteError = false
        Task {
            do {
                try await app.together.server.chatNoticeDelete(notice.id)
                ChatNoticeDraft.save(draftKey, nil)
                deleteBusy = false
                askDelete = false
                onDone()
            } catch {
                deleteBusy = false
                deleteError = true
            }
        }
    }
}

// MARK: - 크루원 명함 · 사진

/// 말풍선 옆 첫 글자 동그라미(안드로이드 `ChatFace`)
struct ChatFaceCircle: View {
    let name: String?
    let owner: Bool
    let size: CGFloat

    var body: some View {
        Circle().fill(ChatInk.face).frame(width: size, height: size)
            .overlay(Text(ChatRoomRules.initial(name)).font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(owner ? ChatInk.ownerFaceText : ChatInk.memberFaceText))
    }
}

/// 크루장 라벨(채팅 밖에서도)
struct ChatOwnerBadgeView: View {
    var body: some View {
        Text(L("chat_owner_badge")).chatText(12, .bold, height: 1.2).foregroundStyle(ChatInk.badgeText).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .frame(minWidth: 44, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(ChatInk.badge))
    }
}

/// 07 크루원 프로필(공개 정보만) · 33 크루장이 내보내기 — 나 · 지금의 크루장에게는 내보내기가 없다
struct ChatMemberView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let userId: String
    let crewName: String
    let isOwner: Bool

    @State private var person: ChatPersonRow?
    @State private var missing = false
    @State private var failed = false
    @State private var removing = false
    @State private var removeBusy = false
    @State private var removeError = false

    var body: some View {
        let me = app.together.server.currentUserID?.lowercased() ?? ""
        let canRemove = person.map { isOwner && $0.userId.lowercased() != me && $0.role == "MEMBER" } ?? false
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_profile_bar"), onBack: { dismiss() })
            if let person {
                content(person, canRemove: canRemove)
            } else if missing {
                VStack(spacing: 18) {
                    ChatFaceCircle(name: nil, owner: false, size: 84)
                    Text(L("chat_profile_gone")).chatText(16, .bold).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                }
                .padding(.top, 26)
                .frame(maxHeight: .infinity, alignment: .top)
            } else if failed {
                VStack(spacing: 10) {
                    Text(L("chat_error_title")).chatText(19, .extraBold).foregroundStyle(RunTone.text)
                    Text(L("chat_error_body")).chatText(15, .medium).foregroundStyle(RunTone.label)
                    StoryButton(title: L("chat_error_retry"), style: .secondary) { Task { await load() } }.frame(maxWidth: 240)
                }
                .padding(.top, 120)
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $removing) {
            ChatConfirmSheet(title: L("chat_remove_title", person?.name ?? ""), message: L("chat_remove_body", crewName),
                             confirm: L("chat_remove_confirm"), busy: removeBusy, error: removeError ? L("chat_action_error") : nil,
                             onDismiss: { removing = false }) { remove() }
        }
    }

    private func content(_ person: ChatPersonRow, canRemove: Bool) -> some View {
        let owner = person.role == "OWNER"
        let role: String? = owner ? L("chat_role_owner") : (person.role == "MEMBER" ? L("chat_role_member") : nil)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    ChatFaceCircle(name: person.name, owner: owner, size: 84)
                    Text(person.name ?? "").chatText(30, .extraBold, height: 1.25).foregroundStyle(RunTone.text).padding(.top, 18)
                    Text(role.map { L("chat_profile_role", crewName, $0) } ?? L("chat_profile_gone")).chatText(16, .bold)
                        .foregroundStyle(role != nil ? ChatInk.info : RunTone.label).padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                if role != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        if let joined = person.joinedAt.flatMap(ServerTime.ms) {
                            Text(L("chat_profile_since", Self.since(joined))).chatText(20, .extraBold, height: 1.35).foregroundStyle(RunTone.text)
                        }
                        let km = person.weekKm ?? 0
                        Text(km > 0 ? L("chat_profile_week", ChatMemberView.km(km)) : L("chat_profile_week_none"))
                            .chatText(15.5, .medium, height: 1.45).foregroundStyle(RunTone.label)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.panel))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(RunTone.panelEdge, lineWidth: 1))
                    .padding(.top, 30)
                    if canRemove {
                        Button { removeError = false; removing = true } label: {
                            HStack {
                                Text(L("chat_profile_remove")).chatText(17, .bold).foregroundStyle(RunTone.dangerText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(RunTone.label)
                            }
                            .frame(minHeight: 60)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 24)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 32)
        }
    }

    /// 거리 글자(안드로이드 `CrewRules.km`) — 100 이상은 정수, 그 아래는 소수 한 자리(0 이면 뗀다)
    static func km(_ value: Double) -> String {
        let v = max(0, value)
        if v >= 100 { return String(Int(v.rounded())) }
        let tenth = (v * 10).rounded() / 10
        return tenth == tenth.rounded() ? String(Int(tenth)) : String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), tenth)
    }

    static func since(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = L("chat_profile_since_pattern")
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    private func load() async {
        failed = false
        do {
            let people = try await app.together.server.chatPeople(crewId)
            if let found = people.first(where: { $0.userId.lowercased() == userId.lowercased() }) { person = found } else { missing = true }
        } catch {
            failed = true
        }
    }

    private func remove() {
        removeBusy = true
        removeError = false
        Task {
            do {
                try await app.together.server.crewRemoveMember(crewId, userId: userId)
                removeBusy = false
                removing = false
                await feed.refreshCrews()
                dismiss()
            } catch {
                removeBusy = false
                removeError = true
            }
        }
    }
}

/// 사진 크게 보기(안드로이드 `ChatViewerScreen`) — 사진 · 보낸 사람 · 날짜 시각 · 설명, 아래 "대화로 돌아가기"
struct ChatPhotoViewerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let message: ChatMessageRow
    let cached: UIImage?

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        let gone = !message.visible
        let shown = gone ? nil : (image ?? cached)
        let ratio: CGFloat = shown.map { max(0.6, min(1.8, $0.size.width / max(1, $0.size.height))) } ?? 1
        VStack(spacing: 0) {
            StoryHeader(title: L("chat_viewer_bar"), onBack: { dismiss() })
            ScrollView {
                VStack(spacing: 0) {
                    ZStack {
                        RunTone.panel
                        if let shown {
                            Image(uiImage: shown).resizable().scaledToFill()
                        } else if gone || failed {
                            Text(L("chat_viewer_gone")).chatText(16, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center).padding(24)
                        } else {
                            ProgressView()
                        }
                    }
                    .aspectRatio(ratio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .accessibilityLabel(L("chat_photo"))
                    if !gone {
                        Text(L("chat_viewer_meta", ChatRoomText.author(message.authorName, deleted: message.authorDeleted),
                               "\(ChatSearchView.date(message.createdMs)) \(ChatRoomText.time(message.createdMs))"))
                            .chatText(15, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center).padding(.top, 22)
                        if let body = message.body, !body.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text(body).chatText(20, .bold, height: 1.45).foregroundStyle(RunTone.text).multilineTextAlignment(.center).padding(.top, 14)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 32)
            }
            StoryButton(title: L("chat_back_to_room")) { dismiss() }.padding(.horizontal, 20).padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard !gone, cached == nil else { return }
            if let text = try? await app.together.server.chatImage(message.id), let data = Data(base64Encoded: text), let ui = UIImage(data: data) {
                image = ui
            } else {
                failed = true
            }
        }
    }
}

extension View {
    /// 안드로이드 `blueText(size, color, weight, height)` — 채팅 · 크루 파란 화면의 글자(자간 없음, 줄 높이 배수)
    func chatText(_ size: CGFloat, _ weight: StepUpFont.Weight = .regular, height: CGFloat = 1.4) -> some View {
        font(StepUpFont.sans(size, weight)).lineSpacing(max(0, (height - 1.2) * size))
    }
}
