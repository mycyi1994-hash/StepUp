import SwiftUI

// 러닝 이야기 글쓰기의 조각 — 안드로이드 `StoryComposeParts.kt`(기록 칸 · 장소 · 한 줄 이야기 · 본문 · 기록 고르기 시트 · 위치 없이 장소 고르기 시트).

let storyComposeGutter: CGFloat = 20

/// 칸 버튼(안드로이드 `ComposeChip`) — 남색 면 · 테두리, 고르면 파란 면 · 흰 글자
struct StoryComposeChip: View {
    let title: String
    var selected = false
    var systemImage: String?
    var minHeight: CGFloat = 52
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        let ink: Color = selected ? .white : RunTone.text
        let face = selected
            ? AnyShapeStyle(LinearGradient(colors: [RunTone.cobalt, tvHex(0xFF1F66FF)], startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(RunTone.panel)
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 19)).foregroundStyle(selected ? Color.white : RunTone.cobaltText)
                }
                Text(title).runText(16, .bold, height: 1.25).foregroundStyle(ink).multilineTextAlignment(.center).lineLimit(2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(shape.fill(face))
            .overlay(shape.stroke(selected ? RunTone.cobalt : RunTone.panelEdge, lineWidth: selected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

/// 기록 칸 안의 작은 테두리 버튼 — "기록 변경" · "첨부 삭제"
private struct StoryCardButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 15)) }
                Text(title).runText(15, .semibold, height: 1.2).lineLimit(1)
            }
            .foregroundStyle(RunTone.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(shape.fill(RunTone.secondaryFace))
            .overlay(shape.stroke(scheme == .dark ? RunTone.cobaltText : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// 테두리 알약 — 기록 칸 오른쪽의 하나뿐인 행동
private struct StoryCardPill: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).runText(15, .bold, height: 1.2).foregroundStyle(RunTone.cobaltText).lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minHeight: 48)
                .background(Capsule().fill(RunTone.secondaryFace))
                .overlay(Capsule().stroke(RunTone.cobaltText, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// 기록 칸의 행동
struct StoryRecordActions {
    var onPick: () -> Void = {}
    var onRemove: () -> Void = {}
    var onRetry: () -> Void = {}
    var onStartRun: () -> Void = {}
    var onHistory: () -> Void = {}
}

/// 글쓰기 위 기록 칸(안드로이드 `StoryRecordCardView`) — 상황마다 모습만 바뀐다
struct StoryRecordCardView: View {
    let card: StoryRecordCard
    let actions: StoryRecordActions
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(RunTone.panel))
            .clipShape(shape)
            .overlay(shape.stroke(RunTone.cobalt.opacity(scheme == .dark ? 0.85 : 0.6), lineWidth: 1.5))
    }

    @ViewBuilder private var content: some View {
        switch card {
        case .attached(let attachment, let days):
            let run = attachment.run
            if run.hasRoute {
                StoryRouteCard(run: run, dateLine: StoryWords.cardDate(run, days), detail: StoryWords.detail(run)) {
                    changeButtons
                }
                .accessibilityIdentifier("story-record-attached")
            } else {
                StoryTextCard(systemImage: "figure.run", title: L("story_blue_summary_title"),
                              sub: StoryWords.summary(run, days), subStrong: true, footer: L("story_blue_summary_note")) {
                    changeButtons
                }
            }
        case .expired(let run, let days):
            StoryRouteCard(run: run, dateLine: StoryWords.cardDate(run, days), detail: StoryWords.detail(run),
                           notice: (L("story_card_expired_title"), L("story_card_expired_body", StoryWords.date(run.day), StoryWords.ago(days)))) {
                problemButtons
            }
        case .invalid(let run):
            StoryRouteCard(run: run, dateLine: nil, detail: StoryWords.detail(run),
                           notice: (L("story_card_invalid_title"), L("story_card_invalid_body"))) {
                problemButtons
            }
        case .loading:
            StoryTextCard(systemImage: nil, busy: true, title: L("story_card_loading_title"), sub: L("story_card_loading_body"))
        case .fetchError:
            StoryTextCard(systemImage: "arrow.clockwise", title: L("story_card_error_title"), sub: L("story_blue_error_body")) {
                StoryCardPill(title: L("story_card_reload"), action: actions.onRetry)
            }
        case .activeRun:
            StoryTextCard(systemImage: "figure.run", title: L("story_card_active_title"), sub: L("story_card_active_body"),
                          side: AnyView(StoryCardPill(title: L("story_card_back_to_run"), action: actions.onStartRun)))
        case .pending:
            StoryTextCard(systemImage: "hourglass", title: L("story_card_pending_title"), sub: L("story_card_pending_body"),
                          side: AnyView(StoryCardPill(title: L("story_blue_check_again"), action: actions.onRetry)))
        case .available:
            availableCard
        case .old(let lastDay, let days):
            StoryTextCard(systemImage: "calendar", title: L("story_card_old_title"),
                          sub: L("story_card_old_body", StoryWords.date(lastDay), StoryWords.ago(days)), footer: L("story_blue_window_info")) {
                historyButtons
            }
        case .never:
            StoryTextCard(systemImage: "doc.text", title: L("story_card_never_title"), sub: "",
                          side: AnyView(StoryCardPill(title: L("story_card_first_run"), action: actions.onStartRun)))
        case .neutral:
            StoryTextCard(systemImage: "calendar", title: L("story_card_old_title"), sub: L("story_card_neutral_body")) {
                historyButtons
            }
        }
    }

    private var changeButtons: some View {
        HStack(spacing: 8) {
            StoryCardButton(title: L("story_card_change"), systemImage: "pencil", action: actions.onPick)
                .accessibilityIdentifier("story-record-pick")
            StoryCardButton(title: L("story_card_remove"), systemImage: "trash", action: actions.onRemove)
                .accessibilityIdentifier("story-record-remove")
        }
    }

    private var problemButtons: some View {
        HStack(spacing: 8) {
            StoryCardButton(title: L("story_card_pick_another"), systemImage: "doc.text", action: actions.onPick)
            StoryCardButton(title: L("story_card_remove_course"), systemImage: "trash", action: actions.onRemove)
        }
    }

    private var historyButtons: some View {
        HStack(spacing: 10) {
            StoryCardButton(title: L("story_card_history"), systemImage: "doc.text", action: actions.onHistory)
            StoryCardButton(title: L("story_card_start_run"), systemImage: "play.fill", action: actions.onStartRun)
        }
    }

    /// 달린 코스 붙이기 — 칸 전체가 버튼(선택사항)
    private var availableCard: some View {
        Button(action: actions.onPick) {
            HStack(spacing: 0) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 30))
                    .foregroundStyle(RunTone.cobaltText).frame(width: 38)
                Spacer().frame(width: 16)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(L("story_blue_attach_title")).runText(19, .extraBold).foregroundStyle(RunTone.text)
                        Text(L("story_blue_optional")).runText(13, .semibold, height: 1.3).foregroundStyle(RunTone.cobaltText)
                            .padding(.horizontal, 10).padding(.vertical, 2)
                            .overlay(Capsule().stroke(RunTone.cobaltText.opacity(0.8), lineWidth: 1))
                    }
                    Text(L("story_blue_attach_body")).runText(15, .medium).foregroundStyle(RunTone.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).foregroundStyle(RunTone.cobaltText)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(minHeight: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("story-record-pick")
    }
}

