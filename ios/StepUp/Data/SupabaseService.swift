import Foundation
import Observation
import Supabase

/// 서버(Supabase) 한 곳 — 안드로이드 `StepUpServer` · `SupabaseAuth` · `AccessApi` 의 iOS 판.
///
/// - 로그인 세션은 supabase-swift 기본 저장소(키체인)에 남는다.
/// - 요청마다 `x-stepup-version`(스토어 번호)을 보낸다 — 서버 0120 강제 업데이트.
/// - 서버 문지기가 막은 답(426 `update_required` · 403 `access_required`)은 거절로 굳히지 않고 앱 상태로 올린다.
@MainActor
@Observable
final class SupabaseService {
    let config: AppConfig
    let client: SupabaseClient?

    /// 강제 업데이트(0120) — 서버가 이 판을 더는 받지 않는다. 서버가 다시 받아 주면(성공 답) 풀린다
    private(set) var updateRequired = false
    @ObservationIgnored private var updateBlockedAt: Date?

    /// 접속 코드 문이 요청을 막았을 때 — 앱이 권한을 다시 묻게 한다
    @ObservationIgnored var onAccessRequired: (() -> Void)?

    /// 426 을 받은 뒤 다시 서버에 물어보기까지(안드로이드 UPDATE_RECHECK_MS 5분)
    static let updateRecheck: TimeInterval = 5 * 60

    init(config: AppConfig = .current) {
        self.config = config
        if let url = config.supabaseURL, !config.supabaseKey.isEmpty {
            client = SupabaseClient(
                supabaseURL: url,
                supabaseKey: config.supabaseKey,
                options: SupabaseClientOptions(
                    // 저장된 세션을 곧바로 알린다(만료됐으면 라이브러리가 새로 받아 다시 알린다)
                    auth: .init(emitLocalSessionAsInitialSession: true),
                    global: .init(headers: AppVersion.headers(storeNumber: config.storeNumber))
                )
            )
        } else {
            client = nil
        }
    }

    enum ServiceError: Error {
        case notConfigured
        /// 업데이트가 필요하다고 들은 지 얼마 안 됐다 — 서버를 두드리지 않는다
        case holdingForUpdate
        case missingToken
    }

    // MARK: - 로그인

    func signInWithGoogle(idToken: String, accessToken: String?, nonce: String) async throws {
        try await send { client in
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .google, idToken: idToken, accessToken: accessToken, nonce: nonce)
            )
        }
    }

    func signInWithApple(idToken: String, nonce: String) async throws {
        try await send { client in
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce)
            )
        }
    }

    /// 이 폰의 로그인만 지운다(다른 기기는 그대로 — 안드로이드 로그아웃과 같다)
    func signOut() async {
        try? await client?.auth.signOut(scope: .local)
    }

    // MARK: - 접속 코드(0079)

    /// 로그인 전에도 — 지금 문(OPEN · CLOSED_BETA · OPEN_BETA)
    func accessMode() async throws -> String {
        try await send { client in try await client.rpc("access_mode").execute().value }
    }

    func accessStatus() async throws -> AccessStatus {
        try await send { client in try await client.rpc("access_status").execute().value }
    }

    func redeem(code: String) async throws -> AccessRedeemResult {
        try await send { client in try await client.rpc("access_redeem", params: ["p_code": code]).execute().value }
    }

    // MARK: - 공통

    /// 모든 서버 부름이 지난다 — 강제 업데이트 · 접속 코드 문을 앱 상태로 올린다
    func send<T>(_ work: (SupabaseClient) async throws -> T) async throws -> T {
        guard let client else { throw ServiceError.notConfigured }
        if updateRequired, let at = updateBlockedAt, Date().timeIntervalSince(at) < Self.updateRecheck {
            throw ServiceError.holdingForUpdate
        }
        do {
            let value = try await work(client)
            if updateRequired { updateRequired = false }
            return value
        } catch {
            note(ServerGate.of(error))
            throw error
        }
    }

    /// 문지기 답을 앱 상태로
    private func note(_ gate: ServerGate?) {
        switch gate {
        case .updateRequired:
            updateBlockedAt = Date()
            updateRequired = true
        case .accessRequired:
            onAccessRequired?()
        case nil:
            break
        }
    }

    // MARK: - 상태 코드를 보는 RPC(러닝 올리기)

    /// 지금 로그인한 계정(소문자 uuid) — 저장된 세션 그대로(만료돼도), 없으면 nil
    nonisolated var currentUserID: String? {
        client?.auth.currentUser?.id.uuidString.lowercased()
    }

    /// RPC 하나를 URLSession 으로 직접 — 안드로이드 `StepUpServer` 의 요청과 같은 머리글 · 같은 갈래.
    /// supabase-swift 의 PostgrestError 는 HTTP 상태를 들고 있지 않아, 다시 보낼지(5xx · 끊김)와 거절(4xx)을 가르려고 따로 둔다.
    ///
    /// - expectedUser: 이 계정으로 로그인했을 때만 보낸다(다른 계정의 러닝을 그 계정으로 올리지 않는다)
    func rpcRaw(_ name: String, body: Data, expectedUser: String? = nil) async -> ServerAnswer<Data> {
        guard let client, let base = config.supabaseURL else { return .retry("not_configured") }
        if updateRequired, let at = updateBlockedAt, Date().timeIntervalSince(at) < Self.updateRecheck {
            return .retry(ServerGate.updateReason)
        }
        let session: Session
        do {
            session = try await client.auth.session
        } catch {
            // 세션이 아예 없으면 다시 로그인, 있는데 갱신만 못 했으면(끊김) 다시 시도
            return client.auth.currentSession == nil ? .signInRequired : .retry("session_refresh")
        }
        if let expectedUser, session.user.id.uuidString.lowercased() != expectedUser.lowercased() {
            return .signInRequired
        }
        var request = URLRequest(url: base.appendingPathComponent("rest/v1/rpc/\(name)"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(config.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        for (key, value) in AppVersion.headers(storeNumber: config.storeNumber) {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let data: Data
        let status: Int
        do {
            let (received, response) = try await URLSession.shared.data(for: request)
            data = received
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            return .retry(error.localizedDescription)
        }
        if (200..<300).contains(status) {
            if updateRequired { updateRequired = false }
            return .ok(data)
        }
        let gate = ServerGate.classify(status: status, body: data)
        note(gate)
        return Self.answer(status: status, body: data, gate: gate)
    }

    /// 상태 · 본문 → 갈래(안드로이드 `Http.kt` 와 같다)
    nonisolated static func answer(status: Int, body: Data, gate: ServerGate?) -> ServerAnswer<Data> {
        switch gate {
        case .updateRequired: return .retry(ServerGate.updateReason)
        case .accessRequired: return .retry(ServerGate.accessReason)
        case nil: break
        }
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let message = (object?["message"] as? String) ?? String(decoding: body.prefix(300), as: UTF8.self)
        let code = (object?["code"] as? String).map { " (\($0))" } ?? ""
        switch status {
        case 0, 401, 408, 429, 500...599:
            return .retry(message + code)
        case 400...499:
            return .rejected(message + code)
        default:
            return .retry(message + code)
        }
    }
}
