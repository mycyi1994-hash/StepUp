import CoreGraphics
import Foundation

/// 자유러닝 시작 연출의 시간표(안드로이드 `FreeRunStartMotion` 그대로 — 값을 바꾸면 두 앱을 함께).
/// 기록은 t = 0(출발을 누른 순간)에 이미 시작했다(RECORD_AT = 0). 3 · 2 · 1 · 0 풍선 → StepUP! → 펼침(빗금 와이프).
enum FreeRunStartMotion {
    static let stepMs: Int64 = 1_000
    static let zeroAt: Int64 = 3_000
    static let launchAt: Int64 = 3_180
    static let launchMs: Int64 = 300
    static let launchTotalMs: Int64 = 580
    static let revealAt: Int64 = launchAt + launchTotalMs
    static let balloonEnterMs: Int64 = 300
    static let balloonBobMs: Int64 = 1_500
    static let balloonBobDp: CGFloat = 6
    static let balloonSwayDeg: CGFloat = 3
    static let confettiMs: Int64 = 1_100
    static let wordmarkExitDelay: Int64 = 120
    static let wordmarkExitMs: Int64 = 300
    static let revealMs: Int64 = 650
    static let reducedFadeMs: Int64 = 200
    static let wipeSlant: CGFloat = 0.12

    struct Look: Equatable {
        var alpha: CGFloat = 1
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var scale: CGFloat = 1
        var tilt: CGFloat = 0
        static let shown = Look()
        static let hidden = Look(alpha: 0)
    }

    enum Layer {
        case lead, accent, screen
        var delay: Int64 { self == .lead ? 0 : (self == .accent ? 35 : 70) }
        var duration: Int64 { self == .lead ? 500 : (self == .accent ? 540 : 580) }
    }

    struct Pup: Equatable {
        var alpha: CGFloat = 1
        var hop: CGFloat = 0
        var dash: CGFloat = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var tilt: CGFloat = 0
        var happy = false
        var frame: CGFloat = 0
    }

    static func digitAt(_ t: Int64) -> Int {
        t < stepMs ? 3 : (t < 2 * stepMs ? 2 : (t < zeroAt ? 1 : 0))
    }

    static func digitOnset(_ t: Int64) -> Int64 {
        t < stepMs ? 0 : (t < 2 * stepMs ? stepMs : (t < zeroAt ? 2 * stepMs : zeroAt))
    }

    static func balloon(_ t: Int64, reduced: Bool) -> Look {
        if reduced { return .shown }
        let p = fraction(t - digitOnset(t), balloonEnterMs)
        let scale = p < 0.6 ? lerp(0.55, 1.08, exitEnter(p / 0.6)) : lerp(1.08, 1, (p - 0.6) / 0.4)
        let alpha = lerp(0.4, 1, min(1, p / 0.4))
        let phase = 2 * Double.pi * Double(max(0, t) % balloonBobMs) / Double(balloonBobMs)
        return Look(alpha: alpha, dy: -balloonBobDp * CGFloat(sin(phase)), scale: scale, tilt: balloonSwayDeg * CGFloat(cos(phase)))
    }

    static func countExit(_ sinceLaunch: Int64, reduced: Bool) -> Look {
        if sinceLaunch < 0 { return .shown }
        if reduced { return Look(alpha: 1 - fraction(sinceLaunch, reducedFadeMs)) }
        let p = exitEnter(fraction(sinceLaunch, launchMs))
        return Look(alpha: 1 - p, scale: lerp(1, 1.3, p))
    }

    static func confetti(_ t: Int64, reduced: Bool) -> CGFloat? {
        if reduced || t < launchAt { return nil }
        let since = t - launchAt
        return since >= confettiMs ? nil : fraction(since, confettiMs)
    }

    static func wordmarkEnter(_ sinceLaunch: Int64, reduced: Bool) -> Look {
        if sinceLaunch < 0 { return .hidden }
        if reduced { return Look(alpha: fraction(sinceLaunch, reducedFadeMs)) }
        if sinceLaunch >= launchMs { return .shown }
        let p = exitEnter(fraction(sinceLaunch, launchMs))
        if p <= 0.72 {
            let k = p / 0.72
            return Look(alpha: lerp(0, 1, k), dx: lerp(-18, 3, k), scale: lerp(0.96, 1.025, k))
        }
        let k = (p - 0.72) / 0.28
        return Look(alpha: 1, dx: lerp(3, 0, k), scale: lerp(1.025, 1, k))
    }

    static func wordmarkExit(_ sinceReveal: Int64, reduced: Bool) -> Look {
        if sinceReveal < 0 { return .shown }
        if reduced { return Look(alpha: 1 - fraction(sinceReveal, reducedFadeMs)) }
        let p = exitEnter(fraction(sinceReveal - wordmarkExitDelay, wordmarkExitMs))
        return Look(alpha: 1 - p, scale: lerp(1, 1.045, p))
    }

