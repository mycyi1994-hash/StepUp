import SwiftUI
import UIKit

/// 코스 러닝 · 코스 기록 러닝의 화면(안드로이드 `RunLiveContent` · `RunResultContent` — 자유 러닝이 아닌 러닝은 예전 러닝 화면 그대로).
/// 안드로이드는 고른 코스가 있거나 "코스 만들기"로 녹화 중이면 자유 러닝 3판 대신 이 화면을 그린다.
enum RunClassicMode: Equatable {
    case course(RunCourse)
    case record
}

enum RunGpsBadge: Equatable { case none, connected, weak, off, approx }

/// 달리는 중 화면 값(안드로이드 `LiveRunUi` — 코스 · 자유 몫)
struct RunClassicLiveUi: Equatable {
    var title: String
    var subtitle: String?
    var paused: Bool
    var status: String
    var gps: RunGpsBadge
    var time: String
    var caption: String?
    var distance: String
    var pace: String
    var meter: Double?
    var meterCaption: String?
    var primaryLabel: String
    var primaryIcon: String
    var finishLabel: String

    /// 코스 러닝 · 녹화 러닝 — 안드로이드 `liveRunUi` 의 courseName 갈래와 else 갈래
    static func of(mode: RunClassicMode, km: Double, seconds: Int64, paused: Bool, gps: RunGpsBadge, pace: String) -> RunClassicLiveUi {
        let status: String = paused ? L("run_status_paused") : {
            if case .course = mode { return L("run_status_course") }
            return L("run_status_recording")
        }()
        let caption: String? = paused ? L("run_paused_caption") : nil
        var ui = RunClassicLiveUi(
            title: paused ? L("run_paused_title") : L("runflow_free"), subtitle: nil, paused: paused, status: status, gps: gps,
            time: RunClockText.text(seconds: seconds), caption: caption,
            distance: String(format: "%.2f", km), pace: pace, meter: nil, meterCaption: nil,
            primaryLabel: L(paused ? "run_resume" : "run_pause"), primaryIcon: paused ? "play.fill" : "pause.fill",
            finishLabel: L("run_finish_run")
        )
        if case .course(let course) = mode {
            ui.title = L("run_course_title")
            ui.subtitle = course.name
            if course.distanceKm > 0 {
                ui.meter = min(1, max(0, km / course.distanceKm))
                ui.meterCaption = String(format: "%.2f / %.2f km", km, course.distanceKm)
            }
        }
        return ui
    }
}

/// 달리는 중(코스 · 녹화) — 화면을 관리한다: 이탈 알림(K05 · K08) · 마칠지(R04) · 기록 없이 끝내기(R07) · 러닝 정보 · 크게 보기
struct RunClassicRunningView: View {
    @Environment(AppModel.self) private var model
    let engine: RunEngine
    let now: Int64
    let mode: RunClassicMode
    let onOpenCourses: () -> Void

    @State private var showDetails = false
    @State private var fullMap = false
    @State private var confirmStop = false
    @State private var discardAsk = false
    @State private var offSince: Int64 = 0
    @State private var offShown = false
    @State private var offSheet = false
    @State private var freeSheet = false

    private var coursePoints: [GeoPoint] {
        if case .course(let course) = mode { return course.points }
        return []
    }

