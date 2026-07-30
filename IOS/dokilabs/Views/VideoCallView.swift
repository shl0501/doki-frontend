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
    @State private var queuedResponses: [CallSessionQueueItem] = []
    @State private var pendingResponses: [UUID: PendingCallResponse] = [:]
    // 서버 통화 클립(ADR-0014). idle 은 현재 무드 풀만 플레이어에 넘긴다.
    @State private var callClips: CallClips?
    @State private var mood = "good"
    // 캐시에 새 파일이 떨어질 때마다 올려 로컬 URL로 갈아끼우게 만드는 트리거.
    @State private var cacheGeneration = 0
    // 응답 영상(reaction -> speaking -> followup)이 도는 동안 참. 이때는 전송을 막는다.
    @State private var isResponsePlaying = false
    // 전환 순간 검은 화면 대신 깔아 둘 캐릭터 사진.
    @State private var posterURL: URL?
    @State private var speechPlayer: AVPlayer?
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var nextMessageID = 1
    // 캐릭터 고유 행동(버튼으로 즉시 발동). 채팅/TTS 없이 영상만 재생.
    @State private var actions: [CallAction] = []
    @State private var showActions = false

    var body: some View {
        ZStack {
            videoBackground
                .ignoresSafeArea()

            // 상단 헤더 가독성용 그라데이션만 남긴다. 하단은 어둡게 덮지 않는다.
            LinearGradient(
                colors: [.black.opacity(0.45), .clear],
                startPoint: .top,
                endPoint: .center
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
                    .padding(.bottom, 0)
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
            // 포스터를 먼저 깔아 첫 프레임 전까지 검은 화면이 없게 한다.
            await loadPoster()
            await loadCallClips()
            await loadGreetingIfNeeded()
        }
        .task {
            await loadActions()
        }
        .sheet(isPresented: $showActions) {
            actionSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
                // 통화 UI는 다크 테마(흰 글씨) — 라이트 모드에서도 시트를 어둡게 고정해 가독성 확보
                .preferredColorScheme(.dark)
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

    /// 받아 둔 파일이 있으면 로컬 경로로 재생한다(네트워크 대기로 인한 검은 화면 방지).
    private var idlePlaybackURLs: [URL] {
        _ = cacheGeneration
        let remote = callClips?.idleURLs(mood: mood) ?? []
        return remote.map { CallMediaCache.shared.playbackURL(for: $0) }
    }

    private var videoBackground: some View {
        CallSessionVideoPlayerView(
            placeholderResourceName: AppMedia.callVideo,
            idleURLs: idlePlaybackURLs,
            queuedResponses: $queuedResponses,
            isMuted: muted,
            posterURL: posterURL,
            onResponsePlaybackStarted: handleResponsePlaybackStarted,
            onResponsePlayingChanged: { isResponsePlaying = $0 }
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

    // 행동 바텀시트 — 영상이 많아져도 그리드 스크롤로 수용. 잠금/해금은 여기에 얹는다(후속).
    private var actionSheet: some View {
        VStack(spacing: 0) {
            Text("행동")
                .font(.app(16, weight: .bold))
                .foregroundStyle(.white)
                .padding(.top, 18)
                .padding(.bottom, 14)

            if actions.isEmpty {
                actionEmptyState
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 100), spacing: 14)],
                        spacing: 16
                    ) {
                        ForEach(actions) { action in
                            Button {
                                triggerAction(action)
                                showActions = false
                            } label: {
                                actionCard(action)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // 행동이 등록되지 않은 캐릭터 — 버튼은 항상 있으므로 시트 안에서 안내한다.
    private var actionEmptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "wand.and.stars")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.white.opacity(0.35))
            Text("아직 준비된 행동이 없어요")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
            Text("이 캐릭터의 고유 행동은 곧 추가될 예정이에요")
                .font(.app(12))
                .foregroundStyle(.white.opacity(0.45))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // 행동 카드: 모자이크(블러) 처리된 네모 + 상단 가격 + 하단 이름 (해금 UI)
    private func actionCard(_ action: CallAction) -> some View {
        VStack(spacing: 8) {
            ZStack {
                // 네모 안: 실제 영상 미리보기를 모자이크(블러)로 가림
                if let url = action.videoURL {
                    RemoteVideoPlayerView(videoURL: url, isPlaying: true, isMuted: true)
                        .blur(radius: 16)
                        .scaleEffect(1.3)   // 블러 가장자리 투명 방지
                } else {
                    LinearGradient(
                        colors: [.gray.opacity(0.5), .black.opacity(0.6)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
                // 살짝 어둡게 + 픽셀 느낌 오버레이
                Color.black.opacity(0.18)

                // 상단 가격 뱃지
                VStack {
                    HStack(spacing: 3) {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("\(priceFor(action))")
                            .font(.app(12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.5), in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .padding(.top, 8)
                    Spacer()
                }
            }
            .frame(height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            }

            // 하단: 행동 이름
            Text(action.label)
                .font(.app(12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // 임의 가격(행동별 고정) — 추후 백엔드 해금 값으로 교체
    private func priceFor(_ action: CallAction) -> Int {
        let tiers = [100, 200, 300, 500, 800, 1000]
        return tiers[abs(action.id) % tiers.count]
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

            // 고유 행동 바텀시트 열기 — 통화 화면 공통 컴포넌트라 등록된 행동 유무와 무관하게 항상 있다.
            // (행동이 없는 캐릭터는 시트 안에서 빈 상태로 안내한다)
            Button {
                showActions = true
            } label: {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.15), in: Circle())
                    .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
            }
            .buttonStyle(.plain)

            TextField("메시지 입력...", text: $input)
                .font(.app(14))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(.white.opacity(0.15), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.2), lineWidth: 1) }
                .disabled(isSending || isResponsePlaying)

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

    /// 캐릭터가 반응·발화·연출 영상을 재생하는 동안에는 새 메시지를 못 보내게 한다.
    /// 시퀀스가 끝나고 대기 영상으로 돌아온 뒤에야 다시 열린다.
    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSending
            && !isResponsePlaying
    }

    /// 행동 영상도 버튼을 누르는 즉시 떠야 하므로 미리 받아 둔다.
    private func prefetchActionVideos() {
        prefetch(actions.compactMap(\.videoURL))
    }

    private func loadActions() async {
        guard actions.isEmpty, let cid = Int(character.id) else { return }
        do {
            actions = try await CallActionAPI.fetch(characterID: cid)
            prefetchActionVideos()
        } catch {
            // 행동 없거나 실패 시 버튼 줄 숨김(빈 목록 유지)
        }
    }

    // 행동 버튼 탭 → 채팅/TTS 없이 행동 영상만 재생 후 idle 복귀.
    // pendingResponses에 등록하지 않으므로 재생 시작 콜백이 메시지·음성을 만들지 않는다.
    private func triggerAction(_ action: CallAction) {
        guard let url = action.videoURL else { return }
        let playable = CallMediaCache.shared.playbackURL(for: url)
        queuedResponses.append(CallSessionQueueItem(id: UUID(), videoURL: playable))
    }

    private func loadPoster() async {
        guard posterURL == nil, let cid = Int(character.id) else { return }
        posterURL = try? await CharacterProfileAPI.fetch(characterID: cid).photoURL
    }

    private func loadCallClips() async {
        guard callClips == nil, let cid = Int(character.id) else { return }
        do {
            let clips = try await CallClipsAPI.fetch(characterID: cid)
            callClips = clips
            prefetch(clips.idleURLs(mood: mood))
        } catch {
            // 실패 시 번들 placeholder 루프 유지
        }
    }

    /// 통화에 쓸 영상을 미리 로컬로 받아 둔다. 다 받히면 다음 전환부터 로컬 파일로 재생된다.
    private func prefetch(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        CallMediaCache.shared.prefetch(urls) { cacheGeneration += 1 }
    }

    private func loadGreetingIfNeeded() async {
        guard messages.isEmpty else { return }

        isSending = true
        defer { isSending = false }

        do {
            try await send(message: "안녕")
        } catch {
            // 백엔드 미연결 시 대기 영상만 계속 재생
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
                try await send(message: trimmed)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func send(message: String) async throws {
        guard let cid = Int(character.id) else { return }
        let response = try await ConversationAPI.send(characterID: cid, message: message)
        applyPlayback(response)
    }

    /// 답변을 화면에 붙이고 재생 계획을 큐에 싣는다.
    ///
    /// 말풍선은 영상 재생 여부와 무관하게 **받는 즉시** 붙인다. 예전에는 발화 클립이
    /// 재생을 시작하는 콜백에 묶어 뒀는데, 클립 로딩이 막히면 답변이 영영 안 보였다.
    /// 대화는 영상이 없어도 성립해야 한다.
    private func applyPlayback(_ response: SendMessageResponse) {
        for text in response.replyTexts where !text.isEmpty {
            appendMessage(fromMe: false, text: text)
        }

        guard let plan = response.playback else { return }

        if mood != plan.mood {
            mood = plan.mood
            // 무드가 바뀌면 그 무드의 대기 영상도 미리 받아 둔다.
            prefetch(callClips?.idleURLs(mood: plan.mood) ?? [])
        }

        // 발화 클립만 말하는 시간만큼 붙잡아 둔다. reaction·followup 은 1회씩.
        let speechDuration = Self.estimatedSpeechDuration(for: response.replyTexts)
        let speakingKey = plan.speaking?.clipKey

        // 역재생본도 미리 받아 둬야 반환점에서 끊기지 않는다.
        prefetch(plan.orderedClips.compactMap(\.reverseVideoURL))

        let items = plan.orderedClips.compactMap { clip -> CallSessionQueueItem? in
            guard let url = clip.videoURL else { return nil }
            let isSpeaking = clip.clipKey == speakingKey
            return CallSessionQueueItem(
                id: UUID(),
                videoURL: CallMediaCache.shared.playbackURL(for: url),
                reverseURL: clip.reverseVideoURL.map { CallMediaCache.shared.playbackURL(for: $0) },
                speechDuration: isSpeaking ? speechDuration : nil
            )
        }
        queuedResponses.append(contentsOf: items)
    }

    /// 답변을 읽는 데 걸리는 시간 추정치.
    ///
    /// TTS 가 아직 백엔드에 없어 실제 오디오 길이를 알 수 없다. 한국어 발화 속도를
    /// 초당 약 5.5자로 잡아 근사한다. TTS 가 붙으면 이 값 대신 응답의 오디오 길이를 쓴다.
    static func estimatedSpeechDuration(for texts: [String]) -> TimeInterval {
        let characters = texts.joined().count
        guard characters > 0 else { return 0 }
        return min(max(Double(characters) / 5.5, 2.5), 30)
    }

    private func handleResponsePlaybackStarted(_ id: UUID) {
        guard let pending = pendingResponses.removeValue(forKey: id) else { return }
        appendMessage(fromMe: false, text: pending.reply)
    }

    private func appendMessage(fromMe: Bool, text: String) {
        let message = ChatMessage(id: nextMessageID, fromMe: fromMe, text: text, kind: .call)
        nextMessageID += 1
        messages.append(message)
    }
}

private struct PendingCallResponse {
    let reply: String
}
