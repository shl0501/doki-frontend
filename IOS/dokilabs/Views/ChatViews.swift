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
            formatter.locale = Locale(identifier: LocaleStore.preferred)
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
        }
        return formatter.string(from: lastMessageAt)
    }
}

struct ChatListView: View {
    @Environment(AuthManager.self) private var authManager
    var onExplore: () -> Void = {}
    let onFollowing: () -> Void
    let onRoom: (Character) -> Void
    let onVideoCall: (Character) -> Void
    /// 도전 중 상대는 채팅이 잠겨 있으므로 프로필로 보낸다.
    var onProfile: (Character) -> Void = { _ in }

    @State private var rows: [ConversationRow] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var filter: RelationFilter = .all
    @State private var searchText = ""

    private enum RelationFilter: String, CaseIterable {
        case all = "전체"
        case girlfriend = "여자친구"
        case challenging = "도전 중"
    }

    private var girlfriendRows: [ConversationRow] {
        rows.filter { RelationshipStage.isGirlfriend(String($0.characterId)) }
    }

    private var challengingRows: [ConversationRow] {
        rows.filter { !RelationshipStage.isGirlfriend(String($0.characterId)) }
    }

    private var visibleRows: [ConversationRow] {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = term.isEmpty ? rows : rows.filter {
            ($0.characterName ?? "").localizedCaseInsensitiveContains(term)
                || ($0.handle ?? "").localizedCaseInsensitiveContains(term)
        }
        switch filter {
        case .all: return matching
        case .girlfriend:
            return matching.filter { RelationshipStage.isGirlfriend(String($0.characterId)) }
        case .challenging:
            return matching.filter { !RelationshipStage.isGirlfriend(String($0.characterId)) }
        }
    }

    private var visibleGirlfriends: [ConversationRow] {
        visibleRows.filter { RelationshipStage.isGirlfriend(String($0.characterId)) }
    }

    private var visibleChallenges: [ConversationRow] {
        visibleRows.filter { !RelationshipStage.isGirlfriend(String($0.characterId)) }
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
        if !authManager.isAuthenticated {
            GuestLoginGate(
                message: LocaleStore.text("대화 기록을 보려면 로그인해 주세요."),
                onSignIn: { authManager.signOut() }
            )
        } else {
            conversationList
        }
    }