    var body: some View {
        let seconds = engine.elapsedSec(now: now)
        let km = engine.liveKm
        let ui = RunClassicLiveUi.of(mode: mode, km: km, seconds: seconds, paused: engine.paused, gps: gpsBadge,
                                     pace: RunPace.text(secPerKm: engine.paceSecPerKm(now: now)))
        Group {
            if fullMap {
                RunFullMapView(distance: String(format: "%.2f", km), time: RunV3ResultUi.duration(seconds), paused: engine.paused,
                               onClose: { fullMap = false }) {
                    RunLiveMap(track: engine.track, here: engine.here, course: coursePoints)
                }
            } else {
                RunClassicLiveContent(
                    ui: ui,
                    onBack: { if engine.paused { askEnd() } else { model.run.pause() } },
                    onDetails: { showDetails = true },
                    onPrimary: { if engine.paused { model.run.resume() } else { model.run.pause() } },
                    onFinish: askEnd,
                    onExpandMap: { fullMap = true },
                    notices: { notices },
                    map: { RunLiveMap(track: engine.track, here: engine.here, course: coursePoints) }
                )
            }
        }
        .onChange(of: offCourse(now: now), initial: true) { _, off in watchOffCourse(off) }
        .sheet(isPresented: $showDetails) {
            RunDetailsSheet(
                ui: detailsUi(seconds: seconds, km: km),
                canDiscard: false,
                onEditGoal: {},
                onDiscard: {},
                onClose: { showDetails = false },
                onCourse: {
                    showDetails = false
                    if case .course = mode { fullMap = true } else { onOpenCourses() }
                }
            )
        }
        .sheet(isPresented: $confirmStop) {
            RunFinishSheet(time: RunClassicText.minSec(seconds), km: String(format: "%.2f", km),
                           onSave: { confirmStop = false; model.run.stop() },
                           onContinue: { confirmStop = false; model.run.resume() },
                           onDiscard: { confirmStop = false; discardAsk = true })
        }
        .sheet(isPresented: $discardAsk) {
            RunClassicDiscardSheet(time: RunClassicText.minSec(seconds), km: String(format: "%.2f", km),
                                   onDiscard: {
                                       discardAsk = false
                                       // "코스 만들기"로 시작한 러닝이면 녹화도 그만둔다 — 다음 러닝이 녹화로 이어지지 않게
                                       if mode == .record { model.run.courses.cancelRecording() }
                                       model.run.discard()
                                   },
                                   onCancel: { discardAsk = false; confirmStop = true })
        }
        .sheet(isPresented: $offSheet) {
            RunCourseOffSheet(onMap: { offSheet = false; fullMap = true },
                              onFree: { offSheet = false; freeSheet = true },
                              onClose: { offSheet = false })
        }
        .sheet(isPresented: $freeSheet) {
            RunCourseFreeSheet(onSwitch: { freeSheet = false; model.run.courses.clearSelection() },
                               onCancel: { freeSheet = false })
        }
    }

    private func askEnd() {
        if !engine.paused { model.run.pause() }
        confirmStop = true
    }

    /// 코스에서 벗어났는가(K05) — 달리는 중 · 정확한 위치로만
    private func offCourse(now: Int64) -> Bool {
        guard case .course = mode, !engine.paused, engine.gpsFix else { return false }
        return RunCourseRules.offCourse(here: engine.here, accurate: engine.hereAccurate, course: coursePoints)
    }

    /// 15초 넘게 떨어져 있으면 한 번 알린다(띠 · 소리). 돌아오면 다시 셀 수 있게
    private func watchOffCourse(_ off: Bool) {
        guard off else {
            offSince = 0
            offShown = false
            return
        }
        if offSince == 0 { offSince = RunController.nowMs() }
        let since = offSince
        Task {
            try? await Task.sleep(for: .milliseconds(RunCourseRules.offCourseMs))
            guard offSince == since, since != 0, !offShown else { return }
            offShown = true
            FeedbackCue.runWarning.play()
            offSheet = true
        }
    }

    private var gpsBadge: RunGpsBadge {
        switch model.run.locationIssue {
        case .off: return .off
        case .approximate: return .approx
        default: break
        }
        if engine.gpsLost(now: now) { return .weak }
        return engine.gpsFix ? .connected : .none
    }

