import SwiftUI

struct SettingsDetailView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var showsTermsPolicies = false
    @State private var showsAccountSettings = false
    @State private var showsNotificationSettings = false

    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(SampleData.settingsDetailSections) { section in
                        sectionView(section)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .background(AppTheme.background)
        .sheet(isPresented: $showsTermsPolicies) {
            TermsPolicyListView()
        }
        .sheet(isPresented: $showsAccountSettings) {
            AccountSettingsView()
        }
        .sheet(isPresented: $showsNotificationSettings) {
            NotificationSettingsView()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Text("설정")
                .font(.app(20, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer()

            Button {
                authManager.signOut()
            } label: {
                Text("로그아웃")
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(AppTheme.urgentRed)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func sectionView(_ section: SettingsDetailSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title)
                .font(.app(12, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.leading, 4)

            VStack(spacing: 10) {
                ForEach(section.items) { item in
                    detailRow(item)
                }
            }
        }
    }

    private func detailRow(_ item: SettingsDetailItem) -> some View {
        Button {
            // 아직 항목별 화면이 다 없어서 되는 것부터 잇는다.
            switch item.title {
            case "약관 및 정책": showsTermsPolicies = true
            case "계정 설정": showsAccountSettings = true
            case "알림 설정": showsNotificationSettings = true
            default: break
            }
        } label: {
            HStack(spacing: 14) {
                if let icon = item.icon {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 40, height: 40)
                        .background(AppTheme.mutedFill, in: Circle())
                }

                VStack(alignment: .leading, spacing: item.subtitle == nil ? 0 : 3) {
                    Text(item.title)
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    if let subtitle = item.subtitle {
                        Text(subtitle)
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, item.subtitle == nil ? 16 : 14)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsDetailView(onBack: {})
        .environment(AuthManager())
}
