import Foundation

/// 러닝 서버 호출(안드로이드 `StepUpServer.recordSession` · `reportOverspeedStop` · `EconomyApi.economy`) — 같은 인자 · 같은 모양
@MainActor
final class SupabaseRunServer: RunServer {
    let service: SupabaseService

    init(service: SupabaseService) {
        self.service = service
    }

    var currentOwner: String? { service.currentUserID }

    func recordSession(_ run: SavedRun) async -> ServerAnswer<SessionRecorded> {
        let first = await sendRecord(run, withSneaker: run.sneakerId > 0)
        // 서버에 p_sneaker 를 받는 함수가 아직 없으면(PGRST202) 신발 번호 없이 한 번 더 — 거절로 두면 이 러닝은 다시 올라가지 않는다
        var answer = first
        if run.sneakerId > 0, case .rejected(let reason) = first, Self.missingFunction(reason) {
            answer = await sendRecord(run, withSneaker: false)
        }
        return answer
    }

    /// 크루 러닝이었으면 어느 크루였는지 적는다(안드로이드 followUp — 서버는 비어 있을 때만 적으므로 다시 보내도 한 번).
    /// 러닝 확인을 막지 않는다 — 끊기면 [RunController.tagCrews] 가 다음 올리기 때 다시 낸다
    func tagCrew(_ run: SavedRun) async -> ServerAnswer<Data> {
        guard let crew = run.group?.crewId, !crew.isEmpty else { return .rejected("not_crew") }
        return await service.rpcRaw("session_tag_crew", body: Self.json(Self.tagCrewBody(run, crewId: crew)), expectedUser: run.owner)
    }

    nonisolated static func tagCrewBody(_ run: SavedRun, crewId: String) -> [String: Any] {
        ["p_started_at": iso(run.startedAt), "p_crew": crewId]
    }

    func reportOverspeedStop(_ stop: OverspeedStop) async -> ServerAnswer<Void> {
        func send(_ withSneaker: Bool) async -> ServerAnswer<Data> {
            var body: [String: Any] = [
                "p_started_at": Self.iso(stop.startedAt),
                "p_stopped_at": Self.iso(stop.stoppedAt),
            ]
            if withSneaker { body["p_sneaker"] = stop.sneakerId }
            return await service.rpcRaw("report_overspeed_stop", body: Self.json(body), expectedUser: stop.owner)
        }
        var answer = await send(stop.sneakerId > 0)
        if stop.sneakerId > 0, case .rejected(let reason) = answer, Self.missingFunction(reason) {
            answer = await send(false)
        }
        switch answer {
        case .ok: return .ok(())
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    /// 지금 신은 신발의 서버 번호(`my_economy` 의 equipped_id) — 모르면 0
    func equippedSneakerId() async -> Int64 {
        guard case .ok(let data) = await service.rpcRaw("my_economy", body: Data("{}".utf8)) else { return 0 }
        struct Row: Decodable {
            let equippedId: Int64?
            enum CodingKeys: String, CodingKey { case equippedId = "equipped_id" }
        }
        return (try? JSONDecoder().decode([Row].self, from: data))?.first?.equippedId ?? 0
    }

    private func sendRecord(_ run: SavedRun, withSneaker: Bool) async -> ServerAnswer<SessionRecorded> {
        let answer = await service.rpcRaw("record_session", body: Self.json(Self.recordBody(run, withSneaker: withSneaker)), expectedUser: run.owner)
        switch answer {
        case .ok(let data):
            // 표를 돌려주므로 배열로 온다. 행이 없으면 뭔가 잘못된 것이다 — 다시 시도
            guard let row = (try? JSONDecoder().decode([SessionRecorded].self, from: data))?.first else {
                return .retry("empty_answer")
            }
            return .ok(row)
        case .retry(let reason): return .retry(reason)
        case .rejected(let reason): return .rejected(reason)
        case .signInRequired: return .signInRequired
        }
    }

    // MARK: - 모양(검사가 본다)

    /// record_session 인자 — 안드로이드와 같은 이름 · 같은 값.
    /// p_boost_bps · p_faction 은 올릴 때 신은 신발(안드로이드 `equippedBoostBps` · `Faction.of` — 모르면 0 · ""), p_party_size 는 모임 인원(혼자 1)
    nonisolated static func recordBody(_ run: SavedRun, withSneaker: Bool) -> [String: Any] {
        var body: [String: Any] = [
            "p_started_at": iso(run.startedAt),
            "p_ended_at": iso(run.endedAt),
            "p_steps": run.steps,
            "p_duration_sec": run.durationSec,
            "p_track": run.track,
            "p_boost_bps": max(0, run.boostBps ?? 0),
            "p_party_size": max(1, run.group?.partySize ?? 1),
            "p_faction": run.faction ?? "",
            "p_mock_location": run.mockLocation,
        ]
        if withSneaker { body["p_sneaker"] = run.sneakerId }
        return body
    }

    nonisolated static func missingFunction(_ reason: String) -> Bool {
        reason.contains("Could not find the function") || reason.contains("PGRST202")
    }

    /// epoch ms → `2026-12-02T01:02:03.456Z`(자바 Instant.toString 과 같은 순간 — 같은 러닝을 다시 보내면 서버가 같은 줄로 본다)
    nonisolated static func iso(_ ms: Int64) -> String {
        let seconds = ms >= 0 ? ms / 1000 : (ms - 999) / 1000
        let millis = ms - seconds * 1000
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                            from: Date(timeIntervalSince1970: TimeInterval(seconds)))
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ",
                      parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1,
                      parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0, Int(millis))
    }

    nonisolated static func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
    }
}