    private var conversationList: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Text("통화")
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(AppTheme.secondaryText)
                    TextField("이름으로 찾기", text: $searchText)
                        .font(.app(15))
                        .submitLabel(.search)
                        .textInputAutocapitalization(.never)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        .accessibilityLabel("검색어 지우기")
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).stroke(AppTheme.border) }

                if !rows.isEmpty { filterBar }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 14)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading, rows.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if rows.isEmpty {
                        emptyState
                    } else if visibleRows.isEmpty {
                        noResultsState
                    } else {
                        if !visibleGirlfriends.isEmpty {
                            contactSection("여자친구", rows: visibleGirlfriends, isGirlfriend: true)
                        }
                        if !visibleChallenges.isEmpty {
                            contactSection("도전 중", rows: visibleChallenges, isGirlfriend: false)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await loadConversations() }
        }
        .background(AppTheme.background)
        .task { await loadConversations() }
    }

    private static let challenge = Color(red: 1.0, green: 0.52, blue: 0.18)

    private func count(for item: RelationFilter) -> Int {
        switch item {
        case .all: rows.count
        case .girlfriend: girlfriendRows.count
        case .challenging: challengingRows.count
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(RelationFilter.allCases, id: \.self) { item in
                let selected = filter == item
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { filter = item }
                } label: {
                    HStack(spacing: 5) {
                        Text(LocalizedStringKey(item.rawValue))
                        Text("\(count(for: item))")
                            .opacity(selected ? 0.8 : 0.65)
                    }
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(selected ? Color.white : AppTheme.secondaryText)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(selected ? AppTheme.romancePinkAction : AppTheme.surface, in: Capsule())
                    .overlay { Capsule().stroke(selected ? Color.clear : AppTheme.border) }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func contactSection(_ title: LocalizedStringKey, rows group: [ConversationRow], isGirlfriend: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: isGirlfriend ? "heart.fill" : "flame.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isGirlfriend ? AppTheme.romancePinkAction : Self.challenge)
                Text(title)
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(group.enumerated()), id: \.element.id) { index, row in
                    contactRow(row, isGirlfriend: isGirlfriend)
                    if index < group.count - 1 {
                        Rectangle()
                            .fill(AppTheme.border)
                            .frame(height: 1)
                            .padding(.leading, 72)
                    }
                }
            }
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border) }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 22)
    }

    private func contactRow(_ row: ConversationRow, isGirlfriend: Bool) -> some View {
        let character = row.asCharacter
        return HStack(spacing: 8) {
            Button {
                if isGirlfriend { onRoom(character) } else { onProfile(character) }
            } label: {
                HStack(spacing: 12) {
                    RemoteCharacterImage(character: character, url: row.photoURL, isCircle: true)
                        .frame(width: 48, height: 48)
                        .overlay {
                            Circle().stroke(
                                isGirlfriend ? AppTheme.romancePink.opacity(0.55) : Self.challenge.opacity(0.4),
                                lineWidth: 1.5
                            )
                        }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(row.characterName ?? "")
                                .font(.app(15, weight: .bold))
                                .foregroundStyle(AppTheme.primaryText)
                            if isGirlfriend {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(AppTheme.romancePinkAction)
                            }
                        }
                        Text(isGirlfriend ? (row.preview ?? "영상통화와 채팅을 시작해보세요") : RelationshipStage.shortLabel(for: String(row.characterId)))
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isGirlfriend {
                actionIcon("message.fill", label: String(format: NSLocalizedString("채팅: %@", comment: ""), row.characterName ?? ""), filled: false) {
                    onRoom(character)
                }
            }
            actionIcon("video.fill", label: String(format: NSLocalizedString(isGirlfriend ? "영상통화: %@" : "통화 도전: %@", comment: ""), row.characterName ?? ""), filled: true) {
                onVideoCall(character)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(minHeight: 76)
    }

    private func actionIcon(_ symbol: String, label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(filled ? Color.white : AppTheme.romancePinkAction)
                .frame(width: 42, height: 42)
                .background(filled ? AppTheme.romancePinkAction : AppTheme.romancePinkSoft, in: Circle())
        }
        .buttonStyle(SpringPressButtonStyle())
        .accessibilityLabel(Text(label))
    }

    private var noResultsState: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 26))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.6))
            Text(searchText.isEmpty ? "이 관계에 해당하는 상대가 없어요" : "검색 결과가 없어요")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
            if searchText.isEmpty {
                Button("캐릭터 둘러보기", action: onExplore)
            } else {
                Button("검색어 지우기") { searchText = "" }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 30))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.5))
            Text(loadError ?? "아직 통화한 캐릭터가 없어요")
                .font(.app(13, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
            if loadError == nil {
                Button("캐릭터 둘러보기", action: onExplore)
            } else {
                Button("다시 시도") { Task { await loadConversations() } }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.vertical, 40)
    }

}

struct FollowingListView: View {
    let onBack: () -> Void
    let onProfile: (Character) -> Void
    let onExplore: () -> Void
    @State private var rows: [InterestedCharacter] = []
    @State private var loaded = false
    @State private var query = ""

