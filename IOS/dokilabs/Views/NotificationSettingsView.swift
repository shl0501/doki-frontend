import SwiftUI

/// 설정 > 알림 설정. 마케팅 수신 동의 토글과 시스템 알림 설정 진입.
struct NotificationSettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @State private var marketingOptIn = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if let memberId = authManager.currentMember?.id {
                        marketingToggle(memberId: memberId)
                    }
                    systemSettingsRow
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("알림 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .onAppear {
                if let memberId = authManager.currentMember?.id {
                    marketingOptIn = ConsentStore.record(memberId: memberId)?.marketingOptIn ?? false
                }
            }
        }
    }

    private func marketingToggle(memberId: Int) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("마케팅 정보 수신")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Text("새 캐릭터, 이벤트 및 혜택 소식")
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("", isOn: $marketingOptIn)
                .labelsHidden()
                .tint(AppTheme.accentBlue)
                .onChange(of: marketingOptIn) { _, newValue in
                    ConsentStore.setMarketingOptIn(memberId: memberId, newValue)
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    private var systemSettingsRow: some View {
        Button {
            // 푸시 허용 여부는 OS 가 관리한다. 앱에서 바꿀 수 없어 설정 앱으로 보낸다.
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("시스템 알림 설정")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("푸시 알림 허용 여부는 iOS 설정에서 변경")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NotificationSettingsView()
        .environment(AuthManager())
}
