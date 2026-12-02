import MapKit
import SwiftUI

// 동네 이야기의 공통 조각 — 안드로이드 `stories/StoryParts.kt` 의 같은 이름 · 같은 값(runTone → RunTone, cyan = cobaltText).

enum StoryButtonStyle { case primary, secondary, danger }

/// 버튼(안드로이드 `StoryButton`) — 주 = 파란 알약 + 원 화살표, 보조 = 회색 알약, [compact] 는 입력 줄 옆 좁은 버튼
struct StoryButton: View {
    let title: String
    var style: StoryButtonStyle = .primary
    var enabled = true
    var busy = false
    var compact = false
    let action: () -> Void

    var body: some View {
        if compact {
            StoryCompactButton(title: title, enabled: enabled, busy: busy, action: action)
        } else {
            switch style {
            case .primary:
                PrimaryButton(title: title, state: busy ? .loading : (enabled ? .idle : .disabled), action: action)
            case .secondary:
                if busy {
                    ProgressView().frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .background(Capsule().fill(StepUpColors.fill))
                } else {
                    SecondaryButton(title: title, enabled: enabled, action: action)
                }
            case .danger:
                Button(action: action) {
                    Text(title).stepUpText(StepUpType.button).foregroundStyle(StepUpColors.live)
                        .frame(maxWidth: .infinity, minHeight: StepUpMetrics.buttonHeight)
                        .background(Capsule().fill(StepUpColors.fill))
                }
                .buttonStyle(PressScale())
                .disabled(!enabled || busy)
            }
        }
    }
}

/// 입력 줄 옆 "등록" — 켜지면 파란 면 · 흰 글자, 꺼지면 흐린 면
private struct StoryCompactButton: View {
    let title: String
    let enabled: Bool
    let busy: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let active = enabled && !busy
        let face: Color = active ? RunTone.cobalt : RunTone.disabledFace.opacity(scheme == .dark ? 0.55 : 1)
        Button(action: action) {
            ZStack {
                if busy { ProgressView() } else {
                    Text(title).runText(17, .bold).foregroundStyle(active ? Color.white : RunTone.disabledInk).lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .frame(minWidth: 72, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16).fill(face))
        }
        .buttonStyle(.plain)
        .disabled(!active)
        .accessibilityLabel(title)
    }
}

/// 글자 버튼(안드로이드 `StoryTextButton`)
struct StoryTextButton: View {
    let title: String
    var color: Color = RunTone.label
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).runText(16, .semibold).foregroundStyle(color).multilineTextAlignment(.center)
                .padding(.horizontal, 12).frame(minHeight: 48)
        }
        .buttonStyle(.plain)
    }
}

/// 글자 링크 "지역 변경 >"(안드로이드 `StoryLink`)
struct StoryLink: View {
    let title: String
    var color: Color = RunTone.cobaltText
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).runText(16, .bold).lineLimit(1)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)) }
            }
            .foregroundStyle(color)
            .padding(.horizontal, 4)
            .frame(minHeight: 48)
        }
        .buttonStyle(.plain)
    }
}

/// 안쪽 화면 머리 — "← 제목" · 오른쪽 행동 하나(안드로이드 `StoryHeader`)
struct StoryHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left").font(.system(size: 22, weight: .semibold)).foregroundStyle(RunTone.text)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L("cd_back"))
            .accessibilityIdentifier("story-back")
            Text(title).runText(20, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailing
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 56)
    }
}

extension StoryHeader where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack) { EmptyView() }
    }
}

