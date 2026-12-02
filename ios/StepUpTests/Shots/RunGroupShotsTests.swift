import SwiftUI
import XCTest
@testable import StepUp

/// 크루 · 번개 달리는 중(안드로이드 `RunLiveShotsTest` R1 · R1r · R2 · R4 · R10 ~ R14) — 같은 장면 이름 · 같은 견본 값.
/// 12:34 · 2.05km · 6'07" · 퇴근런 크루(만나서 3.2km 코스 · 랜선 5km) · 번개(각자 3 · 5 · 7 · 10km). 숫자는 화면 확인용 견본이다.
final class RunGroupShotsTests: ShotTestCase {
    private static let me = "u-doyun"
    private var path: [GeoPoint] { RunShotsTests.livePath }
    private var here: GeoPoint { path[path.count - 1] }

    private func at(_ f: Double) -> GeoPoint { path[min(path.count - 1, max(0, Int(Double(path.count - 1) * f)))] }

    private func member(_ id: String, _ name: String, _ f: Double, km: Double, host: Bool = false, goal: Int? = nil) -> [String: Any] {
        let p = at(f)
        var row: [String: Any] = ["user_id": id, "name": name, "ready": true, "is_me": id == Self.me, "is_host": host, "km": km,
                                  "lat": p.lat, "lng": p.lng]
        if let goal { row["goal_km"] = goal }
        return row
    }

