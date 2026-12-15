import SwiftUI

// 번개러닝 대기실(안드로이드 `community/FlashLobbyV3.kt`, 2026-12-01 flash-02 · flash-03) — 늘 랜선, 각자 있는 곳에서 같은 시각에.
// 머리(← · ⚡ 번개러닝 / ○○님의 방 · 공유) · 전국 지도(내 자리와 고른 거리) · 파란 남은 시간 카드 · 3분 줄 · 스댕이 트랙(거리 배번) · 준비 마감 막대 · 주 버튼.

/// 고를 수 있는 거리(km — 서버 party_goal_set 과 같다)
let flashGoalKmsV3 = [3, 5, 7, 10]
/// 번개 방을 연 뒤 이만큼 지나면 모두 준비했을 때 바로 출발(서버 0136 flash_early_start_sec)
let flashEarlyStartMsV3: Int64 = 180_000
/// 준비 마감 창(안드로이드 `READY_WINDOW_MS`)

private let flashKoreaFocus: [GeoPoint] = [GeoPoint(lat: 34.6, lng: 126.3), GeoPoint(lat: 38.0, lng: 129.4)]
private let flashReadyGreen = tvHex(0xFF22B45A)

/// 대기실 한 사람(지도에 그릴 것)
struct FlashLobbyPersonV3: Equatable, Identifiable {
    let id: String
    let name: String
    let ready: Bool
    let me: Bool
    let goalKm: Int?
    let point: GeoPoint?
}

/// 주 버튼 모양(안드로이드 when 갈래)
enum FlashLobbyButtonV3: Equatable {
    /// pickKmFirst — 거리를 고르기 전에는 준비하지 못한다(안드로이드 2026-12-09 "km 안 정하고도 준비 완료가 된다")
    case none, ready, pickKmFirst, start(alone: Bool, readyCount: Int), readyDone, waiting
}

/// 대기실 한 화면 — 상태 없이 그린다(캡처도 이것을 그린다)
struct FlashLobbyV3Content: View {
    let hostName: String
    let people: [FlashLobbyPersonV3]
    /// 출발까지 남은 시간(서버 시계) — nil 이면 정한 시각 없음
    let leftMs: Int64?
    let planMs: Int64
    let fraction: Double
    let readyCount: Int
    let partySize: Int
    let myGoal: Int?
    let canAct: Bool
    /// 3분 줄 — nil 이면 숨김, true 면 혼자
    let earlySolo: Bool?
    let button: FlashLobbyButtonV3
    let problem: String?
    let kicked: Bool
    var onBack: () -> Void = {}
    var onShare: (() -> Void)? = nil
    var onReady: () -> Void = {}
    var onCancelReady: () -> Void = {}
    var onStart: () -> Void = {}
    var onGoal: (Int) -> Void = { _ in }
    var onOtherFlashes: () -> Void = {}
    /// 머리의 "나가기" — 물은 뒤 방에서 나오고 번개 참여도 취소한다. nil 이면 두지 않는다
    var onExit: (() -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                FlashLobbyHeaderV3(hostName: hostName, onBack: onBack, onShare: onShare, onExit: canAct ? onExit : nil)
                VStack(spacing: 14) {
                    if let problem {
                        Text(L(problem)).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.live)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    FlashLobbyMapV3(people: people).frame(maxWidth: .infinity, minHeight: 180, maxHeight: .infinity)
                    FlashCountdownCardV3(leftMs: leftMs, planMs: planMs, fraction: fraction, readyIds: people.filter(\.ready).map(\.id),
                                         readyCount: readyCount, partySize: partySize)
                    if let earlySolo {
                        Text(L(earlySolo ? "tb2_flash_solo_soon" : "tb2_flash_early_soon"))
                            .stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("flash-lobby-early")
                    }
                    FlashTrackSceneV3(goal: myGoal, enabled: canAct, onGoal: onGoal)
                }
                .padding(.horizontal, StepUpMetrics.gutter)
                // 준비 마감 막대(0132 — 3분)는 뺐다(안드로이드 2026-12-09 — 준비 전후로 버튼이 위아래로 오갔다)
                buttonView
                    .padding(.horizontal, StepUpMetrics.gutter)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
            }
            if kicked { FlashKickedOverlayV3(onOther: onOtherFlashes) }
        }
        .background(StepUpColors.background)
        .accessibilityIdentifier("party-lobby")
    }

    @ViewBuilder private var buttonView: some View {
        switch button {
        case .none: EmptyView()
        case .ready: PrimaryButton(title: L("tv3_ready"), action: onReady).accessibilityIdentifier("party-ready")
        case .pickKmFirst:
            PrimaryButton(title: L("flash_pick_km_first"), state: .disabled, action: {}).accessibilityIdentifier("party-ready")
        case .start(let alone, let count):
            PrimaryButton(title: alone ? L("run_cr_start_alone") : L("run_cr_start_n", count), action: onStart)
        case .readyDone:
            // 준비한 뒤 — 다시 누르면 준비를 푼다(안드로이드 ButtonState.Done)
            PrimaryButton(title: L("tv3_ready"), arrow: false, systemImage: "checkmark", action: onCancelReady)
        case .waiting:
            PrimaryButton(title: L("run_cr_waiting_start"), state: .disabled, action: {})
                .overlay(Color.clear.contentShape(Capsule()).onTapGesture(perform: onCancelReady))
        }
    }
}

