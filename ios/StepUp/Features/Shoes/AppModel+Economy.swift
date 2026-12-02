import Foundation

extension AppModel {
    /// 로그아웃 · 계정 바뀜 — 앞 계정의 신발 · 뽑기 · 가방 사본을 이 폰에서 지운다(안드로이드 `forgetAccountOnPhone` 의 경제 몫)
    func forgetEconomyOnPhone() {
        shoes.clear()
        draws.clear()
        items.clear()
    }
}
