import SwiftUI

enum StoryDetailSheet: String, Identifiable {
    case ownMenu, otherMenu, delete, report, reported
    var id: String { rawValue }
}

enum StoryDetailError { case like, comment, delete, report, signIn }

/// 글 상세(안드로이드 `StoryDetailScreen` · `StoryDetailViewModel`) — 글쓴이 → 제목 · 본문 → 붙인 기록 → 장소 카드 → 반응 → 댓글, 아래 댓글 입력.
/// 메뉴: 내 글은 고치기 · 지우기, 남의 글은 숨기기 · 신고(사유 넷).
struct StoryDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let postId: Int64
    let onOpenPlace: (StoryPlace) -> Void
    let onEdit: (Int64) -> Void

    @State private var fetched: PostRow?
    @State private var missing = false
    @State private var offline = false
    @State private var comments: [CommentRow]?
    @State private var sheet: StoryDetailSheet?
    @State private var busy = false
    @State private var error: StoryDetailError?
    @State private var draft = ""
    @State private var commentKey = UUID().uuidString
    @State private var likeOverride: (liked: Bool, count: Int)?
    @State private var locator = StoryLocator()

    private var server: TogetherServer { app.together.server }
    private var owner: String { server.currentUserID ?? "" }
    private var post: PostRow? { feed.post(postId) ?? fetched }

    var body: some View {
        StoryDetailContent(
            post: post, missing: missing, offline: offline, comments: comments, origin: currentOrigin,
            liked: likeOverride?.liked, likes: likeOverride?.count, error: error, busy: busy,
            notice: StoriesStore.shared.notice.flatMap { $0 == .edited(postId) || $0 == .draftSaved(postId) ? $0 : nil },
            draft: $draft,
            onBack: { dismiss() },
            onMenu: { sheet = post?.isMine == true ? .ownMenu : .otherMenu },
            onRetry: { Task { await load() } },
            onOpenPlace: onOpenPlace,
            onLike: { like() },
            onSend: { send() },
            onConsumeNotice: { if let n = StoriesStore.shared.notice { StoriesStore.shared.consume(n) } },
            onConsumeError: { error = nil })
            .toolbar(.hidden, for: .navigationBar)
            .task { await load() }
            .onAppear { if StoryRegionStore.load() == nil { locator.start() } }
            .onDisappear { if let n = StoriesStore.shared.notice, n == .edited(postId) || n == .draftSaved(postId) { StoriesStore.shared.consume(n) } }
            .task(id: error) {
                if error == .like || error == .signIn {
                    try? await Task.sleep(for: .seconds(3.5))
                    if error == .like || error == .signIn { error = nil }
                }
            }
            .sheet(item: $sheet, onDismiss: {
                if error == .delete || error == .report { error = nil }
            }) { which in sheetBody(which) }
    }

    private var currentOrigin: StoryOrigin? {
        if let region = StoryRegionStore.load() { return StoryOrigin(point: region.point, label: region.name, manual: true) }
        if locator.allowed, let here = locator.here { return StoryOrigin(point: here, label: "", manual: false) }
        return nil
    }

    private func load() async {
        offline = false
        if feed.post(postId) != nil {
            await loadComments()
            return
        }
        do {
            if let row = try await server.post(postId) { fetched = row } else { missing = true }
        } catch {
            offline = true
        }
        await loadComments()
    }

    private func loadComments() async {
        if let rows = try? await server.comments(postId: postId) { comments = storyCommentThreads(rows) }
    }

    /// 좋아요 — 누르는 순간 바뀌고, 서버가 거절하면 되돌린다
    private func like() {
        guard let post, !busy else { return }
        let liked = likeOverride?.liked ?? post.isLiked
        let count = likeOverride?.count ?? post.likeCount
        let wanted = !liked
        likeOverride = (wanted, max(0, count + (wanted ? 1 : -1)))
        Task {
            do {
                _ = try await server.postSetLike(post.id, liked: wanted)
                await feed.refreshPosts()
                likeOverride = nil
            } catch {
                likeOverride = nil
                self.error = .like
            }
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        if error == .comment { error = nil }
        busy = true
        Task {
            do {
                _ = try await server.commentCreate(postId: postId, parentId: 0, body: text, clientKey: commentKey)
                commentKey = UUID().uuidString
                draft = ""
                await loadComments()
                await feed.refreshPosts()
            } catch {
                self.error = .comment
            }
            busy = false
        }
    }

    @ViewBuilder private func sheetBody(_ which: StoryDetailSheet) -> some View {
        switch which {
        case .ownMenu:
            StorySheet(title: L("story_own_menu_title"), onDismiss: { sheet = nil }) {
                StoryMenuRow(systemImage: "pencil", label: L("story_menu_edit"), color: RunTone.text) {
                    sheet = nil
                    onEdit(postId)
                }
                StoryDivider()
                StoryMenuRow(systemImage: "trash", label: L("story_menu_delete"), color: RunTone.dangerText) { sheet = .delete }
            }
        case .otherMenu:
            StorySheet(title: L("story_other_menu_title"), onDismiss: { sheet = nil }) {
                StoryMenuRow(systemImage: "eye.slash", label: L("story_menu_hide"), color: RunTone.text, hint: L("story_blue_hide_hint")) {
                    sheet = nil
                    StoriesStore.shared.hide(owner, postId)
                    dismiss()
                }
                StoryDivider()
                StoryMenuRow(systemImage: "flag", label: L("story_menu_report"), color: RunTone.text) { sheet = .report }
            }
        case .delete:
            let failed = error == .delete
            StorySheet(title: L("story_delete_title"), dismissible: !busy, onDismiss: { sheet = nil }) {
                Text(L("story_blue_delete_body")).runText(17, .bold, height: 1.45).foregroundStyle(RunTone.text)
                if failed {
                    Text(L("story_error_delete")).runText(15, .bold, height: 1.45).foregroundStyle(RunTone.dangerText).padding(.top, 6)
                } else {
                    Text(L("story_blue_delete_note")).runText(14, .medium, height: 1.45).foregroundStyle(RunTone.label).padding(.top, 6)
                }
                HStack(spacing: 10) {
                    StoryButton(title: L("common_cancel"), style: .secondary, enabled: !busy) { sheet = nil }
                    StoryButton(title: L(failed ? "story_blue_delete_retry" : "story_blue_delete_confirm"), busy: busy) { delete() }
                }
                .padding(.top, 20)
            }
        case .report:
            StoryReportSheet(busy: busy, failed: error == .report, onSubmit: { report($0) }, onDismiss: { sheet = nil })
        case .reported:
            StorySheet(title: nil, centered: true, onDismiss: { sheet = nil }) {
                Circle().stroke(RunTone.cobaltText, lineWidth: 3).frame(width: 64, height: 64)
                    .overlay(Image(systemName: "checkmark").font(.system(size: 28, weight: .bold)).foregroundStyle(RunTone.cobaltText))
                    .padding(.top, 8)
                Text(L("story_blue_reported_title")).runText(25, .extraBold).foregroundStyle(RunTone.text)
                    .multilineTextAlignment(.center).padding(.top, 16)
                Text(L("story_blue_reported_body")).runText(16, .medium).foregroundStyle(RunTone.label)
                    .multilineTextAlignment(.center).padding(.top, 6)
                StoryButton(title: L("story_ok")) { sheet = nil }.padding(.top, 22)
            }
        }
    }

    /// 지우기 — 서버가 지운 뒤에만 목록에서 뺀다
    private func delete() {
        error = nil
        busy = true
        Task {
            do {
                try await server.postDelete(postId)
                StoriesStore.shared.notice = .deleted(postId)
                await feed.refreshPosts()
                busy = false
                sheet = nil
                dismiss()
            } catch {
                busy = false
                self.error = .delete
            }
        }
    }

    /// 신고 — 접수는 서버가 받아 준 뒤에만. 글은 그대로 보인다(안 보려면 숨기기)
    private func report(_ reason: StoryReportReason) {
        error = nil
        busy = true
        Task {
            do {
                try await server.report(type: "POST", target: String(postId), reason: reason.serverReason, note: reason.note)
                busy = false
                sheet = .reported
            } catch {
                busy = false
                self.error = .report
            }
        }
    }
}