/// 머리 — 뒤로 · "⚡ 번개러닝 / ○○님의 방" · 나가기 · 공유
private struct FlashLobbyHeaderV3: View {
    let hostName: String
    let onBack: () -> Void
    let onShare: (() -> Void)?
    var onExit: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            circle("arrow.left", L("cd_back"), onBack)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(tvHex(0xFFFFB020))
                    Text(L("tv3_flash_label")).stepUpText(StepUpType.caption.copy(size: 14, weight: .bold))
                        .foregroundStyle(StepUpColors.accentText)
                }
                Text(hostName.isEmpty ? L("tv3_flash_label") : L("tv3_room_title", hostName))
                    .stepUpText(StepUpType.section.copy(size: 22)).foregroundStyle(StepUpColors.label).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onExit {
                // 나가기 — 글자 알약(뒤로 가기 화살표만으로는 나가는 줄 몰랐다, 안드로이드 2026-12-09)
                Button(action: onExit) {
                    Text(L("flash_exit")).stepUpText(StepUpType.rowTitle.copy(size: 15)).foregroundStyle(StepUpColors.secondaryLabel)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(StepUpColors.fill))
                        .tvRim(Capsule(), .control)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("party-exit")
            }
            if let onShare { circle("square.and.arrow.up", L("flash_invite"), onShare) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 72)
    }

    private func circle(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(StepUpColors.label)
                .frame(width: 52, height: 52)
                .background(Circle().fill(StepUpColors.fill))
                .tvRim(Circle(), .control)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 전국 지도 — 내 자리 · 고른 거리. 자리를 모르는 사람은 그리지 않는다
private struct FlashLobbyMapV3: View {
    let people: [FlashLobbyPersonV3]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        CrewV3MapBox(center: nil, focus: flashKoreaFocus, edge: 12,
                     projected: { projection in AnyView(pins(projection)) }) { EmptyView() }
            .background(StepUpColors.mapBackground)
            .clipShape(shape)
            .tvRim(shape, .surface)
            .accessibilityLabel(L("tv3_map_cd"))
            .accessibilityIdentifier("flash-lobby-map")
    }

    /// 같은 칸에 있는 사람은 조금씩 비켜 — 얼굴을 모두 그린 뒤 이름표
    private func placed(_ projection: CrewMapProjection) -> [(FlashLobbyPersonV3, CGPoint)] {
        var seen: [String: Int] = [:]
        return people.compactMap { person in
            guard let point = person.point else { return nil }
            let key = String(format: "%.2f,%.2f", point.lat, point.lng)
            let n = seen[key, default: 0]
            seen[key] = n + 1
            let at = projection.screen(point)
            return (person, CGPoint(x: at.x + CGFloat(n) * 18, y: at.y + CGFloat(n) * 10))
        }
    }

    private func pins(_ projection: CrewMapProjection) -> some View {
        let list = placed(projection)
        let dark = scheme == .dark
        return ZStack(alignment: .topLeading) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, item in
                face(item.0).position(item.1)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { _, item in
                tag(item.0, dark: dark).position(x: item.1.x, y: item.1.y + 19 + 7 + 11)
            }
        }
        .frame(width: projection.size.width, height: projection.size.height, alignment: .topLeading)
    }

    private func face(_ person: FlashLobbyPersonV3) -> some View {
        let ring: Color = person.me ? StepUpColors.primary : (person.ready ? flashReadyGreen : .white)
        return ZStack {
            Circle().fill(Color.black.opacity(0.18)).frame(width: 44, height: 44).offset(y: 2)
            Circle().fill(ring).frame(width: 44, height: 44)
            Circle().fill(faceColor(person.id)).frame(width: 38, height: 38)
            Circle().fill(Color.white).frame(width: 12, height: 12).offset(y: -4)
            HalfDisc().fill(Color.white).frame(width: 22, height: 9.5).offset(y: 8.55)
        }
        .frame(width: 44, height: 44)
    }

    @ViewBuilder private func tag(_ person: FlashLobbyPersonV3, dark: Bool) -> some View {
        let name = person.me ? L("tv3_me") : person.name
        let text = (person.goalKm.map { "\(name) \($0)km" } ?? name).trimmingCharacters(in: .whitespaces)
        if !text.isEmpty {
            let green: Color = dark ? tvHex(0xFF7BE3A0) : tvHex(0xFF167A3C)
            Text(text).font(StepUpFont.sans(13, .bold))
                .foregroundStyle(person.ready && !person.me ? green : StepUpColors.label)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(dark ? tvHex(0xE6101828) : tvHex(0xF2FFFFFF)))
                .fixedSize()
        }
    }
}

