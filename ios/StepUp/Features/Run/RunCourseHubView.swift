import SwiftUI
import UIKit

/// 러닝 코스 허브(안드로이드 `CourseHubScreen` — 시안 K09 · K10 · K11 · K12 ~ K18): 코스 선택 · 코스 만들기 · 코스 게시판.
/// 입구는 러닝 정보 시트의 "코스 고르기 / 코스 보기"(안드로이드 `RunDetailsContent` → `Routes.COURSES`).
struct RunCourseHubView: View {
    @Environment(AppModel.self) private var model
    let onBack: () -> Void
    /// "이 코스로 달리기"(K09) — 달리던 러닝이면 러닝 화면으로 돌아간다. nil 이면 버튼을 두지 않는다
    var onRunCourse: (() -> Void)?

    @State private var tab = 0
    @State private var query = ""
    @State private var sort = 0
    @State private var pendingId: Int64 = -1
    @State private var uploadPicker = false
    @State private var rankingCourseId: Int64 = -1
    @State private var toast: String?

    private var store: CourseStore { model.run.courses }

    var body: some View {
        RunCourseHubContent(
            tab: $tab, query: $query, sort: $sort,
            courses: store.courses,
            board: sortedBoard,
            boardSync: store.boardSync,
            selectedId: store.selectedId,
            recording: store.recording,
            lastTrack: model.run.lastTrack,
            isSelected: { store.isSelected($0) },
            canRun: onRunCourse != nil,
            actions: actions
        )
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).runText(14, .semibold).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(.bottom, 90)
                    .transition(.opacity)
            }
        }
        .task(id: tab) {
            // 게시판 탭을 열 때마다 서버에서 새로 받는다
            if tab == 2 { await store.refreshBoard() }
        }
        .onChange(of: store.problem) { _, problem in
            guard let signIn = problem else { return }
            store.problem = nil
            showToast(L(signIn ? "board_sign_in_needed" : "crew_notice_failed"))
        }
        .sheet(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pendingId = -1 } })) {
            if let course = pending { confirmSheet(course) }
        }
        .sheet(isPresented: $uploadPicker) {
            CourseUploadSheet(
                mine: store.courses.filter { $0.mine && !$0.shared },
                onUpload: { id in
                    uploadPicker = false
                    Task { await store.setShared(id, true) }
                },
                onMake: { uploadPicker = false; tab = 1 },
                onCancel: { uploadPicker = false }
            )
        }
        .sheet(isPresented: Binding(get: { store.ranking != nil }, set: { if !$0 { store.closeRanking() } })) {
            if let state = store.ranking {
                let course = store.course(id: rankingCourseId)
                let canRun = onRunCourse != nil && course.map { store.isSelected($0) } == true
                CourseRankingSheet(state: state, course: course, onDismiss: { store.closeRanking() },
                                   onRun: canRun ? { store.closeRanking(); onRunCourse?() } : nil)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var pending: RunCourse? {
        guard pendingId >= 0 else { return nil }
        return store.course(id: pendingId)
    }

    /// 게시판 — 좋아요 순(기본) · 가까운 순(내 위치에서 코스 출발점까지, 모르면 좋아요 순) · 짧은 코스
    private var sortedBoard: [RunCourse] {
        CourseHubRules.sorted(store.board.filter { $0.matches(query) }, sort: sort, here: model.run.engine?.here)
    }

    private var actions: RunCourseHubActions {
        RunCourseHubActions(
            onBack: onBack,
            onOpen: { pendingId = $0.id },
            onRanking: openRanking,
            onRunCourse: { onRunCourse?() },
            onStartRecording: {
                store.beginRecording()
                onBack()
            },
            onCancelRecording: { store.cancelRecording() },
            onCreate: { name, area, shared in
                let track = model.run.lastTrack
                Task { await store.createAndSelect(name: name, area: area, track: track, shared: shared) }
                tab = 0
            },
            onRetry: { Task { await store.refreshBoard() } },
            onUpload: { uploadPicker = true }
        )
    }

    private func openRanking(_ course: RunCourse) {
        rankingCourseId = course.id
        store.openRanking(course)
    }

    private func confirmSheet(_ course: RunCourse) -> some View {
        let clearing = store.isSelected(course)
        return CourseConfirmSheet(
            course: course, clearing: clearing,
            onConfirm: {
                store.toggleSelect(course.id)
                pendingId = -1
            },
            onCancel: { pendingId = -1 },
            onLike: { Task { await store.toggleLike(course.id) } },
            onRanking: {
                pendingId = -1
                openRanking(course)
            },
            onShareToggle: course.mine ? { Task { await store.setShared(course.id, !course.shared) } } : nil,
            onDelete: course.mine ? {
                pendingId = -1
                Task { await store.delete(course.id) }
            } : nil
        )
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { toast = nil }
        }
    }
}

