import SwiftUI

/// 동네 이야기 목록 그림(안드로이드 `StoryListBody`) — 머리 · (장소 제목) · 카드 · 예전 글, 아래 주 버튼 하나, 확인 한 줄
struct StoriesListContent: View {
    let label: String
    let manual: Bool
    let range: StoryRange
    let filter: StoryPlace?
    let nearby: [StoryItem]
    let legacy: [StoryItem]
    let load: TogetherFeed.Load
    let notice: StoryNotice?
    var onOpenRange: () -> Void = {}
    var onOpenMap: (StoryPlace?) -> Void = { _ in }
    var onClearFilter: () -> Void = {}
    var onWiden: () -> Void = {}
    var onRetry: () -> Void = {}
    var onRefresh: () async -> Void = {}
    var onWrite: () -> Void = {}
    var onOpenPost: (Int64) -> Void = { _ in }
    var onLike: (PostRow) -> Void = { _ in }
    var onNoticeDone: (StoryNotice) -> Void = { _ in }
    var onUndo: (Int64) -> Void = { _ in }

    var body: some View {
        let empty = nearby.isEmpty
        let loading = empty && (load == .loading || load == .idle)
        let failed = empty && load == .failed
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        StoryFeedHead(label: label, manual: manual, range: range, onOpenRange: onOpenRange,
                                      onOpenMap: { onOpenMap(nil) })
                            .id("head")
                        if let filter { sectionTitle(filter) }
                        if loading {
                            ProgressView().padding(.top, 40)
                        } else if failed {
                            StoryStateBlock(systemImage: "arrow.clockwise", titleKey: "story_error_title", bodyKey: "story_error_body")
                        } else if empty {
                            StoryStateBlock(systemImage: "bubble.left", titleKey: filter != nil ? "story_place_no_posts" : "story_blue_empty_title",
                                            bodyKey: "story_blue_empty_body") {
                                if filter == nil, range.next != nil {
                                    StoryTextButton(title: L("story_widen"), color: RunTone.cobaltText, action: onWiden)
                                }
                            }
                        } else {
                            ForEach(nearby) { item in
                                StoryFeedCard(item: item, onOpen: { onOpenPost(item.post.id) }, onLike: { onLike(item.post) },
                                              onOpenPlace: item.place.map { place in { onOpenMap(place) } })
                                    .padding(.top, 14)
                            }
                        }
                        // 장소가 없는 예전 글 — 지도 · 거리에 들어가지 않는다. 목록 끝에 둔다
                        if !legacy.isEmpty, load == .loaded {
                            Text(L("story_legacy_header"))
                                .stepUpText(StepUpType.rowSubtitle.copy(size: 14, weight: .semibold))
                                .foregroundStyle(StepUpColors.secondaryLabel)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 22)
                                .padding(.bottom, 2)
                            ForEach(legacy) { item in
                                StoryFeedCard(item: item, onOpen: { onOpenPost(item.post.id) }, onLike: { onLike(item.post) })
                                    .padding(.top, 14)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .refreshable { await onRefresh() }
                .onChange(of: filter?.key) { _, _ in reader.scrollTo("head", anchor: .top) }
                .onChange(of: nearby.first?.post.id) { _, first in
                    if case .posted(let id) = notice, first == id { withAnimation { reader.scrollTo("head", anchor: .top) } }
                }
            }
            .overlay(alignment: .bottom) {
                if let notice {
                    StoryToast(text: L(notice.textKey), action: L(isHidden(notice) ? "story_undo" : "common_close")) {
                        if case .hidden(let id) = notice { onUndo(id) } else { onNoticeDone(notice) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(isHidden(notice) ? 6 : 3.5))
                        onNoticeDone(notice)
                    }
                }
            }
            Group {
                if failed {
                    StoryButton(title: L("story_card_reload"), action: onRetry)
                } else {
                    // 이 칸의 주 행동 하나 — 글이 있어도 늘 아래에. 빈 목록이면 "첫 이야기 남기기"
                    PrimaryButton(title: L(empty && !loading ? "story_blue_first_post" : "tg_story_write"), action: onWrite)
                        .accessibilityIdentifier("community-write")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
    }

    private func isHidden(_ notice: StoryNotice) -> Bool {
        if case .hidden = notice { return true }
        return false
    }

    /// 장소를 골랐을 때 제목 줄 — 장소 이름 · 글 수 · 전체 장소
    private func sectionTitle(_ filter: StoryPlace) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(filter.name).runText(21, .extraBold).foregroundStyle(RunTone.text).lineLimit(1).accessibilityAddTraits(.isHeader)
                Text(L("story_post_count", nearby.count)).runText(14, .medium).foregroundStyle(RunTone.label)
                Spacer(minLength: 0)
                StoryLink(title: L("story_all_places"), chevron: false, action: onClearFilter)
            }
            .frame(minHeight: 48)
            StoryDivider()
        }
        .padding(.top, 18)
    }
}
