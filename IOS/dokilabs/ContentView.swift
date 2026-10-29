import SwiftUI
import AVFAudio

struct ContentView: View {
    @State private var screen: AppScreen = .explore
    @ObservedObject private var softUpdate = SoftUpdatePrompt.shared
    @State private var activeTab: NavTab = .explore
    @State private var searchQuery = ""
    @State private var profileCharacter = Character.placeholder
    @State private var chatRoomCharacter = Character.placeholder
    @State private var previousScreen: AppScreen = .explore
    @State private var followingReturnScreen: AppScreen = .chat
    @State private var chatRoomReturnScreen: AppScreen = .chat
    @State private var videoCallReturnScreen: AppScreen = .chat
    /// 이번 통화를 하기로 한 관계 단계.
    @State private var callStage: CallStage?
    /// 성공한 통화에서 단계 선택으로 돌아올 때만 쓰는 일회성 연출 정보.
    /// 서버는 이미 다음 단계를 연 뒤라, 완료/해금 순서를 화면에서 재현하려면
    /// 방금 깬 단계와 새로 열린 단계를 함께 넘겨야 한다.
    @State private var stageUnlockTransition: StageUnlockTransition?
    /// 이번 통화의 음성 회선. 연결 화면이 먼저 열고 통화 화면이 이어받는다 —
    /// 첫 마디를 소리로 들으려면 `ttsClientId` 가 그 요청에 실려야 하고,
    /// 그러려면 회선이 요청보다 먼저 서 있어야 한다.
    @State private var callVoice: CallVoiceSession?
    @State private var callStageReturnScreen: AppScreen = .chat
    @State private var showCallEntryError = false
    @State private var showMicrophoneEntry = false
    @State private var isCallStoryPresented = false
    @State private var pendingMicrophoneCall: (Character, CallStage)?
    /// 지금 언어로는 이 캐릭터와 통화할 수 없다(프로필 `call_locales`). 연결 화면을 열기 전에 언어를 바꾸게 한다.
    @State private var callLanguageBlock: CallLanguageBlock?
    /// 언어 안내가 멈춰 세운 통화. 언어를 바꾸면 이 단계로 이어 건다 — 알림이 닫히며
    /// `callLanguageBlock` 은 먼저 비므로 따로 들고 있는다.
    @State private var languageBlockedCall: (Character, CallStage)?

    @State private var callEntryTask: Task<Void, Never>?
    @State private var callEntryAttemptID: UUID?

    private var showsBottomBar: Bool {
        switch screen {
        // 탐색은 바를 단다. 스와이프는 카드를 넘기는 화면이지 몰입해서 보는 화면이
        // 아니라, 여기서 바가 사라지면 다른 탭으로 가는 길이 뒤로가기 하나뿐이 된다.
        case .chatRoom, .videoCall, .following, .profile, .plans, .shortsPlayer,
             .callStagePicker, .callConnecting:
            false
        default:
            true
        }
    }

    /// 엣지 스와이프 뒤로가기의 목적지. 각 화면의 onBack 배선과 같은 값을 봐야 한다 —
    /// 한쪽만 고치면 버튼과 제스처가 서로 다른 곳으로 데려간다.
    ///
    /// nil 이면 스와이프를 받지 않는다: 탭 루트(갈 곳이 없다)와 통화 계열
    /// (스와이프 한 번에 통화가 끊기면 사고라, 명시적인 버튼만 받는다).
    private var edgeBackTarget: AppScreen? {
        // 이야기 내부의 뒤로가기는 이야기 화면이 처리한다.
        guard !isCallStoryPresented else { return nil }
        return switch screen {
        case .search: .explore
        case .searchResults: .search
        case .settingsDetail, .plans, .morningCall: .settings
        case .shortsPlayer: .settings
        case .profile: profileBackTarget
        case .following: followingReturnScreen
        case .chatRoom: chatRoomReturnScreen
        case .callStagePicker: callStageReturnScreen
        case .explore, .shorts, .settings, .chat, .callConnecting, .videoCall: nil
        }
    }

    /// 업데이트 안내를 띄워도 되는 때. 통화 흐름과 다른 알림 위에는 띄우지 않는다.
    private var isCalmForUpdatePrompt: Bool {
        switch screen {
        case .callStagePicker, .callConnecting, .videoCall: return false
        default: return !isCallStoryPresented && !showMicrophoneEntry && !showCallEntryError && callLanguageBlock == nil
        }
    }

