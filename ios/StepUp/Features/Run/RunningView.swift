import SwiftUI
import UIKit

/// 달리는 중(안드로이드 `FreeRunLive` 의 `FreeRunMapLive`, v12 · 13차) — 위 지도(제목 알약 · GPS 칩 · 띠 · 러닝 정보 · 지도 원 버튼),
/// 아래 큰 거리 km · 적립 걸음 · 시간 | 페이스 | 속도 · 신발 띠(RunShoeStrip) · 일시정지 / 이어 달리기 알약 · 길게 눌러 종료 · 잠금.
/// 잠그면 화면을 막고 "길게 눌러 해제"만 남는다.
struct RunningView: View {
    @Environment(AppModel.self) private var model
    let engine: RunEngine
    let now: Int64

    @State private var locked = false
    @State private var tip: String?
    @State private var heldTip = false

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    RunLiveMap(track: engine.track, here: engine.here)
                        .background(StepUpColors.mapBackground)
                        .accessibilityIdentifier("run-live-map")
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            titlePill
                            Spacer()
                            if model.run.locationIssue == .off {
                                mapChip(L("run_status_no_gps"), StepUpColors.tertiaryLabel)
                            } else if engine.gpsFix && !engine.gpsLost(now: now) && !hasBand {
                                mapChip(L("run_gps_connected"), StepUpColors.success)
                            }
                        }
                        if hasBand {
                            bands
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 16).fill(StepUpColors.card.opacity(0.94)))
                                .stepUpRim(RoundedRectangle(cornerRadius: 16), .surface)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .frame(maxHeight: .infinity)
                bottom
            }
            .background(StepUpColors.background.ignoresSafeArea())
            .accessibilityIdentifier("run-live")
            if let bubble = heldTip ? Optional(L("run_hold_tip")) : tip {
                Text(bubble).ktext(14, .semibold).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(.bottom, 100).padding(.horizontal, 24)
                    .accessibilityIdentifier("run-hold-tip")
            }
            if locked {
                Color.black.opacity(0.001).ignoresSafeArea().accessibilityIdentifier("run-locked")
                HoldPill(label: L("v13_run_unlock_hold"), systemImage: "lock", fill: StepUpColors.primary) { locked = false }
                    .padding(.horizontal, 22).padding(.bottom, 60)
                    .accessibilityIdentifier("run-unlock")
            }
        }
        .task(id: tip) {
            guard tip != nil else { return }
            try? await Task.sleep(for: .seconds(2.2))
            tip = nil
        }
    }

    private var hasBand: Bool {
        engine.liveOverspeed(now: now) != nil || model.run.locationIssue != nil || (!engine.paused && engine.isStill(now: now))
            || engine.shoeWornOut(now: now) || engine.gpsLost(now: now)
    }

    private var titlePill: some View {
        HStack(spacing: 7) {
            Circle().fill(engine.paused ? StepUpColors.tertiaryLabel : StepUpColors.live).frame(width: 8, height: 8)
            Text(L(engine.paused ? "run_paused_title" : "v13_run_recording")).font(StepUpFont.sans(15, .extraBold)).tracking(-0.45)
                .foregroundStyle(StepUpColors.label).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(engine.paused ? "run-paused-band" : "run-status")
            if locked {
                Text(L("v13_run_locked")).font(StepUpFont.sans(15, .semibold)).foregroundStyle(StepUpColors.secondaryLabel).padding(.leading, 3)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background(Capsule().fill(StepUpColors.card.opacity(0.94)))
        .stepUpRim(Capsule(), .surface)
    }

    private func mapChip(_ text: String, _ dot: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(text).font(StepUpFont.sans(13, .semibold)).foregroundStyle(StepUpColors.label).lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Capsule().fill(StepUpColors.card.opacity(0.94)))
        .stepUpRim(Capsule(), .surface)
        .accessibilityIdentifier("run-gps-line")
    }

    private var bottom: some View {
        let seconds = engine.elapsedSec(now: now)
        let meters = engine.liveKm * 1000
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(format: "%.2f", engine.liveKm)).font(StepUpFont.number(84)).foregroundStyle(StepUpColors.label).lineLimit(1)
                    .accessibilityIdentifier("run-distance")
                Text(verbatim: "km").font(StepUpFont.sans(22, .medium)).foregroundStyle(StepUpColors.secondaryLabel)
            }
            .accessibilityElement(children: .combine)
            Text(L("v13_run_earn_steps", RunGrouped.text(engine.steps))).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel)
                .accessibilityIdentifier("run-steps-line")
            Spacer().frame(height: 10)
            HStack(alignment: .top, spacing: 0) {
                cell(L("stat_time"), RunClockText.text(seconds: seconds), nil)
                cell(L("run_label_pace"), RunPace.text(secPerKm: RunPace.secPerKm(seconds: seconds, meters: meters)), "/km")
                cell(L("run_label_speed"), RunPace.kmh(seconds: seconds, meters: meters).map { String(format: "%.1f", $0) } ?? "—", L("run_speed_unit"))
            }
            if let shoe = model.shoes.equipped {
                Spacer().frame(height: 12)
                RunShoeStrip(shoe: shoe, name: model.shoes.name(shoe), percent: engine.shoePercent(now: now),
                             minutes: { pct in shoe.durabilityMax > 0 ? (shoe.minutesFull * pct / 100, shoe.minutesFull) : nil })
            }
            Spacer().frame(height: 14)
            if locked {
                Spacer().frame(height: 108)
            } else {
                Button { if engine.paused { model.run.resume() } else { model.run.pause() } } label: {
                    HStack(spacing: 0) {
                        Text(L(engine.paused ? "v13_run_resume" : "run_pause")).stepUpText(StepUpType.button).foregroundStyle(StepUpColors.onPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: engine.paused ? "play.fill" : "pause.fill").font(.system(size: 18)).foregroundStyle(StepUpColors.primary)
                            .frame(width: 42, height: 42).background(Circle().fill(.white))
                    }
                    .padding(.leading, 22).padding(.trailing, 8)
                    .frame(height: 58)
                    .background(Capsule().fill(StepUpColors.primary))
                    .stepUpRim(Capsule(), .primary)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("run-primary-action")
                Spacer().frame(height: 6)
                HStack(spacing: 28) {
                    HoldEndButton(label: engine.paused ? L("v13_run_end") : L("run_hold_end_hint"),
                                  onEnd: { model.run.stop() }, onHint: { tip = $0 }, onHolding: { heldTip = $0; if $0 { tip = nil } })
                    if !engine.paused {
                        Button { locked = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "lock").font(.system(size: 14))
                                Text(L("v12_run_lock")).font(StepUpFont.sans(14, .bold))
                            }
                            .foregroundStyle(StepUpColors.label)
                            .padding(.horizontal, 8).frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("run-lock")
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private func cell(_ label: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).stepUpText(StepUpType.rowSubtitle).foregroundStyle(StepUpColors.secondaryLabel).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(StepUpFont.number(28)).foregroundStyle(StepUpColors.label).lineLimit(1).minimumScaleFactor(0.6)
                if let unit { Text(unit).stepUpText(StepUpType.unit).foregroundStyle(StepUpColors.secondaryLabel) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var bands: some View {
        if let streak = engine.liveOverspeed(now: now) {
            band(L("run_overspeed_band", RunOverspeed.secondsLeft(streak, now: now)), body: L("run_overspeed_body"), alert: true)
        } else if engine.paused {
            band(L("run_status_paused"), body: nil, alert: false)
        } else if model.run.locationIssue == .off {
            band(L("run_loc_off_title"), body: L("run_location_off_hint"), alert: true)
        } else if model.run.locationIssue == .approximate {
            band(L("run_free_pm_approx_title"), body: L("run_location_approx_hint"), alert: false)
        } else if engine.isStill(now: now) {
            band(L("run_still_title"), body: L("run_still_body"), alert: false)
        } else if engine.shoeWornOut(now: now) {
            if let worn = model.run.home.wornPercent {
                band(L("roots_run_worn_band", worn), body: L("roots_run_worn_body"), alert: false)
            } else {
                band(L("run_shoe_worn_band"), body: L("run_shoe_worn_body"), alert: false)
            }
        } else if engine.gpsLost(now: now) {
            band(L("rv3_gps_weak_title"), body: L("rv3_gps_weak_body"), alert: false)
        }
    }

    private func band(_ title: String, body: String?, alert: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(alert ? StepUpColors.live : Color(argb: 0xFFFFB020)).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(StepUpFont.sans(13, .semibold)).foregroundStyle(alert ? StepUpColors.label : StepUpColors.secondaryLabel)
                if let body { Text(body).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel) }
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }
}

/// 신발 띠(안드로이드 `RunShoeStrip`) — 신발 그림 칸 · 이름 · 내구도 분 · 막대(20% 아래면 주황 · 빨강)
struct RunShoeStrip: View {
    let shoe: ServerSneaker
    let name: String
    let percent: Int?
    let minutes: (Int) -> (Int, Int)?

    var body: some View {
        let pct = min(100, max(0, percent ?? Int(shoe.durabilityPct.rounded(.down))))
        let low = pct <= 20
        HStack(spacing: 12) {
            ShoeImage(shoe).padding(3)
                .frame(width: 48, height: 60)
                .background(LinearGradient(colors: [Color(argb: 0xFF13285A), Color(argb: 0xFF0A1633)], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(ShoeGradeBadge.fill(shoe.rarity), lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(StepUpFont.sans(15, .bold)).tracking(-0.45).foregroundStyle(StepUpColors.label).lineLimit(1)
                Spacer().frame(height: 4)
                HStack {
                    Text(L("sdv_stat_durability")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(minutes(pct).map { L("v4s_minutes", "\($0.0) / \($0.1)") } ?? "\(pct)%")
                        .font(StepUpFont.sans(14, .bold)).foregroundStyle(low ? StepUpColors.live : StepUpColors.label)
                        .accessibilityIdentifier("run-shoe-strip-durability")
                }
                Spacer().frame(height: 6)
                RoundBar(fraction: Double(pct) / 100, fill: AnyShapeStyle(low ? Color(argb: 0xFFFF7A1A) : StepUpColors.secondaryLabel.opacity(0.8)),
                         track: StepUpColors.fill, height: 5)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18).fill(StepUpColors.card))
        .stepUpRim(RoundedRectangle(cornerRadius: 18), .surface)
        .accessibilityIdentifier("run-shoe-strip")
    }
}

/// 1초 길게 눌러 끝내기(안드로이드 `HoldEndPill(compact = true)`) — 빨강이 차오름, 짧게 떼면 안내
private struct HoldEndButton: View {
    let label: String
    let onEnd: () -> Void
    let onHint: (String) -> Void
    let onHolding: (Bool) -> Void

    @State private var holding = false
    @State private var done = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "stop.fill").font(.system(size: 13))
            Text(label).font(StepUpFont.sans(14, .bold))
        }
        .foregroundStyle(StepUpColors.live)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(alignment: .leading) {
            GeometryReader { proxy in
                Rectangle().fill(StepUpColors.live.opacity(0.28)).frame(width: holding ? proxy.size.width : 0)
                    .animation(holding ? .linear(duration: 1) : .easeOut(duration: 0.2), value: holding)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .scaleEffect(holding ? 0.96 : 1)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1, perform: {
            guard !done else { return }
            done = true
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            onEnd()
        }, onPressingChanged: { down in
            holding = down
            onHolding(down)
            if !down && !done { onHint(L("run_hold_end_hint")) }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("run_stop"))
        .accessibilityHint(L("run_hold_end_hint"))
        .accessibilityAction { onHint(L("run_hold_end_hint")) }
        .accessibilityAction(named: L("run_stop")) { if !done { done = true; onEnd() } }
        .accessibilityIdentifier("run-finish")
    }
}

/// 길게 눌러 해제(안드로이드 `LiveHoldPill`) — 1초 동안 흰 몫이 차오름
private struct HoldPill: View {
    let label: String
    let systemImage: String
    let fill: Color
    let onDone: () -> Void
    @State private var holding = false

    var body: some View {
        HStack(spacing: 0) {
            Text(label).stepUpText(StepUpType.button).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: systemImage).font(.system(size: 18)).foregroundStyle(fill).frame(width: 42, height: 42).background(Circle().fill(.white))
        }
        .padding(.leading, 22).padding(.trailing, 8)
        .frame(height: 58)
        .background(alignment: .leading) {
            GeometryReader { proxy in
                Rectangle().fill(.white.opacity(0.28)).frame(width: holding ? proxy.size.width : 0)
                    .animation(holding ? .linear(duration: 1) : .easeOut(duration: 0.16), value: holding)
            }
        }
        .background(fill)
        .clipShape(Capsule())
        .onLongPressGesture(minimumDuration: 1, perform: onDone, onPressingChanged: { holding = $0 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAction(named: label, onDone)
    }
}