/// 아래에서 올라오는 시트의 면(안드로이드 `StorySheet`) — 제목 25 · 손잡이 · 닫기. `.sheet` 안에서 `.fitSheet()` 와 함께
struct StorySheet<Content: View>: View {
    let title: String?
    var centered = false
    var dismissible = true
    let onDismiss: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        RunSheetPanel(onClose: dismissible ? onDismiss : nil, closeTag: "story-sheet-close") {
            VStack(alignment: centered ? .center : .leading, spacing: 0) {
                if let title {
                    Text(title).runText(25, .extraBold, height: 1.3).foregroundStyle(RunTone.text)
                        .multilineTextAlignment(centered ? .center : .leading)
                        .padding(.trailing, centered ? 0 : 44)
                        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                        .accessibilityAddTraits(.isHeader)
                    Spacer().frame(height: 8)
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        }
        .fitSheet()
        .interactiveDismissDisabled(!dismissible)
    }
}

/// 이름 첫 글자 원(안드로이드 `StoryAvatar`)
struct StoryAvatar: View {
    let name: String
    var size: CGFloat = 30
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let initial = name.trimmingCharacters(in: .whitespaces).first.map { String($0) } ?? "?"
        let dark = scheme == .dark
        Circle().fill(dark ? tvHex(0xFF0E3468) : RunTone.secondaryFace)
            .frame(width: size, height: size)
            .overlay(Text(initial).runText(size * 0.4, .bold, height: 1.1).foregroundStyle(dark ? tvHex(0xFFBFD6FF) : RunTone.cobaltText))
    }
}

/// 줄 사이 — 왼쪽 16 들인 0.5 선
struct StoryDivider: View {
    var body: some View {
        Rectangle().fill(RunTone.divider).frame(height: 0.5).padding(.leading, 16)
    }
}

/// 하나 고르는 줄 — 범위 · 신고 사유(안드로이드 `StoryRadioRow`)
struct StoryRadioRow: View {
    let label: String
    var hint: String?
    let selected: Bool
    var large = false
    var leading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if leading { mark; Spacer().frame(width: 16) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(label).runText(large ? 22 : 17, large ? .extraBold : .semibold).foregroundStyle(RunTone.text)
                    if let hint { Text(hint).runText(15, .medium).foregroundStyle(RunTone.label) }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !leading { mark }
            }
            .frame(minHeight: large ? 72 : 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    private var mark: some View {
        ZStack {
            if selected {
                Circle().fill(RunTone.cobalt)
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            } else {
                Circle().stroke(RunTone.label.opacity(0.8), lineWidth: 2)
            }
        }
        .frame(width: 28, height: 28)
    }
}

/// 짧은 안내 띠(안드로이드 `StoryToast`) — 확인 · 실패, 오른쪽 글자 버튼
struct StoryToast: View {
    let text: String
    var action: String?
    var error = false
    var onAction: () -> Void = {}

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        HStack(spacing: 10) {
            Image(systemName: error ? "exclamationmark.circle" : "checkmark").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(error ? RunTone.errorIcon : RunTone.cobaltText)
                .frame(width: 20, height: 20)
            Text(text).runText(15, .semibold).foregroundStyle(RunTone.text)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            if let action { StoryTextButton(title: action, color: RunTone.cobaltText, action: onAction) }
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(minHeight: 52)
        .background(shape.fill(RunTone.sheet))
        .overlay(shape.stroke(error ? RunTone.errorIcon.opacity(0.5) : RunTone.panelEdge, lineWidth: 1))
        .accessibilityIdentifier("story-toast")
    }
}

/// 본문 안 한 줄 안내(좋아요 실패)
struct StoryInlineNotice: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 17)).foregroundStyle(RunTone.cobaltText)
            Text(text).runText(14, .semibold).foregroundStyle(RunTone.cobaltText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 검색 칸(안드로이드 `StorySearchField`) — 돋보기 · 입력 · 지우기
struct StorySearchField: View {
    @Binding var text: String
    let placeholder: String
    var autoFocus = false
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 20)).foregroundStyle(RunTone.label)
            ZStack(alignment: .leading) {
                if text.isEmpty { Text(placeholder).runText(17, .medium).foregroundStyle(RunTone.muted).lineLimit(1) }
                TextField("", text: Binding(get: { text }, set: { text = String($0.prefix(60)) }))
                    .runText(18, .bold)
                    .foregroundStyle(RunTone.text)
                    .tint(RunTone.cobaltText)
                    .focused($focused)
                    .submitLabel(.search)
            }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(RunTone.label)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel(L("story_place_clear"))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 60)
        .background(shape.fill(RunTone.panel))
        .overlay(shape.stroke(focused ? RunTone.cobaltText : RunTone.panelEdge, lineWidth: focused ? 1.5 : 1))
        .onAppear { if autoFocus { focused = true } }
    }
}