/// 글 카드 — 왼쪽 아이콘, 제목 · 설명, 오른쪽 버튼 하나 또는 아래 버튼 줄, 맨 아래 한 줄 안내
private struct StoryTextCard<Buttons: View>: View {
    let systemImage: String?
    var busy = false
    let title: String
    let sub: String
    var subStrong = false
    var footer: String?
    var side: AnyView?
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ZStack {
                    if busy { ProgressView().controlSize(.large) } else if let systemImage {
                        Image(systemName: systemImage).font(.system(size: 28)).foregroundStyle(RunTone.cobaltText)
                    }
                }
                .frame(width: 40, height: 40)
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).runText(18, .extraBold, height: 1.3).foregroundStyle(RunTone.text).accessibilityAddTraits(.isHeader)
                    if !sub.isEmpty {
                        Text(sub).runText(subStrong ? 16 : 15, subStrong ? .bold : .medium, height: 1.4)
                            .foregroundStyle(subStrong ? RunTone.cobaltText : RunTone.label)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let side {
                    Spacer().frame(width: 10)
                    side
                }
            }
            if Buttons.self != EmptyView.self {
                buttons.padding(.top, 14)
            }
            if let footer {
                Rectangle().fill(RunTone.panelEdge).frame(height: 1).padding(.top, 12)
                HStack(spacing: 8) {
                    Image(systemName: "info.circle").font(.system(size: 15)).foregroundStyle(RunTone.label)
                    Text(footer).runText(14, .medium).foregroundStyle(RunTone.label)
                }
                .padding(.top, 10)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .padding(.vertical, 16)
    }
}