/// 위가 둥근 반타원(어깨 — 안드로이드 drawArc 180° ~ 360°)
private struct HalfDisc: Shape {
    func path(in rect: CGRect) -> Path {
        let k: CGFloat = 0.552
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.maxY - rect.height * k),
                      control2: CGPoint(x: rect.midX - rect.width / 2 * k, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control1: CGPoint(x: rect.midX + rect.width / 2 * k, y: rect.minY),
                      control2: CGPoint(x: rect.maxX, y: rect.maxY - rect.height * k))
        path.closeSubpath()
        return path
    }
}

/// 파란 남은 시간 카드 — "07:42 뒤 출발" · 막대 · 준비한 사람 얼굴 · "3/6 준비 완료"
private struct FlashCountdownCardV3: View {
    let leftMs: Int64?
    let planMs: Int64
    let fraction: Double
    let readyIds: [String]
    let readyCount: Int
    let partySize: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                leftText.frame(maxWidth: .infinity, alignment: .leading)
                FaceStack(keys: readyIds, size: 30, max: 3, ring: StepUpColors.primary)
            }
            HStack(spacing: 0) {
                GeometryReader { geo in
                    if planMs > 0 {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.3)).frame(width: geo.size.width * 0.9)
                            Capsule().fill(Color.white).frame(width: geo.size.width * 0.9 * min(1, max(0, fraction)))
                        }
                        .frame(height: 7)
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(height: 28)
                Text(L("tv3_ready_count", readyCount, max(partySize, readyCount)))
                    .stepUpText(StepUpType.smallButton.copy(size: 14)).foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.18)))
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background(shape.fill(StepUpColors.primary))
        .overlay(StripesV3().clipShape(shape))
        .stepUpRim(shape, .primary)
        .accessibilityIdentifier("flash-lobby-countdown")
    }

    @ViewBuilder private var leftText: some View {
        if let leftMs, leftMs > 0, let clock = clockLeft(leftMs) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(clock).stepUpText(StepUpType.numberPoster.copy(size: 58)).foregroundStyle(.white).lineLimit(1)
                Text(L("tv3_to_go")).stepUpText(StepUpType.rowTitle.copy(size: 18)).foregroundStyle(.white).lineLimit(1).fixedSize()
            }
        } else if let leftMs, leftMs > 0 {
            Text(TogetherTime.startLine(meetAt: planMs, now: RunController.nowMs()))
                .stepUpText(StepUpType.section.copy(size: 26)).foregroundStyle(.white).lineLimit(1)
        } else if planMs > 0 {
            Text(L("tv3_starting_now")).stepUpText(StepUpType.section.copy(size: 26)).foregroundStyle(.white).lineLimit(1)
        }
    }
}

/// 빗금(흰 6%)
private struct StripesV3: View {
    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 30
            var x = -size.height
            while x < size.width + size.height {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height * 0.6, y: 0))
                context.stroke(path, with: .color(.white.opacity(0.06)), lineWidth: 11)
                x += gap
            }
        }
        .allowsHitTesting(false)
    }
}

