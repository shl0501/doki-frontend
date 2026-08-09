import SwiftUI

struct SettingsView: View {
    @Environment(AuthManager.self) private var authManager

    let onViewAllFollowing: () -> Void
    let onViewAllShorts: () -> Void
    let onPlayShort: (Int) -> Void
    let onOpenPlans: () -> Void
    let onOpenAppSettings: () -> Void

    /// 서버 잔액. 목데이터를 쓰면 실제와 달라 결제·통화 비용 판단이 틀어진다.
    @State private var creditBalance = 0
    @State private var me: MemberMe?
    @State private var showRecharge = false
    /// 좋아요(팔로우)한 캐릭터 + 대화한 적 있는 캐릭터를 합친 목록.
    @State private var interestedCharacters: [InterestedCharacter] = []

    private func loadMe() async {
        guard let profile = try? await MemberAPI.me() else { return }
        me = profile
        creditBalance = profile.creditBalance
    }

    private func loadInterested() async {
        async let followed = try? FollowAPI.following()
        async let talked = try? ConversationAPI.list()

        var merged: [Int: InterestedCharacter] = [:]
        for c in (await followed) ?? [] {
            merged[c.id] = InterestedCharacter(
                id: String(c.id), name: c.name ?? "", photoURL: c.profilePhotoURL.flatMap(URL.init(string:))
            )
        }
        for row in (await talked) ?? [] where merged[row.characterId] == nil {
            merged[row.characterId] = InterestedCharacter(
                id: String(row.characterId), name: row.characterName ?? "", photoURL: row.photoURL
            )
        }
        interestedCharacters = merged.values.sorted { $0.id < $1.id }
    }

    private let shortThumbWidth: CGFloat = 112
    private let packageColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    // 좋아요한 숏츠 썸네일 (샘플)
    private var likedShorts: [String] {
        Array(AppMedia.vivianAllFeedImages.prefix(9))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                headerSection
                membershipBanner
                girlfriendSection
                interestedCharactersSection
                likedShortsSection
                menuSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(AppTheme.background)
        .task { await loadMe() }
        .task { await loadInterested() }
        .sheet(isPresented: $showRecharge) {
            rechargeSheet
        }
    }

    // MARK: - Header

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
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            creditChip