/// 상세 그림(서버 없이)
struct StoryDetailContent: View {
    let post: PostRow?
    var missing = false
    var offline = false
    let comments: [CommentRow]?
    let origin: StoryOrigin?
    var liked: Bool?
    var likes: Int?
    var error: StoryDetailError?
    var busy = false
    var notice: StoryNotice?
    @Binding var draft: String
    var onBack: () -> Void = {}
    var onMenu: () -> Void = {}
    var onRetry: () -> Void = {}
    var onOpenPlace: (StoryPlace) -> Void = { _ in }
    var onLike: () -> Void = {}
    var onSend: () -> Void = {}
    var onConsumeNotice: () -> Void = {}
    var onConsumeError: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            StoryHeader(title: L("story_detail_title"), onBack: onBack) {
                if post != nil {
                    Button(action: onMenu) {
                        Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(RunTone.text)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel(L("story_menu"))
                }
            }
            if let post {
                loaded(post)
            } else {
                emptyState.frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("story-detail")
    }

    @ViewBuilder private var emptyState: some View {
        if missing {
            VStack(spacing: 0) {
                StoryStateBlock(systemImage: "doc.text", titleKey: "story_blue_missing_title", bodyKey: "story_blue_missing_body")
                StoryButton(title: L("story_blue_back_to_list"), action: onBack)
            }
            .padding(.horizontal, storyComposeGutter).padding(.top, 80)
        } else if offline {
            VStack(spacing: 0) {
                StoryStateBlock(systemImage: "arrow.clockwise", titleKey: "story_blue_detail_error_title", bodyKey: "story_error_body")
                StoryButton(title: L("story_retry"), action: onRetry)
            }
            .padding(.horizontal, storyComposeGutter).padding(.top, 80)
        } else {
            StoryDetailSkeleton().padding(.horizontal, storyComposeGutter)
        }
    }

    @ViewBuilder private func loaded(_ post: PostRow) -> some View {
        let place = post.storyPlace
        let run = post.storyRun
        let rows = comments ?? []
        let total = rows.isEmpty ? post.comments : rows.count
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    StoryAvatar(name: storyAuthor(post), size: 48)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            Text(storyAuthor(post)).runText(17, .bold).foregroundStyle(RunTone.text)
                            if post.isMine { Text(L("story_mine_tag")).runText(14, .medium).foregroundStyle(RunTone.label) }
                        }
                        Text(relativeTime(post.createdAtMs)).runText(14, .medium).foregroundStyle(RunTone.label)
                    }
                }
                Text(post.title).runText(30, .extraBold, height: 1.3).foregroundStyle(RunTone.text).padding(.top, 18)
                let body = StoryText.bodyForDisplay(post.bodyText)
                if !body.isEmpty { Text(body).runText(17, .medium, height: 1.5).foregroundStyle(RunTone.label).padding(.top, 10) }
                if let run { StoryRunCard(run: run).padding(.top, 18) }
                if let place {
                    StoryPlaceCard(place: place, distance: storyDistanceFrom(origin, place.point), compact: run != nil) { onOpenPlace(place) }
                        .padding(.top, run != nil ? 12 : 18)
                }
                StoryReactions(likes: likes ?? post.likeCount, liked: liked ?? post.isLiked, comments: post.comments, size: 17, onLike: onLike)
                    .padding(.top, 8)
                if error == .like { StoryInlineNotice(text: L("story_blue_like_failed")).padding(.bottom, 6) }
                StoryDivider().padding(.top, 6)
                Text(L("story_comment_count", total)).runText(20, .extraBold).foregroundStyle(RunTone.text).padding(.top, 20)
                if total == 0 {
                    Text(L("story_blue_comment_empty")).runText(16, .medium).foregroundStyle(RunTone.label)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 40)
                }
                ForEach(rows) { comment in StoryCommentRow(comment: comment) }
            }
            .padding(.horizontal, storyComposeGutter)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        if let notice, error == nil {
            StoryToast(text: L(notice == .draftSaved(post.id) ? "story_notice_draft_saved" : "story_notice_edited"),
                       action: L("common_close"), onAction: onConsumeNotice)
                .padding(.horizontal, storyComposeGutter).padding(.vertical, 6)
                .task { try? await Task.sleep(for: .seconds(3.5)); onConsumeNotice() }
        }
        if error == .signIn {
            StoryToast(text: L("story_error_sign_in"), action: L("common_close"), error: true, onAction: onConsumeError)
                .padding(.horizontal, storyComposeGutter).padding(.vertical, 6)
        }
        if error == .comment {
            Text(L("story_blue_comment_failed")).runText(16, .bold, height: 1.45).foregroundStyle(RunTone.dangerText)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, storyComposeGutter).padding(.vertical, 8)
        }
        StoryCommentInput(text: $draft, busy: busy, retry: error == .comment, onSend: onSend)
    }
}