/// 스댕이 트랙 — 그림 위 스댕이 얼굴 · 말풍선, 아래 거리 배번 넷(안드로이드 `FlashTrackScene`)
private struct FlashTrackSceneV3: View {
    let goal: Int?
    let enabled: Bool
    let onGoal: (Int) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        let dark = scheme == .dark
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                PupCrop(name: dark ? "home_pup_night" : "home_pup_track",
                        src: dark ? CGRect(x: 266, y: 675, width: 409, height: 409) : CGRect(x: 266, y: 653, width: 409, height: 409))
                    .clipShape(Circle()).padding(3).background(Circle().fill(Color.white))
                    .frame(width: 70, height: 70)
                Text(goal.map { L("tv3_going", $0) } ?? L("tv3_pick_km"))
                    .stepUpText(StepUpType.rowTitle.copy(size: 17)).foregroundStyle(tvHex(0xFF1C3FAF)).lineLimit(1)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(Capsule().fill(Color.white))
            }
            .frame(maxWidth: .infinity)
            Spacer().frame(height: 14)
            HStack(spacing: 10) {
                ForEach(flashGoalKmsV3, id: \.self) { km in
                    GoalBibV3(km: km, picked: goal == km, enabled: enabled) { onGoal(km) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .background { backdrop(dark: dark) }
        .background(StepUpColors.card)
        .clipShape(shape)
        .tvRim(shape, .surface)
        .accessibilityIdentifier("flash-lobby-track")
    }

    /// 같은 그림의 트랙(낮 — 아래에 맞춰 1.3배) · 밤하늘(밤 — 위 쪽)
    private func backdrop(dark: Bool) -> some View {
        GeometryReader { geo in
            let grow: CGFloat = dark ? 1 : 1.3
            let fitW: CGFloat = max(geo.size.width, geo.size.height * 941 / 1672) * grow
            let fitH: CGFloat = fitW * 1672 / 941
            let y: CGFloat = dark ? (geo.size.height - fitH) * 0.11 : geo.size.height - fitH
            Image(uiImage: BundleImage.named(dark ? "home_pup_night" : "home_pup_track") ?? UIImage())
                .resizable()
                .frame(width: fitW, height: fitH)
                .offset(x: (geo.size.width - fitW) / 2, y: y)
        }
        .clipped()
    }
}

/// 배번 한 장 — 위 두 핀 구멍 · 큰 숫자 · km, 고르면 파란 면 · 아래 두꺼운 그림자
private struct GoalBibV3: View {
    let km: Int
    let picked: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        let face: Color = picked ? StepUpColors.primary : .white
        let edge: Color = picked ? tvHex(0xFF1C3FAF) : tvHex(0xFFCBD3E1)
        let ink: Color = picked ? .white : tvHex(0xFF10192C)
        let hole: Color = picked ? Color.white.opacity(0.6) : tvHex(0xFFB7C0CE)
        let shape = RoundedRectangle(cornerRadius: 14)
        Button(action: action) {
            VStack(spacing: 0) {
                Text("\(km)").stepUpText(StepUpType.numberRow.copy(size: 30)).foregroundStyle(ink)
                Text(L("tv3_km")).stepUpText(StepUpType.caption.copy(size: 13, weight: .semibold)).foregroundStyle(ink.opacity(0.8))
            }
            .padding(.top, 8).padding(.bottom, 4)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(shape.fill(face))
            .overlay(alignment: .topLeading) { Circle().fill(hole).frame(width: 5, height: 5).padding(7) }
            .overlay(alignment: .topTrailing) { Circle().fill(hole).frame(width: 5, height: 5).padding(7) }
            .padding(.bottom, 4)
            .background(shape.fill(edge))
            .clipShape(shape)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .accessibilityLabel("\(km)\(L("tv3_km"))")
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// 준비 마감으로 방에서 빠졌다(flash-03) — 가운데 창: 잠든 스댕이 · "방에서 나왔어요" · 한 줄 · "다른 번개러닝 보기"
struct FlashKickedOverlayV3: View {
    let onOther: () -> Void

    var body: some View {
        ZStack {
            tvHex(0x8C0A1020).ignoresSafeArea().onTapGesture {}
            VStack(spacing: 0) {
                PupCrop(name: "pup_soon_cushion", src: CGRect(x: 619, y: 0, width: 360, height: 360))
                    .background(tvHex(0xFFFCE9D8))
                    .clipShape(Circle()).padding(5).background(Circle().fill(Color.white))
                    .frame(width: 132, height: 132)
                Spacer().frame(height: 18)
                Text(L("tv3_kicked_title")).stepUpText(StepUpType.section.copy(size: 23)).foregroundStyle(StepUpColors.label)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 8)
                Text(L("tv3_kicked_body")).stepUpText(StepUpType.body.copy(size: 15)).foregroundStyle(StepUpColors.secondaryLabel)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 22)
                PrimaryButton(title: L("tv3_kicked_other"), arrow: false, action: onOther)
            }
            .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 22)
            .frame(maxWidth: 400)
            .background(RoundedRectangle(cornerRadius: 30).fill(StepUpColors.card))
            .tvRim(RoundedRectangle(cornerRadius: 30), .surface)
            .padding(.horizontal, 24)
        }
        .accessibilityIdentifier("flash-kicked")
    }
}

