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

    @State private var showsIncomingCallBanner = true
    @State private var rows: [ConversationRow] = []
    @State private var isLoading = true
    @State private var loadError: String?

    private var incomingCallRow: ConversationRow? {
        rows.first { $0.urgent }
    }

    private var recentRows: [ConversationRow] {
        guard showsIncomingCallBanner, let incoming = incomingCallRow else { return rows }
        return rows.filter { $0.id != incoming.id }
    }

    private func loadConversations() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rows = try await ConversationAPI.list()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("통화")
                    .font(.app(26, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)

                Text("상대를 선택해 바로 영상통화를 시작하세요")
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if showsIncomingCallBanner, let incoming = incomingCallRow {
                        incomingCallBanner(row: incoming, character: incoming.asCharacter)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                    }

                    HStack {
                        Text("최근 대화")
                            .font(.app(15, weight: .bold))
                            .foregroundStyle(AppTheme.primaryText)

                        Spacer()

                        Button(action: onFollowing) {
                            Text("전체보기")
                                .font(.app(12, weight: .semibold))
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)

                    if isLoading, rows.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if rows.isEmpty {
                        emptyState
                    }

                    LazyVStack(spacing: 0) {
                        ForEach(recentRows) { row in
                            recentConversationRow(row: row, character: row.asCharacter)

                            if row.id != recentRows.last?.id {
                                Divider()
                                    .overlay(AppTheme.border)
                                    .padding(.leading, 76)
                                    .padding(.trailing, 20)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
            .refreshable { await loadConversations() }
        }
        .background(AppTheme.background)
        .task { await loadConversations() }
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

    private func incomingCallBanner(row: ConversationRow, character: Character) -> some View {
        HStack(spacing: 12) {
            CharacterArtwork(character: character, isCircle: true)
                .frame(width: 52, height: 52)
                .overlay { Circle().stroke(.white.opacity(0.35), lineWidth: 2) }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(row.characterName ?? "") · \(row.displayTime)")
                    .font(.app(14, weight: .bold))
                    .foregroundStyle(.white)

                Text(row.preview ?? "")
                    .font(.app(13))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    showsIncomingCallBanner = false
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                onVideoCall(character)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "video.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppTheme.callGreen)
                    Text("받기")
                        .font(.app(13, weight: .bold))
                        .foregroundStyle(AppTheme.callGreen)
                }
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(AppTheme.callBannerGradient, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: AppTheme.callViolet.opacity(0.22), radius: 14, y: 6)
    }

    private func recentConversationRow(row: ConversationRow, character: Character) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                onRoom(character)
            } label: {
                HStack(spacing: 12) {
                    CharacterArtwork(character: character, isCircle: true)
                        .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(row.characterName ?? "")
                                .font(.app(15, weight: .bold))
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

            videoCallActionButton {
                onVideoCall(character)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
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
                    ForEach(SampleData.followingRows) { row in
                        HStack(spacing: 12) {
                            CharacterArtwork(
                                character: SampleData.character(named: row.characterName),
                                isCircle: true
                            )
                            .frame(width: 40, height: 40)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.characterName)
                                    .font(.app(13, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)
                                Text(row.desc)
                                    .font(.app(11))
                                    .foregroundStyle(AppTheme.secondaryText)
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
    @State private var errorMessage: String?
    @State private var nextMessageID = 1
    @State private var speechPlayer: AVPlayer?
    @FocusState private var focused: Bool

    /// 서버 대화 이력을 불러와 말풍선으로 옮긴다. 실패하면 빈 방으로 시작한다.
    private func loadHistory() async {
        guard messages.isEmpty, let cid = Int(character.id) else { return }
        do {
            let history = try await ConversationAPI.messages(characterID: cid)
            var id = 1
            messages = history.compactMap { row in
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
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .onTapGesture { focused = false }
            }

            quickRequestBar
            composerBar
        }
        .background(AppTheme.background)
        .onTapGesture { showMenu = false }
        .task(id: character.id) { await loadHistory() }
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

            CharacterArtwork(character: character, isCircle: true)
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
        default:
            chatBubble(message)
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
                CharacterArtwork(character: character, isCircle: true)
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
            defer { isSending = false }

            do {
                guard let cid = Int(character.id) else { return }
                let response = try await ConversationAPI.send(characterID: cid, message: trimmed)
                // 답변은 세그먼트로 쪼개져 온다(ADR-0009) — 말풍선도 그대로 나눠 붙인다.
                for text in response.replyTexts where !text.isEmpty {
                    appendMessage(fromMe: false, text: text)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func appendMessage(fromMe: Bool, text: String) {
        messages.append(ChatMessage(id: nextMessageID, fromMe: fromMe, text: text))
        nextMessageID += 1
    }
}
