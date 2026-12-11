import Foundation

// 지갑(안드로이드 `ui/screens/rewards/RewardsScreen.kt` · `RewardsViewModel.kt` · 폰 원장 `RewardDao`)의 순수 규칙 — 같은 값 · 같은 차례.
// 안드로이드는 서버 원장(`sup_ledger`)을 폰 원장으로 옮겨 두고 읽는다. iOS 는 받은 줄을 그대로 쓴다(폰에 쓰지 않는다).

/// 원장 한 줄(안드로이드 `RewardEntity` — 시각 · 종류 · 금액 · 내용)
struct WalletEntry: Equatable, Identifiable, Sendable {
    let id: Int64
    let timestamp: Int64
    let type: String
    let amount: Double
    let description: String
}

/// 잔액 · 모은 것 · 쓴 것(안드로이드 `RewardTotals`)
struct WalletTotals: Equatable, Sendable {
    let balance: Double
    let earned: Double
    let spent: Double
}

/// 이용 내역 거르개 — 원장 전체에서
enum WalletFilter: Int, CaseIterable, Sendable {
    case all = 0, earned = 1, spent = 2

    var labelKey: String {
        switch self {
        case .all: return "wl_filter_all"
        case .earned: return "wl_filter_earned"
        case .spent: return "wl_filter_spent"
        }
    }
}

/// 지갑 주소 연결 줄(안드로이드 `Web3State` — 스토어 판에는 "이 빌드에 없음"이 없다)
enum WalletWeb3State: Equatable, Sendable {
    case checking, signedOut, notLinked, linked, unknown
}

enum WalletLedger {
    /// 한 번에 보이는 줄 수(안드로이드 `RewardsViewModel.PAGE`)
    static let page = 30

    /// 원장을 끝까지 받지 못했을 때 맨 앞에 두는 나머지 합(안드로이드 `EconomySync.CARRIED_OVER`)
    static let carriedOver = "CARRIED_OVER"

    /// 모은 것 — 러닝 · 목표 · 이벤트 · 파티 · 코스 · 초대 보상만(안드로이드 `RewardDao.observeTotals`)
    static let earnedTypes: Set<String> = ["EARN_WALK", "BONUS_GOAL", "EARN_EVENT", "EARN_PARTY", "EARN_COURSE", "EARN_INVITE"]

    /// 쓴 것 — 뽑기 · 강화 · 부스터 · 수리 · 거래소 구매 · 수수료만
    static let spentTypes: Set<String> = ["SPEND_MINT", "SPEND_UPGRADE", "SPEND_BOOST", "SPEND_DRAW", "SPEND_REPAIR", "TRADE_BUY", "TRADE_FEE"]

    static func totals(_ rows: [WalletEntry]) -> WalletTotals {
        var balance = 0.0, earned = 0.0, spent = 0.0
        for row in rows {
            balance += row.amount
            if earnedTypes.contains(row.type), row.amount > 0 { earned += row.amount }
            if spentTypes.contains(row.type), row.amount < 0 { spent -= row.amount }
        }
        return WalletTotals(balance: balance, earned: earned, spent: spent)
    }

    /// 서버 줄 → 지갑 줄. 끝까지 받았으면 줄의 합이 잔고, 다 못 받았으면 맨 앞에 나머지 합 한 줄(안드로이드 `EconomySync.ledgerRows`)
    static func mirror(_ rows: [LedgerEntry], balance: Double?, complete: Bool) -> [WalletEntry] {
        let mirrored = rows.map {
            WalletEntry(id: $0.id, timestamp: $0.timestamp, type: $0.kind, amount: $0.amount, description: $0.description ?? "")
        }
        guard !complete, let balance else { return mirrored }
        let gap = balance - mirrored.reduce(0) { $0 + $1.amount }
        if abs(gap) < 0.00005 { return mirrored }
        let first = mirrored.map(\.timestamp).min() ?? Int64(Date().timeIntervalSince1970 * 1000)
        return [WalletEntry(id: 0, timestamp: first - 1, type: carriedOver, amount: gap, description: "이전 기록 합계")] + mirrored
    }