    private func detailsUi(seconds: Int64, km: Double) -> RunDetailsUi {
        var courseKm: Double?
        var courseName: String?
        if case .course(let course) = mode {
            courseName = course.name
            if course.distanceKm > 0 { courseKm = course.distanceKm }
        } else {
            courseName = model.run.courses.selected?.name
        }
        let goal = courseKm ?? model.run.goalKm
        var reasons: [String] = []
        if engine.flaggedSegments > 0 { reasons.append(L("run_flagged_body", engine.flaggedSegments)) }
        return RunDetailsUi(
            time: RunV3ResultUi.duration(seconds),
            km: String(format: "%.2f", km),
            goalKm: goal,
            goalFraction: goal > 0 ? min(1, max(0, km / goal)) : 0,
            speed: "—",
            durability: engine.shoePercent(now: now).map(String.init) ?? "—",
            reasons: reasons,
            courseName: courseName,
            goalEditable: false
        )
    }

    @ViewBuilder private var notices: some View {
        if let streak = engine.liveOverspeed(now: now) {
            RunNotice(title: L("run_overspeed_band", RunOverspeed.secondsLeft(streak, now: now)), detail: L("run_overspeed_body"),
                      kind: .error, action: L("run_details_more"), onAction: { showDetails = true })
                .accessibilityIdentifier("run-overspeed")
        } else if engine.flaggedSegments > 0 {
            RunNotice(title: L("run_flag_title"), detail: L("run_flag_body"), kind: .warn,
                      action: L("run_details_more"), onAction: { showDetails = true })
                .accessibilityIdentifier("run-speed-banner")
        }
        if !engine.paused && engine.isStill(now: now) {
            RunNotice(title: L("run_still_title"), detail: L("run_still_body"), kind: .warn,
                      action: L("run_pause"), onAction: { model.run.pause() })
                .accessibilityIdentifier("run-still")
        }
        if engine.shoeWornOut(now: now) {
            let band = model.run.home.wornPercent.map { L("roots_run_worn_band", $0) } ?? L("run_shoe_worn_band")
            let body = L(model.run.home.wornPercent != nil ? "roots_run_worn_body" : "run_shoe_worn_body")
            RunNotice(title: band, detail: body, kind: .warn).accessibilityIdentifier("run-shoe-worn")
        }
        if mode == .record {
            RunNotice(title: L("course_rec_title"), detail: L("course_rec_running"),
                      action: L("common_cancel"), onAction: { model.run.courses.cancelRecording() })
                .accessibilityIdentifier("run-course-recording")
        }
    }
}

enum RunClassicText {
    /// "12분 03초"(안드로이드 `minSecText`)
    static func minSec(_ seconds: Int64) -> String {
        L("run_min_sec", Int(seconds / 60), Int(seconds % 60))
    }
}

