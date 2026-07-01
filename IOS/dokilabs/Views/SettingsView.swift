import SwiftUI

struct SettingsView: View {
    @Environment(AuthManager.self) private var authManager

    let onViewAllFollowing: () -> Void
    let onOpenAppSettings: () -> Void

    @State private var creditBalance = SampleData.creditBalance

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                creditCard
                followingSection
                creditRechargeSection
                menuSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(AppTheme.background)
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            userAvatar
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(displayName)
                    .font(.app(18, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Text(displayHandle)
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
            }

            Spacer()

            Button(action: onOpenAppSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 40, height: 40)
                    .background(AppTheme.surface, in: Circle())
                    .overlay { Circle().stroke(AppTheme.border, lineWidth: 1) }
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 4)
    }

    private var userAvatar: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [
                        Color(hue: 0.58, saturation: 0.35, brightness: 0.92),
                        Color(hue: 0.62, saturation: 0.45, brightness: 0.75),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Text(avatarInitial)
                    .font(.app(22, weight: .bold))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .overlay { Circle().stroke(AppTheme.border, lineWidth: 1) }
    }

    private var displayName: String {
        if authManager.isGuest {
            return "게스트"
        }
        if let nickname = authManager.currentMember?.nickname, !nickname.isEmpty {
            return nickname
        }
        if let email = authManager.currentMember?.email, !email.isEmpty {
            return email.components(separatedBy: "@").first ?? email
        }
        return "사용자"
    }

    private var displayHandle: String {
        if authManager.isGuest {
            return "로그인 후 모든 기능을 이용할 수 있어요"
        }
        if let email = authManager.currentMember?.email, !email.isEmpty {
            return email
        }
        return "@user"
    }

    private var avatarInitial: String {
        String(displayName.prefix(1)).uppercased()
    }

    private var creditCard: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("크레딧")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(creditBalance.formatted())
                        .font(.app(28, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("잔액")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }

            Spacer()

            Button {
                creditBalance += 100
            } label: {
                Text("충전")
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(height: 36)
                    .background(AppTheme.primaryText, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    private var followingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("팔로잉")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Button(action: onViewAllFollowing) {
                    Text("전체 보기")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(SampleData.settingsFollowing) { user in
                        VStack(spacing: 8) {
                            ZStack(alignment: .bottomTrailing) {
                                settingsFollowingAvatar(user)
                                    .frame(width: 56, height: 56)
                                    .overlay {
                                        Circle().stroke(AppTheme.primaryText.opacity(0.15), lineWidth: 2)
                                    }

                                if user.online {
                                    Circle()
                                        .fill(Color.green)
                                        .frame(width: 12, height: 12)
                                        .overlay { Circle().stroke(AppTheme.surface, lineWidth: 2) }
                                        .offset(x: 2, y: 2)
                                }
                            }

                            Text(user.name)
                                .font(.app(11, weight: .medium))
                                .foregroundStyle(AppTheme.primaryText)
                                .lineLimit(1)
                        }
                        .frame(width: 64)
                    }
                }
            }
        }
        .padding(18)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    private var creditRechargeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Text("크레딧 충전")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(SampleData.creditPackages) { package in
                    creditPackageCard(package)
                }
            }
        }
    }

    private var menuSection: some View {
        VStack(spacing: 10) {
            ForEach(SampleData.settingsMenuItems) { item in
                settingsMenuRow(item)
            }
        }
    }

    private func settingsFollowingAvatar(_ user: SettingsFollowingUser) -> some View {
        Group {
            if user.name == "Maya" {
                Circle()
                    .fill(AppTheme.mutedFill)
                    .overlay {
                        Image(systemName: "questionmark")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
            } else {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hue: user.hue, saturation: 0.5, brightness: 0.88),
                                Color(hue: user.hue + 0.06, saturation: 0.65, brightness: 0.6),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        Text(String(user.name.prefix(1)))
                            .font(.app(18, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
            }
        }
    }

    private func creditPackageCard(_ package: CreditPackage) -> some View {
        Button {
            creditBalance += package.credits
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 6) {
                    Text("\(package.credits.formatted())")
                        .font(.app(22, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("크레딧")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                    Text(package.price)
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                }

                if let badge = package.badge {
                    Text(badge)
                        .font(.app(10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.primaryText, in: Capsule())
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func settingsMenuRow(_ item: SettingsMenuItem) -> some View {
        Button {
            if item.destructive {
                authManager.signOut()
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: item.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(item.destructive ? AppTheme.urgentRed : AppTheme.primaryText)
                    .frame(width: 40, height: 40)
                    .background(AppTheme.mutedFill, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(item.destructive ? AppTheme.urgentRed : AppTheme.primaryText)
                    if let subtitle = item.subtitle {
                        Text(subtitle)
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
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
    SettingsView(onViewAllFollowing: {}, onOpenAppSettings: {})
        .environment(AuthManager())
}
