import Foundation

/// 효과음 이름 — 안드로이드 `FeedbackCue`(ui/experience/ExperienceFeedback.kt)와 같은 이름, 파일은 배치표(design/sound-2026-11-26/sounds.csv)의 이름.
/// iOS 앱에 있는 화면의 소리만 둔다(스댕이 방 소리 · 배경음은 그 화면이 iOS 에 없어 싣지 않는다).
/// 파일은 `ios/tools/import_sounds.py` 가 res/raw 의 ogg 가운데 여기 적힌 이름만 Resources/Sounds 의 caf 로 바꾼 것.
enum FeedbackCue: String, CaseIterable, Sendable {
    // 공통
    case tap = "Tap", back = "Back", select = "Select", toggle = "Toggle", stepper = "Stepper"
    case sheetOpen = "SheetOpen", sheetClose = "SheetClose", toast = "Toast"
    case success = "Success", error = "Error", delete = "Delete", updateOpen = "UpdateOpen"
    // 러닝
    case countdown = "Countdown", start = "Start", pause = "Pause", resume = "Resume", holdEnd = "HoldEnd"
    /// 경고(과속 · 오래 멈춤 · 신발 다 씀 · 크루에 혼자 남음)
    case runWarning = "RunWarning"
    case runLock = "RunLock", finish = "Finish", stepBox = "StepBox", goalDone = "GoalDone"
    /// 1km 지날 때마다
    case lap = "Lap"
    // 신발
    case shoeSwipe = "ShoeSwipe", equip = "Equip", repairDone = "RepairDone"
    case upgradeCharge = "UpgradeCharge", upgradeSuccess = "UpgradeSuccess", upgradeFail = "UpgradeFail"
    case shoeLevelUp = "ShoeLevelUp"
    // 뽑기
    case drawShuffle = "DrawShuffle", drawFlip = "DrawFlip"
    case drawCommon = "DrawCommon", drawRare = "DrawRare", drawEpic = "DrawEpic"
    // 아이템 · 지갑
    case itemSet = "ItemSet", itemUse = "ItemUse", supReceive = "SupReceive"
    // 함께 뛰기 · 내 정보
    case crewReady = "CrewReady", crewJoin = "CrewJoin", chatIn = "ChatIn", like = "Like", achievement = "Achievement"

    /// 파일 이름(확장자 없이 — Resources/Sounds/<이름>.caf)
    var file: String {
        switch self {
        case .tap, .back: return "sfx_ui_tap"
        case .select: return "sfx_ui_tab"
        case .toggle: return "sfx_ui_toggle"
        case .stepper: return "sfx_ui_stepper"
        case .sheetOpen: return "sfx_ui_sheet_up"
        case .sheetClose: return "sfx_ui_sheet_down"
        case .toast: return "sfx_ui_toast"
        case .success: return "sfx_ui_success"
        case .error: return "sfx_ui_error"
        case .delete: return "sfx_ui_delete"
        case .updateOpen: return "sfx_update_open"
        case .countdown: return "sfx_run_count_tick"
        case .start: return "sfx_run_count_go"
        case .pause: return "sfx_run_pause"
        case .resume: return "sfx_run_resume"
        case .holdEnd: return "sfx_run_hold_end"
        case .runWarning: return "sfx_run_warning"
        case .runLock: return "sfx_run_lock"
        case .finish: return "sfx_run_finish"
        case .stepBox: return "sfx_step_box"
        case .goalDone: return "sfx_goal_done"
        case .lap: return "sfx_run_km"
        case .shoeSwipe: return "sfx_shoe_swipe"
        case .equip: return "sfx_shoe_equip"
        case .repairDone: return "sfx_repair_done"
        case .upgradeCharge: return "sfx_upgrade_charge"
        case .upgradeSuccess: return "sfx_upgrade_success"
        case .upgradeFail: return "sfx_upgrade_fail"
        case .shoeLevelUp: return "sfx_shoe_levelup"
        case .drawShuffle: return "sfx_gacha_shuffle"
        case .drawFlip: return "sfx_gacha_flip"
        case .drawCommon: return "sfx_gacha_common"
        case .drawRare: return "sfx_gacha_rare"
        case .drawEpic: return "sfx_gacha_epic"
        case .itemSet: return "sfx_item_set"
        case .itemUse: return "sfx_item_use"
        case .supReceive: return "sfx_sup_receive"
        case .crewReady: return "sfx_crew_ready"
        case .crewJoin: return "sfx_crew_join"
        case .chatIn: return "sfx_chat_in"
        case .like: return "sfx_like"
        case .achievement: return "sfx_achievement"
        }
    }

    /// 버튼 누름 소리 — 설정 "버튼 누름 소리"(기본 끔)가 켜져 있을 때만
    var isTap: Bool { self == .tap || self == .back }

    /// 멈출 때까지 반복(뽑기 섞기)
    var loops: Bool { self == .drawShuffle }

    /// 뽑기 결과 공개 — 등급에 맞는 것 하나(에픽 이상은 모두 에픽 소리)
    static func reveal(_ rarity: ShoeRarity) -> FeedbackCue {
        switch rarity {
        case .common: return .drawCommon
        case .rare: return .drawRare
        default: return .drawEpic
        }
    }
}

/// 소리를 낼지 — 설정 · 버튼 누름 소리 · 연달아 누름(같은 소리 100ms · 누름 소리는 다른 소리 뒤 180ms 안이면 건너뜀)
struct SoundGate: Equatable, Sendable {
    var lastCue: FeedbackCue?
    var lastAtMs: Int64 = -1_000

    static let sameCueMs: Int64 = 100
    static let tapAfterMs: Int64 = 180
    /// 동시에 나는 효과음(넘으면 가장 오래된 것을 멈춘다)
    static let maxStreams = 4

    /// 이 소리를 낼 차례인가 — 낸다면 기록한다(설정과 상관없이 — 진동도 같은 차례를 따른다)
    mutating func admit(_ cue: FeedbackCue, nowMs: Int64) -> Bool {
        let elapsed = nowMs - lastAtMs
        if cue == lastCue && elapsed < Self.sameCueMs { return false }
        if cue.isTap && elapsed < Self.tapAfterMs { return false }
        lastCue = cue
        lastAtMs = nowMs
        return true
    }

    static func audible(_ cue: FeedbackCue, sounds: Bool, tapSounds: Bool) -> Bool {
        sounds && (!cue.isTap || tapSounds)
    }
}