/// 게시판 정렬(검사가 본다)
enum CourseHubRules {
    static func sorted(_ list: [RunCourse], sort: Int, here: GeoPoint?) -> [RunCourse] {
        let byLikes: (RunCourse, RunCourse) -> Bool = { a, b in
            if a.likes != b.likes { return a.likes > b.likes }
            if a.runCount != b.runCount { return a.runCount > b.runCount }
            return a.createdAt > b.createdAt
        }
        if sort == 2 {
            return list.sorted { a, b in a.distanceKm != b.distanceKm ? a.distanceKm < b.distanceKm : byLikes(a, b) }
        }
        if sort == 1, let here {
            func far(_ c: RunCourse) -> Double { c.points.first.map { haversineMeters(here, $0) } ?? .greatestFiniteMagnitude }
            return list.sorted { a, b in
                let da = far(a)
                let db = far(b)
                return da != db ? da < db : byLikes(a, b)
            }
        }
        return list.sorted(by: byLikes)
    }

    /// "동네, 공유됨, 최대 보상" — 있는 값만(모두 없으면 "N회 달림")
    static func meta(_ course: RunCourse) -> String {
        var parts: [String] = []
        if !course.area.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(course.area) }
        if course.mine && course.shared { parts.append(L("course_shared_badge")) }
        if course.serverReward > 0 { parts.append(L("course_reward_upto", String(format: "%.0f", course.serverReward))) }
        let joined = TextJoin.shown(parts)
        return joined.isEmpty ? L("course_runs", course.runCount) : joined
    }

    /// 초 → "m:ss" 또는 "h:mm:ss"
    static func duration(_ sec: Int) -> String {
        let h = sec / 3600
        let m = sec % 3600 / 60
        let s = sec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

struct RunCourseHubActions {
    var onBack: () -> Void = {}
    var onOpen: (RunCourse) -> Void = { _ in }
    var onRanking: (RunCourse) -> Void = { _ in }
    var onRunCourse: () -> Void = {}
    var onStartRecording: () -> Void = {}
    var onCancelRecording: () -> Void = {}
    var onCreate: (String, String, Bool) -> Void = { _, _, _ in }
    var onRetry: () -> Void = {}
    var onUpload: () -> Void = {}
}

/// 허브 그림 — 서버 없이 그린다(캡처가 쓴다)
struct RunCourseHubContent: View {
    @Binding var tab: Int
    @Binding var query: String
    @Binding var sort: Int
    let courses: [RunCourse]
    let board: [RunCourse]
    let boardSync: CourseBoardSync
    let selectedId: Int64
    let recording: Bool
    let lastTrack: [GeoPoint]
    let isSelected: (RunCourse) -> Bool
    let canRun: Bool
    let actions: RunCourseHubActions

    var body: some View {
        VStack(spacing: 0) {
            RunCrumbBar(title: L("courses_hub_title"), onBack: actions.onBack)
            StepUpTabs(items: [L("run_courses_tab_select"), L("courses_make"), L("courses_board")], selected: tab, onSelect: { tab = $0 })
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 6)
            ScrollView {
                VStack(spacing: 0) {
                    switch tab {
                    case 0: selectTab
                    case 1: makeTab
                    default: boardTab
                    }
                }
                .padding(.top, 16)
                .padding(.bottom, 20)
            }
            if tab == 2 {
                SecondaryButton(title: "+ " + L("run_course_upload"), action: actions.onUpload)
                    .accessibilityIdentifier("courses-upload")
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.vertical, 12)
            }
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("courses")
    }

    // MARK: 코스 선택(K09)

    @ViewBuilder private var selectTab: some View {
        if let hero = courses.first(where: { $0.id == selectedId }) ?? courses.first {
            let heroSelected = hero.id == selectedId
            CourseHeroCard(course: hero, onOpen: { actions.onOpen(hero) })
            CourseWeightedPair(lead: 0.45) {
                SecondaryButton(title: L("courses_rank_button"), action: { actions.onRanking(hero) })
                    .accessibilityIdentifier("course-rank-\(hero.id)")
            } trailing: {
                if heroSelected && canRun {
                    PrimaryButton(title: L("run_course_run_this"), arrow: false, action: actions.onRunCourse)
                        .accessibilityIdentifier("courses-run")
                } else {
                    PrimaryButton(title: L(heroSelected ? "run_course_clear_do" : "courses_pick_this"), arrow: false,
                                  action: { actions.onOpen(hero) })
                        .accessibilityIdentifier("course-pick-hero")
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.top, 12)
            let others = courses.filter { $0.id != hero.id }
            if !others.isEmpty {
                CourseGroupHeader(title: L("courses_others"))
                CourseGroupedList(items: others) { course in
                    CourseListRow(course: course, onTap: { actions.onOpen(course) })
                }
            }
        } else {
            CourseEmptyState(icon: "map", title: L("courses_empty"))
                .padding(.top, 24)
                .padding(.horizontal, StepUpMetrics.gutter)
                .accessibilityIdentifier("courses-empty")
        }
    }

    // MARK: 코스 만들기(K10)

    private var makeTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            CourseRecorderCard(recording: recording, onStart: actions.onStartRecording, onCancel: actions.onCancelRecording)
            CourseMakerView(lastTrack: lastTrack, onCreate: actions.onCreate)
                .padding(.horizontal, StepUpMetrics.gutter)
                .padding(.top, 28)
        }
    }

    // MARK: 코스 게시판(K11 · K17 · K18)

    @ViewBuilder private var boardTab: some View {
        CourseTextField(text: $query, placeholder: L("run_course_search"), leading: "magnifyingglass", tag: "courses-search")
            .padding(.horizontal, StepUpMetrics.gutter)
        CourseTextTabs(labels: [L("courses_sort_likes"), L("courses_sort_near"), L("courses_sort_short")], selected: $sort)
            .padding(.horizontal, StepUpMetrics.titleGutter)
            .padding(.vertical, 10)
        if boardSync.isFailed {
            CourseBoardFailed(signIn: boardSync == .signInRequired, onRetry: actions.onRetry, onMine: { tab = 0 })
                .padding(.horizontal, StepUpMetrics.gutter)
        } else if boardSync == .loading && board.isEmpty {
            ProgressView().controlSize(.large).tint(RunTone.cobalt)
                .frame(maxWidth: .infinity).padding(.top, 40)
                .accessibilityIdentifier("courses-board-loading")
        }
        if board.isEmpty && !boardSync.isFailed && boardSync != .loading {
            Group {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    CourseBoardEmpty(onUpload: actions.onUpload)
                } else {
                    Text(L("courses_search_empty")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 24)
                        .accessibilityIdentifier("courses-search-empty")
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
        } else if !board.isEmpty {
            CourseGroupedList(items: Array(board.enumerated()).map { CourseRanked(rank: $0.offset + 1, course: $0.element) }) { item in
                CourseBoardRow(course: item.course, rank: item.rank, selected: isSelected(item.course),
                               onTap: { actions.onOpen(item.course) })
            }
        }
    }
}

