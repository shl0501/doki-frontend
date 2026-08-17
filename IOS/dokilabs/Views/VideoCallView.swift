import AVFoundation
import SwiftUI

struct VideoCallView: View {
    let character: Character
    /// 이번 통화를 하기로 한 관계 단계. 이 단계의 클립 세트로 통화가 돈다.
    var stage: CallStage? = nil
    let onBack: () -> Void
    /// 결과 화면에서 프로필로 건너뛸 때 쓴다.
    var onProfile: () -> Void = {}

    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var muted = false
    @State private var showChatLog = true
    @State private var isSpeaking = false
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
    /// 한 통화의 턴 제한. 남은 턴이 줄어드는 게 고백 타이밍의 긴장을 만든다.
    private static let maxTurns = 10
    /// 내가 보낸 메시지 수 = 소모한 턴.
    private var usedTurns: Int { messages.filter(\.fromMe).count }
    private var remainingTurns: Int { max(Self.maxTurns - usedTurns, 0) }

    /// 고백을 열어 주는 최소 턴. 인사만 하고 바로 고백하면 무게가 없다.
    private static let confessAfterTurns = 3

    /// 재도전 비용. 통화 비용과 같은 값으로 두었다 — 결국 통화를 한 번 더 하는 것이다.
    /// 서버에 과금이 붙으면 그 값을 받아 쓴다.
    private static let retryCreditCost = 100

    /// 말하는 영상을 재생할지. 테스트 동안 꺼 둔다 —
    /// 끄면 reaction -> followup 만 돌고 발화 구간은 대기 영상이 이어진다.
    /// 답변 말풍선은 영상과 무관하게 붙으므로 대화 자체는 그대로 된다.
    private static let playsSpeakingClip = false

    /// 이번 통화에서 이미 고백했는지. 한 통화에 한 번만 시도할 수 있다.
    @State private var didConfess = false
    @State private var showConfessConfirm = false
    /// 서버에 기록 중인 통화. 끝낼 때 이 id 로 성패를 보낸다.
    @State private var callID: Int?
    /// 통화 결과. 턴을 다 쓰거나 '대화 마무리하기'를 누르면 재생한다.
    @State private var result: CallResult?