/// 러닝 중 화면 그림(안드로이드 `RunLiveContent`) — 머리 ← · ⋯ → 큰 제목 · 상태 알약 · GPS → 큰 시간 → 진행 막대 → 거리 · 페이스 → 띠 → 지도 → 일시정지 · 러닝 마치기
struct RunClassicLiveContent<Notices: View, Map: View>: View {
    let ui: RunClassicLiveUi
    let onBack: () -> Void
    let onDetails: () -> Void
    let onPrimary: () -> Void
    let onFinish: () -> Void
    let onExpandMap: (() -> Void)?
    @ViewBuilder let notices: () -> Notices
    @ViewBuilder let map: () -> Map

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 0) {
                headline
                Spacer().frame(height: 10)
                statusRow
                Spacer().frame(height: 10)
                hero
                Spacer().frame(height: 10)
                RunStatRow(stats: [RunStat(label: L("run_label_distance"), value: ui.distance, unit: "km", tag: "run-distance-value"),
                                   RunStat(label: L("run_label_pace"), value: ui.pace, unit: "/km")], valueSize: 42)
                    .accessibilityIdentifier("run-stats")
                VStack(spacing: 8) { notices() }.padding(.top, 10)
                Spacer().frame(height: 10)
                mapFrame
            }
            .padding(.horizontal, RunTone.gutter)
            .frame(maxHeight: .infinity, alignment: .top)
            VStack(spacing: 10) {
                PrimaryButton(title: ui.primaryLabel, arrow: false, systemImage: ui.primaryIcon, action: onPrimary)
                    .accessibilityIdentifier("run-primary-action")
                SecondaryButton(title: ui.finishLabel, action: onFinish).accessibilityIdentifier("run-finish")
            }
            .padding(.horizontal, RunTone.gutter)
            .padding(.vertical, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("run-live")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("kit-back")
            Spacer(minLength: 0)
            Button(action: onDetails) {
                Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("run_details"))
            .accessibilityIdentifier("run-details-open")
            .padding(.trailing, 4)
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 4)
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ui.title).runText(30, .extraBold, height: 1.25).tracking(-1.35).foregroundStyle(RunTone.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("run-title")
            if let subtitle = ui.subtitle {
                Text(subtitle).runText(15).foregroundStyle(RunTone.label)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var statusRow: some View {
        HStack(spacing: 0) {
            if ui.paused {
                Spacer(minLength: 0)
                RunClassicPill(text: ui.status, kind: .paused)
                Spacer(minLength: 0)
            } else {
                RunClassicPill(text: ui.status, kind: .live)
                Spacer(minLength: 0)
                RunGpsIndicator(gps: ui.gps)
            }
        }
        .accessibilityIdentifier("run-status")
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Text(L("run_label_time")).runText(17, .semibold).foregroundStyle(RunTone.label)
            Text(ui.time).font(StepUpFont.number(96)).foregroundStyle(RunTone.text).lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityIdentifier("run-hero-value")
            if let caption = ui.caption {
                Text(caption).runText(15, .medium).foregroundStyle(RunTone.label)
            }
            if let meter = ui.meter {
                HStack(spacing: 12) {
                    RunMeter(fraction: meter, height: 18).accessibilityIdentifier("run-goal-bar")
                    if let meterCaption = ui.meterCaption {
                        Text(meterCaption).runText(14, .semibold).foregroundStyle(RunTone.text).multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120, alignment: .trailing)
                            .accessibilityIdentifier("run-goal-left")
                    }
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var mapFrame: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return map()
            .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity)
            .background(StepUpColors.mapBackground)
            .clipShape(shape)
            .overlay(alignment: .topTrailing) {
                if let onExpandMap {
                    Button(action: onExpandMap) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(RunTone.text)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(RunTone.panel.opacity(0.9)))
                            .stepUpRim(Circle(), .control)
                    }
                    .buttonStyle(PressScale())
                    .padding(8)
                    .accessibilityLabel(L("run_map_expand"))
                    .accessibilityIdentifier("run-map-expand")
                }
            }
            .accessibilityIdentifier("run-live-map")
    }
}

/// 상태 알약(안드로이드 `RunStatusPill`) — 기록 중(초록 점) · 멈춤(❚❚) · 저장됨(✓)
struct RunClassicPill: View {
    enum Kind { case live, paused, saved }
    let text: String
    let kind: Kind

    var body: some View {
        HStack(spacing: 7) {
            switch kind {
            case .live: Circle().fill(StepUpColors.success).frame(width: 7, height: 7)
            case .paused: Image(systemName: "pause.fill").font(.system(size: 13)).foregroundStyle(RunTone.label)
            case .saved: Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(StepUpColors.success)
            }
            Text(text).runText(14, .medium).foregroundStyle(kind == .paused ? RunTone.label : RunTone.text).lineLimit(1)
        }
        .padding(.horizontal, 2).padding(.vertical, 4)
        .frame(minHeight: 28)
    }
}

/// GPS 상태(안드로이드 `GpsIndicator`) — 찾는 동안은 적지 않는다
struct RunGpsIndicator: View {
    let gps: RunGpsBadge