/// 두 버튼을 [lead] : (1 − lead) 폭으로(안드로이드 `Modifier.weight`) — 사이 10
struct CourseWeightedPair<Lead: View, Trailing: View>: View {
    let lead: CGFloat
    @ViewBuilder let leading: () -> Lead
    @ViewBuilder let trailing: () -> Trailing

    init(lead: CGFloat, @ViewBuilder _ leading: @escaping () -> Lead, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.lead = lead
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        GeometryReader { proxy in
            let usable: CGFloat = max(0, proxy.size.width - 10)
            let first: CGFloat = usable * lead
            HStack(spacing: 10) {
                leading().frame(width: first)
                trailing().frame(width: usable - first)
            }
        }
        .frame(height: StepUpMetrics.buttonHeight)
    }
}

struct CourseRanked: Identifiable {
    let rank: Int
    let course: RunCourse
    var id: Int64 { course.id }
}

// MARK: - 줄 · 카드

/// 고른 코스(시안 courses 위) — 둥근 지도 카드 230 · 모서리 24, 실제 길 · 아래로 어둡게 · 이름 · 동네 · 큰 거리
struct CourseHeroCard: View {
    let course: RunCourse
    let onOpen: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        ZStack(alignment: .bottomLeading) {
            RunTileMap(track: course.points, here: nil, follow: false, markers: .pin)
                .allowsHitTesting(false)
                .overlay { MapAttribution() }
            LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(course.name).stepUpText(StepUpTextStyle.kr(22, .extraBold, -0.035)).foregroundStyle(.white).lineLimit(1)
                    Text(CourseHubRules.meta(course)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RunBigNumber(value: String(format: "%.2f", course.distanceKm), unit: "km", size: 52, unitSize: 15.6,
                             color: .white, unitColor: .white.opacity(0.75))
                    .fixedSize()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .allowsHitTesting(false)
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.black.opacity(0.35)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(6)
                .allowsHitTesting(false)
                .accessibilityLabel(L("courses_more"))
        }
        .frame(height: 230)
        .background(StepUpColors.mapBackground)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { FeedbackCue.tap.play(); onOpen() }
        .padding(.horizontal, StepUpMetrics.gutter)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("course-card-\(course.id)")
    }
}