/// 장소 한 줄(안드로이드 `StoryPlaceRow`) — 핀 · 이름 · 주소, 오른쪽 거리(모르면 화살표)
struct StoryPlaceRow: View {
    let place: StoryPlace
    let distance: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: "mappin.and.ellipse").font(.system(size: 22)).foregroundStyle(RunTone.cobaltText).frame(width: 28)
                Spacer().frame(width: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text(place.name).runText(19, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                    if !place.address.isEmpty { Text(place.address).runText(15, .medium).foregroundStyle(RunTone.label).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                if distance.isEmpty {
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(RunTone.label)
                } else {
                    Text(distance).runText(16, .bold).foregroundStyle(RunTone.label)
                }
            }
            .padding(.vertical, 12)
            .frame(minHeight: 76)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("story-place-row")
    }
}

/// 장소 칸(시트 안 — 안드로이드 `StoryPlaceCardRow`)
struct StoryPlaceCardRow: View {
    let place: StoryPlace
    let distance: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        let sub = [place.address, distance].filter { !$0.isEmpty }.joined(separator: ", ")
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: "mappin.and.ellipse").font(.system(size: 22)).foregroundStyle(RunTone.cobaltText).frame(width: 28)
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text(place.name).runText(17, .extraBold).foregroundStyle(RunTone.text).lineLimit(1)
                    if !sub.isEmpty { Text(sub).runText(14, .medium).foregroundStyle(RunTone.label).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if chosen {
                    Circle().fill(RunTone.cobaltText).frame(width: 30, height: 30)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(RunTone.screen))
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(RunTone.label)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 68)
            .background(shape.fill(RunTone.panel))
            .overlay(shape.stroke(chosen ? RunTone.cobaltText : RunTone.panelEdge, lineWidth: chosen ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("story-place-row")
    }
}

/// 코스 그림 — 저장된 좌표를 지도 위에. 두 점 미만이면 빈 면(가짜 코스를 그리지 않는다)
struct StoryRouteThumb: View {
    let route: [GeoPoint]
    var radius: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        ZStack {
            RunTone.track
            if route.count >= 2 {
                StepUpTileMap(focus: route, content: TileMapContent(route: route, routeColor: UIColor(RunTone.cobaltText)))
                    .allowsHitTesting(false)
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
    }
}

/// 장소 지도 썸네일(안드로이드 `StoryPlaceThumb` — 이름 없이)
struct StoryPlaceThumb: View {
    let place: StoryPlace
    var showPin = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        StepUpTileMap(focus: [place.point])
            .allowsHitTesting(false)
            .background(RunTone.inset)
            .overlay {
                if showPin {
                    Image(systemName: "mappin.circle.fill").font(.system(size: 24)).foregroundStyle(RunTone.cobaltText)
                }
            }
            .clipShape(shape)
            .overlay(shape.stroke(RunTone.panelEdge, lineWidth: 1))
    }
}

/// 글쓴이 이름 — 내 글이면 "나"
func storyAuthor(_ post: PostRow) -> String {
    post.isMine ? L("story_me") : (post.authorName.isEmpty ? L("story_runner") : post.authorName)
}

/// "내 위치에서 300m" · "선택한 지역에서 300m" — 기준점이 없으면 빈 글
func storyDistanceFrom(_ origin: StoryOrigin?, _ point: GeoPoint) -> String {
    guard let origin else { return "" }
    let text = formatStoryDistance(haversineMeters(origin.point, point))
    guard !text.isEmpty else { return "" }
    return L(origin.manual ? "story_distance_from_region" : "story_distance_from_me", text)
}

func storyDistance(_ meters: Double?) -> String { meters.map(formatStoryDistance) ?? "" }

/// 글을 보는 기준점 — 고른 지역 또는 내 위치(안드로이드 `StoryOrigin`)
struct StoryOrigin: Equatable {
    let point: GeoPoint
    let label: String
    let manual: Bool
}

// MARK: - 장소 핀 지도

/// 지도 위 장소 하나 — 그곳의 글 수
struct StoryPin: Equatable {
    let place: StoryPlace
    let count: Int
    let meters: Double?
}

