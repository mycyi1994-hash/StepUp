import PhotosUI
import SwiftUI

/// 프로필 수정(안드로이드 `ProfileEditScreen` — 시안 03): 원 사진 · "사진 변경"(이 폰에만 저장) · 닉네임 칸(N/16) · 저장.
/// 이름은 이 폰과 서버(`profile_name_set`) 둘 다에 — 크루장 · 명단 · 대기실이 서버 이름을 본다. 못 보냈으면 다음에 다시 보낸다.
struct ProfileEditView: View {
    @Environment(AppModel.self) private var model
    @Environment(ProfileModel.self) private var profile
    @Environment(\.dismiss) private var dismiss

    @State private var name = AccountPrefs.nickname
    @State private var picked: PhotosPickerItem?
    @State private var photoNote: String?
    @State private var photoFailed = false
    @State private var saving = false
    @State private var nameFailed = false

    private var cleaned: String { ProfileName.clean(name) }
    private var changed: Bool { cleaned != AccountPrefs.nickname }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 12) {
                    ProfileAvatar(image: profile.avatar, size: 112)
                    PhotosPicker(selection: $picked, matching: .images) {
                        Text(L("pe_change_photo"))
                            .stepUpText(StepUpType.smallButton)
                            .foregroundStyle(StepUpColors.accentText)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 36)
                            .background(Capsule().fill(StepUpColors.primary.opacity(0.12)))
                    }
                    .accessibilityIdentifier("profile-photo-change")
                    if let photoNote {
                        Text(photoNote).stepUpText(StepUpType.caption)
                            .foregroundStyle(photoFailed ? StepUpColors.live : StepUpColors.secondaryLabel)
                    }
                }
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L("pe_nickname")).stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    HStack {
                        TextField(L("pe_nickname_placeholder"), text: $name)
                            .stepUpText(StepUpType.body)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .accessibilityIdentifier("profile-name-field")
                            .onChange(of: name) { _, value in
                                if value.count > ProfileName.maxLength { name = String(value.prefix(ProfileName.maxLength)) }
                            }
                        Text("\(name.count) / \(ProfileName.maxLength)")
                            .font(StepUpFont.number(15))
                            .foregroundStyle(StepUpColors.tertiaryLabel)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).fill(StepUpColors.card))
                    .overlay(RoundedRectangle(cornerRadius: StepUpMetrics.fieldRadius).stroke(StepUpColors.rim, lineWidth: 1))
                    Text(name.isEmpty ? L("pe_nickname_empty") : L("pe_nickname_limit", ProfileName.maxLength))
                        .stepUpText(StepUpType.caption).foregroundStyle(StepUpColors.secondaryLabel)
                    if nameFailed {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("pe_name_failed_title")).stepUpText(StepUpType.rowTitle)
                            Text(L("pe_name_failed_body")).stepUpText(StepUpType.caption)
                        }
                        .foregroundStyle(StepUpColors.live)
                    }
                }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(
                title: saving ? L("pe_saving") : (nameFailed ? L("pe_save_again") : L("pe_save")),
                state: saving ? .loading : (changed || nameFailed ? .idle : .disabled),
                arrow: false
            ) {
                Task { await save() }
            }
            .padding(.horizontal, StepUpMetrics.gutter)
            .padding(.bottom, 12)
            .accessibilityIdentifier("profile-save")
        }
        .background(StepUpColors.background.ignoresSafeArea())
        .navigationTitle(L("pe_title"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await usePhoto(item) }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let value = cleaned
        // 폰에는 먼저 적는다 — 서버에 못 보내도 이름은 남고 다음 동기화 때 다시 보낸다
        AccountPrefs.nickname = value
        profile.nameSaved(value)
        let api = AccountAPI(service: model.service)
        if await api.setName(value) {
            AccountPrefs.markNicknameSynced(owner: api.owner, name: value)
            nameFailed = false
            dismiss()
        } else {
            nameFailed = true
        }
    }

    private func usePhoto(_ item: PhotosPickerItem) async {
        photoNote = L("pe_photo_saving")
        photoFailed = false
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data), AccountPrefs.saveAvatar(image) else {
            photoNote = L("pe_photo_failed_title")
            photoFailed = true
            picked = nil
            return
        }
        profile.avatarChanged()
        photoNote = L("pe_photo_saved")
        picked = nil
    }
}