    var body: some View {
        if gps != .none {
            let tint: Color = gps == .connected ? RunTone.cobaltText : (gps == .off ? RunTone.muted : RunTone.label)
            HStack(spacing: 4) {
                Image(systemName: gps == .off ? "location.slash" : "location.fill").font(.system(size: 15)).foregroundStyle(tint)
                Text(L(key)).runText(14, .semibold).foregroundStyle(tint)
                if gps == .connected || gps == .weak {
                    Image(systemName: gps == .connected ? "cellularbars" : "antenna.radiowaves.left.and.right.slash")
                        .font(.system(size: 14)).foregroundStyle(tint)
                }
            }
            .accessibilityIdentifier("run-gps-status")
        }
    }

    private var key: String {
        switch gps {
        case .connected: return "run_gps_connected"
        case .weak: return "run_gps_weak"
        case .off: return "run_gps_off"
        case .approx, .none: return "run_gps_approx"
        }
    }
}

// MARK: - 시트

/// R04 — 러닝을 마칠까요? 저장하고 마치기 · 계속 달리기 · 기록 없이 끝내기
struct RunFinishSheet: View {
    let time: String
    let km: String
    let onSave: () -> Void
    let onContinue: () -> Void
    let onDiscard: (() -> Void)?
    /// 번개러닝(안드로이드 `FinishSheetContent(title, note, saveLabel)`) — 함께 달리기 글
    var titleKey = "run_finish_title"
    var noteKey = "run_finish_note"
    var saveKey = "run_save_finish"

    var body: some View {
        RunSheetPanel(onClose: onContinue) {
            RunSheetText(L(titleKey), body: L("run_finish_body", time, km), note: L(noteKey))
            Spacer().frame(height: 20)
            PrimaryButton(title: L(saveKey), arrow: false, action: onSave).accessibilityIdentifier("run-end-save")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_continue"), action: onContinue).accessibilityIdentifier("run-end-continue")
            if let onDiscard {
                Button(action: onDiscard) {
                    Text(L("run_discard")).runText(15, .semibold).foregroundStyle(RunTone.dangerText).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .accessibilityIdentifier("run-end-discard")
            }
        }
        .fitSheet()
        .accessibilityIdentifier("run-end-dialog")
    }
}

/// R07 — 기록 없이 끝낼까요? 기록 없이 끝내기(빨강) · 취소
struct RunClassicDiscardSheet: View {
    let time: String
    let km: String
    let onDiscard: () -> Void
    let onCancel: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onCancel) {
            RunSheetText(L("run_discard_title"), body: L("run_discard_body", time, km))
            Spacer().frame(height: 20)
            Button(action: onDiscard) {
                Text(L("run_discard")).stepUpText(StepUpType.button).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                    .background(Capsule().fill(RunTone.dangerText))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("run-discard-confirm")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_cancel"), action: onCancel).accessibilityIdentifier("run-discard-back")
        }
        .fitSheet()
        .accessibilityIdentifier("run-discard-dialog")
    }
}

/// K05 — 코스에서 벗어났어요. 기록은 이어진다
struct RunCourseOffSheet: View {
    let onMap: () -> Void
    let onFree: () -> Void
    let onClose: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onClose) {
            Text("!").runText(26, .extraBold, height: 1.0).foregroundStyle(RunTone.cobaltText)
                .frame(width: 52, height: 52)
                .overlay(Circle().stroke(RunTone.cobaltText, lineWidth: 2))
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 12)
            RunSheetText(L("run_course_off_title"), note: L("run_course_off_body"))
            Spacer().frame(height: 20)
            PrimaryButton(title: L("run_course_full_map"), arrow: false, action: onMap).accessibilityIdentifier("run-course-off-map")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_course_to_free"), action: onFree).accessibilityIdentifier("run-course-off-free")
        }
        .fitSheet()
    }
}

/// K08 — 자유 러닝으로 바꿀까요? 코스 안내만 끈다
struct RunCourseFreeSheet: View {
    let onSwitch: () -> Void
    let onCancel: () -> Void