/// 상세를 처음 받는 동안 — 글쓴이 · 제목 · 본문 · 장소 자리
private struct StoryDetailSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let bar: Color = scheme == .dark ? tvHex(0xFF1C3A66) : RunTone.track
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Circle().fill(bar).frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 7).fill(bar).frame(width: 80, height: 14)
                    RoundedRectangle(cornerRadius: 6).fill(bar).frame(width: 56, height: 12)
                }
            }
            GeometryReader { proxy in
                VStack(alignment: .leading, spacing: 0) {
                    RoundedRectangle(cornerRadius: 10).fill(bar).frame(width: proxy.size.width * 0.85, height: 26)
                    RoundedRectangle(cornerRadius: 10).fill(bar).frame(width: proxy.size.width * 0.6, height: 26).padding(.top, 12)
                    RoundedRectangle(cornerRadius: 8).fill(bar).frame(width: proxy.size.width * 0.75, height: 16).padding(.top, 20)
                    RoundedRectangle(cornerRadius: 16).fill(bar.opacity(0.6)).frame(height: 96).padding(.top, 24)
                }
            }
            .frame(height: 220)
            .padding(.top, 26)
        }
        .padding(.top, 12)
        .accessibilityLabel(L("story_blue_detail_loading"))
    }
}

/// 상세의 장소 카드 — 지도 썸네일 · 이름 · 거리 · 확대 표시
private struct StoryPlaceCard: View {
    let place: StoryPlace
    let distance: String
    let compact: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        Button(action: action) {
            HStack(spacing: 14) {
                if compact {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 26)).foregroundStyle(RunTone.cobaltText).padding(.horizontal, 8)
                } else {
                    StoryPlaceThumb(place: place, showPin: true).frame(width: 104, height: 80)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.name).runText(18, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                    if !distance.isEmpty { Text(distance).runText(15, .medium).foregroundStyle(RunTone.label) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right.and.arrow.down.left").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(RunTone.cobaltText).padding(8)
                    .accessibilityLabel(L("story_view_map"))
            }
            .padding(12)
            .background(shape.fill(RunTone.panel))
            .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("story-place-card")
    }
}

