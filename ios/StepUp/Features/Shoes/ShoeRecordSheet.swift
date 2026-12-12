import SwiftUI

/// 신발 기록(안드로이드 `RecordSheet` SD15 ~ SD17 — 읽기 전용): 남색 작은 카드 · 이름 + 등급 · No., 신발 번호 · 등급 · 레벨 · 획득일, 닫기.
/// 체인 등록 줄은 블록체인 판에만이라 스토어 판(iOS)에는 없다. 획득일은 서버 `my_sneaker_dates`(0110) — 모르면 "—"
struct ShoeRecordSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let shoe: ServerSneaker

    var body: some View {
        ShoeRecordContent(shoe: shoe, name: model.shoes.name(shoe), acquiredAt: model.shoes.acquiredAt[shoe.id], onClose: { dismiss() })
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .accessibilityIdentifier("shoe-info-sheet")
    }
}

struct ShoeRecordContent: View {
    let shoe: ServerSneaker
    let name: String
    let acquiredAt: Int64?
    let onClose: () -> Void

    var body: some View {
        CareSheet(onClose: onClose) {
            CareSheetTitle(title: L("care_record"), subtitle: nil)
            Spacer().frame(height: 0)
            header
            VStack(spacing: 8) {
                row(L("sdv_info_number"), String(format: "No. %04lld", shoe.serialNumber), id: "shoe-info-number")
                row(L("sdv_info_rarity"), shoe.rarity.title, id: "shoe-info-rarity") { TierChip(rarity: shoe.rarity, small: true) }
                row(L("sdv_info_level"), "\(shoe.level) / \(shoe.maxLevel)", id: "shoe-info-level")
                row(L("care_record_received"), received, id: "shoe-info-received")
            }
            .padding(.top, 4)
            PrimaryButton(title: L("common_close"), arrow: false, action: onClose)
                .padding(.top, 6)
                .accessibilityIdentifier("shoe-info-ok")
        }
    }

    /// 안드로이드 `sdv_date_pattern`(yyyy.MM.dd) · 기기 시간대
    private var received: String {
        guard let acquiredAt else { return "—" }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = L("sdv_date_pattern")
        return format.string(from: Date(timeIntervalSince1970: Double(acquiredAt) / 1000))
    }

    /// 안드로이드 `CareShoeHeader(stageWidth = 96, showLevel = false)` — 그림만 있는 남색 카드 · 이름 21 · 등급 · No.
    private var header: some View {
        HStack(spacing: 14) {
            V12ShoeCard(shoe: shoe, name: name, mini: true, miniLabels: false).frame(width: 96 * 0.72)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).ui(21, .bold).foregroundStyle(StepUpColors.label).lineLimit(3)
                HStack(spacing: 8) {
                    GradeChip(rarity: shoe.rarity)
                    Text(String(format: "No. %04lld", shoe.serialNumber)).ui(14, .medium).monospacedDigit()
                        .foregroundStyle(StepUpColors.secondaryLabel)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ label: String, _ value: String, id: String) -> some View {
        row(label, value, id: id) { Text(value).ui(14, .semibold).foregroundStyle(StepUpColors.label).multilineTextAlignment(.trailing) }
    }

    /// 안드로이드 `CareInfoRow` — 둥근 10 · 최소 40 · 안 14 / 8, 이름 14 Medium · 값 14 SemiBold 오른쪽
    private func row<V: View>(_ label: String, _ value: String, id: String, @ViewBuilder content: () -> V) -> some View {
        HStack(spacing: 0) {
            Text(label).ui(14, .medium).foregroundStyle(StepUpColors.secondaryLabel).padding(.trailing, 12)
            Spacer(minLength: 0)
            content()
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 10).fill(StepUpColors.fillSecondary))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label + " " + value)
        .accessibilityIdentifier(id)
    }
}
