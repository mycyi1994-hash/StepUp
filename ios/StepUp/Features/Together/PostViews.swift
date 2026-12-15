import SwiftUI

/// 글 한 줄
struct PostRowView: View {
    let post: PostRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(post.title)
                .stepUpText(StepUpType.rowTitle)
                .foregroundStyle(StepUpColors.label)
                .lineLimit(2)
            if !post.bodyText.isEmpty {
                Text(post.bodyText)
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .lineLimit(2)
            }
            HStack(spacing: 12) {
                Text(post.authorName)
                Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                Label("\(post.comments)", systemImage: "bubble.right")
            }
            .stepUpText(StepUpType.caption)
            .foregroundStyle(StepUpColors.tertiaryLabel)
        }
        .padding(.vertical, 4)
    }
}

/// 크루 게시판 — 그 크루의 글 · 글쓰기
struct CrewBoardView: View {
    let feed: TogetherFeed
    let crewId: String
    @State private var composing = false

    var body: some View {
        let posts = TogetherRules.crewPosts(feed.posts, crewId: crewId)
        List {
            if posts.isEmpty, feed.postsLoad != .loading {
                Text(L("crew_board_empty"))
                    .stepUpText(StepUpType.rowSubtitle)
                    .foregroundStyle(StepUpColors.secondaryLabel)
                    .listRowBackground(Color.clear)
            }
            ForEach(posts) { post in
                NavigationLink(value: TogetherRoute.post(post.id)) { PostRowView(post: post) }
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(StepUpColors.background.ignoresSafeArea())
        .refreshable { await feed.refreshPosts() }
        .navigationTitle(L("crew_board"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { composing = true } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel(L("post_write"))
            }
        }
        .sheet(isPresented: $composing) {
            PostComposeView(feed: feed, crewId: crewId, flash: false)
        }
    }
}

/// 글 상세 — 본문 · 좋아요 · 댓글 · 신고 · 차단
struct PostDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let postId: Int64

    @State private var comments: [CommentRow] = []
    @State private var draft = ""
    /// 쓰던 댓글의 요청 번호 — 답을 잃고 다시 보내도 댓글은 하나(0062)
    @State private var commentKey = UUID().uuidString
    @State private var sending = false
    @State private var reporting = false

    private var post: PostRow? { feed.post(postId) }

    var body: some View {
        List {
            if let post {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(post.title).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
                        Text(post.authorName).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        if !post.bodyText.isEmpty {
                            Text(post.bodyText).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label)
                        }
                        Button {
                            Task { await feed.setLike(post, liked: !post.isLiked) }
                        } label: {
                            Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                                .stepUpText(StepUpType.smallButton)
                                .foregroundStyle(post.isLiked ? StepUpColors.live : StepUpColors.secondaryLabel)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("post_like_action"))
                    }
                    .listRowBackground(Color.clear)
                }
                Section {
                    if comments.isEmpty {
                        Text(L("comments_empty"))
                            .stepUpText(StepUpType.rowSubtitle)
                            .foregroundStyle(StepUpColors.secondaryLabel)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(comments) { comment in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(comment.author ?? "").stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                            Text(comment.body).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label)
                        }
                        .padding(.leading, (comment.parentId ?? 0) > 0 ? 20 : 0)
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    Text(L("comments_title", comments.count)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(StepUpColors.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { commentBar }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let post {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if post.isMine {
                            Button(L("post_delete"), role: .destructive) {
                                Task {
                                    if (try? await model.together.server.postDelete(post.id)) != nil {
                                        await feed.refreshPosts()
                                        dismiss()
                                    } else {
                                        feed.noticeKey = "crew_notice_failed"
                                    }
                                }
                            }
                        } else {
                            Button(L("report_title")) { reporting = true }
                            if let author = post.authorId, !author.isEmpty {
                                Button(L("report_block", post.authorName), role: .destructive) {
                                    Task {
                                        if (try? await model.together.server.block(userId: author)) != nil {
                                            feed.noticeKey = "board_notice_blocked"
                                            await feed.refreshPosts()
                                            dismiss()
                                        } else {
                                            feed.noticeKey = "crew_notice_failed"
                                        }
                                    }
                                }
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .confirmationDialog(L("report_title"), isPresented: $reporting, titleVisibility: .visible) {
            ForEach(ReportReason.all) { reason in
                Button(L(reason.key)) {
                    Task {
                        let ok = (try? await model.together.server.report(type: "POST", target: String(postId), reason: reason.id)) != nil
                        feed.noticeKey = ok ? "board_notice_reported" : "crew_notice_failed"
                    }
                }
            }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L("report_hint"))
        }
        .task { await loadComments() }
        .refreshable {
            await feed.refreshPosts()
            await loadComments()
        }
    }


    private var commentBar: some View {
        HStack(spacing: 8) {
            TextField(L("comments_hint"), text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.fill))
            Button(L("comments_send")) { send() }
                .stepUpText(StepUpType.smallButton)
                .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, StepUpMetrics.gutter)
        .padding(.vertical, 8)
        .background(StepUpColors.background)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task {
            do {
                _ = try await model.together.server.commentCreate(postId: postId, parentId: 0, body: text, clientKey: commentKey)
                draft = ""
                commentKey = UUID().uuidString
                await loadComments()
                await feed.refreshPosts()
            } catch {
                feed.noticeKey = "crew_notice_failed"
            }
            sending = false
        }
    }

    private func loadComments() async {
        if let list = try? await model.together.server.comments(postId: postId) { comments = list }
    }
}

/// 글쓰기 — 크루 게시판(자유 글) · 번개러닝 모집(기본 제목 · 거리 · 정원 · 출발 시각 · 같이 / 원격)
struct PostComposeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let crewId: String
    let flash: Bool

    @State private var title = ""
    @State private var bodyText = ""
    @State private var place = ""
    @State private var distanceKm = 5
    @State private var capacity = 6
    /// 지금부터 몇 분 뒤 출발(5분 ~ 24시간 — 안드로이드 번개 글쓰기와 같다)
    @State private var minutes = 30
    @State private var remote = false
    /// 글쓰기 요청 번호 — 답을 잃고 다시 올려도 같은 글(0062)
    @State private var clientKey = UUID().uuidString
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section(L("post_field_title")) {
                    TextField(L("post_field_title_hint"), text: $title)
                }
                if flash {
                    Section(L("d26_create_mode")) {
                        Picker(L("d26_create_mode"), selection: $remote) {
                            Text(L("d26_mode_together")).tag(false)
                            Text(L("d26_mode_remote")).tag(true)
                        }
                        .pickerStyle(.segmented)
                        if remote {
                            Text(L("tg_flash_remote_hint")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        } else {
                            TextField(L("post_field_place_hint"), text: $place)
                        }
                    }
                    Section {
                        Stepper("\(L("post_field_distance_short")) \(distanceKm)km", value: $distanceKm, in: 1...42)
                        Stepper("\(L("post_field_capacity")) \(capacity)\(L("post_unit_people"))", value: $capacity, in: 2...20)
                        Stepper(whenText, value: $minutes, in: 5...(24 * 60), step: 5)
                    } header: {
                        Text(L("d26_flash_time"))
                    }
                }
                Section(flash ? L("d26_flash_note") : L("post_field_body")) {
                    TextField(L(flash ? "d26_flash_note_hint" : "post_field_body_hint"), text: $bodyText, axis: .vertical)
                        .lineLimit(4...10)
                }
            }
            .navigationTitle(L(flash ? "d26_flash_header" : "post_write"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("common_cancel")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: L("post_submit"), state: sending ? .loading : (canSubmit ? .idle : .disabled), arrow: false) { submit() }
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.bottom, 8)
            }
            .onAppear {
                // 번개는 제목을 비워 두지 않는다 — 기본 제목 열 개 가운데 하나로 채운다(안드로이드 `flash_title_templates`)
                if flash, title.isEmpty { title = TogetherRules.flashTitles().randomElement() ?? L("d26_flash_header") }
            }
        }
    }

