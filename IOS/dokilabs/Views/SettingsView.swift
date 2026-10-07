import SwiftUI

struct SettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.scenePhase) private var scenePhase

    var onExplore: () -> Void = {}
    let onViewAllFollowing: () -> Void
    let onViewAllShorts: () -> Void
    let onPlayShort: (Int) -> Void
    /// 관심 캐릭터를 눌렀을 때 그 캐릭터 프로필로 보낸다.
    var onOpenCharacter: (Character) -> Void = { _ in }
    let onOpenPlans: () -> Void
    /// 모닝콜 전체 목록으로 보낸다.
    let onOpenMorningCall: () -> Void
    let onOpenAppSettings: () -> Void

    /// 서버 잔액. 목데이터를 쓰면 실제와 달라 결제·통화 비용 판단이 틀어진다.
    @State private var creditBalance: Int?
    @State private var me: MemberMe?
    /// 서버 응답이 없어도 본인인증 진입점은 MY 화면에 남겨 둔다.
    /// 확인 전에는 인증을 요구하거나 완료됐다고 단정하지 않는다.
    @State private var identity: IdentityAPI.Status?
    @State private var identityLoadFailed = false
    @State private var showRecharge = false
    /// 크레딧 충전(StoreKit). 상품·결제 상태는 저장소가 들고 있다.
    @State private var purchases = CreditPurchaseStore.shared
    /// 충전 시트 아래 한 줄 안내(취소·승인 대기·실패·완료).
    @State private var rechargeNotice: LocalizedStringKey?
    @State private var showPaymentHistory = false
    /// 고객문의. 설정 상세의 「고객센터」와 같은 화면을 연다 — 두 자리가 같은 일을
    /// 하는데 한쪽만 열리면 눌러 본 사람은 고장으로 읽는다.
    @State private var showSupport = false
    /// 좋아요(팔로우)한 캐릭터 + 대화한 적 있는 캐릭터를 합친 목록.
    @State private var interestedCharacters: [InterestedCharacter] = []
    /// 좋아요한 것들. 목데이터가 아니라 서버에서 받는다.
    @State private var likedShorts: [LikedShort] = []
    @State private var likedGallery: [LikedGalleryMedia] = []
    @State private var hasLoadedInterested = false
    @State private var hasLoadedLikes = false
    /// 전체보기 — 좋아요한 것만 이어서 훑는 화면.
    @State private var shortsViewerIndex: Int?
    @State private var galleryViewerIndex: Int?

    /// 캐릭터별 모닝콜 구독. 서버에 구독 API가 없어 기기에 저장한다(`MorningCall` 참고).
    @ObservedObject private var morningCalls = MorningCallStore.shared

    private func loadLikes() async {
        defer { hasLoadedLikes = true }
        async let shorts = try? LikesAPI.shorts()
        async let gallery = try? LikesAPI.gallery()
        likedShorts = (await shorts) ?? []
        likedGallery = (await gallery) ?? []
    }

    private func loadIdentity() async {
        do {
            identity = try await IdentityAPI.me()
            identityLoadFailed = false
        } catch {
            identityLoadFailed = true
            AppTrace.record(error, context: "본인인증 상태")
        }
    }

    private func loadMe() async {
        do {
            let profile = try await MemberAPI.me()
            me = profile
            creditBalance = profile.creditBalance
        } catch {
            // 실패하면 잔액이 0 으로 남는다 — 정말 0 인 것과 구분이 안 된다.
            AppTrace.record(error, context: "회원 정보")
        }
    }

    private func loadInterested() async {
        defer { hasLoadedInterested = true }
        let loaded = await InterestedCharacter.loadAll()
        interestedCharacters = loaded
        // 여자친구에서 내려온 캐릭터의 구독은 여기서 걷어낸다.
        //
        // 단, 목록을 못 받아 왔을 때는 손대지 않는다. 통신 한 번 실패한 걸
        // '여자친구가 아무도 없다'로 읽으면 멀쩡한 구독이 통째로 날아간다.
        guard !loaded.isEmpty else { return }
        await morningCalls.refresh()
    }

    /// 여자친구가 된 캐릭터. 모닝콜 대상이자 '내 여자친구' 줄에 서는 사람들이다.
    private var girlfriends: [InterestedCharacter] {
        interestedCharacters.filter { RelationshipStage.isGirlfriend($0.id) }
    }

    private let shortThumbWidth: CGFloat = 112
    private let packageColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        // 게스트에게는 이 탭에 보여 줄 것이 없다. 좋아요·관심 캐릭터·멤버십은 전부
        // 계정에 매달린 것이라, 빈 목록을 늘어놓으면 기능이 고장난 것처럼 보인다.
        // 대신 왜 비어 있는지와 무엇을 하면 되는지만 한가운데에 둔다.
        if authManager.isGuest {
            guestGate
        } else {
            memberBody
        }
    }

    /// 게스트가 MY 탭에서 보는 화면.
    private var guestGate: some View {
        VStack(spacing: 14) {
            Spacer()

            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.5))
                .padding(.bottom, 4)

            Text("로그인할까요?")
                .font(.app(20, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Text("좋아요와 관심 캐릭터, 대화 기록은\n계정에 저장돼요.")
                .font(.app(14))
                .foregroundStyle(AppTheme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Button {
                // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
                authManager.signOut()
            } label: {
                Text("로그인")
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppTheme.accentBlue, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 40)
            .padding(.top, 10)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background)
    }

    private var memberBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                headerSection
                identitySection
                if AppConfig.paymentsEnabled {
                    membershipBanner
                }
                morningCallSection
                girlfriendSection
                if !hasLoadedInterested || !hasLoadedLikes {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                } else if interestedCharacters.isEmpty && likedShorts.isEmpty && likedGallery.isEmpty {
                    discoveryEmptyState
                } else {
                    interestedCharactersSection
                    likedShortsSection
                    likedGallerySection
                }
                menuSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(AppTheme.background)
        .task { await loadMe() }
        .task { await loadIdentity() }
        // 웹에서 본인인증을 마치고 돌아오면 바로 "완료"로 바뀌어야 한다.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await loadIdentity() } }
        }
        .task { await loadInterested() }
        .task { await loadLikes() }
        .sheet(isPresented: $showSupport) {
            SupportView()
        }
        .sheet(isPresented: $showRecharge, onDismiss: { rechargeNotice = nil }) {
            rechargeSheet
        }
        // 백그라운드 재전송(Transaction.updates·unfinished)으로 지급되면 잔액도 따라온다.
        .onReceive(NotificationCenter.default.publisher(for: .creditBalanceChanged)) { note in
            if let balance = note.object as? Int { creditBalance = balance }
        }
        .sheet(isPresented: $showPaymentHistory) {
            PaymentHistoryView()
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
            // 충전(=판매)이 없는 동안에는 열지 않는다. 잔액 표시는 그대로 둔다 —
            // 크레딧은 출석으로도 쌓이므로 잔액 자체는 지금도 의미가 있다.
            showRecharge = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.orange)
                Text(creditBalance?.formatted() ?? "—")
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(AppTheme.surface, in: Capsule())
            .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .disabled(!AppConfig.creditPurchaseEnabled)
    }

    // MARK: - 멤버십 배너

    // MARK: - 본인인증

    /// 결제와 성인 콘텐츠의 관문이라 MY 맨 위에 둔다. 인증창은 웹에만 있어서 브라우저로 보낸다.
    @ViewBuilder
    private var identitySection: some View {
        if let identity {
            if identity.verified {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(identity.isAdult ? "본인인증 완료 · 성인 확인됨" : "본인인증 완료")
                        .font(.app(12, weight: .semibold))
                }
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).stroke(AppTheme.border, lineWidth: 1) }
            } else {
                Button {
                    UIApplication.shared.open(IdentityAPI.verificationPageURL)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(AppTheme.background)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.background.opacity(0.2), in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text("본인인증을 완료해 주세요")
                                .font(.app(15, weight: .bold))
                            Text("크레딧 결제와 성인 콘텐츠 이용에 필요해요")
                                .font(.app(12))
                                .opacity(0.8)
                                .lineLimit(1)
                        }
                        .foregroundStyle(AppTheme.background)

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(AppTheme.background.opacity(0.9))
                    }
                    .padding(16)
                    .background(AppTheme.primaryText, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
        } else {
            Button {
                Task { await loadIdentity() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 20, weight: .semibold))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("본인인증")
                            .font(.app(15, weight: .bold))
                        Text(identityLoadFailed ? "상태를 확인하지 못했어요 · 다시 시도" : "상태 확인 중…")
                            .font(.app(12))
                    }
                    Spacer()
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(AppTheme.primaryText)
                .padding(16)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .disabled(!identityLoadFailed)
        }
    }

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
                    Text(RemoteConfig.string(
                        "copy.membership_banner_subtitle",
                        fallback: "매일 \(PricingConfig.value("plan_premium_daily_credits")) 크레딧 · 무제한 영상통화"
                    ))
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

    // MARK: - 모닝콜

    /// MY 탭에는 요약 한 줄만 둔다. 목록은 `MorningCallView` 가 갖는다 —
    /// 여기에 캐릭터 수만큼 행을 쌓으면 여자친구가 늘수록 아래 섹션들이 밀려 내려간다.
    @ViewBuilder
    private var morningCallSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "sunrise.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MorningCall.tint)
                Text("모닝콜")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
            }

            Button(action: onOpenMorningCall) {
                if activeMorningCalls > 0 {
                    morningCallSummary
                } else {
                    morningCallTeaser
                }
            }
            .buttonStyle(.plain)
        }
    }

    /// 신청한 게 있을 때. 몇 명인지와 이번 달 청구액만 알면 되고, 누구인지는 들어가서 본다.
    private var morningCallSummary: some View {
        HStack(spacing: 12) {
            Image(systemName: "alarm.waves.left.and.right.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(MorningCall.tint)
                .frame(width: 38, height: 38)
                .background(MorningCall.tint.opacity(0.12), in: Circle())

            Text("\(activeMorningCalls)명 신청 중")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer(minLength: 8)

            Text(MorningCall.monthlyTotalLabel(count: activeMorningCalls))
                .font(.app(13, weight: .bold))
                .foregroundStyle(AppTheme.secondaryText)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.6))
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    /// 아직 아무도 신청 안 했을 때. 요약 줄로는 상품이 뭔지 안 드러나므로 홍보를 겸한다.
    private var morningCallTeaser: some View {
        let isLocked = girlfriends.isEmpty
        return HStack(spacing: 14) {
            Image(systemName: "sunrise.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(isLocked ? MorningCall.tint : .white)
                .frame(width: 44, height: 44)
                .background(isLocked ? MorningCall.tint.opacity(0.12) : .white.opacity(0.2), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text("아침마다 여자친구가 깨워줘요")
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(isLocked ? AppTheme.primaryText : .white)
                Text(girlfriends.isEmpty
                     ? "여자친구가 되면 신청할 수 있어요"
                     : "캐릭터마다 따로 신청해요")
                    .font(.app(12))
                    .foregroundStyle(isLocked ? AppTheme.secondaryText : .white.opacity(0.85))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(AppConfig.paymentsEnabled ? MorningCall.priceLabel : "모닝콜")
                .font(.app(13, weight: .bold))
                .foregroundStyle(isLocked ? MorningCall.tint : .white)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(isLocked ? MorningCall.tint.opacity(0.1) : .white.opacity(0.22), in: Capsule())
        }
        .padding(16)
        .background(
            isLocked ? AnyShapeStyle(AppTheme.surface) : AnyShapeStyle(MorningCall.gradient),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            if isLocked {
                RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .shadow(color: isLocked ? .clear : MorningCall.tint.opacity(0.3), radius: 12, y: 5)
    }

    private var activeMorningCalls: Int {
        girlfriends.filter { morningCalls.isOn($0.id) }.count
    }

    // MARK: - 내 여자친구

    /// 여자친구가 된 캐릭터만. 관심 목록과 성격이 달라 위로 뺀다.
    @ViewBuilder
    private var girlfriendSection: some View {
        if !girlfriends.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(title: "내 여자친구", icon: "heart.fill", tint: Self.romance, action: nil)
                characterRow(girlfriends, tint: Self.romance)
            }
        }
    }

    // MARK: - 관심있는 캐릭터

    private var discoveryEmptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(AppTheme.romancePinkAction)
                .padding(.bottom, 2)

            Text("아직 모아둔 콘텐츠가 없어요")
                .font(.app(16, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
            Text("마음에 드는 캐릭터와 숏츠를 여기에서 다시 볼 수 있어요.")
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)

            HStack(spacing: 10) {
                Button("캐릭터 둘러보기", action: onExplore)
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(AppTheme.romancePinkAction, in: Capsule())
                Button("숏츠 보기", action: onViewAllShorts)
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(AppTheme.surface, in: Capsule())
                    .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1) }
    }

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
                Button("캐릭터 둘러보기", action: onExplore)
            } else {
                characterRow(others, tint: AppTheme.secondaryText)
            }
        }
    }

    private static let romance = AppTheme.romancePink

    private func characterRow(_ items: [InterestedCharacter], tint: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(items) { item in
                    Button { onOpenCharacter(item.asCharacter) } label: {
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
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 좋아요한 것들

    @ViewBuilder
    private var likedShortsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "좋아요한 숏츠", icon: "play.rectangle.fill",
                tint: AppTheme.primaryText,
                action: likedShorts.isEmpty ? nil : { shortsViewerIndex = 0 }
            )

            if likedShorts.isEmpty {
                emptyLine("아직 좋아요한 숏츠가 없어요")
                Button("숏츠 둘러보기", action: onViewAllShorts)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(likedShorts.enumerated()), id: \.element.id) { index, item in
                            Button { shortsViewerIndex = index } label: {
                                likedThumb(item.thumb, isVideo: true)
                                    .frame(width: shortThumbWidth)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { shortsViewerIndex != nil },
            set: { if !$0 { shortsViewerIndex = nil } }
        )) {
            LikedMediaViewer(
                items: likedShorts.map {
                    .init(url: $0.thumb, full: nil, isVideo: true, title: $0.characterName, shortID: $0.id, characterID: $0.characterID)
                },
                startIndex: shortsViewerIndex ?? 0,
                onClose: { shortsViewerIndex = nil }
            )
        }
    }

    @ViewBuilder
    private var likedGallerySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "좋아요한 게시물", icon: "heart.text.square.fill",
                tint: AppTheme.primaryText,
                action: likedGallery.isEmpty ? nil : { galleryViewerIndex = 0 }
            )

            if likedGallery.isEmpty {
                emptyLine("아직 좋아요한 게시물이 없어요")
                Button("캐릭터 둘러보기", action: onExplore)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(likedGallery.enumerated()), id: \.element.id) { index, item in
                            Button { galleryViewerIndex = index } label: {
                                likedThumb(item.thumb, isVideo: item.isVideo)
                                    .frame(width: shortThumbWidth)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { galleryViewerIndex != nil },
            set: { if !$0 { galleryViewerIndex = nil } }
        )) {
            LikedMediaViewer(
                items: likedGallery.map {
                    .init(url: $0.thumb, full: $0.full, isVideo: $0.isVideo, title: nil)
                },
                startIndex: galleryViewerIndex ?? 0,
                onClose: { galleryViewerIndex = nil }
            )
        }
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.app(12))
            .foregroundStyle(AppTheme.secondaryText.opacity(0.8))
            .padding(.vertical, 10)
    }

    private func likedThumb(_ url: URL?, isVideo: Bool) -> some View {
        Color.clear
            .aspectRatio(9.0 / 16.0, contentMode: .fit)
            .overlay {
                CachedAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(AppTheme.mutedFill)
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.pink)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                    .padding(7)
            }
            .overlay(alignment: .bottomLeading) {
                if isVideo {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                        .padding(7)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border, lineWidth: 1)
            }
    }

    // MARK: - 메뉴

    private var menuSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(title: "설정", icon: "gearshape.fill",
                          tint: AppTheme.primaryText, action: nil)

            VStack(spacing: 0) {
                ForEach(SampleData.settingsMenuItems) { item in
                    settingsMenuRow(item)
                    if item.id != SampleData.settingsMenuItems.last?.id {
                        Divider().padding(.leading, 54)
                    }
                }
            }
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
    }

    // MARK: - 크레딧 충전

    private var rechargeSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("크레딧 충전")
                    .font(.app(19, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Button { showRecharge = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)
            }

            Text("보유 \(creditBalance?.formatted() ?? "—") 크레딧")
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)

            if purchases.loadFailed && !purchases.items.isEmpty {
                Text("상품을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.")
                    .font(.app(13)).foregroundStyle(AppTheme.secondaryText)
                Button("다시 시도") { Task { await purchases.loadProducts() } }
                    .disabled(purchases.isLoading || purchases.purchasingProductID != nil)
            }
            if purchases.items.isEmpty {
                Group {
                    if purchases.isLoading {
                        ProgressView()
                    } else {
                        Text(purchases.loadFailed
                             ? "상품을 불러오지 못했어요. 잠시 후 다시 시도해 주세요."
                             : "지금은 구매할 수 있는 상품이 없어요.")
                            .font(.app(13))
                            .foregroundStyle(AppTheme.secondaryText)
                            .multilineTextAlignment(.center)
                        Button("다시 시도") {
                            Task { await purchases.loadProducts() }
                        }
                        .disabled(purchases.isLoading || purchases.purchasingProductID != nil)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            } else {
                LazyVGrid(columns: packageColumns, spacing: 10) {
                    ForEach(purchases.items) { item in
                        creditPackageCard(item)
                    }
                }
            }

            if let rechargeNotice {
                Text(rechargeNotice)
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 0)
        }
        .task { await purchases.loadProducts() }
        .padding(20)
        .background(AppTheme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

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

    private func buy(_ item: CreditPurchaseStore.Item) async {
        rechargeNotice = nil
        switch await purchases.purchase(item) {
        case .granted(let balance):
            creditBalance = balance
            rechargeNotice = "충전이 완료됐어요."
            await loadMe()
        case .cancelled:
            break
        case .pending:
            rechargeNotice = "승인을 기다리고 있어요. 승인되면 크레딧이 들어와요."
        case .failed:
            rechargeNotice = "결제를 완료하지 못했어요. 결제된 경우 잠시 후 자동으로 반영돼요."
        }
    }

    private func creditPackageCard(_ item: CreditPurchaseStore.Item) -> some View {
        let busy = purchases.purchasingProductID != nil
        let mine = purchases.purchasingProductID == item.productID
        return Button {
            Task { await buy(item) }
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 6) {
                    Text("\(item.credits.formatted())")
                        .font(.app(22, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("크레딧")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                    Group {
                        if mine {
                            ProgressView()
                        } else {
                            Text(verbatim: item.displayPrice)
                        }
                    }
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
            }
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy && !mine ? 0.55 : 1)
    }

    private func settingsMenuRow(_ item: SettingsMenuItem) -> some View {
        Button {
            if item.destructive {
                authManager.signOut()
            } else if item.title == "고객문의" {
                showSupport = true
            } else if item.title == "결제 내역" {
                showPaymentHistory = true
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
    SettingsView(onViewAllFollowing: {}, onViewAllShorts: {}, onPlayShort: { _ in }, onOpenPlans: {}, onOpenMorningCall: {}, onOpenAppSettings: {})
        .environment(AuthManager())
}
