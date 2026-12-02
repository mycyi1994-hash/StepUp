import PhotosUI
import SwiftUI

/// 프로필 수정(안드로이드 `ProfileEditScreen` · `ProfileEditContent`) — "← 프로필 수정" → 원형 사진(120) → 사진 변경 칩 → (사진 안내 · 오류) →
/// 닉네임 칸(66 · N / 16 · 지우기) → 안내 → (이름 오류) → 아래 저장. 사진은 이 폰에만(앨범 · 기본 이미지), 이름은 폰 + 서버(`profile_name_set`).
struct ProfileEditView: View {
    @Environment(AppModel.self) private var model
    @Environment(ProfileModel.self) private var profile
    @Environment(\.dismiss) private var dismiss

    @State private var name = AccountPrefs.nickname
    @State private var photoSheet = false
    @State private var defaultsSheet = false
    @State private var pickerOpen = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: ProfileEditContent.PhotoWork = .idle
    @State private var photoChanged = false
    @State private var saving = false
    @State private var nameFailed = false

    var body: some View {
        ProfileEditContent(
            face: profile.face, name: $name, stored: AccountPrefs.nickname, photo: photo, photoChanged: photoChanged,
            saving: saving, nameFailed: nameFailed,
            onBack: { dismiss() },
            onChangePhoto: { photoSheet = true },
            onSave: { Task { await save() } }
        )
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $photoSheet) {
            PhotoMethodSheet(
                onAlbum: { photoSheet = false; pickerOpen = true },
                onDefaults: { photoSheet = false; defaultsSheet = true }
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $defaultsSheet) {
            DefaultImageSheet(selected: profile.avatarId) { id in
                AccountPrefs.avatarId = id
                profile.avatarChanged()
                photoChanged = true
                defaultsSheet = false
            }
            .presentationDetents([.large])
        }
        .photosPicker(isPresented: $pickerOpen, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await usePhoto(item) }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let value = ProfileName.clean(name)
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
        photo = .saving
        defer { picked = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data), AccountPrefs.saveAvatar(image) else {
            photo = .failed
            return
        }
        AccountPrefs.avatarId = AccountPrefs.avatarCustom
        profile.avatarChanged()
        photoChanged = true
        photo = .idle
    }
}

/// 상태 없는 그림(화면 캡처가 바로 그린다)
struct ProfileEditContent: View {
    enum PhotoWork { case idle, saving, failed }

    let face: ProfileFace
    @Binding var name: String
    let stored: String
    var photo: PhotoWork = .idle
    var photoChanged = false
    var saving = false
    var nameFailed = false
    var onBack: () -> Void = {}
    var onChangePhoto: () -> Void = {}
    var onRetryPhoto: () -> Void = {}
    var onSave: () -> Void = {}

    private let gutter: CGFloat = 24
    private var dirty: Bool { ProfileName.clean(name) != stored }

    var body: some View {
        VStack(spacing: 0) {
            BluePageHeader(title: L("pe_title"), onBack: onBack).padding(.horizontal, gutter)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    EditAvatar(face: face, saving: photo == .saving).frame(maxWidth: .infinity).padding(.top, 24)
                    Button(action: onChangePhoto) {
                        Text(L(photo == .saving ? "pe_photo_saving_chip" : "pe_change_photo")).runText(17, .bold)
                            .foregroundStyle(photo == .saving || saving ? RunTone.muted : V3Tint.blue.tint)
                            .padding(.horizontal, 26)
                            .frame(minWidth: 150, minHeight: 48)
                            .background(Capsule().fill(V3Tint.blue.face))
                    }
                    .buttonStyle(.plain)
                    .disabled(photo == .saving || saving)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .accessibilityIdentifier("pe-change-photo")
                    if photo == .saving || (photoChanged && photo == .idle) {
                        Text(L(photo == .saving ? "pe_photo_saving" : "pe_photo_saved")).runText(15, .medium)
                            .foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, 12)
                    }
                    if photo == .failed {
                        EditErrorCard(title: L("pe_photo_failed_title"), body_: L("pe_photo_failed_body"), action: L("pe_pick_again"),
                                      onAction: onRetryPhoto)
                    }
                    Text(L("pe_nickname")).runText(16, .semibold).foregroundStyle(RunTone.label).padding(.leading, 4).padding(.top, 28)
                    NicknameField(name: $name, enabled: !saving).padding(.top, 10)
                    let atLimit = name.count >= ProfileName.maxLength
                    if name.isEmpty || atLimit {
                        Text(name.isEmpty ? L("pe_nickname_empty") : L("pe_nickname_limit", ProfileName.maxLength))
                            .runText(14, .medium, height: 1.45).foregroundStyle(atLimit ? RunTone.cyan : RunTone.label)
                            .padding(.top, 10).padding(.leading, 4)
                    }
                    if nameFailed {
                        EditErrorCard(title: L("pe_name_failed_title"), body_: L("pe_name_failed_body"))
                    }
                }
                .padding(.horizontal, gutter)
                .padding(.bottom, 24)
            }
            PrimaryButton(
                title: L(saving ? "pe_saving" : (nameFailed ? "pe_save_again" : "pe_save")),
                state: saving ? .loading : (!dirty || photo == .saving ? .disabled : .idle),
                action: onSave
            )
            .padding(.horizontal, gutter)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .accessibilityIdentifier("pe-save")
        }
        .background(RunTone.screen.ignoresSafeArea())
    }
}

