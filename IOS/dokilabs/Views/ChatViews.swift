import AVFoundation
import SwiftUI

/// 대화 목록 행을 화면이 쓰는 값으로 옮긴다. 서버는 캐릭터 id·이름·미리보기만 주므로
/// 팔로워 수 같은 표시용 값은 기본값으로 채운다(목록에서 쓰지 않는다).
extension ConversationRow {
    var asCharacter: Character {
        Character(
            id: String(characterId),
            name: characterName ?? "",
            handle: handle ?? "",
            desc: "",
            followers: "",
            posts: 0,
            online: true,
            hue: Double(characterId % 10) / 10
        )
    }

    var displayTime: String {
        guard let lastMessageAt else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        if Calendar.current.isDateInToday(lastMessageAt) {
            formatter.dateFormat = "a h:mm"
        } else {
            formatter.dateFormat = "M월 d일"
        }
        return formatter.string(from: lastMessageAt)
    }
}

struct ChatListView: View {
    let onFollowing: () -> Void
    let onRoom: (Character) -> Void
    let onVideoCall: (Character) -> Void
    /// 도전 중 상대는 채팅이 잠겨 있으므로 프로필로 보낸다.
    var onProfile: (Character) -> Void = { _ in }

    @State private var rows: [ConversationRow] = []
    @State private var isLoading = true
    @State private var loadError: String?
    /// 여자친구 / 도전 중 — 두 성격이 달라 한 화면에 섞기보다 토글로 나눈다.
    @State private var tab: RelationTab = .girlfriend

    private enum RelationTab: String, CaseIterable {
        case girlfriend = "여자친구"
        case challenging = "도전 중"

        var icon: String { self == .girlfriend ? "heart.fill" : "flame.fill" }
    }

    private var recentRows: [ConversationRow] { rows }

    /// 여자친구가 된 상대는 위로 따로 모은다 — 도전 중인 상대와 성격이 다르다.
    private var girlfriendRows: [ConversationRow] {
        recentRows.filter { RelationshipStage.isGirlfriend(String($0.characterId)) }
    }

    private var challengingRows: [ConversationRow] {
        recentRows.filter { !RelationshipStage.isGirlfriend(String($0.characterId)) }
    }