    /// 탐색은 사진이 화면을 꽉 채워야 하는 화면이라 바가 콘텐츠를 밀지 않는다.
    /// 대신 사진 위에 띄운다 — 바가 탐색에서만 사라지면 다른 탭으로 가는 길이
    /// 끊겨 낯설고, 그렇다고 밀어 올리면 전면 사진이라는 이 화면의 성격을 잃는다.
    private var overlaysBottomBar: Bool { screen == .explore }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                screenContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 왼쪽 가장자리 스와이프 → 뒤로. NavigationStack 이 아니라서 iOS 의
                    // 몸에 밴 제스처가 없었다(HIG). simultaneousGesture 라 스크롤·탭을
                    // 막지 않고, 가장자리에서 시작해 오른쪽으로 충분히 끌었을 때만 잡는다.
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 25, coordinateSpace: .global)
                            .onEnded { value in
                                guard value.startLocation.x < 30,
                                      value.translation.width > 70,
                                      abs(value.translation.height) < 90,
                                      let target = edgeBackTarget else { return }
                                withAnimation(.easeInOut(duration: 0.22)) { screen = target }
                            }
                    )

                if overlaysBottomBar {
                    CustomBottomBar(
                        activeTab: $activeTab,
                        isVisible: showsBottomBar,
                        onSelect: handleNav,
                        floating: true
                    )
                }
            }

            if !overlaysBottomBar {
                CustomBottomBar(
                    activeTab: $activeTab,
                    isVisible: showsBottomBar,
                    onSelect: handleNav
                )
            }
        }
        .background(AppTheme.background)
        .animation(.easeInOut(duration: 0.2), value: showsBottomBar)
        // 관계 단계는 화면마다 흩어져 쓰이는데(잠금·뱃지·고백 버튼) 목록을 부르지 않는
        // 화면에서 먼저 열릴 수 있다. 켤 때 한 번 채워 둔다.
        .task { await RelationshipStage.refresh() }
        .onChange(of: screen) {
            isCallStoryPresented = false
            pendingMicrophoneCall = nil
            showMicrophoneEntry = false
            callLanguageBlock = nil
            languageBlockedCall = nil
            invalidateCallEntryAttempt()
        }
        .callLanguageAlert(
            $callLanguageBlock,
            characterName: chatRoomCharacter.name,
            onSwitch: switchCallLanguageAndConnect,
            // 그 자리에 머문다 — 단계 선택이면 고르던 카드(와 펼친 이야기)가 그대로다.
            onLeave: { languageBlockedCall = nil }
        )
        .alert("마이크를 사용할까요?", isPresented: $showMicrophoneEntry) {
            Button("설정으로 이동") {
                pendingMicrophoneCall = nil
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("마이크 없이 시작") {
                guard let (character, stage) = pendingMicrophoneCall else { return }
                pendingMicrophoneCall = nil
                connectAfterMicrophoneCheck(character, stage: stage)
            }
            Button("취소", role: .cancel) { pendingMicrophoneCall = nil }
        } message: {
            Text("음성으로 대화하려면 설정에서 마이크 접근을 허용해 주세요. 마이크 없이 텍스트로도 통화할 수 있어요.")
        }
        // "새 버전이 있어요" — 통화 흐름(단계 선택·연결·통화)과 다른 알림이 떠 있을 때는 미뤘다가 끝나면 띄운다.
        .alert(LocaleStore.text("새 버전이 있어요"), isPresented: Binding(
            get: { softUpdate.pendingVersion != nil && isCalmForUpdatePrompt },
            set: { if !$0 && softUpdate.pendingVersion != nil { softUpdate.dismiss() } }
        )) {
            Button(LocaleStore.text("업데이트")) { softUpdate.update() }
            Button(LocaleStore.text("나중에"), role: .cancel) { softUpdate.dismiss() }
        } message: {
            Text(softUpdate.message)
        }
        .alert(LocaleStore.text("통화를 준비하지 못했어요"), isPresented: $showCallEntryError) {
            Button("닫기", role: .cancel) {}
            Button("다시 시도") {
                openVideoCall(chatRoomCharacter)
            }
        } message: {
            Text(LocaleStore.text("서버에서 스테이지 정보를 다시 불러와 주세요."))
        }
    }

    @ViewBuilder
    private var screenContent: some View {
        switch screen {
        case .explore:
            ExploreView(
                onProfile: openProfile,
                onVideoCall: openVideoCall
            )

        case .search:
            SearchView(
                onBack: { screen = .explore },
                onResults: { query in
                    searchQuery = query
                    screen = .searchResults(query)
                }
            )

        case .searchResults(let query):
            SearchResultsView(
                query: query,
                onBack: { screen = .search },
                onProfile: openProfile
            )

        case .shorts:
            ShortsView(
                onProfile: openProfile,
                onVideoCall: openVideoCall
            )

        case .settings:
            SettingsView(
                onExplore: { handleNav(.explore) },
                onViewAllFollowing: {
                    followingReturnScreen = .settings
                    screen = .following
                },
                onViewAllShorts: {
                    activeTab = .shorts
                    screen = .shorts
                },
                // 좋아요 목록은 MY 탭 안에서 전체화면으로 훑는다. 여기로는 안 온다.
                onPlayShort: { _ in },
                onOpenCharacter: openProfile,
                onOpenPlans: { screen = .plans },
                onOpenMorningCall: { screen = .morningCall },
                onOpenAppSettings: { screen = .settingsDetail }
            )

        case .settingsDetail:
            SettingsDetailView(onBack: { screen = .settings })

        case .plans:
            PlansView(onBack: { screen = .settings })

        case .morningCall:
            MorningCallView(onBack: { screen = .settings }, onExplore: { handleNav(.explore) })

        case .shortsPlayer(let startID):
            ShortsPlayerView(
                onProfile: openProfile,
                onVideoCall: openVideoCall,
                onBack: { screen = .settings },
                startItemID: startID
            )

        case .profile:
            ProfileView(
                character: profileCharacter,
                onBack: { screen = profileBackTarget },
                onChat: { openChat(profileCharacter) },
                onVideoCall: { openVideoCall(profileCharacter) },
                onProfile: openProfile
            )

        case .chat:
            ChatListView(
                onExplore: { handleNav(.explore) },
                onFollowing: {
                    followingReturnScreen = .chat
                    screen = .following
                },
                onRoom: { character in
                    chatRoomCharacter = character
                    chatRoomReturnScreen = .chat
                    screen = .chatRoom
                },
                onVideoCall: openVideoCall,
                onProfile: openProfile
            )

        case .following:
            FollowingListView(onBack: { screen = followingReturnScreen },
                onProfile: openProfile, onExplore: { handleNav(.explore) })

        case .chatRoom:
            ChatRoomView(
                character: chatRoomCharacter,
                onBack: { screen = chatRoomReturnScreen },
                onVideoCall: { openVideoCall(chatRoomCharacter) }
            )

        case .callStagePicker:
            CallStagePickerView(
                character: chatRoomCharacter,
                unlockTransition: stageUnlockTransition,
                onUnlockAnimationFinished: { stageUnlockTransition = nil },
                startRequestPending: pendingMicrophoneCall != nil,
                onStoryVisibilityChanged: { isCallStoryPresented = $0 },
                onBack: leaveCallStagePicker,
                onStart: { stage, callLocales in beginConnecting(chatRoomCharacter, stage: stage, callLocales: callLocales) }
            )
            .transition(.opacity)

        case .callConnecting:
            if let callStage {
                CallConnectingView(
                    character: chatRoomCharacter,
                    stage: callStage,
                    voice: callVoice,
                    onConnected: { screen = .videoCall },
                    // 연결을 취소하면 통화를 나온 것과 같은 자리로 간다. 예전에는
                    // 무조건 단계 선택으로 보냈는데, 그 화면을 거치지 않고 들어온
                    // 경우(여자친구 바로 걸기)에는 고른 적 없는
                    // 목록이 서 있었다.
                    onCancel: { screen = videoCallReturnScreen }
                )
                .id("connect-\(chatRoomCharacter.id)-\(callStage.index)")
            } else {
                CallStagePickerView(
                    character: chatRoomCharacter,
                    unlockTransition: stageUnlockTransition,
                    onUnlockAnimationFinished: { stageUnlockTransition = nil },
                    startRequestPending: pendingMicrophoneCall != nil,
                    onStoryVisibilityChanged: { isCallStoryPresented = $0 },
                    onBack: leaveCallStagePicker,
                    onStart: { stage, callLocales in beginConnecting(chatRoomCharacter, stage: stage, callLocales: callLocales) }
                )
            }

        case .videoCall:
            VideoCallView(
                character: chatRoomCharacter,
                stage: callStage,
                sharedVoice: callVoice,
                onBack: { screen = videoCallReturnScreen },
                // 통화를 끝내고 가는 길이라, 프로필에서 뒤로 가면 통화가 아니라 원래 화면으로 돌아간다.
                onProfile: openProfileAfterCall,
                // 성공 결과 애니메이션이 끝나면 버튼 입력 없이 단계 선택으로 돌아간다.
                // 방금 깬 카드의 CLEAR와 다음 카드의 해금을 각각 보여 준 뒤에야
                // 사용자가 새 단계를 고를 수 있다.
                onNextStage: { next in
                    let completed = callStage?.index ?? max(1, next.index - 1)
                    stageUnlockTransition = StageUnlockTransition(
                        completedStageIndex: completed,
                        unlockedStageIndex: next.index
                    )
                    callStage = nil
                    callVoice = nil
                    withAnimation(.easeInOut(duration: 0.34)) {
                        screen = .callStagePicker
                    }
                }
            )
            // 캐릭터나 단계가 바뀌면 통화 화면을 새로 만든다.
            //
            // 이게 없으면 SwiftUI 가 같은 자리의 같은 타입이라고 보고 뷰를 재사용해서
            // @State 가 그대로 남는다. callClips 는 한 번만 불러오도록 되어 있어서
            // (callClips == nil 가드), 2단계로 통화하고 나온 뒤 1단계로 들어가면
            // 이전 단계의 클립이 계속 재생된다.
            .id("call-\(chatRoomCharacter.id)-\(callStage?.index ?? 0)")
            .transition(.opacity)
        }
    }

    private func openProfile(_ character: Character) {
        profileCharacter = character
        previousScreen = screen
        screen = .profile
    }

    /// 통화 결과에서 프로필을 열 때 `프로필 ↔ 단계 선택`이 서로를 이전 화면으로
    /// 가리키지 않게 복귀 경로를 한 번 펴 준다.
    ///
    /// 프로필 → 단계 선택 → 통화 → 프로필 순서로 들어오면 원래 값은
    /// `callStageReturnScreen = .profile`, `previousScreen = .callStagePicker`가 되어
    /// 두 뒤로가기 버튼이 영원히 서로를 오갔다. 프로필의 뒤는 단계 선택으로 두되,
    /// 그 단계 선택의 뒤는 최초에 프로필을 열었던 탭 화면으로 넘긴다.
    private func openProfileAfterCall() {
        let returnScreen: AppScreen
        if videoCallReturnScreen == .profile {
            // 여자친구 통화처럼 프로필에서 단계를 거치지 않고 바로 들어온 경우.
            // 프로필을 자기 자신의 뒤로 지정하면 뒤로가기가 멈추므로 원래 부모를 쓴다.
            returnScreen = safeScreenBeforeProfile
        } else {
            returnScreen = videoCallReturnScreen
        }

        if videoCallReturnScreen == .callStagePicker,
           callStageReturnScreen == .profile {
            callStageReturnScreen = safeScreenBeforeProfile
        }

        profileCharacter = chatRoomCharacter
        previousScreen = returnScreen
        screen = .profile
    }

    /// 이미 잘못 엮인 상태가 남아 있어도 뒤로가기 한 번으로 순환을 끊는 안전망.
    private func leaveCallStagePicker() {
        if callStageReturnScreen == .profile,
           previousScreen == .callStagePicker {
            previousScreen = activeTabRoot
        }
        screen = callStageReturnScreen
    }

    private var safeScreenBeforeProfile: AppScreen {
        profileBackTarget
    }

    private var profileBackTarget: AppScreen {
        if previousScreen == .profile { return activeTabRoot }
        if previousScreen == .callStagePicker,
           callStageReturnScreen == .profile {
            return activeTabRoot
        }
        return previousScreen
    }

    private var activeTabRoot: AppScreen {
        switch activeTab {
        case .explore: .explore
        case .shorts: .shorts
        case .chat: .chat
        case .profile: .settings
        }
    }

    private func openChat(_ character: Character) {
        chatRoomCharacter = character
        chatRoomReturnScreen = screen
        screen = .chatRoom
    }

    /// 도전 중이면 만날 단계를 고르고, 여자친구면 최근 단계로 바로 연결한다.
    private func openVideoCall(_ character: Character) {
        let sourceScreen = screen
        let attemptID = UUID()

        invalidateCallEntryAttempt()
        callEntryAttemptID = attemptID
        showCallEntryError = false
        chatRoomCharacter = character
        callStageReturnScreen = sourceScreen
        callStage = nil
        stageUnlockTransition = nil

        // 여자친구는 단계를 고르지 않는다.
        //
        // 단계는 원래 '넘어야 할 관문'이라 고르는 행위 자체가 도전 선언이었다.
        // 다 넘고 나면 그 의미가 사라지고 '오늘 어디서 만날까'만 남는데, 그걸 매번
        // 통화 전에 묻는 건 사귀는 사이에 어울리지 않는다. 아무 데서나 만나고,
        // 마음이 바뀌면 통화하다 바꾼다(통화 화면의 갈아입기).
        let cachedStage = RelationshipStage.index(for: character.id)
        if CallEntryPolicy.route(cachedStage: cachedStage, serverStage: nil) == .stagePicker {
            screen = .callStagePicker
            return
        }

        callEntryTask = Task {
            do {
                guard let cid = Int(character.id) else { throw URLError(.badURL) }
                let detail = try await CharacterProfileAPI.fetch(characterID: cid)
                try Task.checkCancellation()

                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                let route = CallEntryPolicy.route(
                    cachedStage: RelationshipStage.index(for: character.id),
                    serverStage: detail.stage
                )

                if route == .stagePicker {
                    RelationshipStage.apply(characterID: character.id, detail: detail)

                    guard isCurrentCallEntryAttempt(
                        attemptID,
                        characterID: character.id,
                        sourceScreen: sourceScreen
                    ) else { return }
                    screen = .callStagePicker
                    return
                }

                let catalog = try CallStageCatalog(validating: detail)
                let unlocked = catalog.stages.filter(\.isUnlocked).map(\.index)
                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                guard let index = LastCallStage.pick(character.id, from: unlocked),
                      let stage = catalog.stage(index: index),
                      stage.isUnlocked else {
                    throw URLError(.resourceUnavailable)
                }

                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                RelationshipStage.apply(characterID: character.id, detail: detail)

                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                beginConnecting(character, stage: stage, callLocales: detail.callLocales)
            } catch is CancellationError {
                return
            } catch let error as URLError where error.code == .cancelled {
                return
            } catch {
                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                showCallEntryError = true

                guard isCurrentCallEntryAttempt(
                    attemptID,
                    characterID: character.id,
                    sourceScreen: sourceScreen
                ) else { return }
                AppTrace.record(error, context: "통화 진입 카탈로그 cid=\(character.id)")
            }
        }
    }

    private func invalidateCallEntryAttempt() {
        callEntryTask?.cancel()
        callEntryTask = nil
        callEntryAttemptID = nil
    }

    private func isCurrentCallEntryAttempt(
        _ attemptID: UUID,
        characterID: String,
        sourceScreen: AppScreen
    ) -> Bool {
        !Task.isCancelled
            && callEntryAttemptID == attemptID
            && screen == sourceScreen
            && callStageReturnScreen == sourceScreen
            && chatRoomCharacter.id == characterID
            && (sourceScreen != .profile || profileCharacter.id == characterID)
    }

    /// 통화 화면으로 바로 넘기지 않고 연결 화면을 한 번 거친다.
    /// 실제 전화가 잠깐 울리는 그 시간에 첫 영상을 받아 두면 통화가 검은 화면으로 시작하지 않는다.
    ///
    /// 단계 선택의 시작과 여자친구 바로 걸기가 모두 여기로 온다 — 언어 확인도 여기 한 곳에서 한다.
    private func beginConnecting(_ character: Character, stage: CallStage, callLocales: [String]?) {
        guard pendingMicrophoneCall == nil else { return }
        // 지금 언어로 걸 수 없는 캐릭터면 연결 화면도 음성 회선도 열지 않는다. 예전에는 통화 화면에
        // 들어가 서버 409 를 받고서야 알렸다 — 전화가 울리고 영상까지 받은 뒤에 쫓겨나는 꼴이었다.
        // 마이크 권한도 묻기 전이다. 어차피 못 걸 통화에 권한부터 물을 까닭이 없다.
        if let block = CallVoiceLanguage.block(callLocales: callLocales) {
            languageBlockedCall = (character, stage)
            callLanguageBlock = block
            AppTrace.send("통화 언어 연결 전 차단 cid=\(character.id) locale=\(block.locale) available=\(block.available)")
            return
        }
        if AVAudioApplication.shared.recordPermission == .granted {
            connectAfterMicrophoneCheck(character, stage: stage)
            return
        }
        pendingMicrophoneCall = (character, stage)
        Task { @MainActor in
            // 이야기를 닫지 않은 상태에서 권한을 확인하고 연결 화면으로 교체한다.
            guard pendingMicrophoneCall != nil else { return }
            let granted: Bool
            switch AVAudioApplication.shared.recordPermission {
            case .granted: granted = true
            case .undetermined:
                granted = await withCheckedContinuation { continuation in
                    AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
                }
            default: granted = false
            }
            guard pendingMicrophoneCall != nil else { return }
            if granted {
                pendingMicrophoneCall = nil
                connectAfterMicrophoneCheck(character, stage: stage)
            } else {
                showMicrophoneEntry = true
            }
        }
    }

    /// 언어 안내의 "바꾸고 통화하기". 통화 화면 안의 같은 버튼과 같은 길로 언어를 바꾸고, 멈춰 세웠던 단계로 건다.
    private func switchCallLanguageAndConnect(to appLocale: String) {
        callLanguageBlock = nil
        guard let (character, stage) = languageBlockedCall else { return }
        languageBlockedCall = nil
        CallVoiceLanguage.switchAppLanguage(to: appLocale)
        // 이 알림이 닫히는 중에 마이크 안내(알림)를 띄우면 그 안내가 뜨지 못하고 묻힐 수 있다 —
        // 그러면 `pendingMicrophoneCall` 만 남아 다음 시작도 막힌다. 닫힘이 끝난 뒤에 잇는다.
        let sourceScreen = screen
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard screen == sourceScreen, chatRoomCharacter.id == character.id else { return }
            // 바꾼 언어는 목록에서 고른 것이라 다시 막히지 않는다. 목록을 다시 넘기지 않는다.
            beginConnecting(character, stage: stage, callLocales: nil)
        }
    }

    private func connectAfterMicrophoneCheck(_ character: Character, stage: CallStage) {
        chatRoomCharacter = character
        callStage = stage
        // 통화마다 새 회선이다. 지난 통화의 client_id 를 물려 쓰면 서버가 옛 세션으로
        // 소리를 쏜다.
        callVoice = CallVoiceSession.make(clientID: "call-\(UUID().uuidString.prefix(8))")
        // 통화를 나오면 단계 선택으로 돌아간다.
        //
        // 전에는 그 앞 화면(탐색·채팅)까지 한 번에 나갔다. 그런데 통화를 마치고
        // 하려는 일은 대개 **같은 캐릭터의 다음 단계**나 방금 판의 재도전이라,
        // 목록까지 밀려나면 그 캐릭터를 다시 찾아 들어와야 했다.
        //
        // 다만 여자친구는 그 화면을 거쳐 오지 않는다. 단계라는 개념 자체가 끝난
        // 사이라, 통화를 나왔더니 고른 적도 없는 단계 목록이 서 있으면 어디서
        // 굴러온 화면인지 알 수 없다. 온 자리로 돌려보낸다.
        //
        // **통화 화면에서 곧장 다음 단계로 이어 거는 경우**(결과 화면의 '다음
        // 스테이지로 넘어가기')는 지금 화면이 .videoCall 이다. 그대로 적으면 돌아갈
        // 곳이 자기 자신이 되어 뒤로가기가 아무 일도 하지 않았다 — 그때는 앞선
        // 통화가 기억해 둔 자리를 그대로 물려받는다.
        switch screen {
        case .callStagePicker: videoCallReturnScreen = .callStagePicker
        case .videoCall, .callConnecting: break   // 앞 통화의 복귀 지점을 유지
        default: videoCallReturnScreen = screen
        }
        screen = .callConnecting
    }

    private func startVideoCall(_ character: Character, stage: CallStage?) {
        chatRoomCharacter = character
        callStage = stage
        // 단계 선택에서 들어왔으면 거기로 돌아간다. 다른 곳(여자친구 바로 걸기 등)에서
        // 들어왔으면 그 자리로. 통화에서 통화로 이어 걸 때는 앞 통화의 복귀 지점을
        // 물려받는다 — 자기 자신을 적으면 뒤로가기가 멈춘다.
        switch screen {
        case .callStagePicker: videoCallReturnScreen = .callStagePicker
        case .videoCall, .callConnecting: break
        default: videoCallReturnScreen = screen
        }
        screen = .videoCall
    }

    private func handleNav(_ tab: NavTab) {
        switch tab {
        case .explore:
            screen = .explore
        case .shorts:
            screen = .shorts
        case .chat:
            screen = .chat
        case .profile:
            previousScreen = .settings
            screen = .settings
        }
        activeTab = tab
    }
}

#Preview {
    ContentView()
}
