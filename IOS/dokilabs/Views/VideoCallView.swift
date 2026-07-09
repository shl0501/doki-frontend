import AVFoundation
import SwiftUI

struct VideoCallView: View {
    let character: Character
    let onBack: () -> Void

    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var muted = false
    @State private var isSpeaking = false
    @State private var showChatLog = true
    @State private var queuedResponse: CallSessionQueueItem?
    @State private var pendingResponses: [UUID: PendingCallResponse] = [:]
    @State private var speechPlayer: AVPlayer?
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var nextMessageID = 1

    var body: some View {
        ZStack {
            videoBackground
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    .black.opacity(0.45),
                    .clear,
                    .clear,
                    .black.opacity(0.65),
                    .black.opacity(0.9),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                Spacer()

                if showChatLog {
                    chatLogSection
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if isSpeaking {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform")
                            .font(.system(size: 11, weight: .bold))
                        Text("말하는 중")
                            .font(.app(11, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(AppTheme.callGreen, in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                    .padding(.bottom, 8)
                }

                inputBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
            }

            if isSending {
                ProgressView()
                    .tint(.white)
                    .padding(16)
                    .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: showChatLog)
        .onChange(of: muted) { _, isMuted in
            speechPlayer?.isMuted = isMuted
        }
        .onDisappear {
            speechPlayer?.pause()
            speechPlayer = nil
        }
        .task {
            try? await Task.sleep(nanoseconds: 800_000_000)
            await loadGreetingIfNeeded()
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

    private var videoBackground: some View {
        CallSessionVideoPlayerView(
            placeholderResourceName: AppMedia.callVideo,
            queuedResponse: $queuedResponse,
            isMuted: muted,
            onResponsePlaybackStarted: handleResponsePlaybackStarted
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var headerBar: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: onBack) {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.hangUpRed, in: Circle())
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
        }
        .overlay {
            Text(character.name)
                .font(.app(17, weight: .bold))
                .foregroundStyle(.white)
        }
    }

    private var chatLogSection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(messages) { message in
                    HStack {
                        if message.fromMe { Spacer(minLength: 48) }

                        Text(message.text)
                            .font(.app(14, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                message.fromMe ? AppTheme.callGreen.opacity(0.85) : .black.opacity(0.35),
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                            .frame(maxWidth: 280, alignment: message.fromMe ? .trailing : .leading)

                        if !message.fromMe { Spacer(minLength: 48) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 180)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button {
                showChatLog.toggle()
            } label: {
                Image(systemName: showChatLog ? "captions.bubble.fill" : "captions.bubble")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.15), in: Circle())
                    .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.15)) { isSpeaking.toggle() }
            } label: {
                Image(systemName: isSpeaking ? "mic.fill" : "mic")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(isSpeaking ? AppTheme.callGreen : .white.opacity(0.15), in: Circle())
                    .overlay { Circle().stroke(isSpeaking ? .clear : .white.opacity(0.2), lineWidth: 1) }
                    .scaleEffect(isSpeaking ? 1.06 : 1)
            }
            .buttonStyle(.plain)

            TextField("메시지 입력...", text: $input)
                .font(.app(14))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(.white.opacity(0.15), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.2), lineWidth: 1) }
                .disabled(isSending)

            Button(action: sendMessage) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(canSend ? AppTheme.callGreen : .white.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    private func loadGreetingIfNeeded() async {
        guard messages.isEmpty else { return }

        isSending = true
        defer { isSending = false }

        do {
            let response = try await ChatAPI.send(message: "안녕")
            queueResponse(response)
        } catch {
            // 백엔드 미연결 시 로컬 call.mp4만 재생
        }
    }

    private func sendMessage() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }

        appendMessage(fromMe: true, text: trimmed)
        input = ""

        Task {
            isSending = true
            defer { isSending = false }

            do {
                let response = try await ChatAPI.send(message: trimmed)
                queueResponse(response)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func queueResponse(_ response: ChatResponse) {
        let id = UUID()
        pendingResponses[id] = PendingCallResponse(
            reply: response.reply,
            audioURL: ChatAPI.resolveAudioURL(response.audio.url)
        )
        queuedResponse = CallSessionQueueItem(
            id: id,
            videoURL: ChatAPI.resolveVideoURL(response.video.url)
        )
    }

    private func handleResponsePlaybackStarted(_ id: UUID) {
        guard let pending = pendingResponses.removeValue(forKey: id) else { return }
        appendMessage(fromMe: false, text: pending.reply)
        playSpeech(url: pending.audioURL)
    }

    private func playSpeech(url: URL) {
        speechPlayer?.pause()
        let player = AVPlayer(url: url)
        player.isMuted = muted
        speechPlayer = player
        player.play()
    }

    private func appendMessage(fromMe: Bool, text: String) {
        let message = ChatMessage(id: nextMessageID, fromMe: fromMe, text: text, kind: .call)
        nextMessageID += 1
        messages.append(message)
    }
}

private struct PendingCallResponse {
    let reply: String
    let audioURL: URL
}