    private func loadConversations() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rows = try await ConversationAPI.list()
            RelationshipStage.apply(
                Dictionary(uniqueKeysWithValues: rows.map { (String($0.characterId), $0.stage) })
            )
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 타이틀 대신 토글이 이 화면의 머리 역할을 한다.
            if !rows.isEmpty {
                relationTabBar
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading, rows.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if rows.isEmpty {
                        emptyState
                    }

                    if !rows.isEmpty {
                        switch tab {
                        case .girlfriend:
                            if girlfriendRows.isEmpty {
                                tabEmptyState("아직 여자친구가 된 상대가 없어요")
                            } else {
                                rowGroup(girlfriendRows)
                            }
                        case .challenging:
                            if challengingRows.isEmpty {
                                tabEmptyState("도전 중인 상대가 없어요")
                            } else {
                                LazyVStack(spacing: 10) {
                                    ForEach(challengingRows) { row in
                                        challengeCard(row)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 16)
                            }
                        }
                    }
                }
            }
            .refreshable { await loadConversations() }
        }
        .background(AppTheme.background)
        .task { await loadConversations() }
    }

    private static let romance = AppTheme.romancePink
    private static let challenge = Color(red: 1.0, green: 0.52, blue: 0.18)

    private func count(for tab: RelationTab) -> Int {
        tab == .girlfriend ? girlfriendRows.count : challengingRows.count
    }

    /// 한 줄짜리 세그먼트. 선택된 쪽만 은은하게 색을 얹어 구분하고,
    /// 나머지는 배경에 묻어 화면이 조용하게 유지되도록 했다.
    private var relationTabBar: some View {
        HStack(spacing: 0) {
            ForEach(RelationTab.allCases, id: \.self) { item in
                let selected = tab == item
                let tint = item == .girlfriend ? Self.romance : Self.challenge

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { tab = item }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(selected ? tint : AppTheme.secondaryText)

                        Text(item.rawValue)
                            .font(.app(15, weight: .bold))
                            .foregroundStyle(selected ? AppTheme.primaryText : AppTheme.secondaryText)

                        Text("\(count(for: item))")
                            .font(.app(12, weight: .bold))
                            .foregroundStyle(selected ? tint : AppTheme.secondaryText.opacity(0.7))
                            .padding(.horizontal, 6)
                            .frame(height: 19)
                            .background(
                                (selected ? tint : AppTheme.secondaryText).opacity(0.16),
                                in: Capsule()
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background {
                        if selected {
                            Capsule()
                                .fill(AppTheme.surface)
                                .overlay { Capsule().stroke(tint.opacity(0.45), lineWidth: 1) }
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(AppTheme.surface.opacity(0.45), in: Capsule())
    }

    private func tabEmptyState(_ message: String) -> some View {
        Text(message)
            .font(.app(12))
            .foregroundStyle(AppTheme.secondaryText.opacity(0.8))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
    }

    private func rowGroup(_ group: [ConversationRow]) -> some View {
        LazyVStack(spacing: 10) {
            ForEach(group) { row in
                recentConversationRow(row: row, character: row.asCharacter)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    /// 도전 중 상대는 대화 이력이 없다(텍스트 채팅이 잠겨 있으므로).
    /// 그래서 미리보기 대신 지금 몇 단계인지와 다음 행동을 보여준다.
    private func challengeCard(_ row: ConversationRow) -> some View {
        let cid = String(row.characterId)
        let step = RelationshipStage.index(for: cid) ?? 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                RemoteCharacterImage(character: row.asCharacter, url: row.photoURL, isCircle: true)
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 5) {
                    Text(row.characterName ?? "")
                        .font(.app(15, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)

                    HStack(spacing: 7) {
                        HStack(spacing: 4) {
                            ForEach(1...RelationshipStage.names.count, id: \.self) { i in
                                Circle()
                                    .fill(i <= step ? AppTheme.romancePink : AppTheme.secondaryText.opacity(0.3))
                                    .frame(width: 8, height: 8)
                            }
                        }
                        AppTagChip(
                            text: RelationshipStage.shortLabel(for: cid),
                            style: .light
                        )
                    }
                }

                Spacer()
            }

            HStack(spacing: 8) {
                Button { onProfile(row.asCharacter) } label: {
                    Text("프로필 보기")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(AppTheme.surface, in: Capsule())
                        .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
                }
                .buttonStyle(SpringPressButtonStyle())

                Button { onVideoCall(row.asCharacter) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("통화 도전")
                            .font(.app(13, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                }
                .buttonStyle(SpringPressButtonStyle())
            }
        }
        .padding(14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).stroke(Self.challenge.opacity(0.25), lineWidth: 1)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 30))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.5))
            Text(loadError ?? "아직 대화한 캐릭터가 없어요")
                .font(.app(13, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
            Text("탐색에서 마음에 드는 캐릭터와 먼저 이야기해보세요")
                .font(.app(12))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.vertical, 40)
    }

    private func recentConversationRow(row: ConversationRow, character: Character) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { onRoom(character) } label: {
                HStack(spacing: 12) {
                    RemoteCharacterImage(character: character, url: row.photoURL, isCircle: true)
                        .frame(width: 52, height: 52)
                        .overlay { Circle().stroke(Self.romance.opacity(0.5), lineWidth: 2) }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(row.characterName ?? "")
                                .font(.app(16, weight: .bold))
                                .foregroundStyle(AppTheme.primaryText)

                            Text(row.displayTime)
                                .font(.app(12))
                                .foregroundStyle(AppTheme.secondaryText)
                        }

                        Text(row.preview ?? "")
                            .font(.app(13))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Button { onRoom(character) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "message.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("채팅하기")
                            .font(.app(13, weight: .semibold))
                    }
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(AppTheme.surface, in: Capsule())
                    .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
                }
                .buttonStyle(SpringPressButtonStyle())

                Button { onVideoCall(character) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("영상통화")
                            .font(.app(13, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                }
                .buttonStyle(SpringPressButtonStyle())
            }
        }
        .padding(14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).stroke(Self.romance.opacity(0.3), lineWidth: 1)
        }
    }

    private func videoCallActionButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "video.fill")
                    .font(.system(size: 14, weight: .bold))
                Text("통화")
                    .font(.app(13, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(AppTheme.callButtonGradient, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(.white.opacity(0.28), lineWidth: 1)
            }
            .shadow(color: AppTheme.romancePink.opacity(0.30), radius: 12, y: 5)
        }
        .buttonStyle(SpringPressButtonStyle())
    }
}

struct FollowingListView: View {
    let onBack: () -> Void

    @State private var rows: [FollowAPI.Row] = []
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 12) {
                    BackCircleButton(action: onBack)
                    Text("모든 followers")
                        .font(.app(18, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                Spacer()
                Text("검색")
                    .font(.app(12, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(AppTheme.surface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(AppTheme.border).frame(height: 1)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    if rows.isEmpty {
                        Text(loaded ? "아직 팔로우한 캐릭터가 없어요" : "불러오는 중…")
                            .font(.app(13))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.top, 60)
                    }
                    ForEach(rows, id: \.id) { row in
                        HStack(spacing: 12) {
                            CachedAsyncImage(url: row.profilePhotoURL.flatMap(URL.init(string:))) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.black
                            }
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name ?? "")
                                    .font(.app(13, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)
                                Text(row.description ?? "")
                                    .font(.app(12))
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text("캐릭터 정보")
                                .font(.app(12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(AppTheme.primaryText, in: Capsule())
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 70)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(AppTheme.background)
        .task {
            do {
                rows = try await FollowAPI.following()
            } catch {
                AppTrace.record(error, context: "팔로우 목록")
                rows = []
            }
            loaded = true
        }
    }
}

struct ChatRoomView: View {
    let character: Character
    let onBack: () -> Void
    let onVideoCall: () -> Void

    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var showMenu = false
    @State private var isSending = false
    /// 아직 확정되지 않은 캐릭터 대사. 문장이 확정되면 지워지고 말풍선으로 바뀐다.
    @State private var draft: String?
    /// 아직 문장이 안 된 꼬리와 이번 턴이 붙인 임시 말풍선 ID를 함께 추적한다.
    @State private var subtitleTurn = DialogueSubtitleTurn()
    /// 서버 청크를 어절 단위로 풀어 주는 완충 큐. 턴마다 새로 만든다.
    @State private var pacer: StreamTextPacer?
    /// 성공 응답 뒤 남은 글자를 보여 주고 서버 정본과 맞추는 작업.
    @State private var commitPresentationTask: Task<Void, Never>?
    /// 이번 턴에 스트림으로 대사를 하나라도 받았는가. 폴백 여부를 이걸로 가른다 —
    /// 받은 뒤에 끊겼는데 다시 보내면 같은 말을 두 번 하게 된다.
    @State private var hasStreamedReply = false
    /// 빈 방 오프닝보다 사용자의 첫 전송이 먼저 시작되면 오프닝 효과를 무효화한다.
    @State private var openingGeneration = DialogueGeneration()
    @State private var openingTask: Task<Void, Never>?
    /// 초안 말풍선의 스크롤 앵커. 메시지 id 와 겹치지 않는 값이어야 한다.
    private let draftAnchor = -1
    @State private var errorMessage: String?
    @State private var nextMessageID = 1
    /// 헤더·말풍선 아바타에 쓸 실제 프로필 사진. 못 받으면 기본 아트로 떨어진다.
    @State private var photoURL: URL?
    /// 길게 눌러 신고하려는 캐릭터 메시지.
    @State private var reportingMessage: ChatMessage?
    /// 마지막으로 확정된 캐릭터 턴을 기준으로 만든 다음 답변 후보. 선택은 입력창만 채운다.
    @State private var replySuggestions: [ReplySuggestionItem] = []
    @State private var replySuggestionTask: Task<Void, Never>?
    @State private var replySuggestionGeneration = 0
    @FocusState private var focused: Bool

    private func loadPhoto() async {
        guard photoURL == nil, let cid = Int(character.id) else { return }
        photoURL = try? await CharacterProfileAPI.fetch(characterID: cid).photoURL
    }

    /// 서버 대화 이력을 불러와 말풍선으로 옮긴다. 실패하면 빈 방으로 시작한다.
    private func loadHistory(generation: Int) async {
        guard
            openingGeneration.accepts(generation),
            messages.isEmpty,
            let cid = Int(character.id)
        else { return }
        do {
            let history = try await ConversationAPI.messages(characterID: cid)
            guard openingGeneration.accepts(generation), messages.isEmpty else { return }
            var id = 1
            messages = history.compactMap { row in
                // 사진 행은 content 가 제목뿐이라, 텍스트 말풍선이 아니라 사진으로 그린다.
                if let photo = row.photo {
                    defer { id += 1 }
                    return ChatMessage(
                        id: id,
                        fromMe: false,
                        text: photo.title ?? "",
                        kind: .photo,
                        photo: photo
                    )
                }
                guard let content = row.content, !content.isEmpty else { return nil }
                defer { id += 1 }
                return ChatMessage(id: id, fromMe: row.isFromMe, text: content)
            }
            nextMessageID = id
        } catch {
            // 이력 없거나 인증 실패 — 빈 방으로 둔다(전송은 그대로 동작)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(messages) { message in
                            messageRow(message)
                                .id(message.id)
                        }
                        if let draft, !draft.isEmpty {
                            draftBubble(draft).id(draftAnchor)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .onChange(of: draft) { _, value in
                    // 초안이 길어지는 동안에도 화면이 따라 내려가야 한다.
                    guard value?.isEmpty == false else { return }
                    withAnimation { proxy.scrollTo(draftAnchor, anchor: .bottom) }
                }
                .onTapGesture { focused = false }
            }

            quickRequestBar
            replySuggestionBar
            composerBar
        }
        .background(AppTheme.background)
        .onTapGesture { showMenu = false }
        .sheet(item: $reportingMessage) { message in
            ReportSheet(target: .message, targetID: message.id, snapshot: message.text)
        }
        .task(id: character.id) {
            invalidateOpening()
            hideReplySuggestions()
            let generation = openingGeneration.token
            await loadHistory(generation: generation)
            guard openingGeneration.accepts(generation) else { return }
            let task = Task { @MainActor in
                await loadOpening(generation: generation)
            }
            openingTask = task
            await task.value
            if openingGeneration.accepts(generation) {
                openingTask = nil
            }
        }
        .task(id: character.id) { await loadPhoto() }
        .onDisappear {
            invalidateOpening()
            hideReplySuggestions()
        }
        .alert("오류", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            BackCircleButton(action: onBack)

            RemoteCharacterImage(character: character, url: photoURL, isCircle: true)
                .frame(width: 36, height: 36)

            Text(character.name)
                .font(.app(15, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer(minLength: 8)

            Button(action: onVideoCall) {
                HStack(spacing: 6) {
                    Image(systemName: "video.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text("영상통화")
                        .font(.app(13, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(AppTheme.callButtonGradient, in: Capsule())
                .shadow(color: AppTheme.romancePink.opacity(0.28), radius: 8, y: 3)
            }
            .buttonStyle(SpringPressButtonStyle())

            Button { showMenu.toggle() } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(width: 36, height: 36)
                    .background(AppTheme.mutedFill, in: Circle())
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                if showMenu {
                    roomMenu
                        .offset(y: 42)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(AppTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(AppTheme.border).frame(height: 1)
        }
        .zIndex(1)
    }

    private var quickRequestBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                requestButton("이미지 요청")
                requestButton("영상 요청")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(AppTheme.background)
    }

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("메시지를 입력하세요", text: $input, axis: .vertical)
                .font(.app(14))
                .lineLimit(1...4)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 20))

            Button(action: send) {
                Group {
                    if isSending {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 40, height: 40)
                .background(canSend ? AppTheme.accentBlue : AppTheme.border, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .background(AppTheme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(AppTheme.border).frame(height: 1)
        }
    }

    @ViewBuilder
    private var replySuggestionBar: some View {
        Group {
            if !replySuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(replySuggestions) { suggestion in
                            Button {
                                input = suggestion.text
                                focused = true
                            } label: {
                                Text(suggestion.text)
                                    .font(.app(12, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 38)
                                    .background(AppTheme.surface, in: Capsule())
                                    .overlay { Capsule().stroke(AppTheme.romancePink.opacity(0.45), lineWidth: 1) }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                .background(AppTheme.surface)
                .transition(.opacity)
            } else {
                Color.clear
            }
        }
        // 추천 생성 전후에도 메시지 목록과 입력창이 위아래로 움직이지 않는다.
        .frame(height: 46)
        .clipped()
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSending
            && commitPresentationTask == nil
    }

    private var roomMenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["핀 고정하기", "알림 설정하기", "채팅방 나가기"], id: \.self) { item in
                Button {
                    showMenu = false
                } label: {
                    Text(item)
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(item == "채팅방 나가기" ? .pink : AppTheme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 130)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        switch message.kind {
        case .divider:
            callDivider(message.text)
        case .photo:
            photoBubble(message)
        default:
            chatBubble(message)
        }
    }

    /// 캐릭터가 보낸 사진 말풍선.
    ///
    /// 잠긴 사진은 원본 URL이 그대로 오므로 화면에서 블러로 가린다. 가림은 표시일 뿐이라
    /// 원본 보호는 아니다 — 서버가 blurred 본을 따로 내려주면 그때 이 블러를 걷는다.
    @ViewBuilder
    private func photoBubble(_ message: ChatMessage) -> some View {
        let locked = message.photo?.locked ?? false

        HStack(alignment: .bottom, spacing: 8) {
            RemoteCharacterImage(character: character, url: photoURL, isCircle: true)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                CachedAsyncImage(url: message.photo?.imageURL) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .blur(radius: locked ? 22 : 0)
                } placeholder: {
                    Rectangle().fill(AppTheme.mutedFill)
                        .overlay { ProgressView() }
                }
                .frame(width: 200, height: 267)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay {
                    if locked {
                        VStack(spacing: 6) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 20, weight: .bold))
                            if let cost = message.photo?.unlockCost {
                                Text("\(cost) 크레딧으로 보기")
                                    .font(.app(12, weight: .bold))
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.45), in: Capsule())
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                }

                if let title = message.photo?.title, !title.isEmpty, !locked {
                    Text(title)
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }

            Spacer(minLength: 48)
        }
    }

    // 카톡처럼 통화 시작/종료 구분선
    private func callDivider(_ text: String) -> some View {
        HStack(spacing: 10) {
            Rectangle().fill(AppTheme.border).frame(height: 1)

            HStack(spacing: 5) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(text)
                    .font(.app(12, weight: .semibold))
            }
            .foregroundStyle(AppTheme.secondaryText)
            .fixedSize()

            Rectangle().fill(AppTheme.border).frame(height: 1)
        }
        .padding(.vertical, 6)
    }

    private func chatBubble(_ message: ChatMessage) -> some View {
        let isCall = message.kind == .call

        return HStack(alignment: .bottom, spacing: 8) {
            if message.fromMe {
                Spacer(minLength: 48)
            } else {
                RemoteCharacterImage(character: character, url: photoURL, isCircle: true)
                    .frame(width: 32, height: 32)
            }

            VStack(alignment: message.fromMe ? .trailing : .leading, spacing: 3) {
                if isCall {
                    HStack(spacing: 4) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("영상통화")
                            .font(.app(12, weight: .bold))
                    }
                    .foregroundStyle(AppTheme.romancePink)
                }

                Text(message.text)
                    .font(.app(14))
                    .foregroundStyle(bubbleTextColor(message, isCall: isCall))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(bubbleBackground(message, isCall: isCall), in: RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        if !message.fromMe {
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(isCall ? AppTheme.romancePink.opacity(0.35) : AppTheme.border, lineWidth: 1)
                        }
                    }
                    // AI 발화 신고 — App Store 1.2. 길게 누르면 신고 메뉴가 뜬다.
                    .contextMenu {
                        if !message.fromMe {
                            Button(role: .destructive) {
                                reportingMessage = message
                            } label: {
                                Label("신고하기", systemImage: "exclamationmark.bubble")
                            }
                        }
                    }
            }
            .frame(maxWidth: 260, alignment: message.fromMe ? .trailing : .leading)

            if !message.fromMe {
                Spacer(minLength: 48)
            }
        }
    }

    private func bubbleBackground(_ message: ChatMessage, isCall: Bool) -> Color {
        if message.fromMe {
            return isCall ? AppTheme.romancePink : AppTheme.accentBlue
        }
        return isCall ? AppTheme.romancePink.opacity(0.14) : AppTheme.surface
    }

    private func bubbleTextColor(_ message: ChatMessage, isCall: Bool) -> Color {
        if message.fromMe {
            return .white
        }
        return AppTheme.primaryText
    }

    private func requestButton(_ title: String) -> some View {
        Button {} label: {
            Text(title)
                .font(.app(12, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .padding(.horizontal, 20)
                .frame(height: 34)
                .background(AppTheme.surface, in: Capsule())
                .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
        }
        .buttonStyle(.plain)
    }

    private func send() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending, commitPresentationTask == nil else { return }

        invalidateOpening()
        hideReplySuggestions()
        appendMessage(fromMe: true, text: trimmed)
        input = ""
        focused = false

        Task {
            isSending = true
            defer {
                isSending = false
                draft = nil
            }

            // 스트리밍을 먼저 시도한다. 이 캐릭터가 chat-svc 위임 대상이 아니거나
            // 서버가 스트림을 꺼 뒀으면 기존 방식으로 내려간다.
            do {
                try await streamReply(message: trimmed)
                return
            } catch is CancellationError {
                return
            } catch let error as ConversationStreamAPI.StreamError where error.shouldFallBack {
                draft = nil
            } catch {
                draft = nil
                if hasStreamedReply {
                    return
                }
                errorMessage = error.localizedDescription
                return
            }

            await sendWithoutStreaming(message: trimmed)
        }
    }

    private func streamReply(message: String) async throws {
        hasStreamedReply = false
        beginTurn()
        let request = ConversationTurnRequest(
            characterRef: character.id,
            message: message,
            clientMessageID: UUID().uuidString,
            ttsClientID: nil
        )
        let stream = ConversationTurnStream(transport: ConversationStreamAPI.live)
        let turnID = try await stream.run(request: request) { effect in
            applyTurnEffect(effect)
        }
        await commitPresentationTask?.value
        commitPresentationTask = nil
        beginReplySuggestions(turnID: turnID)
    }

    /// 빈 방이면 캐릭터가 먼저 말을 걸게 한다.
    ///
    /// `loadHistory` 뒤에 부른다 — 이력이 있으면 이미 시작된 대화라 첫 마디를 넣을
    /// 자리가 없다. 서버가 이 기능을 꺼 뒀거나(404) 이미 시작된 방이면(409) 조용히
    /// 넘어가고, 방은 지금처럼 빈 채로 열린다.
    private func loadOpening(generation: Int) async {
        guard
            openingGeneration.accepts(generation),
            messages.isEmpty,
            draft == nil,
            !isSending
        else { return }
        do {
            try await streamOpening(generation: generation)
        } catch is CancellationError {
            return
        } catch {
            guard openingGeneration.accepts(generation) else { return }
            // 첫 마디는 없어도 대화는 시작할 수 있다. 화면에 오류를 띄우지 않는다.
            pacer?.reset()
            commitPresentationTask?.cancel()
            commitPresentationTask = nil
            draft = nil
            removeMessages(ids: subtitleTurn.cancel())
        }
    }

    /// 오프닝 SSE 를 일반 턴과 똑같이 받는다.
    ///
    /// 재접속·초안 검증이 전부 일반 턴과 같은 경로를 타므로, 첫 마디만 다르게
    /// 동작할 여지가 없다.
    private func streamOpening(generation: Int) async throws {
        guard openingGeneration.accepts(generation), messages.isEmpty, !isSending else {
            throw CancellationError()
        }
        beginTurn()
        let request = ConversationTurnRequest.opening(characterRef: character.id)
        let stream = ConversationTurnStream(transport: ConversationStreamAPI.live)
        let turnID = try await stream.run(request: request) { effect in
            guard openingGeneration.accepts(generation) else { return }
            applyTurnEffect(effect)
        }
        guard openingGeneration.accepts(generation) else { throw CancellationError() }
        await commitPresentationTask?.value
        commitPresentationTask = nil
        beginReplySuggestions(turnID: turnID)
    }

    private func applyTurnEffect(_ effect: ConversationTurnEffect) {
        switch effect {
        case .accepted:
            break
        case .appendDraft(let delta, _):
            // 서버가 주는 청크는 40자를 넘는다. 받는 즉시 그리면 한 덩이가 통째로
            // 튀어나오므로, 완충 큐에 넣어 어절 단위로 고르게 풀어 놓는다.
            pacer?.append(delta)
        case .clearDraft:
            pacer?.reset()
            removeMessages(ids: subtitleTurn.cancel())
            draft = nil
        case .commit(let segments, _):
            // 채팅에는 소리가 없다 — 저작 첫 마디의 audioURL 은 통화 화면만 튼다.
            commit(segments)
        case .affinity:
            // 일반 채팅 화면에는 스테이지 공략도 HUD가 없다.
            break
        }
    }

    /// 완충 큐가 풀어 준 어절을 받아 화면에 반영한다.
    ///
    /// **말풍선은 여기서 붙인다.** 문장 부호가 나온 만큼 끊어 확정 말풍선으로 굳히고,
    /// 아직 문장이 안 된 꼬리만 흐린 초안으로 남긴다. `output_ready` 를 기다렸다가
    /// 한꺼번에 그리면 초안이 흐르다 말풍선 여러 개가 동시에 튀어나온다.
    private func reveal(_ word: String) {
        for sentence in subtitleTurn.append(word) {
            let id = appendMessage(fromMe: false, text: sentence)
            subtitleTurn.recordDisplayed(id: id, text: sentence)
            hasStreamedReply = true
        }
        draft = subtitleTurn.current.isEmpty ? nil : subtitleTurn.current
    }

    /// 서버가 확정한 문장으로 화면을 맞춘다.
    ///
    /// 완충 큐에 남은 글자를 먼저 다 흘려보낸다 — 여기서 잘라 버리면 읽는 도중에
    /// 문장이 사라진다. 다 흐른 뒤 초안으로 그린 것과 정본이 다르면(안전 가드가
    /// 고쳤거나 끊겼다 이어붙은 경우) 그 부분만 다시 그린다.
    private func commit(_ segments: [String]) {
        let texts = DialogueSentenceBuffer.sentences(in: segments)
        pacer?.finishInput()
        let mine = pacer
        commitPresentationTask = Task { @MainActor in
            await mine?.drain()
            guard mine === pacer else { return }

            for sentence in subtitleTurn.finish() {
                let id = appendMessage(fromMe: false, text: sentence)
                subtitleTurn.recordDisplayed(id: id, text: sentence)
            }

            let hadDisplayedDraft = !subtitleTurn.displayed.isEmpty
            let reconciliation = subtitleTurn.reconciliation(with: texts)
            removeMessages(ids: reconciliation.removeIDs)
            for text in reconciliation.appendTexts {
                appendMessage(fromMe: false, text: text)
            }
            subtitleTurn.complete()
            draft = nil
            hasStreamedReply = hasStreamedReply || !texts.isEmpty || hadDisplayedDraft
        }
    }

    /// 한 턴을 받을 준비. 완충 큐를 새로 만들어 이전 턴의 잔여 글자와 섞이지 않게 한다.
    private func beginTurn() {
        commitPresentationTask?.cancel()
        commitPresentationTask = nil
        pacer?.reset()
        removeMessages(ids: subtitleTurn.cancel())
        draft = nil
        pacer = StreamTextPacer { word in reveal(word) }
    }

    private func invalidateOpening() {
        openingGeneration.invalidate()
        openingTask?.cancel()
        openingTask = nil
    }

    private func hideReplySuggestions() {
        replySuggestionGeneration += 1
        replySuggestionTask?.cancel()
        replySuggestionTask = nil
        replySuggestions = []
    }

    private func beginReplySuggestions(turnID: String?) {
        hideReplySuggestions()
        guard let turnID, !turnID.isEmpty else { return }
        let generation = replySuggestionGeneration
        replySuggestionTask = Task { @MainActor in
            let items = await ReplySuggestionsAPI.load(characterRef: character.id, turnID: turnID)
            guard !Task.isCancelled, generation == replySuggestionGeneration else { return }
            replySuggestions = items
            replySuggestionTask = nil
        }
    }

    private func removeMessages(ids: [Int]) {
        guard !ids.isEmpty else { return }
        let removed = Set(ids)
        messages.removeAll { removed.contains($0.id) }
    }

    /// 기존 방식. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다.
    private func sendWithoutStreaming(message: String) async {
        do {
            guard let cid = Int(character.id) else { return }
            let response = try await ConversationAPI.send(characterID: cid, message: message)
            // 구 API 세그먼트도 문장 경계라고 가정하지 않고 같은 말풍선 규칙을 쓴다.
            for text in DialogueSentenceBuffer.sentences(in: response.replyTexts) {
                appendMessage(fromMe: false, text: text)
            }
            // 사진은 말풍선 뒤에 붙는다. 없는 턴이 대부분이다.
            if let photo = response.photo {
                appendPhoto(photo)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 아직 확정되지 않은 대사. 흐리게 두고 커서를 붙인다.
    private func draftBubble(_ text: String) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            RemoteCharacterImage(character: character, url: photoURL, isCircle: true)
                .frame(width: 32, height: 32)

            Text(text)
                .font(.app(14))
                .foregroundStyle(AppTheme.primaryText.opacity(0.55))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppTheme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(AppTheme.border.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                .frame(maxWidth: 260, alignment: .leading)

            Spacer(minLength: 48)
        }
        .transition(.opacity)
    }

    @discardableResult
    private func appendMessage(fromMe: Bool, text: String) -> Int {
        let message = ChatMessage(id: nextMessageID, fromMe: fromMe, text: text)
        messages.append(message)
        nextMessageID += 1
        return message.id
    }

    private func appendPhoto(_ photo: ChatPhoto) {
        messages.append(
            ChatMessage(
                id: nextMessageID,
                fromMe: false,
                text: photo.title ?? "",
                kind: .photo,
                photo: photo
            )
        )
        nextMessageID += 1
    }
}