extension StoryTextCard where Buttons == EmptyView {
    init(systemImage: String?, busy: Bool = false, title: String, sub: String, subStrong: Bool = false,
         footer: String? = nil, side: AnyView? = nil) {
        self.init(systemImage: systemImage, busy: busy, title: title, sub: sub, subStrong: subStrong, footer: footer, side: side) { EmptyView() }
    }
}

/// 코스가 붙은 카드 — 왼쪽 실제 코스 지도, 오른쪽 날짜 · 거리 · 시간 · 페이스 · 버튼 둘
private struct StoryRouteCard<Buttons: View>: View {
    let run: StoryRun
    let dateLine: String?
    let detail: String
    var notice: (String, String)?
    @ViewBuilder var buttons: Buttons

    var body: some View {
        HStack(spacing: 14) {
            if run.hasRoute {
                StoryRouteThumb(route: run.route).frame(width: 112, height: notice != nil ? 160 : 124)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(RunTone.track).frame(width: 72, height: 72)
                    .overlay(Image(systemName: "figure.run").font(.system(size: 24)).foregroundStyle(RunTone.label))
            }
            VStack(alignment: .leading, spacing: 0) {
                if let dateLine { Text(dateLine).runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1) }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(StoryComposeRules.km(run.distanceMeters)).runNumber(32).foregroundStyle(RunTone.text)
                    Text("km").runText(17, .bold).foregroundStyle(RunTone.text)
                }
                Text(detail).runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1)
                if let notice {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle").font(.system(size: 17)).foregroundStyle(RunTone.label)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(notice.0).runText(15, .bold).foregroundStyle(RunTone.text)
                            Text(notice.1).runText(13, .medium).foregroundStyle(RunTone.label)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(RunTone.panelEdge, lineWidth: 1))
                    .padding(.top, 8)
                }
                buttons.padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
    }
}

/// 장소(안드로이드 `StoryPlaceBlock`) — "장소" · 장소 줄 · 장소 버튼(셋까지)
struct StoryPlaceBlock: View {
    let place: StoryPlace?
    let sources: [StoryPlaceSource]
    let selected: StoryPlaceSource?
    let onOpen: () -> Void
    let onSource: (StoryPlaceSource) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(alignment: .leading, spacing: 0) {
            Text(L("story_compose_place_label")).runText(15, .medium).foregroundStyle(RunTone.label).accessibilityAddTraits(.isHeader)
            Button(action: onOpen) {
                HStack(spacing: 0) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 24)).foregroundStyle(RunTone.cobaltText).frame(width: 28)
                    Spacer().frame(width: 14)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(place?.name ?? L("story_compose_place_empty")).runText(18, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                        if place != nil {
                            Text(L("story_blue_place_public")).runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 18, weight: .semibold)).foregroundStyle(RunTone.label)
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
                .frame(minHeight: 64)
                .background(shape.fill(RunTone.panel))
                .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("story-compose-pick")
            .padding(.top, 8)
            HStack(spacing: 10) {
                ForEach(sources, id: \.self) { source in
                    let (label, icon) = storyPlaceSourceLabel(source)
                    StoryComposeChip(title: label, selected: source == selected, systemImage: icon) { onSource(source) }
                }
            }
            .padding(.top, 10)
        }
    }
}

