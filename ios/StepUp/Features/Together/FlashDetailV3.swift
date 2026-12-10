import SwiftUI

// 번개러닝 상세(안드로이드 `community/FlashRunDetailScreen.kt`) — 사진 포스터(모이는 곳 사진 `PlacePhoto` · 날씨 효과 `CurrentWeatherLayer`(설정
// weather_background 가 켜졌을 때만) · 아래로 어둡게 · 유리 원 버튼 · LIVE · 시각 · 제목) · 숫자 줄(달릴 거리 · 나와의 거리 · 참여) · 연 사람 · 본문 ·
// 채팅 · 참가자 줄 → 아래 큰 버튼(대기실로 가기 · 참가 · 마감 · 꽉 참).

/// 포스터 그림(상태 없음 — 캡처도 이것)
struct FlashPosterV3: View {
    let post: PostRow
    let now: Int64
    var onBack: () -> Void = {}
    var onShare: () -> Void = {}
    var onMore: () -> Void = {}

    var body: some View {
        let meet = post.meetAtMs
        let closed = meet > 0 && meet < now && !TogetherRules.lobbyOpen(post, now: now)
        let status: String = closed ? L("flash_closed_badge") : (TogetherRules.isFull(post) ? L("flash_full_badge") : TogetherTime.startLine(meetAt: meet, now: now))
        let place: String? = post.isRemote ? L("d26_mode_remote") : post.place.flatMap { $0.isEmpty ? nil : $0 }
        let live = !closed && meet - now <= 10 * 60_000
        ZStack(alignment: .bottomLeading) {
            PlacePhoto(place: post.place, lat: post.lat, lng: post.lng, seed: "flash-\(post.id)")
            CurrentWeatherLayer()
            LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    if live {
                        Text("LIVE").stepUpText(StepUpType.liveCaption).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(StepUpColors.live))
                    }
                    Text(joinShownV3([status, place ?? ""])).stepUpText(StepUpType.liveCaption).foregroundStyle(.white).lineLimit(1)
                }
                Spacer().frame(height: 8)
                Text(TogetherTime.clock(meet)).stepUpText(StepUpType.numberPoster.copy(size: 112)).foregroundStyle(.white).lineLimit(1)
                Text(post.title).stepUpText(StepUpType.section.copy(size: 24)).foregroundStyle(.white).lineLimit(2)
            }
            .padding(20)
            VStack {
                HStack(spacing: 8) {
                    glass("arrow.left", L("cd_back"), onBack)
                    Spacer()
                    glass("square.and.arrow.up", L("flash_invite"), onShare)
                    glass("ellipsis", L("run_free_more"), onMore)
                }
                .padding(.horizontal, 6).padding(.vertical, 4)
                Spacer()
            }
        }
        .frame(height: 390)
        .clipped()
        .accessibilityIdentifier("flash-poster")
    }

    private func glass(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(.ultraThinMaterial.opacity(0.9)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 번개러닝 상세 그림
struct FlashDetailV3Content: View {
    let post: PostRow
    let now: Int64
    let here: GeoPoint?
    var onBack: () -> Void = {}
    var onShare: () -> Void = {}
    var onChat: () -> Void = {}
    var onPrimary: () -> Void = {}
    var onMore: () -> Void = {}

    var body: some View {
        let lobby = TogetherRules.lobbyOpen(post, now: now) && (post.isJoined || post.isMine)
        let closed = post.meetAtMs > 0 && post.meetAtMs < now && !lobby
        let full = TogetherRules.isFull(post) && !post.isJoined && !post.isMine
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FlashPosterV3(post: post, now: now, onBack: onBack, onShare: onShare, onMore: onMore)
                    stats.padding(.horizontal, 20).padding(.top, 20)
                    Text(L("flash_hosted_by", post.authorName)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                        .padding(.horizontal, 20).padding(.top, 16)
                    if !post.bodyText.isEmpty {
                        Text(post.bodyText).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.label).padding(.horizontal, 20).padding(.top, 12)
                    }
                    TogetherCard {
                        rowLine("bubble.left", L("flash_chat"), (post.commentCount ?? 0) > 0 ? String(post.commentCount ?? 0) : "", onChat)
                        Divider()
                        rowLine("person.2", L("flash_members"), L("post_slots", post.joinedCount ?? 0, post.capacity ?? 0), nil)
                    }
                    .padding(.horizontal, 16).padding(.top, 28)
                }
            }
            PrimaryButton(title: L(lobby || post.isJoined || post.isMine ? "flash_lobby_cta" : (closed ? "flash_closed_badge" : (full ? "flash_full_badge" : "flash_join_cta"))),
                          state: closed || full ? .disabled : .idle, action: onPrimary)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
    }

    private var stats: some View {
        let away: Double? = {
            guard let here, let lat = post.lat, let lng = post.lng, !post.isRemote else { return nil }
            return haversineMeters(here, GeoPoint(lat: lat, lng: lng)) / 1000
        }()
        let km = post.distanceKm ?? 0
        return HStack(alignment: .top, spacing: 0) {
            stat(L("flash_est_distance"), km > 0 ? String(format: "%.1f", km) : "—", km > 0 ? "km" : nil)
            if let away { stat(L("flash_from_me"), String(format: "%.1f", away), "km") }
            stat(L("flash_count_label"), "\(post.joinedCount ?? 0)/\(post.capacity ?? 0)", nil)
        }
    }

    private func stat(_ label: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).stepUpText(StepUpType.numberStat.copy(size: 40)).foregroundStyle(StepUpColors.label)
                if let unit { Text(unit).stepUpText(StepUpType.unit).foregroundStyle(StepUpColors.secondaryLabel) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowLine(_ icon: String, _ title: String, _ value: String, _ action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(StepUpColors.secondaryLabel)
                Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                Spacer()
                Text(value).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                if action != nil { Image(systemName: "chevron.right").foregroundStyle(StepUpColors.tertiaryLabel) }
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }
}

/// 서버 글을 붙인 상세
struct FlashDetailV3Screen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let feed: TogetherFeed
    let postId: Int64
    let onChat: (Int64) -> Void
    @State private var locator = StoryLocator()
    @State private var more = false
    @State private var confirmDelete = false
    @State private var working = false

    var body: some View {
        let post = feed.post(postId)
        Group {
            if let post {
                FlashDetailV3Content(post: post, now: model.together.now, here: locator.here, onBack: { dismiss() },
                                     onShare: { shareText(post.title) }, onChat: { onChat(post.id) },
                                     onPrimary: { Task { await model.together.openFlash(post) } },
                                     onMore: { more = true })
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { locator.start() }
        .task { if feed.post(postId) == nil { await feed.refreshPosts() } }
        // ⋯ — 좋아요 · 참여 취소(참가한 사람) · 번개 취소(쓴 사람, 출발 전) — 안드로이드 `FlashRunDetailScreen` 의 더 보기 시트
        .confirmationDialog(post?.title ?? "", isPresented: $more, titleVisibility: .hidden) {
            if let post {
                Button(L(post.isLiked ? "post_unlike_action" : "post_like_action")) { setLike(post) }
                if post.isMine && cancelable(post) {
                    Button(L("fx_flash_cancel_host"), role: .destructive) { confirmDelete = true }
                } else if !post.isMine && post.isJoined && !closed(post) {
                    Button(L("flash_cancel_join"), role: .destructive) { cancelJoin(post) }
                }
                Button(L("common_cancel"), role: .cancel) {}
            }
        }
        .confirmationDialog(L("fx_flash_delete_title"), isPresented: $confirmDelete, titleVisibility: .visible) {
            if let post {
                Button(L("fx_flash_cancel_host"), role: .destructive) { deleteFlash(post) }
                Button(L("common_cancel"), role: .cancel) {}
            }
        } message: {
            if let post {
                Text((post.joinedCount ?? 0) > 1 ? L("fx_flash_delete_body", post.joinedCount ?? 0) : L("fx_post_delete_body"))
            }
        }
    }

    private func closed(_ post: PostRow) -> Bool {
        let now = model.together.now
        return post.meetAtMs > 0 && post.meetAtMs < now && !TogetherRules.lobbyOpen(post, now: now)
    }

    /// 그 번개로 이미 출발했거나 달리는 중이면 취소하지 않는다(안드로이드 `flashCancelable`)
    private func cancelable(_ post: PostRow) -> Bool {
        let party = model.together
        guard party.flashPostId == post.id else { return true }
        return !(party.phase == .running || party.phase == .finished || party.state?.status == "COUNTDOWN")
    }

    private func setLike(_ post: PostRow) {
        guard !working else { return }
        working = true
        Task {
            if (try? await model.together.server.postSetLike(post.id, liked: !post.isLiked)) == nil { feed.noticeKey = "crew_notice_failed" }
            await feed.refreshPosts()
            working = false
        }
    }

    /// 참여 취소(leave_flash) — 그 번개의 대기실에 들어가 있으면 방에서도 나온다
    private func cancelJoin(_ post: PostRow) {
        guard !working else { return }
        working = true
        Task {
            let party = model.together
            if party.inRoom, party.kind == .flash, party.flashPostId == post.id { await party.leave() }
            if (try? await party.server.leaveFlash(post.id)) == nil { feed.noticeKey = "crew_notice_failed" }
            await feed.refreshPosts()
            working = false
        }
    }

    /// 번개 취소(글 지우기) — 지운 것을 본 뒤 닫는다
    private func deleteFlash(_ post: PostRow) {
        guard !working else { return }
        working = true
        Task {
            let party = model.together
            if (try? await party.server.postDelete(post.id)) != nil {
                if party.inRoom, party.kind == .flash, party.flashPostId == post.id { await party.leave() }
                await feed.refreshPosts()
                working = false
                dismiss()
            } else {
                feed.noticeKey = "crew_notice_failed"
                working = false
            }
        }
    }

    /// 친구 부르기 — 시스템 공유(글)
    private func shareText(_ text: String) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        top.present(UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
    }
}