/// 원형 사진 120 — 사진 · 기본 이미지 · 사람 윤곽(그라데이션 면 · 둘레 2 cobaltText). 저장 중이면 도는 표시
private struct EditAvatar: View {
    let face: ProfileFace
    let saving: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(
                colors: scheme == .dark
                    ? [Color(red: 0x1B / 255, green: 0x42 / 255, blue: 0x78 / 255), Color(red: 0x0A / 255, green: 0x22 / 255, blue: 0x46 / 255)]
                    : [Color(red: 0xE6 / 255, green: 0xEF / 255, blue: 1), Color(red: 0xCA / 255, green: 0xDC / 255, blue: 0xFB / 255)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            switch face {
            case .photo(let image): Image(uiImage: image).resizable().scaledToFill()
            case .emoji(let emoji): Text(emoji).font(.system(size: 120 * 0.42))
            case .shoe, .empty:
                Image(systemName: "person").font(.system(size: 52, weight: .regular))
                    .foregroundStyle(scheme == .dark ? Color(red: 0xCF / 255, green: 0xE0 / 255, blue: 1) : RunTone.cobalt)
            }
            if saving {
                Circle().fill(Color(red: 3 / 255, green: 0x14 / 255, blue: 0x27 / 255).opacity(0.4))
                ProgressView().tint(.white)
            }
        }
        .frame(width: 120, height: 120)
        .clipShape(Circle())
        .overlay(Circle().stroke(RunTone.cobaltText, lineWidth: 2))
        .accessibilityLabel(L("pe_photo_cd"))
    }
}

/// 닉네임 칸 — 높이 66, 모서리 24, 둘레 2(누르면 파랑), 글 19 Medium, 오른쪽 "N / 16"(17) · 지우기(48)
private struct NicknameField: View {
    @Binding var name: String
    let enabled: Bool
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if name.isEmpty {
                    Text(L("pe_nickname_placeholder")).runText(19, .medium).foregroundStyle(RunTone.muted).lineLimit(1)
                }
                TextField("", text: $name)
                    .runText(19, .medium)
                    .foregroundStyle(enabled ? RunTone.text : RunTone.muted)
                    .tint(RunTone.cyan)
                    .focused($focused)
                    .submitLabel(.done)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(!enabled)
                    .accessibilityIdentifier("pe-nickname")
                    .onChange(of: name) { _, value in
                        if value.count > ProfileName.maxLength { name = String(value.prefix(ProfileName.maxLength)) }
                    }
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            Text(L("pe_count", name.count, ProfileName.maxLength)).numberText(17)
                .foregroundStyle(name.count >= ProfileName.maxLength ? RunTone.cyan : RunTone.label)
                .padding(.leading, 8)
            if !name.isEmpty {
                Button { name = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(enabled ? RunTone.label : RunTone.muted).frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .accessibilityLabel(L("pe_nickname_clear"))
            } else {
                Spacer().frame(width: 16, height: 48)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
        .frame(minHeight: 66)
        .background(RoundedRectangle(cornerRadius: 24).fill(V3.face))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(focused ? StepUpColors.primary : (enabled ? V3.edge : RunTone.divider), lineWidth: 2))
    }
}

/// 사진 · 이름 오류 칸 — 위 20, 모서리 16, 정보 아이콘(30) · 제목 16 Bold · 본문 14, 오른쪽 세로 선 · 행동(16 Bold cyan)
private struct EditErrorCard: View {
    let title: String
    let body_: String
    var action: String?
    var onAction: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "info.circle").font(.system(size: 26)).foregroundStyle(RunTone.cyan).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).runText(16, .bold).foregroundStyle(RunTone.text)
                Text(body_).runText(14, .medium).foregroundStyle(RunTone.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
            if let action {
                Rectangle().fill(RunTone.divider).frame(width: 1, height: 40).padding(.horizontal, 6)
                Button(action: onAction) {
                    Text(action).runText(16, .bold).foregroundStyle(RunTone.cyan).lineLimit(1).padding(.horizontal, 10).frame(minHeight: 48)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 12)
        .frame(minHeight: 72)
        .background(RoundedRectangle(cornerRadius: 16).fill(RunTone.listFace))
        .padding(.top, 20)
    }
}

/// 프로필 사진 고르는 시트(안드로이드 `pe_photo_sheet`) — 앨범에서 · 기본 이미지
private struct PhotoMethodSheet: View {
    let onAlbum: () -> Void
    let onDefaults: () -> Void

    var body: some View {
        StepUpSheet(title: L("pe_photo_sheet_title")) {
            VStack(spacing: 12) {
                Text(L("pe_photo_sheet_body")).runText(15, .medium).foregroundStyle(RunTone.label).multilineTextAlignment(.center)
                V3Group {
                    V3NavRow(title: L("pe_from_album"), systemImage: "photo", tint: .blue, action: onAlbum)
                    V3Divider()
                    V3NavRow(title: L("pe_default_images"), systemImage: "person", tint: .violet, action: onDefaults)
                }
            }
        } actions: { EmptyView() }
    }
}

/// 기본 이미지 16개(안드로이드 `AvatarEmojis` · 4칸)
private struct DefaultImageSheet: View {
    let selected: Int?
    let onPick: (Int) -> Void

    var body: some View {
        StepUpSheet(title: L("pe_default_images")) {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("pe_default_sheet_body")).runText(16, .medium).foregroundStyle(RunTone.label)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(Array(AvatarEmojis.all.enumerated()), id: \.offset) { index, emoji in
                        Button { onPick(index) } label: {
                            Text(emoji).font(.system(size: 34))
                                .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                                .background(Circle().fill(StepUpColors.fill))
                                .overlay(Circle().stroke(selected == index ? StepUpColors.primary : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected == index ? .isSelected : [])
                    }
                }
            }
        } actions: { EmptyView() }
    }
}