func storyPlaceSourceLabel(_ source: StoryPlaceSource) -> (String, String) {
    switch source {
    case .course: return (L("story_place_src_course"), "point.topleft.down.to.point.bottomright.curvepath")
    case .nearby: return (L("story_place_src_nearby"), "scope")
    case .recent: return (L("story_place_src_recent"), "clock")
    case .search: return (L("story_place_src_search"), "magnifyingglass")
    }
}

/// 한 줄 이야기 — 2 × 2 문구 버튼. 불러오는 중이면 빈 자리만
struct StoryPhraseBlock: View {
    let set: StoryPhraseSet?
    let selected: StoryPhrase?
    let onPhrase: (StoryPhrase) -> Void

    var body: some View {
        let phrases = set.map(StoryPhrase.of) ?? []
        VStack(alignment: .leading, spacing: 10) {
            Text(L("story_phrase_title")).runText(18, .extraBold).foregroundStyle(RunTone.text).accessibilityAddTraits(.isHeader)
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { col in
                        cell(phrases.indices.contains(row * 2 + col) ? phrases[row * 2 + col] : nil)
                    }
                }
            }
        }
    }

    @ViewBuilder private func cell(_ phrase: StoryPhrase?) -> some View {
        if let phrase {
            StoryComposeChip(title: L(phrase.labelKey), selected: phrase == selected) { onPhrase(phrase) }
        } else {
            RoundedRectangle(cornerRadius: 14).fill(RunTone.panel.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(RunTone.panelEdge.opacity(0.5), lineWidth: 1))
                .frame(maxWidth: .infinity).frame(height: 52)
        }
    }
}

/// 본문(안드로이드 `StoryBodyBox`) — 1,000자에 가까워지면 남은 글자
struct StoryBodyBox: View {
    @Binding var text: String
    let enabled: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        let count = StoryText.length(text)
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(L("story_blue_write_hint")).runText(17, .medium, height: 1.6).foregroundStyle(RunTone.label.opacity(0.8))
                    .padding(.top, 8).padding(.leading, 5)
            }
            TextEditor(text: $text)
                .runText(17, .medium, height: 1.6)
                .foregroundStyle(RunTone.text)
                .tint(RunTone.cobaltText)
                .scrollContentBackground(.hidden)
                .disabled(!enabled)
                .frame(minHeight: 120)
                .accessibilityIdentifier("story-compose-text")
        }
        .overlay(alignment: .bottomTrailing) {
            if count >= StoryText.maxChars - 100 {
                Text(String(format: "%@ / %@", count.formatted(), StoryText.maxChars.formatted()))
                    .runText(12, .medium).foregroundStyle(count >= StoryText.maxChars ? RunTone.dangerText : RunTone.label)
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(minHeight: 150, alignment: .top)
        .background(shape.fill(RunTone.panel))
        .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
    }
}

// MARK: - 기록 고르기 시트

/// 붙일 기록 고르기(안드로이드 `StoryRunsSheet`) — 전체 · 오늘 · 어제 · 2일 전 · 3일 전. 한 번 누르면 바로 붙는다
struct StoryRunsSheet: View {
    let records: StoryRecords
    let attachedId: Int64?
    let onPick: (StoryRun) -> Void
    let onRetry: () -> Void
    let onDismiss: () -> Void
    @State private var day = -1

