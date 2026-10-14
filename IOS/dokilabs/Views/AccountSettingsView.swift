import SwiftUI

/// 설정 > 계정 설정. 프로필 정보 확인, 로그아웃, 회원 탈퇴.
struct AccountSettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var showsDeleteConfirm = false
    @State private var deleteErrorMessage: String?
    @State private var isDeleting = false
    @State private var showsProfileEdit = false
    /// 서버에서 받은 내 정보. 크레딧·팔로잉처럼 로컬에 없는 값이 실린다.
    @State private var me: MemberMe?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    profileCard

                    VStack(spacing: 10) {
                        if !authManager.isGuest {
                            editProfileRow
                        }
                        signOutRow
                        deleteAccountRow
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("계정 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .sheet(isPresented: $showsProfileEdit) {
                ProfileEditView()
            }
            // 로그아웃과 같은 이유로 alert 다 — 되돌릴 수 없는 일이라 취소가 반드시 보여야 한다.
            .alert(LocaleStore.text("정말 탈퇴하시겠어요?"), isPresented: $showsDeleteConfirm) {
                Button("취소", role: .cancel) {}
                Button("탈퇴하기", role: .destructive) {
                    Task { await deleteAccount() }
                }
            } message: {
                Text("계정과 대화 이력이 모두 삭제되며 되돌릴 수 없습니다.")
            }
            .alert(LocaleStore.text("탈퇴 실패"), isPresented: .init(
                get: { deleteErrorMessage != nil },
                set: { if !$0 { deleteErrorMessage = nil } }
            )) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(deleteErrorMessage ?? "")
            }
            .overlay {
                if isDeleting {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        ProgressView()
                            .controlSize(.large)
                    }
                }
            }
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if authManager.isGuest {
                infoRow(label: LocaleStore.text("이용 상태"), value: LocaleStore.text("게스트 (로그인 안 함)"))
            } else {
                infoRow(label: "닉네임", value: me?.nickname ?? authManager.currentMember?.nickname ?? "-")
                Divider()
                infoRow(label: LocaleStore.text("이메일"), value: me?.email ?? authManager.currentMember?.email ?? "-")
                if let birth = me?.birthDate {
                    Divider()
                    infoRow(label: "생년월일", value: birth)
                }
                if let gender = me?.gender, gender != "none" {
                    Divider()
                    infoRow(label: "성별", value: gender == "female" ? "여성" : "남성")
                }
                if let me {
                    Divider()
                    infoRow(label: "보유 크레딧", value: "\(me.creditBalance)")
                    Divider()
                    infoRow(label: LocaleStore.text("팔로잉"), value: LocaleStore.text("{n}명").replacingOccurrences(of: "{n}", with: "\(me.followingCount)"))
                    Divider()
                    infoRow(label: LocaleStore.text("회원번호"), value: "#\(me.id)")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
        .task {
            me = try? await MemberAPI.me()
        }
        .onChange(of: showsProfileEdit) { was, isShowing in
            // 프로필 수정 시트가 닫히면 새 값을 다시 받아 온다.
            if was, !isShowing {
                Task { me = try? await MemberAPI.me() }
            }
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)
            Spacer()
            Text(value)
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
        }
    }

    private var editProfileRow: some View {
        Button {
            showsProfileEdit = true
        } label: {
            Text("프로필 수정")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private var signOutRow: some View {
        Button {
            authManager.signOut()
            dismiss()
        } label: {
            Text(authManager.isGuest ? "로그인하러 가기" : "로그아웃")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private var deleteAccountRow: some View {
        Button {
            showsDeleteConfirm = true
        } label: {
            Text("회원 탈퇴")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.urgentRed)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        // 게스트는 삭제할 계정이 없다.
        .opacity(authManager.isGuest ? 0 : 1)
        .disabled(authManager.isGuest)
    }

    private func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }

        do {
            try await authManager.deleteAccount()
            dismiss()
        } catch {
            deleteErrorMessage = LocaleStore.text("탈퇴 처리에 실패했습니다. 잠시 후 다시 시도해 주세요.")
        }
    }
}

#Preview {
    AccountSettingsView()
        .environment(AuthManager())
}