    private func state(_ members: [[String: Any]], remote: Bool = false, courseKm: Double? = nil, crew: Bool = true) -> PartyStateRow {
        var object: [String: Any] = ["id": crew ? 8801 : 9901, "status": "RUNNING", "server_now": "2026-12-02T03:00:00Z", "members": members,
                                     "run_mode": remote ? "REMOTE" : "TOGETHER", "capacity": 10]
        if crew { object["crew_id"] = "afterwork" } else { object["flash_post_id"] = 501 }
        if let courseKm { object["course_km"] = courseKm; object["course_name"] = "한강 한 바퀴"; object["course_rev"] = 1 }
        return try! JSONDecoder().decode(PartyStateRow.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private var crewTag: RunGroupTag { RunGroupTag(kind: .crew, partyId: 8801, crewId: "afterwork", flashPostId: 0, partySize: 4, title: "퇴근런 크루") }
    private var flashTag: RunGroupTag { RunGroupTag(kind: .flash, partyId: 9901, crewId: "", flashPostId: 501, partySize: 4, title: "반포 한강 야간 번개") }

    private func crewParty(remote: Bool) -> PartyStateRow {
        if remote {
            return state([
                member("u-junho", "준호", 0.9, km: 2.7, host: true, goal: 5),
                member(Self.me, "도윤", 1.0, km: 2.05, goal: 5),
                member("u-jiyeon", "지연", 0.72, km: 4.0, goal: 5),
                member("u-minsu", "현우", 0.5, km: 1.0, goal: 5),
            ], remote: true)
        }
        return state([
            member("u-junho", "준호", 0.98, km: 2.03, host: true),
            member(Self.me, "도윤", 1.0, km: 2.05),
            member("u-jiyeon", "지연", 0.97, km: 2.01),
            member("u-minsu", "현우", 0.96, km: 1.99),
        ], courseKm: 3.2)
    }

    private func flashParty(myGoal: Int = 5) -> PartyStateRow {
        state([
            member("u-sora", "소라", 0.92, km: 4.3, host: true, goal: 7),
            member(Self.me, "도윤", 1.0, km: 2.05, goal: myGoal),
            member("u-ara", "지연", 0.8, km: 7.8, goal: 10),
            member("u-hyun", "준호", 0.66, km: 0.4, goal: 3),
        ], crew: false)
    }

    private func pool(empty: Bool) -> CrewPoolRow {
        try! JSONDecoder().decode(CrewPoolRow.self, from: JSONSerialization.data(withJSONObject: [
            "total": 1240.0, "remaining": empty ? 0.0 : 612.4, "contributors": 4, "exhausted": empty,
        ]))
    }

    /// 지도 — 지금 자리를 가운데, 같이 달리는 사람이 다 들어오게(안드로이드 `followFrame`). 만나서는 가까이
    private func map(_ party: PartyStateRow, near: Bool) -> ShotTileMapView {
        let peers = RunV3GroupPrep.peers(linked: true, state: party)
        if near {
            return ShotTileMapView(track: path, center: here, zoom: 17, pins: false, here: here, peers: peers, arrow: true)
        }
        let mirrored = peers.map { GeoPoint(lat: 2 * here.lat - $0.point.lat, lng: 2 * here.lng - $0.point.lng) }
        return ShotTileMapView(track: path, pins: false, here: here, fit: [here] + peers.map(\.point) + mirrored, peers: peers, arrow: true)
    }

    private func live(_ tag: RunGroupTag, _ party: PartyStateRow, paused: Bool = false, band: RunV3Band? = nil,
                      pool poolRow: CrewPoolRow? = nil, near: Bool = false) -> some View {
        let ui = RunV3GroupPrep.ui(group: tag, linked: true, state: party, myKm: 2.05, runGoalKm: 5, pool: poolRow)
        let mapView = map(party, near: near)
        return RunLiveSoloContent(time: "12:34", distance: "2.05", pace: "6'07\"", km: 2.05, paused: paused, band: band,
                                  shoe: nil, shoeName: nil, shoePercent: nil, onDetails: {}, onExpandMap: {},
                                  group: ui, holdToStop: false) { mapView }
    }

    @MainActor func testCrewLive() {
        let meet = crewParty(remote: false)
        let remote = crewParty(remote: true)
        shotBoth("R1_크루만나서_달리는중") { self.live(self.crewTag, meet, pool: self.pool(empty: false), near: true) }
        shotBoth("R1r_크루랜선_달리는중") { self.live(self.crewTag, remote, pool: self.pool(empty: false)) }
        shot("R4_크루러닝_일시정지", dark: true) { self.live(self.crewTag, meet, paused: true, pool: self.pool(empty: false), near: true) }
        shot("R11_크루체력다씀", dark: false) {
            self.live(self.crewTag, remote, band: RunV3Band(icon: "heart", title: L("rv3_pool_empty_title"), body: L("rv3_pool_empty_body"),
                                                            tone: .violet, tag: "run-crew-pool-empty"),
                      pool: self.pool(empty: true))
        }
        shot("R12_크루원모두끝냄", dark: false) {
            self.live(self.crewTag, remote, band: RunV3Band(icon: "flag", title: L("rv3_alone_title"), body: L("rv3_alone_left", "0:48"),
                                                            highlight: "0:48", tone: .violet, tag: "run-crew-alone"),
                      pool: self.pool(empty: false))
        }
    }

    @MainActor func testFlashLive() {
        let flash = flashParty()
        shotBoth("R2_번개러닝_달리는중") { self.live(self.flashTag, flash) }
        shot("R4_번개러닝_일시정지", dark: false) { self.live(self.flashTag, flash, paused: true) }
    }

    /// R10 — 혼자 러닝 위치 신호 약함(안드로이드 `gpsLost`)
    @MainActor func testGpsWeak() {
        shot("R10_위치신호약함", dark: false) {
            RunLiveSoloContent(time: "12:34", distance: "2.05", pace: "6'07\"", km: 2.05, paused: false,
                               band: RunV3Band(icon: "scope", title: L("rv3_gps_weak_title"), body: L("rv3_gps_weak_body"), tag: "run-gps-weak"),
                               shoe: nil, shoeName: nil, shoePercent: nil, onDetails: {}, onExpandMap: {}) {
                ShotTileMapView(track: self.path, center: self.here, zoom: 16, pins: false, here: self.here)
            }
        }
    }

    @MainActor func testArrival() {
        let meet = crewParty(remote: false)
        shot("R13_번개러닝_도착", dark: false) {
            RunV3ArrivalContent(mode: .flash, crewName: "", crewModeKnown: true, goalKm: 2, title: L("rv3_arrived_title", "2"),
                                time: "12:34", pace: "6'07\"", others: [], onResult: {})
        }
        let others = meet.people.filter { !$0.me }.map { RunV3Runner(id: $0.userId, name: $0.name ?? "", km: $0.km) }
        shot("R14_크루만나서_코스완주", dark: false) {
            RunV3ArrivalContent(mode: .crewMeet, crewName: "퇴근런 크루", crewModeKnown: true, goalKm: 3.2, title: L("rv3_course_done"),
                                time: "12:34", pace: "3'52\"", others: others, onResult: {})
        }
    }
}