    private var filtered: [InterestedCharacter] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? rows : rows.filter { $0.name.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                BackCircleButton(action: onBack)
                Text(LocaleStore.text("관심있는 캐릭터")).font(.app(18, weight: .bold))
                Spacer()
            }
            .padding(20)
            TextField("캐릭터 검색", text: $query)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.search)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 10) {
                    if !loaded { ProgressView().padding(.top, 40) }
                    else if filtered.isEmpty {
                        Text(query.isEmpty ? "아직 관심있는 캐릭터가 없어요" : "검색 결과가 없어요")
                            .foregroundStyle(AppTheme.secondaryText).padding(.top, 40)
                        if query.isEmpty {
                            Button("캐릭터 둘러보기", action: onExplore).padding()
                        }
                    }
                    ForEach(filtered) { row in
                        Button { onProfile(row.asCharacter) } label: {
                            HStack(spacing: 12) {
                                RemoteCharacterImage(character: row.asCharacter, url: row.photoURL, isCircle: true)
                                    .frame(width: 44, height: 44)
                                Text(row.name).font(.app(14, weight: .semibold))
                                Spacer()
                                Text("캐릭터 정보").font(.app(12, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(AppTheme.mutedFill, in: Capsule())
                                    .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
                            }
                            .foregroundStyle(AppTheme.primaryText)
                            .padding(16)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(.plain)
                    }
                }.padding(16)
            }
        }
        .background(AppTheme.background)
        .task { rows = await InterestedCharacter.loadAll(); loaded = true }
    }
}

enum ConversationHistoryState {
    case loading, loaded, empty, failed
    var allowsSending: Bool { self == .loaded || self == .empty }
    var allowsOpening: Bool { self == .empty }
}

struct ChatRoomView: View {
    let character: Character
    let onBack: () -> Void
    let onVideoCall: () -> Void

    @State private var messages: [ChatMessage] = []
    @State private var historyState = ConversationHistoryState.loading
    @State private var historyCharacterID: String?
    @State private var input = ""
    @State private var showMenu = false
    @State private var roomPreferences: ConversationPreferences?
    @State private var isUpdatingRoom = false
    @State private var showLeaveConfirmation = false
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
    /// 크레딧이 모자라 서버가 메시지를 받지 않았다(402). 값이 있으면 충전 안내를 띄운다.
    @State private var creditShortage: InsufficientCreditError?
    @State private var showCreditRecharge = false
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

