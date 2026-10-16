import SwiftUI

/// 가입 직후 프로필 입력 — 닉네임·생년월일·성별. 약관 동의 다음, 앱 진입 전에 뜬다.
struct ProfileSetupView: View {
    @Environment(AuthManager.self) private var authManager
    @AppStorage(LocaleStore.key) private var preferredLocale = LocaleStore.preferred
    @State private var nickname = ""
    // 기본값을 스크롤이 적은 자리(2000년)에 둔다. 오늘 날짜에서 시작하면 다들 한참 돌린다.
    @State private var birthDate = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()
    @State private var gender = "none"
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var nicknameFocused: Bool

    private static let genders: [(id: String, title: String)] = [
        ("female", "여성"), ("male", "남성"), ("none", "선택 안 함"),
    ]

    private static let earliestBirthDate = Calendar.current.date(
        from: DateComponents(year: 1900, month: 1, day: 1)
    ) ?? Date()

    private var latestBirthDate: Date {
        Calendar.current.date(byAdding: .year, value: -16, to: Date()) ?? Date()
    }

    private var canSubmit: Bool {
        !nickname.trimmingCharacters(in: .whitespaces).isEmpty && !isSubmitting
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("거의 다 왔어요!\n프로필을 알려주세요")
                    .font(.app(24, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineSpacing(4)

                Text("대화에서 캐릭터가 이 이름으로 불러요")
                    .font(.app(14))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.top, 32)
            .padding(.bottom, 28)

            VStack(alignment: .leading, spacing: 18) {
                field("닉네임") {
                    TextField("2~20자", text: $nickname)
                        .font(.app(15, weight: .semibold))
                        .focused($nicknameFocused)
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(nicknameFocused ? AppTheme.accentBlue : AppTheme.border, lineWidth: 1)
                        }
                }

                field("생년월일") {
                    DatePicker(
                        "", selection: $birthDate,
                        in: Self.earliestBirthDate...latestBirthDate,
                        displayedComponents: .date
                    )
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
                                        gender == option.id ? AppTheme.accentBlue : AppTheme.surface,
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

                field("사용 언어") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("앱에서 사용할 언어를 선택해 주세요")
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            languageButton(code: "ko-KR", title: "한국어")
                            languageButton(code: "en-US", title: "English")
                            languageButton(code: "ja-JP", title: "日本語")
                            languageButton(code: "hi-IN", title: "हिन्दी")
                            languageButton(code: "es-ES", title: "Español")
                        }
                    }
                }
            }

            Spacer()

            Button {
                Task { await submit() }
            } label: {
                Text(LocalizedStringKey(isSubmitting ? "저장 중..." : "시작하기"))
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        canSubmit ? AppTheme.accentBlue : AppTheme.secondaryText.opacity(0.4),
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSubmit)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .background(AppTheme.background)
        .onTapGesture { nicknameFocused = false }
        .alert("저장하지 못했어요", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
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

    private func languageButton(code: String, title: String) -> some View {
        let selected = preferredLocale == code
        return Button {
            preferredLocale = code
            LocaleStore.preferred = code
            Task {
                TermsCache.shared.activateLocale(code)
                await TermsCache.shared.refresh()
            }
        } label: {
            HStack {
                Text(verbatim: title)
                    .font(.app(14, weight: .semibold))
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .foregroundStyle(selected ? AppTheme.accentBlue : AppTheme.primaryText)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                selected ? AppTheme.accentBlue.opacity(0.1) : AppTheme.surface,
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? AppTheme.accentBlue : AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
    }

    private func submit() async {
        let name = nickname.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if birthDate < Self.earliestBirthDate {
            errorMessage = String(localized: "1900년생 이후부터 가입할 수 있습니다.")
            return
        }
        if birthDate > latestBirthDate {
            errorMessage = String(localized: "만 16세 이상만 가입할 수 있습니다.")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            // 기기 선택값과 계정 설정을 함께 저장한 뒤 프로필 게이트를 닫는다.
            try await MemberAPI.updatePreferences(preferredLocale: preferredLocale)
            let me = try await MemberAPI.updateProfile(
                nickname: name, birthDate: birthDate, gender: gender
            )
            authManager.applyProfile(
                nickname: me.nickname ?? name,
                birthDate: me.birthDate,
                gender: me.gender
            )
        } catch {
            errorMessage = (error as? MemberAPI.ProfileError)?.errorDescription
                ?? String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }
}

#Preview {
    ProfileSetupView()
        .environment(AuthManager())
}