// MARK: - 서버 값을 붙인 번개 대기실

/// [PartyStore] 의 지금 번개 대기실을 그린다
struct FlashLobbyV3Screen: View {
    @Environment(AppModel.self) private var model
    @State private var locator = StoryLocator()
    @State private var confirmLeave = false
    @State private var confirmExit = false

    private var party: PartyStore { model.together }

    var body: some View {
        let state = party.state
        let me = state?.me
        let lobby = state == nil || state?.status == "LOBBY"
        let canAct = lobby && party.inRoom && !party.offline
        let serverNow = party.now + party.offset
        let plan = state?.planAt.flatMap(ServerTime.ms) ?? 0
        let opened = state?.createdAt.flatMap(ServerTime.ms) ?? 0
        let openedForBar: Int64 = (opened > 0 && opened < plan) ? opened : plan - 10 * 60_000
        let fraction: Double = (plan > 0 && plan > openedForBar) ? Double(serverNow - openedForBar) / Double(plan - openedForBar) : 0
        let size = max(1, state?.people.count ?? 1)
        let auto = state?.isAuto ?? false
        let showEarly = lobby && auto && (state?.crewId == nil) && opened > 0 && serverNow - opened < flashEarlyStartMsV3
        FlashLobbyV3Content(
            hostName: state?.people.first(where: \.host)?.name ?? "",
            people: people(state),
            leftMs: plan > 0 ? plan - serverNow : nil, planMs: plan, fraction: fraction,
            readyCount: state?.readyCount ?? 0, partySize: size, myGoal: me?.goalKm, canAct: canAct,
            earlySolo: showEarly ? size <= 1 : nil,
            button: buttonKind(canAct: canAct, me: me, state: state, auto: auto, size: size),
            problem: party.offline ? "crew5_lobby_offline" : nil, kicked: false,
            onBack: { confirmLeave = true }, onShare: nil,
            onReady: { Task { await party.setReady(true) } }, onCancelReady: { Task { await party.setReady(false) } },
            onStart: { Task { await party.hostStart() } }, onGoal: { km in Task { await party.setGoal(km) } },
            onExit: { confirmExit = true })
        .onAppear { locator.start() }
        .confirmationDialog(L("crew3_leave_title"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L("crew3_leave"), role: .destructive) { Task { await party.leave() } }
            Button(L("crew3_stay"), role: .cancel) {}
        }
        // 나가기(안드로이드 2026-12-09 사용자 "번개러닝 나가기 되어야 함") — 묻고, 방에서 나오며 번개 참여도 취소한다.
        // 내가 연 번개는 글이 남는다(번개 취소는 글의 ⋯)
        .confirmationDialog(L("flash_exit_title"), isPresented: $confirmExit, titleVisibility: .visible) {
            Button(L("flash_exit"), role: .destructive) { Task { await party.exitFlash() } }
            Button(L("common_cancel"), role: .cancel) {}
        } message: {
            Text(L(party.flashMine ? "flash_exit_body_mine" : "flash_exit_body"))
        }
    }

    private func people(_ state: PartyStateRow?) -> [FlashLobbyPersonV3] {
        (state?.people ?? []).map(person)
    }

    private func person(_ m: PartyMemberRow) -> FlashLobbyPersonV3 {
        var point: GeoPoint?
        if let lat = m.lat, let lng = m.lng { point = GeoPoint(lat: lat, lng: lng) } else if m.me { point = locator.here }
        return FlashLobbyPersonV3(id: m.userId, name: m.name ?? "", ready: m.isReady, me: m.me, goalKm: m.goalKm, point: point)
    }

    private func buttonKind(canAct: Bool, me: PartyMemberRow?, state: PartyStateRow?, auto: Bool, size: Int) -> FlashLobbyButtonV3 {
        guard canAct else { return .none }
        if me?.isReady != true { return me?.goalKm == nil ? .pickKmFirst : .ready }
        if !auto && state?.iAmHost == true { return .start(alone: size <= 1, readyCount: state?.readyCount ?? 0) }
        return auto ? .readyDone : .waiting
    }
}