    /// Only a successful empty response may start a new opening.
    private func loadHistory(generation: Int) async {
        guard
            openingGeneration.accepts(generation),
            let cid = Int(character.id)
        else { return }
        do {
            let history = try await ConversationAPI.messages(characterID: cid)
            guard !Task.isCancelled, openingGeneration.accepts(generation) else { return }
            var id = 1
            messages = history.compactMap { row in
                // 사진 행은 content 가 제목뿐이라, 텍스트 말풍선이 아니라 사진으로 그린다.
                if let photo = row.photo {
                    guard !photo.isHiddenLocked else { return nil }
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
            historyState = history.isEmpty ? .empty : .loaded
        } catch {
            guard !Task.isCancelled, openingGeneration.accepts(generation) else { return }
            historyState = .failed
        }
    }

    private func loadConversation() async {
        invalidateOpening()
        hideReplySuggestions()
        historyState = .loading
        if historyCharacterID != character.id {
            messages = []
            input = ""
            historyCharacterID = character.id
        }
        let generation = openingGeneration.token
        await loadHistory(generation: generation)
        guard !Task.isCancelled, openingGeneration.accepts(generation), historyState.allowsOpening else { return }
        let task = Task { @MainActor in await loadOpening(generation: generation) }
        openingTask = task
        await task.value
        if openingGeneration.accepts(generation) { openingTask = nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            if historyState == .loading {
                ProgressView("대화 이력을 불러오는 중…").padding()
            } else if historyState == .failed {
                VStack(spacing: 8) {
                    Text("대화 이력을 불러오지 못했어요. 연결을 확인하고 다시 시도해 주세요.")
                        .font(.app(13)).multilineTextAlignment(.center)
                    Button("다시 시도") { Task { await loadConversation() } }
                }.padding()
            }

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

            replySuggestionBar
            chatCostHint
            composerBar
        }
        .background(AppTheme.background)
        .onTapGesture { showMenu = false }
        .sheet(item: $reportingMessage) { message in
            ReportSheet(target: .message, targetID: message.id, snapshot: message.text)
        }
        .task(id: character.id) { await loadConversation() }
        .task(id: character.id) { await loadPhoto() }
        .task(id: character.id) {
            guard let cid = Int(character.id) else { return }
            roomPreferences = try? await ConversationAPI.preferences(characterID: cid)
        }
        .onDisappear {
            invalidateOpening()
            hideReplySuggestions()
        }
        .alert(LocaleStore.text("오류"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        // 메시지 과금 402. 일반 "오류"로 띄우면 서버 코드(INSUFFICIENT_CREDIT)가 그대로 보였다.
        .alert(LocaleStore.text("크레딧이 부족해요"), isPresented: Binding(
            get: { creditShortage != nil },
            set: { if !$0 { creditShortage = nil } }
        )) {
            if AppConfig.creditPurchaseEnabled {
                Button(LocaleStore.text("나중에"), role: .cancel) {}
                Button(LocaleStore.text("충전하기")) { showCreditRecharge = true }
            } else {
                Button(LocaleStore.text("확인"), role: .cancel) {}
            }
        } message: {
            if let creditShortage,
               let detail = ChatMessageCredit.shortageDetail(creditShortage, fallbackCost: ChatMessageCredit.cost) {
                Text(detail)
            }
        }
        .sheet(isPresented: $showCreditRecharge) {
            CreditRechargeSheet(
                onGranted: { _ in showCreditRecharge = false },
                onClose: { showCreditRecharge = false }
            )
        }
        .confirmationDialog(
            LocaleStore.text("채팅방을 나갈까요?"),
            isPresented: $showLeaveConfirmation,
            titleVisibility: .visible
        ) {
            Button("나가기", role: .destructive) {
                Task { await leaveRoom() }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(LocaleStore.text("대화 목록에서 이 채팅방이 사라집니다. 대화 기록은 남습니다."))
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

    // '이미지 요청'·'영상 요청' 줄은 걷었다(2026-09-29).
    //
    // 두 버튼 모두 `Button {}` — 눌러도 아무 일이 없었다. 애플은 동작하지 않는 UI 를
    // 미완성으로 본다(2.1 App Completeness). 이 앱은 9/3 에 이미 2.1 로 한 번 리젝당했고,
    // 하필 이 줄이 제출용 채팅 스크린샷에도 찍혀 있어 심사원이 누를 자리에 있었다.
    //
    // 기능을 붙일 때 되살린다. 그때는 버튼에 실제 동작이 있어야 한다.

    /// 입력창 위 "메시지 1개 N크레딧". 가격이 0 이면 아무것도 그리지 않는다.
    @ViewBuilder
    private var chatCostHint: some View {
        if let hint = ChatMessageCredit.hint(cost: ChatMessageCredit.cost) {
            Text(hint)
                .font(.app(11, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 20)
                .padding(.bottom, 2)
        }
    }

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(LocaleStore.text("메시지를 입력하세요"), text: $input, axis: .vertical)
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
                .background(canSend ? AppTheme.romancePinkAction : AppTheme.border, in: Circle())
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
            && historyState.allowsSending
            && !isSending
            && commitPresentationTask == nil
    }

    private var roomMenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            roomMenuButton(roomPreferences?.isPinned == true ? "핀 고정 해제" : "핀 고정하기") {
                Task { await updateRoom(isPinned: !(roomPreferences?.isPinned ?? false)) }
            }
            .disabled(roomPreferences == nil || isUpdatingRoom)
            roomMenuButton(roomPreferences?.notificationsMuted == true ? "알림 켜기" : "알림 끄기") {
                Task { await updateRoom(notificationsMuted: !(roomPreferences?.notificationsMuted ?? false)) }
            }
            .disabled(roomPreferences == nil || isUpdatingRoom)
            roomMenuButton("채팅방 나가기", destructive: true) {
                showLeaveConfirmation = true
            }
            .disabled(isUpdatingRoom)
        }
        .frame(width: 130)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private func roomMenuButton(
        _ title: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            showMenu = false
            action()
        } label: {
            Text(LocaleStore.text(title))
                .font(.app(12, weight: .semibold))
                .foregroundStyle(destructive ? .pink : AppTheme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }

    private func updateRoom(isPinned: Bool? = nil, notificationsMuted: Bool? = nil) async {
        guard let cid = Int(character.id), !isUpdatingRoom else { return }
        isUpdatingRoom = true
        defer { isUpdatingRoom = false }
        do {
            roomPreferences = try await ConversationAPI.updatePreferences(
                characterID: cid,
                isPinned: isPinned,
                notificationsMuted: notificationsMuted
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func leaveRoom() async {
        guard let cid = Int(character.id), !isUpdatingRoom else { return }
        isUpdatingRoom = true
        defer { isUpdatingRoom = false }
        do {
            try await ConversationAPI.leave(characterID: cid)
            onBack()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        switch message.kind {
        case .divider:
            callDivider(message.text)
        case .photo:
            if message.photo?.isHiddenLocked != true { photoBubble(message) }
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
                    // 주소가 없으면 받을 것도 없다 — 끝나지 않는 로딩 대신 멈춘 자리표시.
                    Rectangle().fill(AppTheme.mutedFill)
                        .overlay {
                            if message.photo?.imageURL == nil {
                                Image(systemName: "photo")
                                    .font(.system(size: 22))
                                    .foregroundStyle(AppTheme.secondaryText)
                            } else {
                                ProgressView()
                            }
                        }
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
                                Text(LocaleStore.text("{n} 크레딧으로 보기").replacingOccurrences(of: "{n}", with: "\(cost)"))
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
            return AppTheme.romancePinkAction
        }
        return isCall ? AppTheme.romancePink.opacity(0.14) : AppTheme.surface
    }

    private func bubbleTextColor(_ message: ChatMessage, isCall: Bool) -> Color {
        if message.fromMe {
            return .white
        }
        return AppTheme.primaryText
    }


    private func send() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard historyState.allowsSending, !trimmed.isEmpty, !isSending, commitPresentationTask == nil else { return }

        invalidateOpening()
        hideReplySuggestions()
        let sentMessageID = appendMessage(fromMe: true, text: trimmed)
        input = ""
        focused = false

        // 크레딧이 모자라 서버가 받지 않았다(아무것도 저장하지 않는다). 내 말풍선을 걷고
        // 친 글을 입력창으로 돌려 둔다 — 충전한 뒤 그대로 다시 보내면 된다.
        func rejectForCredit(_ shortage: InsufficientCreditError) {
            removeMessages(ids: [sentMessageID])
            if input.isEmpty { input = trimmed }
            creditShortage = shortage
        }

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
            } catch let error where ChatMessageCredit.shortage(from: error) != nil {
                draft = nil
                if let shortage = ChatMessageCredit.shortage(from: error) { rejectForCredit(shortage) }
                return
            } catch {
                draft = nil
                if hasStreamedReply {
                    return
                }
                errorMessage = error.localizedDescription
                return
            }

            if let shortage = await sendWithoutStreaming(message: trimmed) {
                rejectForCredit(shortage)
            }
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
    /// 크레딧 부족(402)이면 그 내용을 돌려준다. 부르는 쪽이 말풍선을 걷고 충전 안내를 띄운다.
    @discardableResult
    private func sendWithoutStreaming(message: String) async -> InsufficientCreditError? {
        do {
            guard let cid = Int(character.id) else { return nil }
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
            if let shortage = ChatMessageCredit.shortage(from: error) { return shortage }
            errorMessage = error.localizedDescription
        }
        return nil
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
        guard !photo.isHiddenLocked else { return }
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