/// 다른 코스 한 줄 — 장소 칸 · 이름 · 동네 · 거리
struct CourseListRow: View {
    let course: RunCourse
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                CoursePlaceThumb(course: course)
                CourseTitleSubtitle(title: course.name, subtitle: CourseHubRules.meta(course))
                RunBigNumber(value: String(format: "%.2f", course.distanceKm), unit: "km", size: 28, unitSize: 12,
                             color: StepUpColors.label, unitColor: StepUpColors.secondaryLabel)
                    .fixedSize()
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(minHeight: 76)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("course-pick-\(course.id)")
    }
}

/// 게시판 한 줄 — 순위(1위는 블루) · 장소 칸 · 이름 · "동네, 거리" · 하트 수
struct CourseBoardRow: View {
    let course: RunCourse
    let rank: Int
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                Text("\(rank)").font(StepUpFont.number(26)).foregroundStyle(rank == 1 ? StepUpColors.accentText : StepUpColors.tertiaryLabel)
                    .frame(width: 16)
                CoursePlaceThumb(course: course)
                CourseTitleSubtitle(title: course.name, subtitle: subtitle)
                HStack(spacing: 4) {
                    Image(systemName: course.liked ? "heart.fill" : "heart").font(.system(size: 14))
                        .foregroundStyle(course.liked ? StepUpColors.live : StepUpColors.secondaryLabel)
                    Text("\(course.likes)").stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(minHeight: 76)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("board-card-\(course.id)")
    }

    private var subtitle: String {
        var parts: [String] = []
        if !course.area.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(course.area) }
        parts.append(String(format: "%.2fkm", course.distanceKm))
        if selected { parts.append(L("course_selected_badge")) }
        return TextJoin.shown(parts)
    }
}

struct CourseTitleSubtitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label).lineLimit(1)
            if !subtitle.isEmpty {
                Text(subtitle).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 장소 사진 칸(안드로이드 `PlaceThumb` + `rememberPlacePhoto(동네, 출발점, "course-<id>")`) — 풀리기 전엔 채움 면
struct CoursePlaceThumb: View {
    let course: RunCourse

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        PlacePhoto(place: course.area, lat: course.points.first?.lat, lng: course.points.first?.lng, seed: "course-\(course.id)", widthPt: 52)
            .frame(width: 52, height: 52)
            .background(StepUpColors.fill)
            .clipShape(shape)
            .stepUpRim(shape, .surface, darkOnly: true)
            .accessibilityHidden(true)
    }
}

struct CourseGroupHeader: View {
    let title: String

    var body: some View {
        Text(title).stepUpText(StepUpType.section).foregroundStyle(StepUpColors.label)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, StepUpMetrics.titleGutter).padding(.trailing, 12)
            .padding(.top, 22).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 묶음 목록 — 모서리 16 + 왼쪽 16 들인 0.5 구분선(안드로이드 `GroupedList`)
struct CourseGroupedList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StepUpMetrics.groupedRadius)
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { pair in
                if pair.offset > 0 {
                    Rectangle().fill(StepUpColors.separator).frame(height: 0.5).padding(.leading, 16)
                }
                row(pair.element)
            }
        }
        .background(shape.fill(StepUpColors.card))
        .clipShape(shape)
        .stepUpRim(shape, .surface)
        .padding(.horizontal, StepUpMetrics.gutter)
    }
}

/// 글자 탭(안드로이드 `TextTabs` — 고른 칸만 진하게)
struct CourseTextTabs: View {
    let labels: [String]
    @Binding var selected: Int

