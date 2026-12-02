import Foundation
import Supabase

/// 내 정보 · 설정 · 푸시가 부르는 서버 함수(안드로이드 `EconomyApi` 의 이름 · 잔고, `RunnerLevelApi`, `AccessApi` 의 코드, `PushApi`, `StepUpServer.deleteAccount`).
/// 모두 `SupabaseService.rpcRaw` 를 지난다 — 강제 업데이트 · 접속 코드 문은 거기서 앱 상태로 올라간다.
@MainActor
struct AccountAPI {
    let service: SupabaseService

    var owner: String? { service.currentUserID }

    private func call(_ name: String, _ params: [String: Any] = [:]) async -> ServerAnswer<Data> {
        let body = (try? JSONSerialization.data(withJSONObject: params)) ?? Data("{}".utf8)
        return await service.rpcRaw(name, body: body)
    }

    /// 서버에 그 함수(또는 그 인자 모양)가 아직 없다 — PostgREST PGRST202
    nonisolated static func missingFunction(_ reason: String) -> Bool {
        reason.contains("PGRST202") || reason.contains("Could not find the function")
    }

    // MARK: - 이름 · 잔고

    /// 프로필 이름 저장(0084 — 16자, 비면 서버가 '러너')
    func setName(_ name: String) async -> Bool {
        if case .ok = await call("profile_name_set", ["p_name": ProfileName.clean(name)]) { return true }
        return false
    }

    /// 서버의 내 이름(`profiles.display_name`) — 이 폰 이름이 비었을 때 받아 온다(안드로이드 `pullNickname`)
    func serverName() async -> String? {
        guard let owner else { return nil }
        struct Row: Decodable { let display_name: String? }
        let rows: [Row]? = try? await service.send { client in
            try await client.from("profiles").select("display_name").eq("id", value: owner).limit(1).execute().value
        }
        return rows?.first?.display_name?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 지금 잔고(서버 원장의 합, `sup_balances`) — 한 번도 적립한 적이 없으면 행이 없다(0). 못 읽으면 nil
    func balance() async -> Double? {
        struct Row: Decodable { let balance: Double? }
        do {
            let rows: [Row] = try await service.send { client in
                try await client.from("sup_balances").select("balance").limit(1).execute().value
            }
            return rows.first?.balance ?? 0
        } catch {
            return nil
        }
    }

    // MARK: - 러너 레벨(0121)

    /// 서버가 러너 레벨을 주지 않으면(함수 없음 · 꺼짐 · 못 읽음) nil — 화면은 칸을 숨긴다
    func runnerLevel() async -> RunnerLevel? {
        guard case .ok(let data) = await call("runner_me"), let level = RunnerLevel.parse(data), level.enabled else { return nil }
        return level
    }

    // MARK: - 베타 초대 코드(0079 · 0113 · 0134)

    func betaCodeStatus() async -> BetaCodeStatus? {
        guard case .ok(let data) = await call("access_status") else { return nil }
        return BetaCodeStatus.parse(data)
    }

    func myBetaCodes() async -> [BetaCodeRow]? {
        guard case .ok(let data) = await call("my_access_codes") else { return nil }
        return BetaCodeRow.parseList(data)
    }

    enum IssueResult: Equatable {
        case made(String)
        case refused(BetaCodeRefusal, next: Date?)
        case failed
    }

    /// 코드 하나 만들기(`access_code_issue_v2`) — 한도 · 권한 거절은 서버가 붙인 hint 로 가른다(서버 문장은 한국어)
    func issueBetaCode() async -> IssueResult {
        do {
            let data: Data = try await service.send { client in
                try await client.rpc("access_code_issue_v2").execute().data
            }
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if let code = o?["code"] as? String, !code.isEmpty { return .made(code) }
            if let error = (o?["error"] as? String).flatMap(BetaCodeRefusal.init(rawValue:)) {
                return .refused(error, next: (o?["next_at"] as? String).flatMap(AccountTime.parse))
            }
            return .failed
        } catch let error as PostgrestError {
            guard let refusal = error.hint.flatMap(BetaCodeRefusal.init(rawValue:)) else { return .failed }
            return .refused(refusal, next: error.detail.flatMap(AccountTime.parse))
        } catch {
            return .failed
        }
    }

    // MARK: - 알림(0013 · 0016 · 0139)

    /// 푸시 주소 올리기 — 새 서버는 플랫폼을 받는다(`p_platform` 'ios'), 예전 서버(인자 둘)면 플랫폼 없이 한 번 더
    func registerPush(token: String, locale: String) async -> Bool {
        let answer = await call("push_register", ["p_token": token, "p_locale": locale, "p_platform": "ios"])
        switch answer {
        case .ok: return true
        case .rejected(let reason) where Self.missingFunction(reason):
            if case .ok = await call("push_register", ["p_token": token, "p_locale": locale]) { return true }
            return false
        default: return false
        }
    }

    func unregisterPush(token: String) async {
        _ = await call("push_unregister", ["p_token": token])
    }

    func setNotifyPrefs(push: Bool, goalReminder: Bool, partyInvite: Bool, eventNews: Bool) async -> Bool {
        let answer = await call("notify_prefs_set", [
            "p_push": push, "p_goal_reminder": goalReminder, "p_party_invite": partyInvite, "p_event_news": eventNews,
        ])
        if case .ok = answer { return true }
        return false
    }

    // MARK: - 계정 삭제(0021) · Apple 토큰 취소

    func deleteAccount() async -> AccountDeletion {
        AccountDeletion.of(await call("account_delete"))
    }

    /// 지금 계정이 Apple 로 로그인했는가(세션 app_metadata 의 provider · providers)
    var signedInWithApple: Bool {
        guard let user = service.client?.auth.currentUser else { return false }
        if case .string(let provider)? = user.appMetadata["provider"], provider == "apple" { return true }
        if case .array(let list)? = user.appMetadata["providers"] {
            return list.contains { if case .string(let p) = $0 { return p == "apple" } else { return false } }
        }
        return user.identities?.contains { $0.provider == "apple" } ?? false
    }

    /// 지금 계정이 구글로 로그인했는가(설정 › 연결된 계정 줄의 값)
    var signedInWithGoogle: Bool {
        guard let user = service.client?.auth.currentUser else { return false }
        if case .string(let provider)? = user.appMetadata["provider"], provider == "google" { return true }
        return user.identities?.contains { $0.provider == "google" } ?? false
    }

    /// 이 계정의 이메일(연결된 계정 카드) — 모르면 nil
    var email: String? { service.client?.auth.currentUser?.email }

    /// Apple refresh 토큰 취소(Edge Function `apple-revoke`) — 실패해도 삭제는 이어 간다(돌려줌: 서버가 취소했다고 답했나)
    func revokeApple(authorizationCode: String) async -> Bool {
        guard let client = service.client, let base = service.config.supabaseURL,
              let session = try? await client.auth.session else { return false }
        var request = URLRequest(url: base.appendingPathComponent("functions/v1/apple-revoke"))
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(service.config.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        for (key, value) in AppVersion.headers(storeNumber: service.config.storeNumber) {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["authorization_code": authorizationCode])
        guard let received = try? await URLSession.shared.data(for: request),
              let status = (received.1 as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else { return false }
        return ((try? JSONSerialization.jsonObject(with: received.0)) as? [String: Any])?["ok"] as? Bool ?? false
    }
}
