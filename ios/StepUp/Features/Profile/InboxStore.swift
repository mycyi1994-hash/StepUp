import Foundation
import Observation
import SwiftUI

/// 알림함의 한 줄(안드로이드 `NotificationEntity` 와 같은 칸)
struct InboxItem: Codable, Equatable, Identifiable, Sendable {
    var id: Int64
    var timestamp: Int64
    /// 종류 글자(`InboxType` — CREW_JOINED · PARTY_MEMBER_LEFT)
    var type: String
    var argText: String
    var argAmount: Double
    /// 대상 — 크루 ID
    var argExtra: String
    var read: Bool
    /// 안드로이드와 같은 칸(저장 파일의 모양) — iOS 는 쓰지 않는다(늘 false)
    var actioned: Bool
}

/// 알림 종류(안드로이드 `NotificationType` 과 같은 글자) — iOS 앱이 알림함에 넣는 둘만 둔다(크루 가입 · 함께 뛰던 사람이 나감).
/// 안드로이드의 다른 종류(초대 · 이벤트 보상 · 부스트 …)는 iOS 에 넣는 곳이 없어 이름도 글도 두지 않는다
enum InboxType {
    static let crewJoined = "CREW_JOINED"
    static let partyMemberLeft = "PARTY_MEMBER_LEFT"
}

/// 이 폰의 알림함(안드로이드 `NotificationRepository` · notifications 표) — 이 폰에만, 계정을 바꾸면 비운다.
/// 머리의 알림 종([HeaderBell])이 [unread] 를 본다. 다른 묶음은 [add] 로 넣는다(안드로이드 `RewardRepository.notify` 와 같은 자리에서).
@MainActor
@Observable
final class InboxStore {
    static let shared = InboxStore()

    private(set) var items: [InboxItem] = []

    var unread: Int { items.filter { !$0.read }.count }

    @ObservationIgnored private let file: URL?

    init(file: URL? = InboxStore.defaultFile, items: [InboxItem]? = nil) {
        self.file = file
        if let items {
            self.items = items
        } else if let file, let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode([InboxItem].self, from: data) {
            self.items = saved
        }
    }

    nonisolated static var defaultFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("inbox.json")
    }

    /// 새 알림(안드로이드 `RewardRepository.notify`) — 맨 앞에, 최근 100 줄까지
    func add(type: String, argText: String = "", argAmount: Double = 0, argExtra: String = "", at: Int64 = RunController.nowMs()) {
        let id = (items.map(\.id).max() ?? 0) + 1
        items.insert(InboxItem(id: id, timestamp: at, type: type, argText: argText, argAmount: argAmount, argExtra: argExtra,
                               read: false, actioned: false), at: 0)
        items.sort { $0.timestamp > $1.timestamp }
        if items.count > 100 { items = Array(items.prefix(100)) }
        save()
    }

    /// 모두 읽음 — 지금 보이는 가장 최근 것까지(행은 지우지 않는다)
    func markAllRead(upTo: Int64? = nil) {
        let limit = upTo ?? Int64.max
        for index in items.indices where items[index].id <= limit { items[index].read = true }
        save()
    }

    func markRead(_ id: Int64) {
        guard let index = items.firstIndex(where: { $0.id == id }), !items[index].read else { return }
        items[index].read = true
        save()
    }

    func remove(_ id: Int64) {
        items.removeAll { $0.id == id }
        save()
    }

    /// 알림 기록 지우기(설정) — 이 폰의 알림함을 비운다
    func clearHistory() {
        items = []
        save()
    }

    /// 로그아웃 · 계정 삭제 — 앞 계정의 알림이 다음 계정에 남지 않게
    func forget() {
        items = []
        save()
    }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: file, options: [.atomic, .completeFileProtection]) }
    }
}

/// 머리의 알림 종(안드로이드 `MainHeader` 의 `NotificationBell`) — 회색 원 36(누르는 곳 48), 벨 20,
/// 읽지 않은 알림이 있으면 가운데에서 (+9, −10) 자리에 점 8. 내 정보 머리만 빨간 점(`red`), 다른 탭은 파란 점.
/// 누르면 알림함(내 정보 탭 아래 — `AppLink.inbox`). 쓰는 법: 머리 줄 오른쪽에 `HeaderBell()` 또는 `HeaderBell(red: true)`.
struct HeaderBell: View {
    var red = false
    /// 누르면(기본: 알림함 링크)
    var action: (() -> Void)?
    /// 캡처 · 미리보기용 — 넣으면 알림함 대신 이 수
    var unreadOverride: Int?

    init(red: Bool = false, unread: Int? = nil, action: (() -> Void)? = nil) {
        self.red = red
        unreadOverride = unread
        self.action = action
    }

    var body: some View {
        let unread = unreadOverride ?? InboxStore.shared.unread
        Button {
            if let action { action() } else { LinkRouter.shared.open(.inbox) }
        } label: {
            ZStack {
                Image(systemName: "bell")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(StepUpColors.label)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(StepUpColors.fill))
                if unread > 0 {
                    Circle().fill(red ? V3.danger : StepUpColors.primary).frame(width: 8, height: 8).offset(x: 9, y: -10)
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("cd_notifications") + (unread > 0 ? ", " + L("cd_notifications_unread", unread) : ""))
        .accessibilityIdentifier("header-notifications")
    }
}