    var body: some View {
        HStack(spacing: 18) {
            ForEach(Array(labels.enumerated()), id: \.offset) { pair in
                let on = pair.offset == selected
                Button {
                    if !on { FeedbackCue.select.play(); selected = pair.offset }
                } label: {
                    Text(pair.element).stepUpText(StepUpTextStyle.kr(15, on ? .bold : .semibold, -0.03))
                        .foregroundStyle(on ? StepUpColors.label : StepUpColors.tertiaryLabel)
                        .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }
}

/// 한 줄 입력칸(안드로이드 `RunTextField`) — 모서리 14, 고르면 2 블루 테두리, 글이 있으면 지우기
struct CourseTextField: View {
    @Binding var text: String
    var label: String?
    var placeholder: String?
    var leading: String?
    var tag: String?
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius)
        HStack(spacing: 10) {
            if let leading { Image(systemName: leading).font(.system(size: 17)).foregroundStyle(RunTone.label) }
            VStack(alignment: .leading, spacing: 2) {
                if let label {
                    Text(label).runText(12.5, .regular, height: 1.2).foregroundStyle(focused ? RunTone.cobaltText : RunTone.label)
                }
                TextField(placeholder ?? "", text: $text)
                    .font(StepUpFont.sans(16, .medium))
                    .foregroundStyle(RunTone.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .accessibilityIdentifier(tag ?? "")
            }
            .padding(.vertical, label == nil ? 0 : 10)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(RunTone.label)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("run_course_clear_text"))
            }
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .frame(minHeight: 52)
        .background(shape.fill(RunTone.panel))
        .overlay(focused ? shape.stroke(RunTone.cobalt, lineWidth: 2) : nil)
        .stepUpRim(shape, .surface)
    }
}

/// 빈 자리 안내(안드로이드 `RunEmptyState`) — 둥근 그림 · 제목 22 · 설명 15
struct CourseEmptyState: View {
    let icon: String
    let title: String
    var detail: String?
    var alert = false

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: icon).font(.system(size: 40, weight: .regular))
                .foregroundStyle(alert ? RunTone.dangerText : RunTone.cobaltText)
                .frame(width: 92, height: 92)
                .background(Circle().fill(RunTone.inset))
            Spacer().frame(height: 16)
            Text(title).runText(22, .extraBold, height: 1.3).tracking(-0.88).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail).runText(15, .regular, height: 1.5).foregroundStyle(RunTone.label).multilineTextAlignment(.center).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// K17 — 아직 공유된 코스가 없어요
struct CourseBoardEmpty: View {
    let onUpload: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            CourseEmptyState(icon: "map", title: L("run_course_board_empty_title"), detail: L("run_course_board_empty_body"))
                .accessibilityIdentifier("courses-board-empty")
            PrimaryButton(title: L("run_course_upload"), arrow: false, action: onUpload)
                .accessibilityIdentifier("courses-board-empty-upload")
        }
        .padding(.top, 24)
    }
}

/// K18 — 코스를 불러오지 못했어요. 저장한 내 코스는 볼 수 있다
struct CourseBoardFailed: View {
    let signIn: Bool
    let onRetry: () -> Void
    let onMine: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            CourseEmptyState(icon: "icloud.slash", title: L(signIn ? "board_sign_in_needed" : "run_course_board_failed_title"),
                             detail: signIn ? nil : L("run_course_board_failed_body"), alert: true)
            Spacer().frame(height: 18)
            PrimaryButton(title: L("run_course_board_reload"), arrow: false, action: onRetry)
                .accessibilityIdentifier("courses-board-retry")
            Spacer().frame(height: 14)
            RunDivider()
            Spacer().frame(height: 12)
            Text(L("run_course_board_local")).runText(14, .medium).foregroundStyle(RunTone.label)
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_course_board_mine"), action: onMine)
                .accessibilityIdentifier("courses-board-mine")
        }
        .padding(.top, 12)
        .accessibilityIdentifier("courses-board-failed")
    }
}

// MARK: - 만들기