            Button(action: onOpenAppSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 34, height: 34)
                    .background(AppTheme.surface, in: Circle())
                    .overlay { Circle().stroke(AppTheme.border, lineWidth: 1) }
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 2)
    }

    // 우상단 작은 크레딧 칩 → 탭하면 충전 시트
    private var creditChip: some View {
        Button {
            showRecharge = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.orange)
                Text(creditBalance.formatted())
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(AppTheme.surface, in: Capsule())
            .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 멤버십 배너

    private var membershipBanner: some View {
        Button(action: onOpenPlans) {
            HStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.2), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("프리미엄 멤버십")
                        .font(.app(15, weight: .bold))
                        .foregroundStyle(.white)
                    Text("매일 100 크레딧 · 무제한 영상통화")
                        .font(.app(12))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [
                        Color(hue: 0.78, saturation: 0.62, brightness: 0.72),
                        Color(hue: 0.62, saturation: 0.7, brightness: 0.62),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .shadow(color: Color(hue: 0.72, saturation: 0.6, brightness: 0.6).opacity(0.3), radius: 12, y: 5)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 내 여자친구

    /// 여자친구가 된 캐릭터만. 관심 목록과 성격이 달라 위로 뺀다.
    @ViewBuilder
    private var girlfriendSection: some View {
        let mine = interestedCharacters.filter { RelationshipStage.isGirlfriend($0.id) }
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(title: "내 여자친구", icon: "heart.fill", tint: Self.romance, action: nil)
                characterRow(mine, tint: Self.romance)
            }
        }
    }

    // MARK: - 관심있는 캐릭터

    /// 한 번이라도 대화한 캐릭터 + 좋아요만 눌러둔 캐릭터를 함께 담는다.
    /// 둘을 나누면 사용자 입장에서 구분할 이유가 없어 하나로 묶었다.
    @ViewBuilder
    private var interestedCharactersSection: some View {
        let others = interestedCharacters.filter { !RelationshipStage.isGirlfriend($0.id) }
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "관심있는 캐릭터", icon: "sparkles",
                tint: AppTheme.primaryText, action: onViewAllFollowing
            )
            if others.isEmpty {
                Text("아직 관심있는 캐릭터가 없어요")
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText.opacity(0.8))
                    .padding(.vertical, 10)
            } else {
                characterRow(others, tint: AppTheme.secondaryText)
            }
        }
    }

    private static let romance = Color(red: 1.0, green: 0.34, blue: 0.54)

    private func characterRow(_ items: [InterestedCharacter], tint: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(items) { item in
                    VStack(spacing: 8) {
                        ZStack(alignment: .bottomTrailing) {
                            RemoteCharacterImage(
                                character: item.asCharacter, url: item.photoURL, isCircle: true
                            )
                            .frame(width: 64, height: 64)
                            .overlay { Circle().stroke(tint.opacity(0.35), lineWidth: 2) }

                            if RelationshipStage.isGirlfriend(item.id) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 20, height: 20)
                                    .background(Self.romance, in: Circle())
                                    .overlay { Circle().stroke(AppTheme.background, lineWidth: 2) }
                                    .offset(x: 2, y: 2)
                            }
                        }

                        Text(item.name)
                            .font(.app(12, weight: .medium))
                            .foregroundStyle(AppTheme.primaryText)
                            .lineLimit(1)
                    }
                    .frame(width: 70)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 좋아요한 숏츠

    private var likedShortsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(title: "좋아요한 숏츠", icon: "play.rectangle.fill", tint: AppTheme.primaryText, action: onViewAllShorts)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(likedShorts.enumerated()), id: \.offset) { index, name in
                        Button {
                            onPlayShort(index)
                        } label: {
                            likedShortThumb(name)
                                .frame(width: shortThumbWidth)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
    }

    private func likedShortThumb(_ name: String) -> some View {
        Color.clear
            .aspectRatio(9.0 / 16.0, contentMode: .fit)
            .overlay {
                Image(name)
                    .resizable()
                    .scaledToFill()
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.pink)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                    .padding(7)
            }
            .overlay(alignment: .bottomLeading) {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                    .padding(7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border, lineWidth: 1)
            }
    }

    // MARK: - Menu

    private var menuSection: some View {
        VStack(spacing: 10) {
            ForEach(SampleData.settingsMenuItems) { item in
                settingsMenuRow(item)
            }
        }
    }

    // MARK: - 충전 시트

    private var rechargeSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.orange)
                    Text("크레딧 충전")
                        .font(.app(20, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    Spacer()
                }

                HStack(spacing: 6) {
                    Text("보유 크레딧")
                        .font(.app(13))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    Text(creditBalance.formatted())
                        .font(.app(18, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .padding(16)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1) }

                LazyVGrid(columns: packageColumns, spacing: 10) {
                    ForEach(SampleData.creditPackages) { package in
                        creditPackageCard(package)
                    }
                }
            }
            .padding(20)
        }
        .background(AppTheme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Shared header

    private func sectionHeader(title: String, icon: String, tint: Color, action: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.app(16, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer()

            if let action {
                Button(action: action) {
                    Text("전체 보기")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Header helpers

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
        // 서버 값이 최신이다. 로컬 토큰에 담긴 값은 로그인 시점 스냅샷이라 뒤처질 수 있다.
        if let nickname = me?.nickname ?? authManager.currentMember?.nickname, !nickname.isEmpty {
            return nickname
        }
        if let email = me?.email ?? authManager.currentMember?.email, !email.isEmpty {
            return email.components(separatedBy: "@").first ?? email
        }
        return "사용자"
    }

    private var displayHandle: String {
        if authManager.isGuest {
            return "로그인 후 모든 기능을 이용할 수 있어요"
        }
        if let email = me?.email ?? authManager.currentMember?.email, !email.isEmpty {
            return email
        }
        return "@user"
    }

    private var avatarInitial: String {
        String(displayName.prefix(1)).uppercased()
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
                            .font(.app(20, weight: .bold))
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
    SettingsView(onViewAllFollowing: {}, onViewAllShorts: {}, onPlayShort: { _ in }, onOpenPlans: {}, onOpenAppSettings: {})
        .environment(AuthManager())
}