/// 장소 핀 지도(안드로이드 `StoryPinsMap`) — 장소마다 "이름 · 글 수" 알약, 기준점 점, 지도에서 고른 자리.
/// 알약을 누르면 [onPin], 빈 자리를 누르면 [onTapMap]
struct StoryPinsMap: UIViewRepresentable {
    var pins: [StoryPin]
    var origin: GeoPoint?
    var originLabel: String
    var selectedKey: String?
    var interactive = true
    var rangeMeters: Double?
    var extraFocus: [GeoPoint] = []
    var picked: GeoPoint?
    var onPin: ((StoryPin) -> Void)?
    var onTapMap: ((GeoPoint) -> Void)?
    /// 확대 · 축소 버튼이 누른 횟수(+1 확대 · −1 축소) — 바뀐 만큼 배율을 두 배씩
    var zoom = 0
    /// 다시 가운데로 버튼이 누른 횟수 — 바뀌면 처음 맞춘 자리로
    var recenter = 0
    /// 손가락으로 지도를 옮겼다
    var onMoved: (() -> Void)?

    /// 맞출 점 — 기준점 · 범위 동서 끝 · 핀 · 덤
    var focus: [GeoPoint] {
        var list: [GeoPoint] = []
        if let origin {
            list.append(origin)
            if let rangeMeters {
                let dLng = rangeMeters / (111_320 * max(0.01, cos(origin.lat * .pi / 180)))
                list.append(GeoPoint(lat: origin.lat, lng: origin.lng + dLng))
                list.append(GeoPoint(lat: origin.lat, lng: origin.lng - dLng))
            }
        }
        list.append(contentsOf: pins.map(\.place.point))
        list.append(contentsOf: extraFocus)
        if list.isEmpty, let picked { list.append(picked) }
        return list
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addOverlay(StepUpTileOverlay(), level: .aboveLabels)
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        context.coordinator.fit(map)
        context.coordinator.draw(map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        let before = coordinator.parent
        coordinator.parent = self
        if before.focus != focus { coordinator.fit(map) }
        if before.recenter != recenter {
            coordinator.fit(map)
        } else if before.zoom != zoom {
            let factor = pow(2.0, Double(before.zoom - zoom))
            var region = map.region
            region.span.latitudeDelta = min(160, region.span.latitudeDelta * factor)
            region.span.longitudeDelta = min(320, region.span.longitudeDelta * factor)
            map.setRegion(region, animated: true)
        }
        if before.pins != pins || before.selectedKey != selectedKey || before.origin != origin || before.picked != picked {
            coordinator.draw(map)
        }
    }

    final class PinAnnotation: NSObject, MKAnnotation {
        enum Kind { case place(StoryPin, selected: Bool), origin(String), picked }
        let kind: Kind
        let coordinate: CLLocationCoordinate2D

        init(kind: Kind, coordinate: CLLocationCoordinate2D) {
            self.kind = kind
            self.coordinate = coordinate
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: StoryPinsMap

        init(_ parent: StoryPinsMap) { self.parent = parent }

        func fit(_ map: MKMapView) {
            let focus = parent.focus
            guard let first = focus.first else { return }
            if focus.count == 1 {
                map.setRegion(MKCoordinateRegion(center: first.coordinate, latitudinalMeters: 800, longitudinalMeters: 800), animated: false)
                return
            }
            var rect = MKMapRect.null
            for point in focus {
                let p = MKMapPoint(point.coordinate)
                rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
            }
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 40), animated: false)
        }

        func draw(_ map: MKMapView) {
            map.removeAnnotations(map.annotations)
            if let origin = parent.origin {
                map.addAnnotation(PinAnnotation(kind: .origin(parent.originLabel), coordinate: origin.coordinate))
            }
            if let picked = parent.picked {
                map.addAnnotation(PinAnnotation(kind: .picked, coordinate: picked.coordinate))
            }
            for pin in parent.pins {
                map.addAnnotation(PinAnnotation(kind: .place(pin, selected: pin.place.key == parent.selectedKey),
                                                coordinate: pin.place.point.coordinate))
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MKMapView else { return }
            let at = gesture.location(in: map)
            if let hit = map.hitTest(at, with: nil), hit is MKAnnotationView || hit.superview is MKAnnotationView { return }
            guard let onTap = parent.onTapMap else { return }
            let coordinate = map.convert(at, toCoordinateFrom: map)
            onTap(GeoPoint(lat: coordinate.latitude, lng: coordinate.longitude))
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            // 손가락으로 옮긴 것만(맞추기 · 버튼은 아니다)
            let touched = mapView.subviews.first?.gestureRecognizers?.contains { $0.state == .began || $0.state == .changed } ?? false
            if touched { parent.onMoved?() }
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            mapView.deselectAnnotation(view.annotation, animated: false)
            guard let annotation = view.annotation as? PinAnnotation, case .place(let pin, _) = annotation.kind else { return }
            parent.onPin?(pin)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let annotation = annotation as? PinAnnotation else { return nil }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let dark = mapView.traitCollection.userInterfaceStyle == .dark
            let cobalt = UIColor(RunTone.cobalt)
            let cyan = UIColor(RunTone.cobaltText)
            switch annotation.kind {
            case .origin(let label):
                view.image = Self.originImage(label: label, dot: cobalt, ink: UIColor(RunTone.text))
                view.centerOffset = CGPoint(x: (view.image?.size.width ?? 28) / 2 - 14, y: 0)
            case .picked:
                view.image = Self.dot(fill: cobalt, ring: .white, halo: cyan.withAlphaComponent(0.25))
            case .place(let pin, let selected):
                let text = pin.count > 0 ? "\(pin.place.name)  \(pin.count)" : pin.place.name
                let face = selected ? cobalt : (dark ? UIColor(tvHex(0xFF0B2B50)) : UIColor.white).withAlphaComponent(0.94)
                view.image = Self.pill(text: text, face: face, edge: selected ? cobalt : cyan.withAlphaComponent(0.7),
                                       ink: selected ? .white : UIColor(RunTone.text))
                view.isEnabled = true
                view.canShowCallout = false
            }
            return view
        }

        private static func pill(text: String, face: UIColor, edge: UIColor, ink: UIColor) -> UIImage {
            let font = UIFont.systemFont(ofSize: 12, weight: .semibold)
            let size = (text as NSString).size(withAttributes: [.font: font])
            let box = CGSize(width: ceil(size.width) + 20, height: 28)
            return UIGraphicsImageRenderer(size: box).image { _ in
                let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: box).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 14)
                face.setFill(); path.fill()
                edge.setStroke(); path.lineWidth = 1; path.stroke()
                (text as NSString).draw(at: CGPoint(x: 10, y: (box.height - size.height) / 2),
                                        withAttributes: [.font: font, .foregroundColor: ink])
            }
        }