/// 코스 만들기 입구(K10) — 코스는 실제로 뛴 길이라야 한다. 러닝 화면으로 보내 한 번 뛰게 하고, 끝난 자리에서 저장한다
struct CourseRecorderCard: View {
    let recording: Bool
    let onStart: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("courses_make_headline")).stepUpText(StepUpTextStyle.kr(32, .extraBold, -0.045, 1.15)).foregroundStyle(StepUpColors.label)
                .padding(.horizontal, StepUpMetrics.titleGutter).padding(.top, 12).padding(.bottom, 22)
                .accessibilityAddTraits(.isHeader)
            CourseGroupedList(items: steps) { step in
                HStack(spacing: 14) {
                    Text("\(step.id)").font(StepUpFont.number(30)).foregroundStyle(StepUpColors.accentText).frame(width: 22, alignment: .leading)
                    Text(L(step.key)).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 66)
            }
            Spacer().frame(height: 12)
            CourseGroupedList(items: [CourseRecStep(id: 0, key: "")]) { _ in
                HStack(spacing: 14) {
                    Image(systemName: "bitcoinsign.circle").font(.system(size: 22)).foregroundStyle(StepUpColors.accentText)
                    Text(CourseText.perKm).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 68)
            }
            Group {
                if recording {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("course_rec_waiting")).stepUpText(StepUpType.rowTitle).foregroundStyle(StepUpColors.accentText)
                        SecondaryButton(title: L("course_rec_stop"), action: onCancel).accessibilityIdentifier("course-recorder-stop")
                    }
                } else {
                    PrimaryButton(title: L("run_course_record_start"), arrow: false, action: onStart)
                        .accessibilityIdentifier("course-recorder-start")
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.top, 20)
        }
        .accessibilityIdentifier("course-recorder")
    }

    private var steps: [CourseRecStep] {
        ["course_rec_step1", "course_rec_step2", "course_rec_step3", "course_rec_step4"].enumerated()
            .map { CourseRecStep(id: $0.offset + 1, key: $0.element) }
    }
}

struct CourseRecStep: Identifiable {
    let id: Int
    let key: String
}

enum CourseText {
    static var perKm: String {
        L("course_per_km", String(format: "%.0f", CourseRewards.supPerKm), String(format: "%.0f", CourseRewards.maxReward))
    }
}

/// 마지막 러닝의 길을 이름 붙여 등록(안드로이드 `CourseMaker`)
struct CourseMakerView: View {
    let lastTrack: [GeoPoint]
    let onCreate: (String, String, Bool) -> Void
    @State private var name = ""
    @State private var area = ""
    @State private var share = true

    var body: some View {
        let km = RunCourseGeo.trackDistanceKm(lastTrack)
        VStack(alignment: .leading, spacing: 10) {
            Text(L("run_course_recent")).runText(18, .extraBold).foregroundStyle(RunTone.text)
            if lastTrack.count < 2 || km < RunCourseRules.minCourseKm {
                Text(L("run_course_recent_none")).runText(14).foregroundStyle(RunTone.label).accessibilityIdentifier("course-maker-none")
                Text(L("course_make_none")).runText(13).foregroundStyle(RunTone.muted)
            } else {
                CourseMapFrame(points: lastTrack).frame(height: 170)
                Text(L("course_make_last", String(format: "%.2f", km))).runText(14, .bold).foregroundStyle(RunTone.cobaltText)
                CourseTextField(text: $name, label: L("run_course_field_name"), tag: "course-maker-name")
                CourseTextField(text: $area, label: L("run_course_field_area"), tag: "course-maker-area")
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("run_course_share_label")).runText(15, .bold).foregroundStyle(RunTone.text)
                        Text(L("run_course_share_desc")).runText(12).foregroundStyle(RunTone.label)
                    }
                    Spacer(minLength: 8)
                    Toggle("", isOn: $share).labelsHidden().tint(RunTone.cobalt).accessibilityIdentifier("course-maker-share")
                }
                SecondaryButton(title: L("run_course_save_this"), enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    onCreate(name, area, share)
                }
                .accessibilityIdentifier("course-maker-save")
            }
            Text(CourseText.perKm).runText(12).foregroundStyle(RunTone.muted)
        }
        .accessibilityIdentifier("course-maker")
    }
}

/// 지도 틀 안의 코스 길(안드로이드 `CourseMap` — `RunMapFrame` 모서리 22)
struct CourseMapFrame: View {
    let points: [GeoPoint]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        RunTileMap(track: points, here: nil, follow: false, markers: .pin, routeColor: UIColor(RunTone.cobaltText))
            .allowsHitTesting(false)
            .overlay { MapAttribution() }
            .background(StepUpColors.mapBackground)
            .clipShape(shape)
    }
}

// MARK: - 시트

/// K13 · K14 — 코스 고르기 · 풀기 확인. 아래 줄에 좋아요 · 순위, 내 코스면 공유 · 지우기
struct CourseConfirmSheet: View {
    let course: RunCourse
    let clearing: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let onLike: () -> Void
    let onRanking: () -> Void
    let onShareToggle: (() -> Void)?
    let onDelete: (() -> Void)?