    var body: some View {
        StorySheet(title: L("story_blue_runs_title"), onDismiss: onDismiss) {
            Text(L("story_blue_runs_body")).runText(15, .medium).foregroundStyle(RunTone.label)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(-1...StoryRunRules.windowDays, id: \.self) { option in
                        StoryComposeChip(title: option < 0 ? L("story_runs_all") : StoryWords.ago(option), selected: option == day,
                                         minHeight: 48) { day = option }
                            .frame(minWidth: 66)
                            .fixedSize()
                    }
                }
            }
            .padding(.top, 14)
            content.padding(.top, 6)
            StoryButton(title: L("story_blue_runs_skip"), style: .secondary, action: onDismiss)
                .padding(.top, 12)
                .accessibilityIdentifier("story-runs-skip")
        }
    }

    @ViewBuilder private var content: some View {
        switch records {
        case .loading:
            HStack(spacing: 12) {
                ProgressView()
                Text(L("story_card_loading_title")).runText(15, .medium).foregroundStyle(RunTone.label)
            }
            .padding(.vertical, 22)
        case .failed:
            VStack(alignment: .leading, spacing: 4) {
                Text(L("story_card_error_title")).runText(17, .bold).foregroundStyle(RunTone.text)
                Text(L("story_card_error_body")).runText(15, .medium).foregroundStyle(RunTone.label)
                StoryButton(title: L("story_card_reload"), style: .secondary, action: onRetry).padding(.top, 8)
            }
            .padding(.vertical, 14)
        case .ready(let options, _):
            let all = options.runs
            let shown = day < 0 ? all : all.filter { StoryRunRules.daysAgo($0.day, options.today) == day }
            if shown.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "calendar").font(.system(size: 34)).foregroundStyle(RunTone.cobaltText)
                    Text(L(all.isEmpty ? "story_runs_empty" : "story_runs_empty_day")).runText(17, .bold)
                        .foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                    if !all.isEmpty { StoryTextButton(title: L("story_runs_show_all"), color: RunTone.cobaltText) { day = -1 } }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { index, run in
                            StoryRunPickRow(run: run, days: StoryRunRules.daysAgo(run.day, options.today), attached: run.id == attachedId) { onPick(run) }
                            if index != shown.count - 1 { StoryDivider() }
                        }
                    }
                }
                .frame(maxHeight: 380)
                .fixedSize(horizontal: false, vertical: true)
                Text(L("story_blue_runs_footer", StoryWords.date(options.today.plus(-StoryRunRules.windowDays))))
                    .runText(13, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.top, 6)
            }
        }
    }
}

private struct StoryRunPickRow: View {
    let run: StoryRun
    let days: Int
    let attached: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if run.hasRoute {
                    StoryRouteThumb(route: run.route, radius: 10).frame(width: 84, height: 72)
                } else {
                    RoundedRectangle(cornerRadius: 10).fill(RunTone.track).frame(width: 84, height: 72)
                        .overlay(Image(systemName: "figure.run").font(.system(size: 22)).foregroundStyle(RunTone.label))
                        .accessibilityLabel(L("story_runs_no_route"))
                }
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 4) {
                    Text(StoryWords.cardDate(run, days)).runText(15, .semibold).foregroundStyle(RunTone.text).lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: 14)).foregroundStyle(RunTone.cobaltText)
                        Text("\(StoryComposeRules.km(run.distanceMeters)) km").runText(15, .semibold).foregroundStyle(RunTone.text)
                        Spacer().frame(width: 10)
                        Image(systemName: "timer").font(.system(size: 14)).foregroundStyle(RunTone.cobaltText)
                        Text(StoryWords.duration(run.durationSec)).runText(15, .semibold).foregroundStyle(RunTone.text).lineLimit(1)
                    }
                    if !run.hasRoute { Text(L("story_runs_no_route")).runText(13, .medium).foregroundStyle(RunTone.label) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                if attached {
                    Circle().fill(RunTone.cobaltText).frame(width: 32, height: 32)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(RunTone.screen))
                } else {
                    Text(L("story_blue_attach")).runText(15, .bold).foregroundStyle(RunTone.cobaltText)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RunTone.cobaltText, lineWidth: 1.5))
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 위치를 쓸 수 없을 때(안드로이드 `StoryNoLocationSheet`) — 이름으로 검색 · 지도에서 고르기 · 위치 설정 열기
struct StoryNoLocationSheet: View {
    let onSearch: () -> Void
    let onMap: () -> Void
    let onSettings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        StorySheet(title: L("story_blue_noloc_title"), centered: true, onDismiss: onDismiss) {
            Text(L("story_blue_noloc_body")).runText(16, .medium, height: 1.55).foregroundStyle(RunTone.text)
                .multilineTextAlignment(.center).padding(.top, 4)
            StoryButton(title: L("story_noloc_search"), action: onSearch).padding(.top, 22)
            StoryButton(title: L("story_noloc_map"), style: .secondary, action: onMap).padding(.top, 10)
            StoryTextButton(title: L("story_noloc_settings"), color: RunTone.cobaltText, action: onSettings).padding(.top, 4)
        }
    }
}