    /// 여자친구는 더 고백할 게 없고, 턴을 어느 정도 쌓아야 자격이 생긴다.
    private var canConfess: Bool {
        !RelationshipStage.isGirlfriend(character.id)
            && !didConfess
            && usedTurns >= Self.confessAfterTurns
            && remainingTurns > 0
    }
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
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 8)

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

                HStack(spacing: 8) {
                    stageHint
                    Spacer(minLength: 8)
                    if canConfess {
                        confessButton
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                inputBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 0)
            }

            // 응답을 기다리는 동안 스피너를 띄우지 않는다. 대기 영상이 이미 돌고 있어서
            // 화면이 멈춘 것처럼 보이지 않는데, 그 위에 스피너를 덮으면 오히려 통화가
            // 끊긴 것처럼 읽힌다. 입력 잠금(inputBar 의 disabled)만으로 충분하다.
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
        .task {
            // 통화가 곧 미션이다. 시작을 서버에 남겨야 이번 판이 몇 단계에 도전하는지가
            // 정해지고, 끝날 때 그 단계까지 올릴 수 있다.
            guard let cid = Int(character.id) else { return }
            callID = try? await CallSessionAPI.start(characterID: cid).callID
        }
        .sheet(isPresented: $showActions) {
            actionSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
                // 통화 UI는 다크 테마(흰 글씨) — 라이트 모드에서도 시트를 어둡게 고정해 가독성 확보
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(item: $result) { outcome in
            CallResultView(
                outcome: outcome,
                characterName: character.name,
                stage: RelationshipStage.index(for: character.id) ?? 0,
                retryCost: Self.retryCreditCost,
                onRetry: {
                    result = nil
                    restartConversation()
                },
                onProfile: {
                    result = nil
                    onProfile()
                },
                onClose: {
                    result = nil
                    onBack()
                }
            )
        }
        .confirmationDialog(
            "\(character.name)에게 고백할까요?",
            isPresented: $showConfessConfirm,
            titleVisibility: .visible
        ) {
            Button("고백하기") { confess() }
            Button("아직이요", role: .cancel) {}
        } message: {
            Text("이번 통화에서 한 번만 시도할 수 있어요.")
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
            // 번들에 넣어 둔 폴백 영상은 쓰지 않는다. 그건 특정 캐릭터(김민지)의 영상이라
            // 서버 클립이 늦으면 통화 상대가 아닌 사람이 화면에 떴다. 없으면 검은 화면이 낫다.
            placeholderResourceName: nil,
            idleURLs: idlePlaybackURLs,
            queuedResponses: $queuedResponses,
            isMuted: muted,
            posterURL: posterURL,
            onResponsePlaybackStarted: handleResponsePlaybackStarted,
            onResponsePlayingChanged: { isResponsePlaying = $0 }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 한 줄로 끝낸다. 이름은 영상만 봐도 누군지 알 수 있어 뺐고,
    /// 미션·진행은 버튼 사이 남는 폭에 넣어 화면을 더 가리지 않게 했다.
    private var headerBar: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // 여자친구는 오를 단계가 없어 미션이 의미 없다.
            // 대신 이름과, 지금 어느 단계에서 만나고 있는지를 보여준다.
            if RelationshipStage.isGirlfriend(character.id) {
                VStack(spacing: 1) {
                    Text(character.name)
                        .font(.app(17, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if let stage {
                        Text(stage.name)
                            .font(.app(10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    missionBar
                    turnText
                    if let stage {
                        Text(stage.name)
                            .font(.app(9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            Button { finishConversation() } label: {
                Text("결과 보기")
                    .font(.app(12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .frame(height: 34)
                    .background(AppTheme.hangUpRed, in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
        }
    }

    /// 위: 지금 어떤 미션을 하는 중인지.
    private var missionBar: some View {
        let stage = RelationshipStage.index(for: character.id) ?? 1
        return HStack(spacing: 7) {
            Text("STAGE \(min(stage, RelationshipStage.names.count))")
                .font(.app(9, weight: .black))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(height: 15)
                .background(AppTheme.callGreen.opacity(0.9), in: Capsule())

            Text(CallMission.objective(forStage: stage))
                .font(.app(11, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(.black.opacity(0.4), in: Capsule())
        .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
    }

    /// 아래: 몇 턴을 썼고 몇 턴이 남았는지.
    private var turnText: some View {
        let warning = remainingTurns <= 3
        let used = min(usedTurns, Self.maxTurns)
        return HStack(spacing: 5) {
            Text("\(used)/\(Self.maxTurns)턴")
                .font(.app(10, weight: .black))
                .foregroundStyle(warning ? Self.warmOrange : .white)

            Text(remainingTurns > 0
                 ? "· \(remainingTurns)번 뒤 결과를 봅니다"
                 : "· 결과를 볼 차례예요")
                .font(.app(9, weight: .semibold))
                .foregroundStyle(warning ? Self.warmOrange.opacity(0.9) : .white.opacity(0.7))
        }
        .animation(.easeOut(duration: 0.25), value: remainingTurns)
    }

    private static let warmOrange = Color(red: 1, green: 0.55, blue: 0.32)

    /// 지금 무엇을 할 단계인지 한 줄로 알려 준다.
    /// 턴만 보여주면 '그래서 뭘 하라는 거지'가 남는다.
    @ViewBuilder
    private var stageHint: some View {
        if let (icon, text, tint) = stageHintContent {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
                Text(text)
                    .font(.app(11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(.black.opacity(0.45), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
        }
    }

    /// 알릴 게 있을 때만 안내를 띄운다. 고백 전 카운트다운은 재촉처럼 읽혀 뺐다.
    private var stageHintContent: (String, String, Color)? {
        if RelationshipStage.isGirlfriend(character.id) {
            return ("heart.fill", "여자친구와의 통화예요", Self.romancePink)
        }
        if didConfess {
            return ("hourglass", "결과를 기다려요", .white)
        }
        if canConfess && remainingTurns <= 3 {
            return ("exclamationmark.circle.fill", "마지막 기회예요. 지금 고백하세요", Self.warmOrange)
        }
        if canConfess {
            return ("heart.circle.fill", "이제 고백할 수 있어요", Self.romancePink)
        }
        return nil
    }

    private static let romancePink = Color(red: 1, green: 0.4, blue: 0.58)

    /// 통화 자막 — 방금 말한 한 줄만 보여 준다.
    ///
    /// 통화는 얼굴을 보는 화면이라 대화 로그가 쌓이면 영상을 가린다. 실제 통화에서도
    /// 지난 말을 다시 읽지 않으니, 자막처럼 마지막 발화만 남기고 지나간 것은 흘려보낸다.
    /// 전체 이력은 채팅방에서 볼 수 있다.
    @ViewBuilder
    private var chatLogSection: some View {
        if let latest = messages.last {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(latest.fromMe ? "나" : character.name)
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(latest.fromMe ? AppTheme.callGreen : .white)
                    .lineLimit(1)
                    .layoutPriority(1)

                Text(":")
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))

                Text(latest.text)
                    .font(.app(15, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            // 말이 바뀔 때마다 갈아 끼운다. 밀려 올라가면 자막이 아니라 로그로 읽힌다.
            .id(latest.id)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.22), value: latest.id)
        }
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

    /// 아직 성공/실패 판정이 서버에 없어 번갈아 낸다(통화를 넘겨도 순번이 이어진다).
    /// 재도전 — 턴과 고백 기록을 비우고 같은 상대와 처음부터 다시 한다.
    private func restartConversation() {
        messages.removeAll()
        nextMessageID = 1
        didConfess = false
        queuedResponses.removeAll()
        pendingResponses.removeAll()
        input = ""
        Task { await loadGreetingIfNeeded() }
    }

    /// 통화를 끝내고 결과 화면으로 넘어간다.
    ///
    /// 성패 기준은 아직 서버가 정하지 않는다(ADR-0015). 지금은 **고백했는지**로 가른다 —
    /// 이 화면에서 사용자가 하는 유일한 미션 행동이라서다. 예전에는 성공·실패를 번갈아
    /// 내는 목데이터였는데, 그건 사용자가 무엇을 하든 결과가 정해져 있다는 뜻이었다.
    private func finishConversation() {
        guard result == nil else { return }
        let cleared = didConfess
        result = cleared ? .success : .fail

        // 서버가 단계를 올리고, 올라간 값을 돌려준다. 실패해도 통화 종료 자체는 막지 않는다.
        guard let id = callID else { return }
        callID = nil
        Task {
            guard let outcome = try? await CallSessionAPI.end(callID: id, missionCleared: cleared)
            else { return }
            if let stage = outcome.stage {
                RelationshipStage.apply(characterID: character.id, stage: stage)
            }
        }
    }

    /// 고백은 통화의 클라이맥스라 항상 떠 있으면 무게가 없어진다.
    /// 한 번이라도 말을 주고받은 뒤에야 나타나고, 얼굴을 가리지 않도록
    /// 이미 조작 영역인 입력 바 바로 위 오른쪽에 붙인다.
    private var confessButton: some View {
        Button {
            showConfessConfirm = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .bold))
                Text("고백하기")
                    .font(.app(13, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(
                LinearGradient(
                    colors: [Color(red: 1, green: 0.34, blue: 0.54),
                             Color(red: 1, green: 0.45, blue: 0.42)],
                    startPoint: .leading, endPoint: .trailing
                ),
                in: Capsule()
            )
            .shadow(color: Color(red: 1, green: 0.34, blue: 0.54).opacity(0.4), radius: 10, y: 3)
        }
        .buttonStyle(.plain)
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

    /// 앞 화면에서 고른 단계의 세트로 통화한다. 고르지 않고 들어왔으면 서버 기본값(1단계).
    private func loadCallClips() async {
        guard callClips == nil, let cid = Int(character.id) else { return }
        do {
            let clips = try await CallClipsAPI.fetch(characterID: cid, stage: stage?.index)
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

    /// 고백은 결국 '특별한 한 마디'다. 별도 API가 없으므로 대화 흐름을 그대로 태우고,
    /// 이번 통화에서 다시 못 하도록 잠근다.
    private func confess() {
        guard canConfess else { return }
        didConfess = true

        let line = "사실 계속 생각했어. 나랑 만나줄래?"
        appendMessage(fromMe: true, text: line)

        Task {
            isSending = true
            defer { isSending = false }
            do {
                try await send(message: line)
            } catch {
                errorMessage = error.localizedDescription
                didConfess = false   // 전송 자체가 실패했으면 다시 시도할 수 있게
            }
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

    /// 턴을 다 쓰면 자동으로 결과로 넘어간다.
    private func finishIfTurnsExhausted() {
        guard result == nil, usedTurns >= Self.maxTurns else { return }
        finishConversation()
    }

    private func send(message: String) async throws {
        guard let cid = Int(character.id) else { return }
        // 고른 단계를 함께 보낸다. 안 보내면 서버가 1단계 세트에서 반응·발화를 고르는데,
        // 대기 영상은 이 단계 것이라 클립이 넘어갈 때 의상이 바뀐다.
        let response = try await ConversationAPI.send(
            characterID: cid,
            message: message,
            stage: stage?.index
        )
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

        // 테스트 중에는 말하는 영상을 빼고 reaction -> followup 만 재생한다.
        let clips = Self.playsSpeakingClip
            ? plan.orderedClips
            : plan.orderedClips.filter { $0.clipKey != speakingKey }

        // 이번 턴에 틀 클립을 재생 순서대로 지금 바로 받기 시작한다.
        //
        // 예전에는 쓰지도 않는 역재생본만 받고 있었다(발화는 정재생만 한다). 정작 필요한
        // reaction·speaking·followup 은 아무도 미리 받지 않아서, 플레이어가 전환하려는
        // 순간에야 내려받기 시작했다 — 그 몇 초가 그대로 멈춤으로 보였다.
        //
        // 서버 응답이 도착한 지금부터 앞 클립이 재생되는 동안 뒤 클립을 받아 두면,
        // 뒤로 갈수록 기다림이 줄어든다.
        CallMediaCache.shared.prefetchOrdered(clips.compactMap(\.videoURL))

        let items = clips.compactMap { clip -> CallSessionQueueItem? in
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
        if fromMe { finishIfTurnsExhausted() }
    }
}

private struct PendingCallResponse {
    let reply: String
}


/// 통화 결과. 지금은 성공/실패 두 갈래다.
enum CallResult: String, Identifiable {
    case success, fail
    var id: String { rawValue }

    var resourceName: String {
        self == .success ? AppMedia.callResultSuccess : AppMedia.callResultFail
    }
}

/// 결과 영상을 끝까지 보여준 뒤 축포와 함께 결과 문구를 띄운다.
private struct CallResultView: View {
    let outcome: CallResult
    let characterName: String
    /// 이번 통화로 통과한 단계. 보상 문구와 다음 미션을 여기서 뽑는다.
    let stage: Int
    let retryCost: Int
    let onRetry: () -> Void
    /// 실패했을 때 프로필로 보낸다 — 뭘 좋아하는지 읽고 오라는 안내와 짝이다.
    let onProfile: () -> Void
    let onClose: () -> Void

    @State private var finished = false
    @State private var burst = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            OneShotVideoPlayerView(resourceName: outcome.resourceName) {
                guard !finished else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { finished = true }
                if outcome == .success { burst += 1 }
            }
            .ignoresSafeArea()

            // 영상이 끝나면 화면을 살짝 눌러 문구가 읽히게 한다.
            if finished {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            HeartBurstEffect(trigger: burst)

            if finished {
                resultCard
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
        }
    }

    private var resultCard: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 10) {
                Image(systemName: outcome == .success ? "heart.fill" : "heart.slash.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(outcome == .success ? Self.romance : .white.opacity(0.5))
                    .shadow(color: outcome == .success ? Self.romance.opacity(0.6) : .clear,
                            radius: 18)

                Text(outcome == .success ? "미션 성공!" : "이번엔 아쉽게 됐어요")
                    .font(.app(26, weight: .black))
                    .foregroundStyle(.white)

                // 실패는 '다음에 또 해보라'로 끝내면 배울 게 없다.
                // 프로필을 읽고 오라는 구체적인 다음 행동을 준다.
                Text(outcome == .success
                     ? CallMission.reward(afterStage: stage).unlocked
                     : "프로필에서 \(characterName.withParticle("이", "가")) 좋아하는 걸 알아보고,\n그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요")
                    .font(.app(15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            .padding(.horizontal, 28)

            Spacer()

            VStack(spacing: 10) {
                // 성공했으면 다음 미션으로 바로 이어갈 수 있게 한다.
                if outcome == .success, let next = CallMission.reward(afterStage: stage).next {
                    Button(action: onRetry) {
                        HStack(spacing: 8) {
                            Image(systemName: next.icon)
                                .font(.system(size: 14, weight: .bold))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("다음 미션")
                                    .font(.app(10, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.75))
                                Text(next.title)
                                    .font(.app(16, weight: .bold))
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text("\(retryCost)")
                                    .font(.app(13, weight: .bold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(.black.opacity(0.22), in: Capsule())
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(
                            LinearGradient(
                                colors: [Self.romance, Color(red: 1, green: 0.45, blue: 0.42)],
                                startPoint: .leading, endPoint: .trailing
                            ),
                            in: Capsule()
                        )
                        .shadow(color: Self.romance.opacity(0.4), radius: 12, y: 4)
                    }
                    .buttonStyle(.plain)
                }

                // 실패는 끝이 아니라 다시 시도할 수 있는 지점이다.
                if outcome == .fail {
                    Button(action: onRetry) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .bold))
                            Text("다시 도전하기")
                                .font(.app(16, weight: .bold))

                            Spacer()

                            HStack(spacing: 4) {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text("\(retryCost)")
                                    .font(.app(13, weight: .bold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(.black.opacity(0.22), in: Capsule())
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(AppTheme.callButtonGradient, in: Capsule())
                        .shadow(color: AppTheme.callGreen.opacity(0.3), radius: 10, y: 3)
                    }
                    .buttonStyle(.plain)
                }

                // 실패하면 그냥 내보내지 않고 위 안내대로 프로필로 보낸다.
                if outcome == .fail {
                    Button(action: onProfile) {
                        HStack(spacing: 8) {
                            Image(systemName: "person.text.rectangle.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text("프로필 보러가기")
                                .font(.app(16, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color.white.opacity(0.2), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onClose) {
                        Text("나중에")
                            .font(.app(16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color.white.opacity(0.2), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }

    private static let romance = Color(red: 1.0, green: 0.34, blue: 0.54)
}