    var body: some View {
        RunSheetPanel(onClose: onCancel) {
            Text(L(clearing ? "run_course_clear_title" : "run_course_apply_title")).stepUpText(StepUpTextStyle.kr(24, .extraBold, -0.035))
                .foregroundStyle(StepUpColors.label).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 40)
            Spacer().frame(height: 12)
            CourseMapFrame(points: course.points).frame(height: 160)
            Spacer().frame(height: 10)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(course.name).stepUpText(StepUpTextStyle.kr(18, .bold, -0.03)).foregroundStyle(StepUpColors.label)
                    Text(CourseHubRules.meta(course)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RunBigNumber(value: String(format: "%.2f", course.distanceKm), unit: "km", size: 34, unitSize: 12,
                             color: StepUpColors.label, unitColor: StepUpColors.secondaryLabel)
                    .fixedSize()
            }
            Text(L(clearing ? "run_course_clear_note" : "run_course_apply_note")).stepUpText(StepUpType.caption)
                .foregroundStyle(StepUpColors.secondaryLabel).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            HStack(spacing: 0) {
                likeButton
                rankLink
                if let onShareToggle {
                    Spacer(minLength: 8)
                    Text(L("run_course_share_mine")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
                    Toggle("", isOn: Binding(get: { course.shared }, set: { _ in onShareToggle() }))
                        .labelsHidden().tint(RunTone.cobalt).padding(.leading, 8)
                        .accessibilityIdentifier("course-share-\(course.id)")
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, 8)
            Spacer().frame(height: 14)
            CourseWeightedPair(lead: 0.36) {
                SecondaryButton(title: L("run_cancel"), action: onCancel)
                    .accessibilityIdentifier("course-confirm-cancel")
            } trailing: {
                PrimaryButton(title: L(clearing ? "run_course_clear_do" : "run_course_apply_do"), arrow: false, action: onConfirm)
                    .accessibilityIdentifier("course-confirm")
            }
            if let onDelete {
                Button(action: onDelete) {
                    Text(L("run_course_delete")).runText(15, .semibold).foregroundStyle(RunTone.dangerText).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .accessibilityIdentifier("course-delete-\(course.id)")
            }
        }
        .fitSheet()
        .accessibilityIdentifier(clearing ? "course-clear-sheet" : "course-apply-sheet")
    }

    private var likeButton: some View {
        Button(action: onLike) {
            HStack(spacing: 6) {
                Image(systemName: course.liked ? "heart.fill" : "heart").font(.system(size: 18))
                    .foregroundStyle(course.liked ? Color(argb: 0xFFFF4D5E) : RunTone.label)
                Text("\(course.likes)").runText(14, .semibold).foregroundStyle(RunTone.text)
            }
            .padding(.horizontal, 10).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(course.liked ? "course_unlike_action" : "course_like_action"))
    }

    private var rankLink: some View {
        Button(action: onRanking) {
            HStack(spacing: 6) {
                Image(systemName: "trophy.fill").font(.system(size: 17)).foregroundStyle(RunTone.cobaltText)
                Text(L("run_course_rank_short")).runText(14, .semibold).foregroundStyle(RunTone.text)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(RunTone.label)
            }
            .padding(.horizontal, 8).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("course-confirm-rank")
    }
}

/// K16 — 공유할 코스 고르기. 올릴 것이 없으면 만드는 쪽으로
struct CourseUploadSheet: View {
    let mine: [RunCourse]
    let onUpload: (Int64) -> Void
    let onMake: () -> Void
    let onCancel: () -> Void
    @State private var picked: Int64?

    var body: some View {
        RunSheetPanel(onClose: onCancel) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("run_course_pick_upload_title")).runText(24, .extraBold).foregroundStyle(RunTone.text)
                Text(L("run_course_pick_upload_sub")).runText(15, .medium).foregroundStyle(RunTone.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 14)
            if mine.isEmpty {
                Text(L("course_upload_none")).runText(15).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).accessibilityIdentifier("course-upload-none")
                Spacer().frame(height: 18)
                PrimaryButton(title: L("course_rec_card_title"), arrow: false, action: onMake).accessibilityIdentifier("course-upload-make")
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(mine) { course in row(course) }
                    }
                }
                .frame(maxHeight: 420)
                Spacer().frame(height: 16)
                PrimaryButton(title: L("run_course_pick_upload_do"), state: current == nil ? .disabled : .idle, arrow: false) {
                    if let id = current { onUpload(id) }
                }
                .accessibilityIdentifier("course-upload-do")
            }
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_cancel"), action: onCancel).accessibilityIdentifier("course-upload-cancel")
        }
        .fitSheet()
        .accessibilityIdentifier("course-upload-sheet")
    }

    private var current: Int64? { picked ?? mine.first?.id }

    private func row(_ course: RunCourse) -> some View {
        let on = current == course.id
        let blue = Color(argb: 0xFF4D8BFF)
        return Button { picked = course.id } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Circle().stroke(on ? blue : RunTone.label, lineWidth: 2).frame(width: 24, height: 24)
                        .overlay { if on { Circle().fill(blue).frame(width: 12, height: 12) } }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(course.name).runText(17, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                        RunBigNumber(value: String(format: "%.1f", course.distanceKm), unit: "km", size: 22, unitSize: 13)
                    }
                    Spacer(minLength: 0)
                }
                CourseMapFrame(points: course.points).frame(height: 120)
            }
            .padding(10)
            .runPanel()
            .overlay(on ? RoundedRectangle(cornerRadius: RunTone.cardRadius).stroke(RunTone.cobalt, lineWidth: 2) : nil)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("course-upload-\(course.id)")
    }
}

