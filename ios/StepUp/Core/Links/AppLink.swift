import Foundation

/// 앱 안 자리 하나 — 푸시 알림의 `link` 칸 · 공유 링크(Universal Links)가 가리키는 곳.
/// 안드로이드 `core/InviteLinks.kt` 의 `PushTarget` · `crewIdOf` · `flashIdOf` · `chatIdOfPush` · `crewRequestsIdOfPush` 와 같은 모양만 받는다
/// (아무 주소나 받아 주면 남의 링크로 앱 화면을 조작할 수 있다).
enum AppLink: Equatable, Sendable {
    /// 댓글 · 답글 알림 — 그 글(`post/<id>`)
    case post(Int64)
    /// 번개러닝 알림 · 공유 링크 `https://stepupcrew.com/f/<id>`
    case flash(Int64)
    /// 크루 대기실(`room/<크루 id>/<방 번호>`) — 이 폰이 그 방에 있을 때만 바로 열고, 아니면 그 크루의 열린 대기실 목록(안드로이드 `opensRoomDirectly`)
    case room(crewId: String, partyId: Int64)
    /// 크루(`crew/<id>`) · 초대 링크 `https://stepupcrew.com/c/<uuid>`
    case crew(String)
    /// 크루장이 받은 가입 신청(`crew/<id>/requests`)
    case crewRequests(String)
    /// 크루 채팅(`crew-chat/<id>`)
    case crewChat(String)
    /// 아이템 탭(`bag`)
    case bag
    /// 러닝 탭(`run`)
    case run
    /// 신발 탭(`shoes`)
    case shoes
    /// 신발 뽑기(`draw`)
    case draw
    /// 신발 뽑기의 상급 칸(앱 안에서만 — 지갑 주소 연결 완료의 "상급 뽑기 하러 가기")
    case drawPremium
    /// 내 러닝 기록(앱 안에서만 — 내 정보의 "전체 보기")
    case records
    /// 내 러닝 기록 하나(앱 안에서만 — 내 정보의 최근 러닝 줄, 러닝 시작 시각 ms)
    case record(Int64)
    /// 알림함(앱 안에서만 — 머리의 알림 종)
    case inbox

    static let host = "stepupcrew.com"

    /// 이 자리가 어느 아래 탭에 있나
    var tab: MainTabView.Tab {
        switch self {
        case .post, .flash, .room, .crew, .crewRequests, .crewChat: return .together
        case .bag: return .items
        case .run, .records, .record: return .run
        case .shoes, .draw, .drawPremium: return .shoes
        case .inbox: return .me
        }
    }

    private static let uuid = try? NSRegularExpression(
        pattern: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
    )

    static func isUUID(_ text: String) -> Bool {
        guard let uuid else { return false }
        return uuid.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// 글 · 번개 · 방 번호 — 1 이상 숫자만(앞자리 0 · 부호 · 너무 큰 수는 받지 않는다)
    static func idOf(_ raw: Substring) -> Int64? {
        guard !raw.isEmpty, raw.count <= 18, raw.first != "0", raw.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int64(raw)
    }

    /// 푸시 알림이 싣고 온 앱 안 링크 → 자리. 모르는 모양이면 nil
    static func ofPush(_ link: String?) -> AppLink? {
        guard let link else { return nil }
        // 안드로이드 trim('/').split('/') 와 같다 — 가운데 빈 조각은 남겨 모양이 틀리게 한다
        let trimmed = link.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/", omittingEmptySubsequences: false)
        switch trimmed.count {
        case 1:
            switch trimmed[0] {
            case "bag": return .bag
            case "run": return .run
            case "shoes": return .shoes
            case "draw": return .draw
            default: return nil
            }
        case 2:
            let id = String(trimmed[1])
            switch trimmed[0] {
            case "post": return idOf(trimmed[1]).map { .post($0) }
            case "flash": return idOf(trimmed[1]).map { .flash($0) }
            case "crew": return isUUID(id) ? .crew(id.lowercased()) : nil
            case "crew-chat": return isUUID(id) ? .crewChat(id.lowercased()) : nil
            default: return nil
            }
        case 3:
            let crew = String(trimmed[1])
            if trimmed[0] == "room", isUUID(crew), let party = idOf(trimmed[2]) {
                return .room(crewId: crew.lowercased(), partyId: party)
            }
            if trimmed[0] == "crew", trimmed[2] == "requests", isUUID(crew) {
                return .crewRequests(crew.lowercased())
            }
            return nil
        default:
            return nil
        }
    }

    /// 공유 링크(Universal Links) — 우리 주소(https · stepupcrew.com · www)의 `/c/<uuid>` · `/f/<번호>` 만
    static func ofURL(_ url: URL) -> AppLink? {
        guard url.scheme == "https", let host = url.host, host == Self.host || host == "www.\(Self.host)" else { return nil }
        let parts = url.path.split(separator: "/")
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "c":
            let id = String(parts[1])
            return isUUID(id) ? .crew(id.lowercased()) : nil
        case "f":
            return idOf(parts[1]).map { .flash($0) }
        default:
            return nil
        }
    }
}