    private var whenText: String {
        minutes >= 60 ? L("d26_flash_when_hours", minutes / 60, minutes % 60) : L("d26_flash_when", minutes)
    }

    private var canSubmit: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (flash || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func submit() {
        guard canSubmit, !sending else { return }
        sending = true
        let meetAt: Int64? = flash ? RunController.nowMs() + Int64(minutes) * 60_000 : nil
        Task {
            do {
                _ = try await model.together.server.postCreate(
                    category: flash ? "FLASH" : "FREE", crewId: crewId,
                    title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    body: bodyText.trimmingCharacters(in: .whitespacesAndNewlines),
                    place: flash && !remote ? place.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                    distanceKm: flash ? Double(distanceKm) : 0, meetAt: meetAt, capacity: flash ? capacity : 0,
                    remote: flash && remote, clientKey: clientKey)
                await feed.refreshPosts()
                sending = false
                dismiss()
            } catch {
                sending = false
                feed.noticeKey = "crew_notice_failed"
            }
        }
    }
}

/// 신고 사유 — 서버 값 · 글 키(안드로이드 `BoardParts` 의 사유 목록)
struct ReportReason: Identifiable {
    let id: String
    let key: String

    static let all: [ReportReason] = [
        ReportReason(id: "SPAM", key: "report_reason_spam"),
        ReportReason(id: "ABUSE", key: "report_reason_abuse"),
        ReportReason(id: "SEXUAL", key: "report_reason_sexual"),
        ReportReason(id: "DANGER", key: "report_reason_danger"),
        ReportReason(id: "FRAUD", key: "report_reason_fraud"),
        ReportReason(id: "OTHER", key: "report_reason_other"),
    ]
}