    var body: some View {
        RunSheetPanel(onClose: onCancel) {
            RunSheetText(L("run_course_free_title"), note: L("run_course_free_body"))
            Spacer().frame(height: 20)
            PrimaryButton(title: L("run_course_free_ok"), arrow: false, action: onSwitch).accessibilityIdentifier("run-course-free-ok")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("run_cancel"), action: onCancel).accessibilityIdentifier("run-course-free-cancel")
        }
        .fitSheet()
    }
}

/// K15 — 러닝이 끝나고 뜨는 코스 저장. 닫으면 녹화를 그만둔다 — 바깥을 눌러 닫히지 않고 아래 버튼은 "저장 안 함"
struct RunCourseSaveSheet: View {
    let track: [GeoPoint]
    let elapsedSec: Int64
    let onSave: (String, String, Bool) -> Void
    let onSkip: () -> Void
    @State private var name = ""
    @State private var area = ""
    @State private var share = true

    var body: some View {
        let km = RunCourseGeo.trackDistanceKm(track)
        RunSheetPanel(onClose: nil) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("run_course_save_title")).runText(24, .extraBold).foregroundStyle(RunTone.text)
                    Spacer().frame(height: 12)
                    CourseMapFrame(points: track).frame(height: 170)
                    Spacer().frame(height: 12)
                    RunStatRow(stats: [RunStat(label: L("run_label_distance"), value: String(format: "%.2f", km), unit: "km", tag: "course-save-km"),
                                       RunStat(label: L("run_label_time"), value: RunV3ResultUi.duration(elapsedSec))], valueSize: 32)
                    Spacer().frame(height: 12)
                    CourseTextField(text: $name, label: L("run_course_field_name"), tag: "course-save-name")
                    Spacer().frame(height: 10)
                    CourseTextField(text: $area, label: L("run_course_field_area"), tag: "course-save-area")
                    Spacer().frame(height: 12)
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("run_course_save_share")).runText(15, .bold).foregroundStyle(RunTone.text)
                            Text(L("run_course_save_share_desc")).runText(12).foregroundStyle(RunTone.label)
                        }
                        Spacer(minLength: 8)
                        Toggle("", isOn: $share).labelsHidden().tint(RunTone.cobalt).accessibilityIdentifier("course-save-share")
                    }
                }
            }
            .frame(maxHeight: 620)
            .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 16)
            PrimaryButton(title: L("run_course_save_do"),
                          state: name.trimmingCharacters(in: .whitespaces).isEmpty ? .disabled : .idle, arrow: false) {
                guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                onSave(name, area, share)
            }
            .accessibilityIdentifier("course-save-do")
            Spacer().frame(height: 10)
            SecondaryButton(title: L("course_save_skip"), action: onSkip).accessibilityIdentifier("course-save-skip")
        }
        .fitSheet()
        .interactiveDismissDisabled(true)
        .accessibilityIdentifier("course-save-sheet")
    }
}

// MARK: - 결과(안드로이드 `RunResultContent` — 코스 · 녹화 러닝)

/// 결과 화면 값(안드로이드 `RunResultUi` 의 else 갈래)
struct RunClassicResultUi: Equatable {
    var title: String
    var pill: String?
    var date: String?
    var heroAbove: String?
    var heroValue: String
    var heroLine: String?
    var time: String
    var pace: String
    var speed: String
    var message: String?
    var note: String?

    static func of(_ run: SavedRun) -> RunClassicResultUi {
        let km = run.distanceMeters / 1000
        let shownKm = max(km, RunDistance.liveKm(gpsKm: RunV3ResultUi.gpsKm(run) ?? 0, steps: run.countedSteps))
        let seconds = run.elapsedSec
        let pace = RunPace.secPerKm(seconds: seconds, meters: shownKm * 1000)
        let speed = RunPace.kmh(seconds: seconds, meters: shownKm * 1000)
        let done = run.courseName != nil
        return RunClassicResultUi(
            title: L("run_result_title"),
            pill: L("run_saved_pill"),
            date: run.startedAt > 0 ? RunDateText.text(run.startedAt, patternKey: "result_date_pattern") : nil,
            heroAbove: run.courseName,
            heroValue: String(format: "%.2f", shownKm),
            heroLine: done ? nil : L("runflow_free"),
            time: RunV3ResultUi.duration(seconds),
            pace: RunPace.text(secPerKm: pace),
            speed: speed.map { String(format: "%.1f", $0) } ?? "—",
            message: done ? L("run_result_course_done") : nil,
            note: (RunV3ResultUi.gpsKm(run) ?? 0) <= 0 && shownKm > 0 ? L("run_result_steps_basis") : nil
        )
    }
}