/// 글에 붙은 러닝 — 코스 그림 · 날짜 · 거리 · 시간 · 평균 페이스(읽기 전용)
private struct StoryRunCard: View {
    let run: StoryRun

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        HStack(spacing: 16) {
            if run.hasRoute {
                StoryRouteThumb(route: run.route).frame(maxWidth: .infinity).frame(height: 130)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(RunTone.inset).frame(width: 64, height: 64)
                    .overlay(Image(systemName: "figure.run").font(.system(size: 24)).foregroundStyle(RunTone.label))
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(L("story_blue_run_record")).runText(18, .extraBold).foregroundStyle(RunTone.text)
                Text(StoryWords.date(run.day)).runText(14, .medium).foregroundStyle(RunTone.label)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(StoryComposeRules.km(run.distanceMeters)).runNumber(34).foregroundStyle(RunTone.text)
                    Text("km").runText(18, .bold).foregroundStyle(RunTone.text)
                }
                .padding(.top, 4)
                HStack(spacing: 0) {
                    stat(StoryWords.duration(run.durationSec), L("story_blue_time"))
                    if let pace = StoryComposeRules.pace(run.paceSecPerKm) { stat(pace, L("story_blue_avg_pace")) }
                }
                .padding(.top, 4)
                if !run.hasRoute { Text(L("story_run_card_no_route")).runText(13, .medium).foregroundStyle(RunTone.label).padding(.top, 4) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(shape.fill(RunTone.panel))
        .overlay(shape.stroke(RunTone.cobalt.opacity(0.8), lineWidth: 1.5))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).runText(15, .bold).foregroundStyle(RunTone.text).lineLimit(1)
            Text(label).runText(12, .medium).foregroundStyle(RunTone.label).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StoryCommentRow: View {
    let comment: CommentRow

    var body: some View {
        let mine = comment.mine ?? false
        let name = mine ? L("story_me") : ((comment.author ?? "").isEmpty ? L("story_runner") : comment.author ?? "")
        HStack(alignment: .top, spacing: 14) {
            StoryAvatar(name: name, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                // 안드로이드 Row(이름 weight(1, fill = false) · 내 댓글 · Spacer(weight 1) · 시각) — 남는 폭을 이름 칸과 빈칸이 반씩 나눈다
                StoryHalfSplitRow {
                    Text(name).runText(16, .bold).foregroundStyle(RunTone.text).lineLimit(1)
                    Group {
                        if mine { Text(L("story_my_comment")).runText(13, .semibold).foregroundStyle(RunTone.cobaltText).padding(.leading, 6) }
                        else { Color.clear.frame(width: 0, height: 0) }
                    }
                    Text(relativeTime(ServerTime.ms(comment.createdAt) ?? 0)).runText(13, .medium).foregroundStyle(RunTone.label)
                }
                Text(comment.body).runText(16, .medium, height: 1.45).foregroundStyle(RunTone.text)
            }
        }
        .padding(.top, 16)
        .padding(.leading, (comment.parentId ?? 0) > 0 ? 28 : 0)
    }
}

/// 아래 댓글 입력 — 공백 아닌 내용이 있어야 "등록", 200자까지, 실패 뒤에는 "재시도"
private struct StoryCommentInput: View {
    @Binding var text: String
    let busy: Bool
    let retry: Bool
    let onSend: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        let canSend = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !busy
        HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                if text.isEmpty { Text(L("story_blue_comment_hint")).runText(16, .medium).foregroundStyle(RunTone.muted) }
                TextField("", text: Binding(get: { text }, set: { text = StoryText.clamp($0, StoryText.commentMaxChars) }), axis: .vertical)
                    .lineLimit(1...4)
                    .runText(16, .medium)
                    .foregroundStyle(RunTone.text)
                    .tint(RunTone.cobaltText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(minHeight: 52)
            .background(shape.fill(RunTone.inset))
            .overlay(shape.stroke(text.isEmpty ? RunTone.panelEdge : RunTone.cobalt, lineWidth: 1))
            StoryButton(title: L(retry ? "story_blue_comment_retry" : "story_comment_send"), enabled: canSend, busy: busy, compact: true, action: onSend)
        }
        .padding(.horizontal, storyComposeGutter)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}

private struct StoryMenuRow: View {
    let systemImage: String
    let label: String
    let color: Color
    var hint: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: systemImage).font(.system(size: 22)).foregroundStyle(color).frame(width: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(label).runText(19, .bold).foregroundStyle(color)
                    if let hint { Text(hint).runText(14, .medium).foregroundStyle(RunTone.label) }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 신고 — 사유 하나를 고른 뒤 접수(보내는 중 · 실패 뒤에도 고른 사유는 그대로)
private struct StoryReportSheet: View {
    let busy: Bool
    let failed: Bool
    let onSubmit: (StoryReportReason) -> Void
    let onDismiss: () -> Void
    @State private var picked: StoryReportReason?

    var body: some View {
        StorySheet(title: L("story_blue_report_title"), dismissible: !busy, onDismiss: onDismiss) {
            ForEach(StoryReportReason.allCases, id: \.self) { reason in
                StoryRadioRow(label: L(reason.labelKey), selected: picked == reason, leading: true) { if !busy { picked = reason } }
                StoryDivider()
            }
            Group {
                if failed {
                    Text(L("story_error_report")).runText(15, .bold).foregroundStyle(RunTone.dangerText)
                } else {
                    Text(L("story_report_private")).runText(14, .medium).foregroundStyle(RunTone.label)
                }
            }
            .padding(.top, 10)
            StoryButton(title: L(failed ? "story_blue_report_retry" : "story_blue_report_submit"), enabled: picked != nil, busy: busy) {
                if let picked { onSubmit(picked) }
            }
            .padding(.top, 14)
        }
    }
}

/// 세 칸 줄 — [이름 · 붙임 · 시각], 남는 폭(전체 − 붙임 − 시각)의 반까지 이름, 나머지 반은 빈칸(안드로이드 weight 두 개)
struct StoryHalfSplitRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let tag = subviews[1].sizeThatFits(.unspecified)
        let time = subviews[2].sizeThatFits(.unspecified)
        let rest = max(0, bounds.width - tag.width - time.width)
        let nameIdeal = subviews[0].sizeThatFits(.unspecified)
        let nameWidth = min(nameIdeal.width, rest / 2)
        var x = bounds.minX
        subviews[0].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: nameWidth, height: nameIdeal.height))
        x += nameWidth
        subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(tag))
        x += tag.width + rest / 2
        subviews[2].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(time))
    }
}