    /// 최근순(같은 시각이면 번호 큰 것 먼저) · 거른 줄
    static func filtered(_ rows: [WalletEntry], _ filter: WalletFilter) -> [WalletEntry] {
        let kept: [WalletEntry]
        switch filter {
        case .all: kept = rows
        case .earned: kept = rows.filter { $0.amount > 0 }
        case .spent: kept = rows.filter { $0.amount < 0 }
        }
        return kept.sorted { $0.timestamp != $1.timestamp ? $0.timestamp > $1.timestamp : $0.id > $1.id }
    }

    /// 금액 글 — 원장 소수 4자리로 맞춘 뒤 두 자리로 내림(천 단위 쉼표). [signed] 면 +/−, 아니면 음수에만 −. 0 은 부호 없이
    static func amountText(_ value: Double, signed: Bool) -> String {
        let magnitude = supDown2(abs(value))
        if magnitude == supDown2(0) { return magnitude }
        if value < 0 { return "−" + magnitude }
        return signed ? "+" + magnitude : magnitude
    }

    /// 안드로이드 `formatSupDown(value, 2)` — 소수 넷째 자리 반올림(HALF_UP) 뒤 둘째 자리로 내림
    static func supDown2(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        // 자바 `BigDecimal.valueOf(double)` 처럼 가장 짧은 십진 글에서(1.99995 가 1.99994999… 로 읽히지 않게)
        var exact = Decimal(string: String(value), locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(value)
        var four = Decimal()
        NSDecimalRound(&four, &exact, 4, .plain)
        var two = Decimal()
        NSDecimalRound(&two, &four, 2, value < 0 ? .up : .down)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: two as NSDecimalNumber) ?? String(format: "%.2f", NSDecimalNumber(decimal: two).doubleValue)
    }

    static func kindKey(_ amount: Double) -> String {
        if amount > 0 { return "wl_kind_earned" }
        if amount < 0 { return "wl_kind_spent" }
        return "wl_kind_other"
    }

    /// 원장 종류 이름 — 모르는 종류는 "기타 내역"(안드로이드 `ledgerLabel`)
    static func labelKey(_ type: String) -> String {
        switch type {
        case "EARN_WALK": return "ledger_earn_walk"
        case "BONUS_GOAL": return "ledger_bonus_goal"
        case "SPEND_UPGRADE": return "ledger_spend_upgrade"
        case "SPEND_MINT": return "ledger_spend_mint"
        case "SPEND_BOOST": return "ledger_spend_boost"
        case "EARN_EVENT": return "ledger_earn_event"
        case "EARN_PARTY": return "ledger_earn_party"
        case "TRADE_BUY": return "ledger_trade_buy"
        case "TRADE_SELL": return "ledger_trade_sell"
        case "TRADE_FEE": return "ledger_trade_fee"
        case "ESCROW_LOCK": return "ledger_escrow_lock"
        case "ESCROW_UNLOCK": return "ledger_escrow_unlock"
        case "SPEND_DRAW": return "ledger_spend_draw"
        case "SPEND_REPAIR": return "ledger_spend_repair"
        case "EARN_COURSE": return "ledger_earn_course"
        case "EARN_INVITE": return "ledger_earn_invite"
        case "CHAIN_WITHDRAW", "CHAIN_REFUND", "CHAIN_DEPOSIT": return "ledger_chain"
        case carriedOver: return "ledger_carried_over"
        default: return "ledger_other"
        }
    }

    /// 일시 — 올해면 "MM.dd HH:mm", 아니면 연도까지(`wl_date_pattern` · `wl_date_year_pattern`)
    static func dateText(_ millis: Int64, full: Bool = false, zone: TimeZone = .current, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let thisYear = calendar.component(.year, from: now) == calendar.component(.year, from: date)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = L(full || !thisYear ? "wl_date_year_pattern" : "wl_date_pattern")
        return formatter.string(from: date)
    }
}