/// 코스 · 녹화 러닝 결과 — 녹화 러닝이면 위에 코스 저장(K15)
struct RunClassicResultView: View {
    @Environment(AppModel.self) private var model
    let run: SavedRun

    @State private var deleteSheet = false
    @State private var deleting = false
    @State private var deleteFailed = false
    @State private var shareOpen = false
    @State private var repairShoe: ServerSneaker?

    var body: some View {
        let shoe = model.shoes.sneakers.first { $0.id == run.sneakerId } ?? model.shoes.equipped
        let track = RunTrack.decode(run.track)
        RunClassicResultContent(
            ui: RunClassicResultUi.of(run),
            deleteFailed: deleteFailed,
            onBack: { model.run.dismissResult() },
            onDelete: { deleteSheet = true },
            onShare: { shareOpen = true },
            onRecords: openRecords,
            onHome: { model.run.dismissResult() },
            map: { track.count >= 2 ? AnyView(RunResultRouteMap(track: track)) : nil },
            cards: {
                if let shoe {
                    RunShoeCardV3(shoe: shoe, name: model.shoes.name(shoe), percent: nil,
                                  onRepair: shoe.durabilityNow < shoe.durabilityMax || run.shoeWornOut == true ? { repairShoe = shoe } : nil)
                }
                RunRewardCard(run: run).padding(16).runPanel()
            }
        )
        .sheet(isPresented: $deleteSheet) {
            RunDeleteSheet(subject: RunClassicText.minSec(run.elapsedSec), busy: deleting, onDelete: { delete() }, onCancel: { deleteSheet = false })
                .interactiveDismissDisabled(deleting)
        }
        .sheet(isPresented: $shareOpen) {
            RunShareSheet(run: run, shoe: shoe, shoeName: shoe.map { model.shoes.name($0) }, onDismiss: { shareOpen = false })
        }
        .sheet(item: $repairShoe) { shoe in
            ShoeRepairSheet(shoe: shoe).environment(model)
        }
        // 코스 만들기로 달린 러닝 — 방금 뛴 길을 코스로 저장(닫으면 녹화를 그만둔다)
        .sheet(isPresented: Binding(get: { saveShown }, set: { _ in })) {
            RunCourseSaveSheet(
                track: RunCourseGeo.simplify(track.map(\.geo)),
                elapsedSec: run.elapsedSec,
                onSave: { name, area, shared in
                    let points = track.map(\.geo)
                    Task { await model.run.courses.saveRecorded(name: name, area: area, track: points, shared: shared) }
                },
                onSkip: { model.run.courses.cancelRecording() }
            )
        }
    }

    private var saveShown: Bool {
        model.run.courses.recording && RunTrack.decode(run.track).count >= 2 && !deleteSheet
    }

    private func delete() {
        deleting = true
        let outcome = model.run.deleteRun(startedAt: run.startedAt)
        deleting = false
        deleteSheet = false
        switch outcome {
        case .deleted, .missing: model.run.dismissResult()
        case .uploading: deleteFailed = true
        }
    }

    private func openRecords() {
        model.run.dismissResult()
        LinkRouter.shared.open(.records)
    }
}

