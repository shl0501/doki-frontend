import SwiftUI

struct SwipeView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    /// 지금 보고 있는 카드 위치. **그리는 데 쓰는 값은 이것 하나뿐이다.**
    ///
    /// 넘김이 끝나는 순간 이 값과 `dragOffset` 은 같은 프레임에 함께 바뀌어야 한다.
    /// 예전에는 이 자리에 SceneStorage 를 그대로 놓았는데, 저장소에 얹힌 값은 그 한 번을
    /// 같이 넘어오지 못했다 — 되돌아온 `dragOffset` 이 먼저 반영되면서, 방금 밀어낸
    /// 카드가 화면 한가운데로 온전히 돌아왔다가 사라졌다. 그게 넘길 때마다 이전 인물이
    /// 한 번 번쩍이던 정체다.
    @State private var imageIndex = 0
    /// 화면이 다시 만들어져도 남는 자리. 복원에만 쓰고 그리기에는 쓰지 않는다.
    ///
    /// 프로필로 갔다 오면 SwiftUI 가 이 화면을 통째로 다시 만든다. 그때 위치를 잃으면
    /// 보던 인물이 사라지고 처음부터 다시 넘겨야 한다.
    @SceneStorage("explore.cardIndex") private var storedIndex = 0
    @State private var dragOffset: CGSize = .zero
    /// 다음 카드 미리 받기 예약. 카드가 바뀌면 취소하고 다시 건다.
    @State private var prefetchTask: Task<Void, Never>?
    // 백엔드 탐색 피드. 비어 있으면 로컬 목업 이미지로 폴백.
    @State private var feed: [ExploreCharacter] = []

    /// 좋아요한 캐릭터 id. 낙관적으로 먼저 뒤집고 서버 실패 시 되돌린다.
    @State private var likedIDs: Set<String> = []
    @State private var likeBurst = 0
    @State private var savingLikeIDs: Set<String> = []
    @State private var likeError = false

    private static let romance = AppTheme.romancePink

    private var isGirlfriend: Bool { RelationshipStage.isGirlfriend(character.id) }

    /// 서버가 준비됐다고 한 캐릭터만 통화를 연다. 값이 없으면(구 응답) 열어 둔다.
    private var callEnabled: Bool { character.callEnabled ?? true }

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
        .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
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
        let id = character.id
        guard let cid = Int(id), !savingLikeIDs.contains(id) else { return }
        savingLikeIDs.insert(id)
        let wasLiked = isLiked
        withAnimation(.spring(response: 0.3)) {
            if wasLiked { likedIDs.remove(character.id) } else { likedIDs.insert(character.id) }
        }
        if !wasLiked { likeBurst += 1 }
        Track.like(characterID: character.id, liked: !wasLiked)

        Task {
            defer { savingLikeIDs.remove(id) }
            let ok = await FollowActionAPI.setFollowed(characterID: cid, followed: !wasLiked)
            if !ok {
                if wasLiked { likedIDs.insert(id) } else { likedIDs.remove(id) }
                likeError = true
            }
        }
    }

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

    // 현재 카드와 이웃 카드 한 장만 유지한다. 이웃은 미리 만들어 두되 재생하지 않는다.
    //
    // 스와이프는 순서 넘김이다 — 왼쪽으로 밀면 다음, 오른쪽으로 밀면 이전. 그래서 뒤 카드는
    // 손이 가는 방향의 이웃이고, 손을 대기 전에는 다음 사람을 깔아 둔다(앞으로가 훨씬 잦다).
    private var cardSlots: [CardSlot] {
        guard cardCount > 0 else { return [] }
        let front = CardSlot(index: imageIndex % cardCount, depth: 0)
        guard cardCount > 1 else { return [front] }
        let towardPrevious = dragOffset.width > 0
        let back = towardPrevious ? (imageIndex - 1 + cardCount) % cardCount : (imageIndex + 1) % cardCount
        return [front, CardSlot(index: back, depth: 1)]
    }

    // 방향별 강조 색상

    // 서버 피드만 쓴다. 목업을 깔아 두면 실제 데이터가 오기 전까지 엉뚱한 인물이 보인다.
    private var useRemote: Bool { !feed.isEmpty }
    private var cardCount: Int { feed.count }

    private var currentRemote: ExploreCharacter? {
        useRemote ? feed[imageIndex % feed.count] : nil
    }

    private var character: Character {
        currentRemote?.asCharacter ?? Character(
            id: "", name: "", handle: "", desc: "",
            followers: "", posts: 0, online: false, hue: 0
        )
    }

    var body: some View {
        GeometryReader { geo in
            if feed.isEmpty {
                // 아직 못 받았으면 비워 둔다. 목업을 깔면 실제 인물로 바뀔 때 화면이 튄다.
                Color.black
            } else {
                swipeCard(size: geo.size)
            }
        }
        .background(.black)
        // 탐색 탭에 들어올 때마다 코치마크를 다시 노출
        .task {
            imageIndex = storedIndex
            await loadFeed()
            do { likedIDs = Set(try await FollowAPI.following().map { String($0.id) }) }
            catch { AppTrace.record(error, context: "탐색 관심 상태") }
        }
        .alert("관심 등록을 변경하지 못했어요", isPresented: $likeError) {
            Button("확인", role: .cancel) {}
        }
    }

    /// 탐색에 보여줄 순서. 서버는 id 오름차순으로 주는데 노출 순서는 따로 정한다.
    /// 목록에 없는 캐릭터는 뒤에 id 순으로 붙는다.
    ///
    /// 서버 app_config(explore.preferred_order, "2,5,8" 꼴)가 원본.
    /// 없으면 이서연(2) → 이하은(5) → 서지안(8).
    private static var preferredOrder: [Int] {
        RemoteConfig.intList("explore.preferred_order", fallback: [2, 5, 8])
    }

    private static func ordered(_ items: [ExploreCharacter]) -> [ExploreCharacter] {
        let preferredOrder = Self.preferredOrder
        return items.sorted { a, b in
            let ra = preferredOrder.firstIndex(of: a.id) ?? preferredOrder.count + a.id
            let rb = preferredOrder.firstIndex(of: b.id) ?? preferredOrder.count + b.id
            return ra < rb
        }
    }

    private func loadFeed() async {
        guard feed.isEmpty else { return }
        do {
            let response = try await ExploreAPI.fetch()
            // 단계 캐시를 여기서도 채운다. 대화방 목록만 믿으면 채팅한 적 없는
            // 캐릭터는 여자친구여도 잠겨 보인다.
            // 0은 안 덮는다 — 토큰이 빠지는 등 어떤 이유로든 서버가 0을 주면
            // 이미 알고 있는 단계를 지우는 쪽보다 놔두는 쪽이 안전하다.
            RelationshipStage.apply(Dictionary(uniqueKeysWithValues:
                response.characters.compactMap { c in
                    (c.stage ?? 0) > 0 ? (String(c.id), c.stage!) : nil
                }))
            if !response.characters.isEmpty {
                feed = Self.ordered(response.characters)
                // 위치는 건드리지 않는다. 프로필에 갔다 오면 이 화면이 다시 만들어지면서
                // 피드도 다시 불러오는데, 여기서 0 으로 되돌리면 보던 인물이 사라진다.
                imageIndex = min(imageIndex, max(feed.count - 1, 0))
                storedIndex = imageIndex
                prefetchAhead()
            }
        } catch {
            // 실패 시 로컬 목업 유지
        }
    }

    /// 다음 카드들의 프로필 영상 앞부분을 미리 받아 둔다.
    ///
    /// 카드를 넘기는 순간 영상이 바로 돌아야 하는데, 그때부터 받기 시작하면 검은
    /// 화면이 잠깐 보인다. 앞 1.2MB(색인 + 초반 2초)만 있으면 기다림이 사라진다.
    /// 나머지는 재생하면서 이어받는다.
    private func prefetchAhead() {
        guard !feed.isEmpty else { return }
        prefetchTask?.cancel()
        prefetchTask = Task {
            // 지금 카드가 먼저다. 2초 뒤에 다음 카드들의 앞부분을 받는다.
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            for step in 1...2 {
                let card = feed[(imageIndex + step) % feed.count]
                if let url = card.videoURL {
                    StreamingCache.shared.prefetchHead(url)
                }
            }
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


            infoPanel
                .padding(.horizontal, 20)
                // 하단바가 영상 위에 떠 있다. 그 높이만큼만 비운다 — 더 띄우면
                // 이름·태그·버튼이 화면 한가운데로 올라와 얼굴을 가린다.
                .padding(.bottom, CustomBottomBar.overlayHeight + 2)
                // 이 판은 앞 카드의 것이다. 그러니 앞 카드와 같이 사라져야 한다.
                //
                // 고정해 두었더니 넘기는 0.4초 동안 뒷사람 영상이 이미 화면을 다 채웠는데
                // 이름·나이·태그는 앞사람 것이 그대로 남아, 둘이 짝이 안 맞는 채로 보였다.
                // 카드가 밀려나는 만큼 같이 옅어지면 어긋난 짝은 눈에 닿지 않는다.
                .opacity(frontOpacity)
                .zIndex(3)

            HeartBurstEffect(trigger: likeBurst)
                .zIndex(4)

        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    // 최상단 카드에만 붙는 드래그 제스처
    private func dragGesture(commitThreshold: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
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

    // 카드 배경 — 원격이면 프로필 영상 재생, 없으면 로컬 목업 이미지
    @ViewBuilder
    private func cardBackground(index: Int, size: CGSize, isActive: Bool) -> some View {
        if useRemote {
            let card = feed[index % feed.count]
            ZStack {
                RemoteVideoPlayerView(
                    videoURL: card.videoURL,
                    isPlaying: isActive,
                    isMuted: true,
                    // 중계기를 거친다. 안 그러면 대기 중인 카드가 CallMediaCache 로
                    // 프로필 영상 27MB 를 통째로 받고, 그 다운로드가 탭을 떠난 뒤에도
                    // 계속 흘러 쇼츠 재생과 회선을 나눠 쓴다.
                    useStreamingCache: true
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

    /// 카드 아래 정보.
    ///
    /// 판을 깔지 않는다. 한 번 깔아 봤더니 검은 상자가 영상 아래를 통째로 덮어,
    /// 정작 이 화면의 주인공이 가려졌다. 글자는 카드에 이미 깔린 아래쪽
    /// 그라데이션이 받치고, 회색 판은 태그만 두른다 — 여러 개가 붙어 있어
    /// 하나하나 끊어 읽어야 하는 건 그것뿐이다.
    private var infoPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 관계는 이름보다 먼저 읽혀야 한다.
            if isGirlfriend {
                AppTagChip(text: "여자친구", systemImage: "heart.fill", style: .accent)
            }

            // 좋아요를 이름 줄 오른쪽 끝에 앉힌다. 예전에는 판 위에 따로 띄워 두어
            // 어느 줄에도 걸리지 않고 혼자 떠 있었다 — 이름과 같은 높이에 서면
            // 글과 버튼이 한 덩어리로 읽힌다.
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(character.name)
                        .font(.app(26, weight: .bold))
                        .foregroundStyle(.white)

                    if let card = currentRemote {
                        profileMeta(card)
                    }
                }
                // 판이 없으니 밝은 장면에서는 글자가 배경에 먹힌다. 그림자로 받친다 —
                // 어두운 판을 다시 까는 것보다 영상을 덜 가린다.
                .shadow(color: .black.opacity(0.55), radius: 6, y: 1)

                Spacer(minLength: 8)

                likeButton
            }

            if let card = currentRemote, !card.displayTags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(card.displayTags.prefix(4), id: \.self) { tag in
                        AppTagChip(text: "#\(tag)")
                    }
                }
            }

            actionRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 통화와 프로필. 통화가 남는 폭을 다 갖고 프로필은 정해진 폭만 지킨다 —
    /// 둘이 같은 크기면 어느 쪽이 이 화면의 일인지 흐려진다.
    /// 통화 버튼의 아이콘. 여자친구면 그냥 거는 전화라 카메라, 아니면 마음을
    /// 얻으러 가는 길이라 하트다.
    private var callIcon: String {
        guard callEnabled else { return "video.slash.fill" }
        return isGirlfriend ? "video.fill" : "heart.fill"
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            // 탐색은 사람을 고르는 자리라 관계 쪽 색을 쓴다. 초록은 통화라는
            // 기능의 색이고, 여기서 고르는 건 기능이 아니라 사람이다.
            Button {
                Track.openProfile(characterID: character.id, from: "explore_call")
                onVideoCall(character)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: callIcon)
                        .font(.system(size: 13, weight: .bold))
                    // 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다.
                    // '통화하기'는 무슨 일이 벌어지는지만 말하고 왜 거는지는 말하지
                    // 않는다 — 이 화면에서 사람을 고르는 이유가 버튼에 적혀야 한다.
                    Text(callEnabled ? (isGirlfriend ? "통화하기" : "여자친구 만들기") : LocaleStore.text("통화 준비 중"))
                        .font(.app(15, weight: .bold))
                }
                .foregroundStyle(.white.opacity(callEnabled ? 1 : 0.5))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                // 준비 안 된 캐릭터는 눌리지 않게 눕힌다.
                .background(callEnabled ? AppTheme.romancePink : .white.opacity(0.1), in: Capsule())
                .shadow(
                    color: callEnabled ? AppTheme.romancePink.opacity(0.28) : .clear,
                    radius: 10,
                    y: 4
                )
            }
            .buttonStyle(SpringPressButtonStyle())
            .disabled(!callEnabled)

            // 프로필은 통화로 가기 전에 들르는 곳이라 속을 비우고 테두리만 남긴다.
            //
            // 통화 준비 여부로 잠그지 않는다. 프로필은 그냥 읽는 화면이고,
            // 걸 수 있는지는 옆 버튼이 이미 답하고 있다.
            Button {
                Track.openProfile(characterID: character.id, from: "explore")
                onProfile(character)
            } label: {
                Text("프로필")
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 88, height: 46)
                    .overlay { Capsule().stroke(.white.opacity(0.45), lineWidth: 1) }
                    // 속이 투명한 버튼은 글자에만 탭이 먹는다 — 캡슐 전체를 히트 영역으로.
                    .contentShape(Capsule())
            }
            .buttonStyle(SpringPressButtonStyle())
        }
    }

    @ViewBuilder
    private func profileMeta(_ card: ExploreCharacter) -> some View {
        let age = card.age?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let job = card.job?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if !age.isEmpty || !job.isEmpty {
            HStack(spacing: 5) {
                if !age.isEmpty {
                    Text(LocaleStore.text("{n}세").replacingOccurrences(of: "{n}", with: "\(age)"))
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }

                if !age.isEmpty && !job.isEmpty {
                    Text("·")
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.62))
                }

                if !job.isEmpty {
                    Text(job)
                        .font(.app(12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }
        }
    }

    private func advance(_ direction: SwipeDirection, width: CGFloat) {
        // 어느 쪽으로 넘겼는지 남긴다. 왼쪽은 다음으로, 오른쪽은 이전으로 간 것이다.
        Track.swipe(direction == .left ? "next" : "previous", characterID: character.id)

        // 임계값 너머로 끝까지 밀어내 지수 축소를 완성 (scale→0.05, opacity→0)
        let targetX = direction == .left ? -width * 1.2 : width * 1.2
        let targetY = -width * 0.35

        // 날아가는 속도 상한: 이동 거리에 비례해 시간을 정해 최대 속도를 넘지 않게
        let maxSpeed: CGFloat = 800                       // 최대 속도 (pt/s)
        let distance = hypot(targetX - dragOffset.width, targetY - dragOffset.height)
        let duration = max(0.35, Double(distance / maxSpeed))

        // 교체 시점은 애니메이션이 알려 주는 것을 쓴다. 예전에는 같은 길이의 타이머를
        // 따로 걸었는데, 그 둘은 정확히 같은 순간에 끝나지 않는다. 타이머가 조금이라도
        // 이르면 아직 날아가는 중인 카드를 제자리로 되돌려 놓은 뒤에 위치를 바꾸게 되고,
        // 그 사이 한 프레임 동안 방금 밀어낸 인물이 화면을 채운다.
        withAnimation(.easeOut(duration: duration), completionCriteria: .logicallyComplete) {
            dragOffset = CGSize(width: targetX, height: targetY)
        } completion: {
            // 다음 카드로 교체 + 리셋은 애니메이션 없이 즉시 처리 (튐 방지)
            // 뒤 카드가 이미 scale 1.0으로 올라와 있어 자연스럽게 최상단으로 이어짐
            //
            // 위치와 드래그 값은 반드시 한 묶음으로 바뀌어야 한다. 둘 다 @State 라야
            // SwiftUI 가 이 둘을 한 번의 갱신으로 처리한다.
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                let count = max(cardCount, 1)
                // 왼쪽으로 밀면 다음, 오른쪽으로 밀면 이전 — 예전에는 어느 쪽이든 다음이라
                // 방금 지나친 사람에게 돌아갈 길이 없었다.
                imageIndex = direction == .left ? (imageIndex + 1) % count : (imageIndex - 1 + count) % count
                dragOffset = .zero
            }
            storedIndex = imageIndex
            prefetchAhead()
        }
    }
}
