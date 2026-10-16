import SwiftUI

/// 설정 > 계정 설정 > 프로필 수정. 가입 때 받은 닉네임·생년월일·성별을 고친다.
/// 저장은 가입 화면과 같은 PATCH /members/me 를 쓴다.
struct ProfileEditView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var birthDate = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()
    @State private var gender = "none"
    @State private var isLoaded = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private static let genders: [(id: String, title: String)] = [
        ("female", "여성"), ("male", "남성"), ("none", "선택 안 함"),
    ]

    private var latestBirthDate: Date {
        Calendar.current.date(byAdding: .year, value: -16, to: Date()) ?? Date()
    }

    private var canSubmit: Bool {
        isLoaded && !nickname.trimmingCharacters(in: .whitespaces).isEmpty && !isSubmitting
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    field("닉네임") {
                        TextField("2~20자", text: $nickname)
                            .font(.app(15, weight: .semibold))
                            .textInputAutocapitalization(.never)
                            .padding(.horizontal, 16)
                            .frame(height: 52)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                            }
                    }

                    field("생년월일") {
                        DatePicker("", selection: $birthDate, in: ...latestBirthDate, displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .labelsHidden()
                    }

                    field("성별") {
                        HStack(spacing: 8) {
                            ForEach(Self.genders, id: \.id) { option in
                                Button {
                                    gender = option.id
                                } label: {
                                    Text(LocalizedStringKey(option.title))
                                        .font(.app(14, weight: .semibold))
                                        .foregroundStyle(gender == option.id ? .white : AppTheme.primaryText)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .background(
                                            gender == option.id ? AppTheme.romancePinkAction : AppTheme.surface,
                                            in: Capsule()
                                        )
                                        .overlay {
                                            Capsule().stroke(
                                                gender == option.id ? .clear : AppTheme.border, lineWidth: 1
                                            )
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("프로필 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("저장") { Task { await submit() } }
                        .font(.app(14, weight: .bold))
                        .foregroundStyle(canSubmit ? AppTheme.romancePinkAction : AppTheme.secondaryText)
                        .disabled(!canSubmit)
                }
            }
            .task { await load() }
            .alert("저장하지 못했어요", isPresented: .init(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(.app(13, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
            content()
        }
    }

    private func load() async {
        guard let me = try? await MemberAPI.me() else { isLoaded = true; return }
        nickname = me.nickname ?? ""
        gender = me.gender ?? "none"
        if let birth = me.birthDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            if let date = formatter.date(from: birth) { birthDate = date }
        }
        isLoaded = true
    }

    private func submit() async {
        let name = nickname.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let me = try await MemberAPI.updateProfile(
                nickname: name, birthDate: birthDate, gender: gender
            )
            authManager.applyProfile(
                nickname: me.nickname ?? name,
                birthDate: me.birthDate,
                gender: me.gender
            )
            dismiss()
        } catch {
            errorMessage = (error as? MemberAPI.ProfileError)?.errorDescription
                ?? String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }
}

#Preview {
    ProfileEditView()
        .environment(AuthManager())
}
