import Foundation

/// 서버 판정 까닭(record_session `verdict_reason`) → 앱 글(안드로이드 `domain/RunVerdictReason.kt`).
/// 서버 글은 " · " 로 잇는다. 아는 까닭만 사람 말로 옮기고 모르는 글은 버린다(지어내지 않는다).
/// **서버 글과 글자까지 같아야 한다** — 서버 문구를 바꾸면 안드로이드 · iOS 를 함께.
enum RunVerdictReason {
    /// 원시 값 = 안드로이드 문자열 키의 뒤 조각(`run_reason_<값>`)
    enum Kind: String, CaseIterable, Sendable {
        case mock, banned, cadence, speed
        case trackTime = "track_time"
        case duplicateRoute = "duplicate_route"
        case overlap
        case noSteps = "no_steps"
        case stepsOverGps = "steps_over_gps"
        case overspeedStop = "overspeed_stop"
        case crewDone = "crew_done"
        case dailySteps = "daily_steps"
        case held
        case crewEmpty = "crew_empty"
        case crewAfter = "crew_after"
        case wornAfter = "worn_after"
        case energy, worn
        case dailySup = "daily_sup"
        case noGpsCap = "no_gps_cap"
        case uploadCap = "upload_cap"
        case tooOld = "too_old"
        case noRouteReward = "no_route_reward"
        case wornPartial = "worn_partial"
        case dailyMax = "daily_max"

        var stringKey: String { "run_reason_\(rawValue)" }
    }

    static let known: [String: Kind] = [
        "가짜 위치가 감지되었습니다": .mock,
        "과속으로 멈춘 뒤 러닝 금지 시간에 시작한 러닝입니다": .banned,
        "케이던스가 사람 범위를 벗어납니다": .cadence,
        "이동 속도가 사람 범위를 벗어납니다": .speed,
        "경로 시각이 러닝 시간과 맞지 않습니다": .trackTime,
        "이미 올린 경로입니다": .duplicateRoute,
        "다른 러닝과 시간이 겹칩니다": .overlap,
        "걸음 없이 이동한 거리입니다": .noSteps,
        "걸음 수가 GPS 거리보다 많습니다": .stepsOverGps,
        "과속이 이어져 러닝이 멈췄습니다": .overspeedStop,
        "오늘 크루 러닝을 이미 했습니다": .crewDone,
        "하루 적립 상한에 걸렸습니다": .dailySteps,
        "최근 무효 러닝이 많아 적립을 보류합니다": .held,
        "크루 체력을 다 썼습니다": .crewEmpty,
        "크루 러닝이 끝난 뒤의 기록은 크루 보상에서 뺐습니다": .crewAfter,
        "내구도가 다 닳은 뒤의 걸음은 적립하지 않습니다": .wornAfter,
        "에너지를 다 썼습니다": .energy,
        "내구도가 다 닳아 적립이 없습니다": .worn,
        "하루 적립 금액 상한에 걸렸습니다": .dailySup,
        "경로 없는 러닝의 하루 상한에 걸렸습니다": .noGpsCap,
        "하루에 올릴 수 있는 적립 상한에 걸렸습니다": .uploadCap,
        "경로가 확인되지 않아 보상 걸음에 들지 않았습니다": .noRouteReward,
        "신발이 다 닳은 뒤의 걸음은 일부만 적립했습니다": .wornPartial,
        "하루 최대 SUP 에 걸렸습니다": .dailyMax,
        "너무 오래된 러닝입니다": .tooOld,
    ]

    static let maxKinds = 2

    struct Note: Equatable {
        /// 적립이 0 이었다(무효 · 거절 포함)
        let zero: Bool
        /// 아는 까닭(앞에서부터 겹치지 않게 최대 둘) — 비면 까닭을 모른다
        let kinds: [Kind]
    }

    static func kinds(_ reason: String) -> [Kind] {
        var out: [Kind] = []
        for piece in reason.components(separatedBy: " · ") {
            guard let kind = known[piece.trimmingCharacters(in: .whitespaces)], !out.contains(kind) else { continue }
            out.append(kind)
            if out.count == maxKinds { break }
        }
        return out
    }

    /// 서버가 확인한 러닝(signed) — 적립 0 이거나 줄어든 까닭이 있으면
    static func signedNote(points: Double, verdictReason: String) -> Note? {
        let found = kinds(verdictReason)
        if points <= 0 { return Note(zero: true, kinds: found) }
        return found.isEmpty ? nil : Note(zero: false, kinds: found)
    }

    /// 서버가 거절한 러닝(rejected)
    static func rejectedNote(uploadError: String) -> Note {
        Note(zero: true, kinds: kinds(uploadError))
    }
}
