import SwiftUI

/// 설정 > 계정 설정. 프로필 정보 확인, 로그아웃, 회원 탈퇴.
struct AccountSettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var showsDeleteConfirm = false
    @State private var deleteErrorMessage: String?
    @State private var isDeleting = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    profileCard

                    VStack(spacing: 10) {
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
            .confirmationDialog(
                "정말 탈퇴하시겠어요?",
                isPresented: $showsDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("탈퇴하기", role: .destructive) {
                    Task { await deleteAccount() }
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("계정과 대화 이력이 모두 삭제되며 되돌릴 수 없습니다.")
            }
            .alert("탈퇴 실패", isPresented: .init(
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
                infoRow(label: "이용 상태", value: "게스트 (로그인 안 함)")
            } else {
                infoRow(label: "닉네임", value: authManager.currentMember?.nickname ?? "-")
                Divider()
                infoRow(label: "이메일", value: authManager.currentMember?.email ?? "-")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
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
            deleteErrorMessage = "탈퇴 처리에 실패했습니다. 잠시 후 다시 시도해 주세요."
        }
    }
}

#Preview {
    AccountSettingsView()
        .environment(AuthManager())
}