/// K12 — 코스 기록 순위. 사람마다 가장 빠른 기록 하나 — 서버가 경로로 확인한 기록만
struct CourseRankingSheet: View {
    let state: CourseRankingState
    let course: RunCourse?
    let onDismiss: () -> Void
    var onRun: (() -> Void)?

    var body: some View {
        RunSheetPanel(onClose: onDismiss) {
            Text(L("course_rank_title")).stepUpText(StepUpTextStyle.kr(24, .extraBold, -0.035)).foregroundStyle(StepUpColors.label)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 40)
            Text(subtitle).stepUpText(StepUpTextStyle.kr(14, .regular, -0.03)).foregroundStyle(StepUpColors.secondaryLabel)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 3)
            Spacer().frame(height: 16)
            ScrollView { content }
                .frame(maxHeight: 360)
                .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 16)
            if let onRun {
                CourseWeightedPair(lead: 0.36) {
                    SecondaryButton(title: L("run_close"), action: onDismiss).accessibilityIdentifier("course-ranking-close")
                } trailing: {
                    PrimaryButton(title: L("run_course_run_this"), arrow: false, action: onRun).accessibilityIdentifier("course-ranking-run")
                }
            } else {
                SecondaryButton(title: L("run_close"), action: onDismiss).accessibilityIdentifier("course-ranking-close")
            }
        }
        .fitSheet()
        .accessibilityIdentifier("course-ranking")
    }

    private var subtitle: String {
        var parts = [state.courseName]
        if let course { parts.append(String(format: "%.2fkm", course.distanceKm)) }
        return TextJoin.shown(parts)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            HStack(spacing: 10) {
                ProgressView().tint(RunTone.cobalt)
                Text(L("course_rank_loading")).stepUpText(StepUpType.body).foregroundStyle(StepUpColors.secondaryLabel)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 18)
        case .failed(_, let signIn):
            Text(L(signIn ? "board_sign_in_needed" : "course_rank_failed")).stepUpText(StepUpType.body)
                .foregroundStyle(StepUpColors.secondaryLabel).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18)
        case .ready(_, let rows):
            if rows.isEmpty {
                VStack(spacing: 4) {
                    Text(L("course_rank_empty_title")).stepUpText(StepUpTextStyle.kr(17, .extraBold, -0.03)).foregroundStyle(StepUpColors.label)
                    Text(L("course_rank_empty_body")).stepUpText(StepUpTextStyle.kr(14, .regular, -0.03)).foregroundStyle(StepUpColors.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                        if pair.offset > 0 { Rectangle().fill(StepUpColors.separator).frame(height: 0.5) }
                        rankRow(pair.element)
                    }
                }
            }
        }
    }

    private func rankRow(_ row: CourseRankRowDTO) -> some View {
        HStack(spacing: 0) {
            Text(row.isMe ? "·" : "\(row.rank)").font(StepUpFont.number(26))
                .foregroundStyle(row.rank == 1 ? StepUpColors.accentText : StepUpColors.tertiaryLabel)
                .frame(width: 30, alignment: .leading)
            Text(row.isMe ? L("course_rank_me", row.displayName) : row.displayName).stepUpText(StepUpType.rowTitle)
                .foregroundStyle(row.isMe ? StepUpColors.accentText : StepUpColors.label).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(CourseHubRules.duration(row.durationSec)).font(StepUpFont.number(26)).foregroundStyle(StepUpColors.label)
        }
        .frame(minHeight: 56)
    }
}
