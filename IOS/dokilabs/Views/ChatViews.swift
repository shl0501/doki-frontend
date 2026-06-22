import SwiftUI

struct ChatListView: View {
    let onFollowing: () -> Void
    let onRoom: (Character) -> Void

    @State private var openMenuID: Int?

    var body: some View {
        VStack(spacing: 0) {
            Text("채팅")
                .font(.app(26, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(AppTheme.secondaryText)
                Text("캐릭터 또는 대화 검색")
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(SampleData.chatRailNames.enumerated()), id: \.offset) { _, name in
                        let character = SampleData.character(named: name)
                        Button {
                            onRoom(character)
                        } label: {
                            VStack(spacing: 6) {
                                CharacterArtwork(character: character, isCircle: true)
                                    .frame(width: 60, height: 60)
                                    .overlay {
                                        Circle().stroke(AppTheme.border, lineWidth: 2)
                                    }
                                Text(name)
                                    .font(.app(10))
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .lineLimit(1)
                                    .frame(width: 60)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Button(action: onFollowing) {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(AppTheme.mutedFill)
                                .frame(width: 60, height: 60)
                                .overlay {
                                    Text("→")
                                        .font(.app(20))
                                        .foregroundStyle(AppTheme.secondaryText)
                                }
                                .overlay { Circle().stroke(AppTheme.border, lineWidth: 2) }
                            Text("전체보기")
                                .font(.app(10))
                                .foregroundStyle(AppTheme.secondaryText)
                                .frame(width: 60)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .padding(.bottom, 12)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(SampleData.chatRows) { row in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                onRoom(SampleData.character(named: row.characterName))
                            } label: {
                                HStack(spacing: 12) {
                                    CharacterArtwork(
                                        character: SampleData.character(named: row.characterName),
                                        isCircle: true
                                    )
                                    .frame(width: 50, height: 50)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(row.characterName)
                                            .font(.app(13, weight: .semibold))
                                            .foregroundStyle(AppTheme.primaryText)
                                        Text(row.preview)
                                            .font(.app(12, weight: row.urgent ? .medium : .regular))
                                            .foregroundStyle(row.urgent ? AppTheme.urgentRed : Color(red: 0.25, green: 0.28, blue: 0.32))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    VStack(alignment: .trailing, spacing: 8) {
                                        Text(row.time)
                                            .font(.app(11, weight: .semibold))
                                            .foregroundStyle(AppTheme.primaryText)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2)
                                            .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 8))

                                        Button {
                                            openMenuID = openMenuID == row.id ? nil : row.id
                                        } label: {
                                            Text("···")
                                                .font(.app(16, weight: .bold))
                                                .foregroundStyle(AppTheme.secondaryText)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .frame(height: 78)
                                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)

                            if openMenuID == row.id {
                                chatOverflowMenu {
                                    openMenuID = nil
                                }
                                .padding(.top, 52)
                                .padding(.trailing, 8)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .background(AppTheme.background)
        .onTapGesture { openMenuID = nil }
    }

    private func chatOverflowMenu(onDismiss: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            menuItem("핀 고정하기", destructive: false, action: onDismiss)
            menuItem("알림 설정하기", destructive: false, action: onDismiss)
            menuItem("나가기", destructive: true, action: onDismiss)
        }
        .frame(width: 110)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private func menuItem(_ title: String, destructive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.app(12, weight: .semibold))
                .foregroundStyle(destructive ? AppTheme.urgentRed : AppTheme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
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

    @State private var messages = SampleData.initialChatMessages
    @State private var input = ""
    @State private var showMenu = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                BackCircleButton(action: onBack)

                HStack(spacing: 8) {
                    CharacterArtwork(character: character, isCircle: true)
                        .frame(width: 36, height: 36)
                    Text(character.name)
                        .font(.app(16, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .frame(maxWidth: .infinity)

                Button(action: onVideoCall) {
                    Label("영상통화", systemImage: "video.fill")
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(AppTheme.accentBlue, in: Capsule())
                }
                .buttonStyle(.plain)

                Button { showMenu.toggle() } label: {
                    Text("···")
                        .font(.app(16, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 36, height: 36)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .topTrailing) {
                    if showMenu {
                        roomMenu
                            .offset(y: 44)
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

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { message in
                            messageRow(message)
                                .id(message.id)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            HStack(spacing: 10) {
                requestButton("이미지 요청")
                requestButton("영상 요청")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            HStack(alignment: .bottom, spacing: 8) {
                Button {} label: {
                    Text("+")
                        .font(.app(22))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)

                TextField("메시지 입력", text: $input, axis: .vertical)
                    .font(.app(13))
                    .lineLimit(1...5)
                    .focused($focused)
                    .padding(.vertical, 8)

                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(AppTheme.primaryText, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).stroke(AppTheme.border, lineWidth: 1) }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .background(AppTheme.background)
        .onTapGesture { showMenu = false }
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

    private func messageRow(_ message: ChatMessage) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !message.fromMe {
                CharacterArtwork(character: character, isCircle: true)
                    .frame(width: 40, height: 40)
            } else {
                Spacer(minLength: 48)
            }

            Text(message.text)
                .font(.app(13))
                .foregroundStyle(message.fromMe ? .white : AppTheme.primaryText)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    message.fromMe ? AppTheme.primaryText : AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: 18)
                )
                .overlay {
                    if !message.fromMe {
                        RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border, lineWidth: 1)
                    }
                }
                .frame(maxWidth: 280, alignment: message.fromMe ? .trailing : .leading)

            if message.fromMe {
                Spacer(minLength: 48)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.fromMe ? .trailing : .leading)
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
        guard !trimmed.isEmpty else { return }
        messages.append(ChatMessage(id: Int(Date().timeIntervalSince1970), fromMe: true, text: trimmed))
        input = ""
    }
}