        private static func dot(fill: UIColor, ring: UIColor, halo: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { _ in
                halo.setFill(); UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 32, height: 32)).fill()
                fill.setFill(); UIBezierPath(ovalIn: CGRect(x: 9, y: 9, width: 14, height: 14)).fill()
                ring.setStroke()
                let ringPath = UIBezierPath(ovalIn: CGRect(x: 9, y: 9, width: 14, height: 14)); ringPath.lineWidth = 2; ringPath.stroke()
            }
        }

        private static func originImage(label: String, dot: UIColor, ink: UIColor) -> UIImage {
            let font = UIFont.systemFont(ofSize: 11, weight: .medium)
            let size = (label as NSString).size(withAttributes: [.font: font])
            let box = CGSize(width: 28 + 10 + ceil(size.width), height: 28)
            return UIGraphicsImageRenderer(size: box).image { _ in
                dot.withAlphaComponent(0.25).setFill(); UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 28, height: 28)).fill()
                UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: 6, y: 6, width: 16, height: 16)).fill()
                dot.setFill(); UIBezierPath(ovalIn: CGRect(x: 8.5, y: 8.5, width: 11, height: 11)).fill()
                (label as NSString).draw(at: CGPoint(x: 24, y: (box.height - size.height) / 2), withAttributes: [.font: font, .foregroundColor: ink])
            }
        }
    }
}