/// 결과 그림(안드로이드 `RunResultContent`) — 머리 ← · 삭제 → 제목 · 저장 알약 · 날짜 → 큰 거리 → 시간 · 페이스 · 속도 → 지도 → 카드 → 한 줄 → 공유 | 내 기록 · 처음 화면으로
struct RunClassicResultContent<Cards: View>: View {
    let ui: RunClassicResultUi
    var deleteFailed = false
    let onBack: () -> Void
    let onDelete: () -> Void
    let onShare: () -> Void
    let onRecords: () -> Void
    let onHome: () -> Void
    let map: () -> AnyView?
    @ViewBuilder let cards: () -> Cards

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(ui.title).runText(30, .extraBold, height: 1.25).tracking(-1.35).foregroundStyle(RunTone.text)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("run-result-title")
                    if ui.pill != nil || ui.date != nil {
                        HStack(spacing: 12) {
                            if let pill = ui.pill { RunClassicPill(text: pill, kind: .saved).accessibilityIdentifier("run-result-saved") }
                            if let date = ui.date { Text(date).runText(14, .medium).foregroundStyle(RunTone.label) }
                        }
                        .padding(.top, 8)
                    }
                    Spacer().frame(height: 10)
                    if let above = ui.heroAbove {
                        Text(above).font(StepUpFont.sans(17, .bold).italic()).foregroundStyle(RunTone.text)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("run-result-note")
                    }
                    RunBigNumber(value: ui.heroValue, unit: "km", size: 92, unitSize: 40, color: RunTone.text, unitColor: RunTone.text)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("run-result-distance")
                    if let line = ui.heroLine {
                        Text(line).font(StepUpFont.sans(18, .bold).italic()).foregroundStyle(RunTone.text)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("run-result-mode")
                    }
                    Spacer().frame(height: 12)
                    RunStatRow(stats: [RunStat(label: L("run_label_time"), value: ui.time, tag: "run-result-time"),
                                       RunStat(label: L("run_label_pace"), value: ui.pace, unit: "/km", tag: "run-result-pace"),
                                       RunStat(label: L("run_label_speed"), value: ui.speed, unit: "km/h", tag: "run-result-speed")],
                               framed: true, valueSize: 26)
                    Spacer().frame(height: 12)
                    mapFrame
                    if let note = ui.note {
                        Text(note).runText(13).foregroundStyle(RunTone.label).padding(.bottom, 10)
                    }
                    if deleteFailed {
                        RunNotice(title: L("run_delete_failed"), kind: .error).padding(.bottom, 10)
                    }
                    VStack(spacing: 10) { cards() }
                    if let message = ui.message {
                        Text(message).runText(17, .bold).foregroundStyle(RunTone.text).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, 12)
                            .accessibilityIdentifier("run-result-message")
                    }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, RunTone.gutter)
            }
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    tile(L("run_share"), "square.and.arrow.up", onShare, "run-result-share")
                    tile(L("run_records_short"), "chart.bar", onRecords, "run-result-records")
                }
                PrimaryButton(title: L("run_go_home"), arrow: false, action: onHome).accessibilityIdentifier("run-result-done")
            }
            .padding(.horizontal, RunTone.gutter)
            .padding(.top, 10).padding(.bottom, 12)
        }
        .background(RunTone.screen.ignoresSafeArea())
        .accessibilityIdentifier("run-result")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("cd_back"))
            Spacer(minLength: 0)
            Button(action: onDelete) {
                HStack(spacing: 4) {
                    Image(systemName: "trash").font(.system(size: 16))
                    Text(L("run_delete")).runText(15, .semibold)
                }
                .foregroundStyle(RunTone.dangerText)
                .padding(.horizontal, 12).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("run-result-delete")
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var mapFrame: some View {
        if let content = map() {
            content
                .frame(height: 184)
                .background(StepUpColors.mapBackground)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .padding(.bottom, 10)
        }
    }

    private func tile(_ title: String, _ icon: String, _ action: @escaping () -> Void, _ tag: String) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                Text(title).runText(14, .semibold).lineLimit(1)
            }
            .foregroundStyle(RunTone.text)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: RunTone.cardRadius).fill(RunTone.secondaryFace))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier(tag)
    }
}