    static func revealFraction(_ layer: Layer, _ sinceReveal: Int64) -> CGFloat {
        reveal(fraction(sinceReveal - layer.delay, layer.duration))
    }

    static func revealDuration(reduced: Bool) -> Int64 { reduced ? reducedFadeMs : revealMs }

    static func wipeEdge(_ fraction: CGFloat, x: CGFloat, width: CGFloat, height: CGFloat, extra: CGFloat) -> CGFloat {
        let slant = height * wipeSlant
        let span = height + slant + extra * 2
        let across = width <= 0 ? 0 : min(1, max(0, x / width))
        return -extra + fraction * span - slant * across
    }

    // 스댕이(안 C) — 숫자마다 콩, 0 에서 웅크림, StepUP! 와 함께 폴짝, 펼침에서 오른쪽으로 쌩
    static func pup(_ t: Int64, sinceReveal: Int64?, reduced: Bool) -> Pup {
        if reduced { return t >= launchAt ? Pup(happy: true, frame: 1.0 / 3) : Pup(frame: 0) }
        if let sinceReveal { return pupDash(t, sinceReveal) }
        if t >= launchAt { return pupJump(t - launchAt) }
        let idle = fraction(max(0, t) % 3_200, 3_200)
        if t < 0 { return Pup(frame: idle) }
        if t >= zeroAt {
            let k = exitEnter(fraction(t - zeroAt, launchAt - zeroAt))
            return Pup(scaleX: lerp(1, 1.1, k), scaleY: lerp(1, 0.88, k), frame: idle)
        }
        var hop = pupHop(t - digitOnset(t))
        hop.frame = idle
        return hop
    }

    private static func touchFrame(_ sinceLaunch: Int64) -> CGFloat {
        min(1, 12.0 / 90 + CGFloat(max(0, sinceLaunch)) / 3_000)
    }

    private static func pupHop(_ s: Int64) -> Pup {
        if s >= 440 { return Pup() }
        if s >= 320 {
            let squash = CGFloat(sin(Double(fraction(s - 320, 120)) * .pi))
            return Pup(scaleX: 1 + 0.08 * squash, scaleY: 1 - 0.08 * squash)
        }
        let p = fraction(s, 320)
        let stretch = p < 0.2 ? p / 0.2 : 1 - (p - 0.2) / 0.8
        return Pup(hop: 0.08 * 4 * p * (1 - p), scaleX: 1 - 0.05 * stretch, scaleY: 1 + 0.07 * stretch)
    }

    private static func pupJump(_ s: Int64) -> Pup {
        let frame = touchFrame(s)
        if s >= 450 {
            let squash = CGFloat(sin(Double(fraction(s - 450, 120)) * .pi))
            return Pup(scaleX: 1 + 0.12 * squash, scaleY: 1 - 0.12 * squash, happy: true, frame: frame)
        }
        let p = fraction(s, 450)
        return Pup(hop: 0.62 * 4 * p * (1 - p), scaleX: lerp(0.9, 1, p), scaleY: lerp(1.14, 1, p),
                   tilt: 7 * (1 - p) * CGFloat(sin(Double(p) * .pi)), happy: true, frame: frame)
    }

    private static func pupDash(_ t: Int64, _ s: Int64) -> Pup {
        let frame = touchFrame(t - launchAt)
        if s < 90 {
            let k = fraction(s, 90)
            return Pup(scaleX: lerp(1, 1.1, k), scaleY: lerp(1, 0.9, k), happy: true, frame: frame)
        }
        let p = fraction(s - 90, 380)
        return Pup(alpha: 1 - fraction(s - 90 - 190, 190), dash: reveal(p), scaleX: lerp(1.1, 1.2, p), scaleY: lerp(0.9, 0.94, p),
                   tilt: lerp(0, 10, p), happy: true, frame: frame)
    }

    static func fraction(_ elapsed: Int64, _ duration: Int64) -> CGFloat {
        duration <= 0 ? 1 : min(1, max(0, CGFloat(elapsed) / CGFloat(duration)))
    }

    static func lerp(_ from: CGFloat, _ to: CGFloat, _ p: CGFloat) -> CGFloat {
        p <= 0 ? from : (p >= 1 ? to : from + (to - from) * p)
    }

    /// 안드로이드 `CubicBezierEasing(0.23, 1, 0.32, 1)` · `(0.77, 0, 0.175, 1)`
    static func exitEnter(_ x: CGFloat) -> CGFloat { cubic(x, 0.23, 1, 0.32, 1) }
    static func reveal(_ x: CGFloat) -> CGFloat { cubic(x, 0.77, 0, 0.175, 1) }

    private static func cubic(_ x: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> CGFloat {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func bez(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t }
        var lo: CGFloat = 0, hi: CGFloat = 1, t: CGFloat = x
        for _ in 0..<24 {
            t = (lo + hi) / 2
            if bez(t, x1, x2) < x { lo = t } else { hi = t }
        }
        return bez(t, y1, y2)
    }
}
