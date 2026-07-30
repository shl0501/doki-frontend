import SwiftUI

struct SwipeView: View {
    let onProfile: (Character) -> Void
    let onChat: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var imageIndex = 0
    @State private var swipeCards = AppMedia.vivianSwipeCards.shuffled()
    @State private var dragOffset: CGSize = .zero
    // 백엔드 탐색 피드. 비어 있으면 로컬 목업 이미지로 폴백.
    @State private var feed: [ExploreCharacter] = []

    // 탐색 탭에 들어올 때마다 처음에 보여주는 스와이프 안내(코치마크)
    @State private var showCoach = true
    /// 잠긴 채팅을 눌렀을 때 이유를 잠깐 알린다.
    @State private var chatLockedToast = false
    /// 좋아요한 캐릭터 id. 낙관적으로 먼저 뒤집고 서버 실패 시 되돌린다.
    @State private var likedIDs: Set<String> = []
    @State private var likeBurst = 0

    private static let romance = Color(red: 1.0, green: 0.34, blue: 0.54)

    private var isGirlfriend: Bool { RelationshipStage.isGirlfriend(character.id) }

    private var isLiked: Bool { likedIDs.contains(character.id) }

    /// 관심 표시. 여기서 누른 좋아요가 MY 탭의 '관심있는 캐릭터'로 모인다.
    private var likeButton: some View {
        Button { toggleLike() } label: {
            Image(systemName: isLiked ? "heart.fill" : "heart")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isLiked ? Self.romance : .white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.3), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.35), lineWidth: 1.5) }
                .shadow(color: isLiked ? Self.romance.opacity(0.5) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
    }

    /// 더블탭은 '좋아요 켜기'만 한다. 실수로 두 번 눌러 취소되면 억울하다.
    private func likeOnDoubleTap() {
        guard !isLiked else {
            likeBurst += 1   // 이미 좋아요면 연출만
            return
        }
        toggleLike()
    }

    private func toggleLike() {
        guard let cid = Int(character.id) else { return }
        let wasLiked = isLiked
        withAnimation(.spring(response: 0.3)) {
            if wasLiked { likedIDs.remove(character.id) } else { likedIDs.insert(character.id) }
        }
        if !wasLiked { likeBurst += 1 }

        Task {
            let ok = await FollowActionAPI.setFollowed(characterID: cid, followed: !wasLiked)
            if !ok {
                if wasLiked { likedIDs.insert(character.id) } else { likedIDs.remove(character.id) }
            }
        }
    }

    private func showChatLockedToast() {
        withAnimation(.spring(response: 0.35)) { chatLockedToast = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            withAnimation(.easeOut(duration: 0.25)) { chatLockedToast = false }
        }
    }
    @State private var coachHandOffset: CGFloat = -70

    private enum SwipeDirection {
        case left, right
    }

    /// 화면에 유지하는 카드 한 장. `index`(= feed 위치)를 뷰 식별자로 써서
    /// 스와이프로 순서가 바뀌어도 뒤 카드의 뷰(=플레이어)가 그대로 앞 카드로 이어진다.
    private struct CardSlot: Identifiable {
        let index: Int
        let depth: Int      // 0 = 최상단(현재 프로필), 1 = 뒤에서 대기
        var id: Int { index }
        var isFront: Bool { depth == 0 }
    }

    // 현재 카드와 바로 다음 카드만 유지한다. 다음 카드는 미리 만들어 두되 재생하지 않는다.
    private var cardSlots: [CardSlot] {
        guard cardCount > 0 else { return [] }
        let front = CardSlot(index: imageIndex % cardCount, depth: 0)
        guard cardCount > 1 else { return [front] }
        return [front, CardSlot(index: (imageIndex + 1) % cardCount, depth: 1)]
    }

    // 방향별 강조 색상
    private let rejectColor = Color(red: 1.0, green: 0.36, blue: 0.42)   // 거절: 코럴레드
    private let holdColor = Color(red: 1.0, green: 0.58, blue: 0.12)     // 보류: 주황

    // 원격 피드가 있으면 카드로 사용, 없으면 로컬 목업으로 폴백.
    private var useRemote: Bool { !feed.isEmpty }
    private var cardCount: Int { useRemote ? feed.count : swipeCards.count }

    private var currentRemote: ExploreCharacter? {
        useRemote ? feed[imageIndex % feed.count] : nil
    }

    private var character: Character {
        if let c = currentRemote { return c.asCharacter }
        return SampleData.character(named: "Vivian")
    }

    private var currentImageName: String {
        swipeCards[imageIndex % swipeCards.count].image
    }

    private var nextImageName: String {
        swipeCards[(imageIndex + 1) % swipeCards.count].image
    }

    var body: some View {
        GeometryReader { geo in
            swipeCard(size: geo.size)
        }
        .background(.black)
        // 탐색 탭에 들어올 때마다 코치마크를 다시 노출
        .onAppear { showCoach = true }
        .task { await loadFeed() }
    }

    /// 탐색에 보여줄 순서. 서버는 id 오름차순으로 주는데 노출 순서는 따로 정한다.
    /// 목록에 없는 캐릭터는 뒤에 id 순으로 붙는다.
    private static let preferredOrder = [2, 3, 4, 1]

    private static func ordered(_ items: [ExploreCharacter]) -> [ExploreCharacter] {
        items.sorted { a, b in
            let ra = preferredOrder.firstIndex(of: a.id) ?? preferredOrder.count + a.id
            let rb = preferredOrder.firstIndex(of: b.id) ?? preferredOrder.count + b.id
            return ra < rb
        }
    }

    private func loadFeed() async {
        guard feed.isEmpty else { return }
        do {
            let response = try await ExploreAPI.fetch()
            if !response.characters.isEmpty {
                feed = Self.ordered(response.characters)
                imageIndex = 0
            }
        } catch {
            // 실패 시 로컬 목업 유지
        }
    }

    private func swipeCard(size: CGSize) -> some View {
        // 드래그 거리 → 애니메이션 변수 매핑
        // 시각(축소/투명) 기준은 크게 잡아 드래그 중엔 천천히 줄고, 소멸은 손 뗀 뒤 날아가며 완성
        let visualThreshold = size.width
        let commitThreshold = size.width * 0.22                       // 넘김 판정 기준 (낮게)
        let ratio = min(abs(dragOffset.width) / visualThreshold, 1)   // 0(중앙) ~ 1
        // 지수적(가속) 축소: 밀어낼수록 더 빠르게 작아져 빨려 들어가듯 사라짐 (1.0 → 0.05)
        let frontScale = 1 - 0.95 * ratio * ratio
        // 끝까지 갈수록 서서히 투명 (초반엔 거의 선명하게 유지)
        let frontOpacity = Double(1 - ratio * ratio * ratio)
        // 뒤 카드는 대기(0.9)에서 앞으로 올라오며 커짐(1.0)
        let backScale = 0.9 + 0.1 * ratio
        let backOpacity = 0.55 + 0.45 * ratio

        return ZStack(alignment: .bottom) {
            // 카드는 feed 위치로 식별한다. 뒤 카드는 미리 만들어져 버퍼링만 하고 멈춰 있다가,
            // 스와이프로 최상단에 올라온 뒤에야 처음부터 재생된다.
            // (겹침 순서는 선언 순서가 아니라 zIndex로 정한다)
            ForEach(cardSlots) { slot in
                cardBackground(index: slot.index, size: size, isActive: slot.isFront)
                    // 최상단 카드는 밀어낼수록 지수적으로 작아지며 소멸 (기울기 없이 똑바로),
                    // 뒤 카드는 대기(0.9)에서 앞으로 올라오며 커짐
                    .scaleEffect(slot.isFront ? frontScale : backScale)
                    .offset(
                        x: slot.isFront ? dragOffset.width : 0,
                        y: slot.isFront ? dragOffset.height * 0.15 : 0
                    )
                    .opacity(slot.isFront ? frontOpacity : backOpacity)
                    .zIndex(slot.isFront ? 1 : 0)
                    .onTapGesture(count: 2) {
                        if slot.isFront { likeOnDoubleTap() }
                    }
                    .gesture(
                        dragGesture(commitThreshold: commitThreshold, width: size.width),
                        including: slot.isFront ? .all : .subviews
                    )
            }

            // 스와이프 방향 표시 (컬러 글로우 + 아이콘 배지)
            directionIndicator(goingLeft: dragOffset.width < 0, intensity: ratio, size: size)
                .zIndex(2)

            infoPanel
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                .zIndex(3)

            HeartBurstEffect(trigger: likeBurst)
                .zIndex(4)

            if chatLockedToast {
                VStack {
                    Spacer()
                    HStack(spacing: 7) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("여자친구가 되면 채팅할 수 있어요")
                            .font(.app(13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(.black.opacity(0.82), in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
                    .padding(.bottom, 210)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(5)
                .allowsHitTesting(false)
            }

            // 탐색 탭 진입 시마다 보이는 스와이프 튜토리얼
            if showCoach {
                coachOverlay
                    .transition(.opacity)
                    .zIndex(4)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    // 최상단 카드에만 붙는 드래그 제스처
    private func dragGesture(commitThreshold: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if showCoach { dismissCoach() }
                dragOffset = value.translation
            }
            .onEnded { value in
                // 실제 이동 또는 속도(플릭) 반영 예측 이동이 기준을 넘으면 넘김
                let actual = value.translation.width
                let predicted = value.predictedEndTranslation.width
                if abs(actual) > commitThreshold || abs(predicted) > commitThreshold * 1.8 {
                    advance(actual < 0 ? .left : .right, width: width)
                } else {
                    withAnimation(.spring(response: 0.35)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // 스와이프 방향 표시 — 방향 쪽에서 번지는 컬러 글로우 + 프로스티드 글래스 아이콘
    private func directionIndicator(goingLeft: Bool, intensity: CGFloat, size: CGSize) -> some View {
        let color = goingLeft ? rejectColor : holdColor
        let icon = goingLeft ? "xmark" : "clock.fill"

        return ZStack {
            // 스와이프하는 가장자리에서 안쪽으로 번지는 컬러 그라데이션
            LinearGradient(
                colors: [color.opacity(0.5), color.opacity(0.12), .clear],
                startPoint: goingLeft ? .leading : .trailing,
                endPoint: goingLeft ? .trailing : .leading
            )

            // 아이콘 배지
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 76, height: 76)
                .background(.ultraThinMaterial, in: Circle())
                .overlay { Circle().strokeBorder(color.opacity(0.85), lineWidth: 1.5) }
                .shadow(color: color.opacity(0.55), radius: 16, y: 4)
                .scaleEffect(0.7 + 0.3 * intensity)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: goingLeft ? .leading : .trailing)
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
        }
        .opacity(Double(min(intensity * 1.15, 1)))
        .allowsHitTesting(false)
    }

    // 스와이프 방법을 손가락 애니메이션으로 시연 — 처음 한 번만 노출
    private var coachOverlay: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            VStack(spacing: 30) {
                Text("스와이프해서 선택하세요")
                    .font(.app(18, weight: .bold))
                    .foregroundStyle(.white)

                // 좌 = 거절 / 우 = 보류
                HStack {
                    coachDirection(text: "거절", systemImage: "arrow.left", color: .pink)
                    Spacer()
                    coachDirection(text: "보류", systemImage: "arrow.right", color: .yellow)
                }
                .padding(.horizontal, 36)

                // 좌우로 둥둥 움직이는 손가락
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    .rotationEffect(.degrees(coachHandOffset > 0 ? -12 : 12))
                    .offset(x: coachHandOffset)

                Text("아무 곳이나 탭하면 시작해요")
                    .font(.app(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { dismissCoach() }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                coachHandOffset = 70
            }
        }
    }

    private func coachDirection(text: String, systemImage: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .bold))
            Text(text)
                .font(.app(15, weight: .bold))
        }
        .foregroundStyle(color)
    }

    private func dismissCoach() {
        withAnimation(.easeOut(duration: 0.3)) {
            showCoach = false
        }
    }

    // 카드 배경 — 원격이면 프로필 영상 재생, 없으면 로컬 목업 이미지
    // isActive가 false면(뒤에서 대기 중) 재생하지 않고 첫 프레임에 멈춰 버퍼링만 한다.
    @ViewBuilder
    private func cardBackground(index: Int, size: CGSize, isActive: Bool) -> some View {
        if useRemote {
            let card = feed[index % feed.count]
            ZStack {
                RemoteVideoPlayerView(
                    videoURL: card.videoURL,
                    isPlaying: isActive,
                    isMuted: true
                )
                LinearGradient(
                    colors: [.black.opacity(0.92), .black.opacity(0.25), .clear],
                    startPoint: .bottom,
                    endPoint: .center
                )
                .allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        } else {
            cardImage(swipeCards[index % swipeCards.count].image, size: size)
        }
    }

    // 카드 이미지 (현재/다음 공통 스타일)
    private func cardImage(_ name: String, size: CGSize) -> some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0.92), .black.opacity(0.25), .clear],
                    startPoint: .bottom,
                    endPoint: .center
                )
                .allowsHitTesting(false)
            }
    }

    private var infoPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(character.name)
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(.white)

                if isGirlfriend {
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("여자친구")
                            .font(.app(11, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Self.romance, in: Capsule())
                    .shadow(color: Self.romance.opacity(0.5), radius: 6, y: 2)
                }

                Spacer()

                likeButton
            }

            if let card = currentRemote {
                HStack(spacing: 8) {
                    if let age = card.age, !age.isEmpty {
                        Text("\(age)세")
                            .font(.app(13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    if let job = card.job, !job.isEmpty {
                        Text(job)
                            .font(.app(12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
                .padding(.top, 3)

                if !card.tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(card.tags.prefix(4), id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.app(11, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.16), in: Capsule())
                        }
                    }
                    .padding(.top, 7)
                }
            }

            Button { onVideoCall(character) } label: {
                Label(isGirlfriend ? "영상통화하기" : "통화 도전하기", systemImage: "video.fill")
                    .font(.app(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .shadow(color: AppTheme.callGreen.opacity(0.25), radius: 6, y: 2)
            }
            .buttonStyle(.plain)
            .padding(.top, 12)

            HStack(spacing: 10) {
                Button {
                    if isGirlfriend {
                        onChat(character)
                    } else {
                        showChatLockedToast()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isGirlfriend ? "message.fill" : "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("채팅하기")
                            .font(.app(11, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(isGirlfriend ? 1 : 0.4))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(.white.opacity(isGirlfriend ? 0.18 : 0.08), in: Capsule())
                    .overlay {
                        Capsule().stroke(.white.opacity(isGirlfriend ? 0.28 : 0.14), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)

                Button { onProfile(character) } label: {
                    Label("프로필 보기", systemImage: "person.fill")
                        .font(.app(11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(.white.opacity(0.18), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.28), lineWidth: 1) }
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func advance(_ direction: SwipeDirection, width: CGFloat) {
        // 임계값 너머로 끝까지 밀어내 지수 축소를 완성 (scale→0.05, opacity→0)
        let targetX = direction == .left ? -width * 1.2 : width * 1.2
        let targetY = -width * 0.35

        // 날아가는 속도 상한: 이동 거리에 비례해 시간을 정해 최대 속도를 넘지 않게
        let maxSpeed: CGFloat = 800                       // 최대 속도 (pt/s)
        let distance = hypot(targetX - dragOffset.width, targetY - dragOffset.height)
        let duration = max(0.35, Double(distance / maxSpeed))

        withAnimation(.easeOut(duration: duration)) {
            dragOffset = CGSize(width: targetX, height: targetY)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            // 다음 카드로 교체 + 리셋은 애니메이션 없이 즉시 처리 (튐 방지)
            // 뒤 카드가 이미 scale 1.0으로 올라와 있어 자연스럽게 최상단으로 이어짐
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                imageIndex = (imageIndex + 1) % max(cardCount, 1)
                dragOffset = .zero
            }
        }
    }
}
