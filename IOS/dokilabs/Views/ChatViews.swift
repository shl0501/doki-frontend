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

    private static let romance = Color(red: 1.0, green: 0.34, blue: 0.54)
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
                                    .fill(i <= step ? AppTheme.callGreen : AppTheme.secondaryText.opacity(0.3))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        Text(RelationshipStage.shortLabel(for: cid))
                            .font(.app(12, weight: .semibold))
                            .foregroundStyle(AppTheme.secondaryText)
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
                .buttonStyle(.plain)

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
                .buttonStyle(.plain)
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
                                .font(.app(11))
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
                .buttonStyle(.plain)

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
                .buttonStyle(.plain)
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
            .shadow(color: AppTheme.callGreen.opacity(0.30), radius: 12, y: 5)
        }
        .buttonStyle(.plain)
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
                                    .font(.app(11))
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text("캐릭터 정보")
                                .font(.app(11, weight: .semibold))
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
    /// 이번 턴에 스트림으로 대사를 하나라도 받았는가. 폴백 여부를 이걸로 가른다 —
    /// 받은 뒤에 끊겼는데 다시 보내면 같은 말을 두 번 하게 된다.
    @State private var hasStreamedReply = false
    /// 초안 말풍선의 스크롤 앵커. 메시지 id 와 겹치지 않는 값이어야 한다.
    private let draftAnchor = -1
    @State private var errorMessage: String?
    @State private var nextMessageID = 1
    @State private var speechPlayer: AVPlayer?
    /// 헤더·말풍선 아바타에 쓸 실제 프로필 사진. 못 받으면 기본 아트로 떨어진다.
    @State private var photoURL: URL?
    @FocusState private var focused: Bool

    private func loadPhoto() async {
        guard photoURL == nil, let cid = Int(character.id) else { return }
        photoURL = try? await CharacterProfileAPI.fetch(characterID: cid).photoURL
    }

    /// 서버 대화 이력을 불러와 말풍선으로 옮긴다. 실패하면 빈 방으로 시작한다.
    private func loadHistory() async {
        guard messages.isEmpty, let cid = Int(character.id) else { return }
        do {
            let history = try await ConversationAPI.messages(characterID: cid)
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

    /// 빈 방이면 캐릭터가 먼저 말을 걸게 한다.
    ///
    /// `loadHistory` 뒤에 부른다 — 이력이 있으면 이미 시작된 대화라 첫 마디를 넣을 자리가
    /// 없다. 서버가 이 기능을 꺼 뒀거나(404) 이미 대화가 시작된 방이면(409) 조용히 넘어가고,
    /// 방은 지금처럼 빈 채로 열린다.
    private func loadOpening() async {
        guard messages.isEmpty, draft == nil, !isSending else { return }
        do {
            try await streamOpening()
        } catch {
            // 첫 마디는 없어도 대화는 시작할 수 있다. 화면에 오류를 띄우지 않는다.
            draft = nil
        }
    }

    /// 오프닝 SSE 를 받아 일반 턴과 같은 방식으로 말풍선을 붙인다.
    private func streamOpening() async throws {
        var pending = ""
        var shownCount = 0

        for try await event in ConversationStreamAPI.opening(characterRef: character.id) {
            switch event {
            case .draftDelta(let text):
                pending += text
                while let sentence = Self.takeSentence(&pending) {
                    appendMessage(fromMe: false, text: sentence)
                    shownCount += 1
                }
                draft = pending.isEmpty ? nil : pending

            case .draftReset:
                removeLastMessages(shownCount)
                shownCount = 0
                pending = ""
                draft = nil

            case .sentence:
                break

            case .outputReady(let segments):
                draft = nil
                let shown = shownCount
                let tail = pending.trimmingCharacters(in: .whitespacesAndNewlines)
                if !segments.isEmpty, segments != lastTexts(shown) || !tail.isEmpty {
                    removeLastMessages(shown)
                    for text in segments {
                        appendMessage(fromMe: false, text: text)
                    }
                }
                pending = ""

            case .failed(let code):
                removeLastMessages(shownCount)
                draft = nil
                throw ConversationStreamAPI.StreamError.server(status: 200, code: code)
            }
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
            composerBar
        }
        .background(AppTheme.background)
        .onTapGesture { showMenu = false }
        .task(id: character.id) {
            await loadHistory()
            await loadOpening()
        }
        .task(id: character.id) { await loadPhoto() }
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
                .shadow(color: AppTheme.callGreen.opacity(0.28), radius: 8, y: 3)
            }
            .buttonStyle(.plain)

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

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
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
                        .font(.app(11))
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
                    .font(.system(size: 9, weight: .bold))
                Text(text)
                    .font(.app(11, weight: .semibold))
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
                            .font(.system(size: 9, weight: .bold))
                        Text("영상통화")
                            .font(.app(9, weight: .bold))
                    }
                    .foregroundStyle(AppTheme.callGreen)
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
                                .stroke(isCall ? AppTheme.callGreen.opacity(0.35) : AppTheme.border, lineWidth: 1)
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
            return isCall ? AppTheme.callGreen : AppTheme.accentBlue
        }
        return isCall ? AppTheme.callGreen.opacity(0.14) : AppTheme.surface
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
        guard !trimmed.isEmpty, !isSending else { return }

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
                try await streamReplyRetryingWhileBusy(message: trimmed)
                return
            } catch let error as ConversationStreamAPI.StreamError where error.shouldFallBack {
                draft = nil
            } catch {
                // 스트림이 도중에 끊겼다. 이미 붙은 말풍선은 서버에도 저장돼 있으므로
                // 다시 보내지 않는다 — 같은 말을 두 번 하게 된다.
                draft = nil
                if hasStreamedReply {
                    return
                }
            }

            await sendWithoutStreaming(message: trimmed)
        }
    }

    /// 서버가 "지금은 말고"라고 하면 잠깐 기다렸다 같은 턴을 다시 보낸다.
    ///
    /// 관계 평가가 밀리면 새 턴이 잠시 막힌다. 답을 읽자마자 바로 답장하는 속도가
    /// 평가 처리 속도와 비슷해서, 빠르게 주고받으면 실제로 걸린다. 사용자에게는 살짝
    /// 느린 것으로만 보이면 된다.
    ///
    /// `clientMessageID` 를 고정해 보내는 것이 핵심이다 — 서버가 이 값으로 같은 턴을
    /// 알아보므로, 앞선 시도가 이미 접수됐더라도 말이 두 번 들어가지 않는다.
    private func streamReplyRetryingWhileBusy(message: String) async throws {
        let clientMessageID = UUID().uuidString
        // 사람이 기다려 줄 만한 선까지만 시도하고, 그 뒤로는 평소 실패로 다룬다.
        for attempt in 0..<Self.busyRetryLimit {
            do {
                try await streamReply(message: message, clientMessageID: clientMessageID)
                return
            } catch let error as ConversationStreamAPI.StreamError {
                guard case .busy(_, let after) = error, attempt + 1 < Self.busyRetryLimit else {
                    throw error
                }
                try await Task.sleep(nanoseconds: UInt64(after * 1_000_000_000))
            }
        }
    }

    /// 밀린 평가가 빠지기를 기다리는 최대 시도 횟수.
    private static let busyRetryLimit = 4

    /// SSE 로 답변을 받아 문장이 완성될 때마다 말풍선을 붙인다.
    ///
    /// **말풍선은 `draft_delta` 를 보고 붙인다.** `sentence` 는 생성이 끝난 뒤에야
    /// 한꺼번에 오는데(실측 7문장이 10ms 안에), 그걸 기다리면 화면에는 통째로 튀어나온다.
    /// 초안은 0.9초에 걸쳐 흘러오므로 여기서 문장을 잘라야 한 줄씩 쌓인다.
    ///
    /// `sentence` 는 그래서 표시가 아니라 **대조용**이다. 서버가 확정한 문장이
    /// 내가 그린 것과 다르면(안전 가드가 고쳐 보낸 경우) 그때 바로잡는다.
    private func streamReply(message: String, clientMessageID: String) async throws {
        hasStreamedReply = false
        draft = nil
        var pending = ""          // 아직 문장이 안 된 꼬리
        var shownCount = 0        // 초안에서 그려 낸 말풍선 수

        // 도착하는 즉시 그린다. 속도를 고르게 다듬는 층(StreamTextPacer)을 뒀었는데,
        // 지금은 지연 없이 보이는 쪽을 택했다 — 음성과 속도가 달라도 상관없다.
        for try await event in ConversationStreamAPI.send(
            characterRef: character.id, message: message, clientMessageID: clientMessageID
        ) {
            switch event {
            case .draftDelta(let text):
                pending += text
                // 문장 부호가 나온 만큼 끊어서 말풍선으로 굳힌다.
                while let sentence = Self.takeSentence(&pending) {
                    appendMessage(fromMe: false, text: sentence)
                    shownCount += 1
                    hasStreamedReply = true
                }
                // 아직 문장이 안 된 꼬리는 흐린 초안으로 바로 보여 준다.
                draft = pending.isEmpty ? nil : pending

            case .draftReset:
                // 초안이 무효가 됐다. 그려 둔 말풍선까지 걷어내고 다시 받는다.
                removeLastMessages(shownCount)
                shownCount = 0
                pending = ""
                draft = nil
                hasStreamedReply = false

            case .sentence:
                // 표시는 초안이 이미 했다. 여기서는 아무것도 그리지 않는다.
                break

            case .outputReady(let segments):
                draft = nil
                // 서버가 확정한 문장으로 맞춘다. 초안으로 그린 것과 다르면
                // (안전 가드가 고쳤거나 끊겼다 이어붙은 경우) 그 부분만 다시 그린다.
                let shown = shownCount
                let tail = pending.trimmingCharacters(in: .whitespacesAndNewlines)
                if !segments.isEmpty, segments != lastTexts(shown) || !tail.isEmpty {
                    removeLastMessages(shown)
                    for text in segments {
                        appendMessage(fromMe: false, text: text)
                    }
                }
                pending = ""
                hasStreamedReply = !segments.isEmpty || shown > 0

            case .failed(let code):
                removeLastMessages(shownCount)
                draft = nil
                throw ConversationStreamAPI.StreamError.server(status: 200, code: code)
            }
        }
    }

    /// 완성된 문장 하나를 잘라 낸다. 아직 문장이 안 됐으면 nil.
    ///
    /// chat-svc 가 문장을 나누는 기준과 같은 부호를 쓴다 — 다르게 자르면
    /// `output_ready` 에서 매번 다시 그리게 된다.
    private static func takeSentence(_ buffer: inout String) -> String? {
        guard let end = buffer.firstIndex(where: { ".!?…~".contains($0) }) else { return nil }
        // 부호가 연달아 오면(…, ?!) 다 포함한다.
        var cut = buffer.index(after: end)
        while cut < buffer.endIndex, ".!?…~".contains(buffer[cut]) {
            cut = buffer.index(after: cut)
        }
        let sentence = String(buffer[buffer.startIndex..<cut])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = String(buffer[cut...])
        guard !sentence.isEmpty else { return takeSentence(&buffer) }
        return sentence
    }

    private func lastTexts(_ count: Int) -> [String] {
        guard count > 0, messages.count >= count else { return [] }
        return messages.suffix(count).map(\.text)
    }

    private func removeLastMessages(_ count: Int) {
        guard count > 0 else { return }
        messages.removeLast(min(count, messages.count))
    }

    /// 기존 방식. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다.
    private func sendWithoutStreaming(message: String) async {
        do {
            guard let cid = Int(character.id) else { return }
            let response = try await ConversationAPI.send(characterID: cid, message: message)
            // 답변은 세그먼트로 쪼개져 온다(ADR-0009) — 말풍선도 그대로 나눠 붙인다.
            for text in response.replyTexts where !text.isEmpty {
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

    private func appendMessage(fromMe: Bool, text: String) {
        messages.append(ChatMessage(id: nextMessageID, fromMe: fromMe, text: text))
        nextMessageID += 1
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
